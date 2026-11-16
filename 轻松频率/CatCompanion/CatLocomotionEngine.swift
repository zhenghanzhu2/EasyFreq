import Foundation
import RealityKit
import simd

// MARK: - CatLocomotionEngine（SceneEvents.Update 每帧驱动；骨骼覆盖在动画求值后生效）
// 前提（已写入 docs/资产契约.md）：walk_normal 循环时长须为 1.0s，Root 位移不烘进动画。

#if DEBUG
import os.log
/// 调试日志（统一日志系统，模拟器里 log show --predicate 'subsystem == "catdbg"' 可见）
enum CatDebugLog {
    static let tap = Logger(subsystem: "catdbg", category: "tap")
    static let walk = Logger(subsystem: "catdbg", category: "walk")
}
#endif

// Swift 的 sin/cos 对 Float 会提升为 Double，这里提供确定返回 Float 的三角函数
private func fsin(_ x: Float) -> Float { Float(Foundation.sin(Double(x))) }
private func fcos(_ x: Float) -> Float { Float(Foundation.cos(Double(x))) }

final class CatLocomotionEngine {
    // MARK: 可调参数
    var baseWalkSpeed: Float = 0.55          // m/s，与 walk_normal 自然步幅匹配（契约值）
    var turnSpring: Float = 10               // 转弯弹簧刚度
    var turnDamping: Float = 6               // 转弯阻尼
    var boneSpring: Float = 14               // 骨骼旋转弹簧

    /// 实时 3D：跨文件动画片段库（Blender 每动作导一个 usdz；每个动作是一组轨道，键为动作名）
    var clips: [String: [AnimationResource]] = [:]
    /// 闲置时播放的片段名（默认坐姿；实时 3D 线路通常用 "idle_stand"）
    var idleClipName = "idle_sit"
    /// 程序化骨骼覆盖（脊柱链/尾巴/耳朵）总开关。
    /// 实时 3D 使用 Blender 烘焙的高质量动作时须关闭，否则每帧覆盖会破坏烘焙动画。
    var proceduralOverridesEnabled = false
    /// 锁死俯仰/侧翻：每帧把模型节点（含 MikanRig 对象层）的旋转投影为纯 Yaw，
    /// 杜绝"跷跷板"式的 X 轴 Pitch / Z 轴 Roll 翻动
    var lockPitchRoll = true
    /// 支撑相速度剖面幅度（烘焙动画自带支撑相变化时设为 0 防滑步）
    var dutyWaveAmplitude: Float = 0.18

    // MARK: 骨骼
    private weak var root: Entity?
    /// 动画宿主实体（MikanRig），轨道从它播放保证绑定
    private var animationHost: Entity?
    private var bones: [String: Entity] = [:]
    private var walkControllers: [AnimationPlaybackController] = []
    private var idleControllers: [AnimationPlaybackController] = []

    // MARK: 运动状态
    private var target: SIMD3<Float>?
    private var heading: Float = 0           // 当前朝向（弧度，绕Y）
    private var desiredHeading: Float = 0
    private var turnVelocity: Float = 0
    private var speed: Float = 0
    private var stridePhase: Float = 0       // 步态相位（锚定 clip 1s 循环）
    private var headingHistory: [(t: Float, h: Float)] = []  // 尾巴延迟用
    private var now: Float = 0
    #if DEBUG
    private var debugTick: Float = 0
    #endif

    // 转弯链弹簧状态（头/颈/腰1/腰2），权重 45/30/15/10
    private let chain: [(name: String, weight: Float)] = [
        ("Head", 0.45), ("Neck", 0.30), ("Spine2", 0.15), ("Spine1", 0.10)
    ]
    private var chainAngle: [String: Float] = [:]
    private var chainVelocity: [String: Float] = [:]

    // 耳朵雷达
    private var earTimer: Float = 3
    private var earActive: (name: String, t: Float)?

    /// 骨骼覆盖值（欧拉，绕Y为主 + 少量Z弯曲）
    private var boneYaw: [String: Float] = [:]
    private var boneRoll: [String: Float] = [:]

    // MARK: 安装

    func attach(to cat: Entity) {
        root = cat
        // 动画宿主：轨道挂在 MikanRig 对象上，从该实体播放绑定最可靠
        animationHost = cat.findEntity(named: "MikanRig") ?? cat
        for name in ["Root","Pelvis","Spine1","Spine2","Chest","Neck","Head","L_Ear","R_Ear",
                     "Tail1","Tail2","Tail3","Tail4","Tail5"] {
            bones[name] = cat.findEntity(named: name)
        }
        playIdle()
    }

    func setTarget(_ p: SIMD3<Float>?) {
        target = p
        #if DEBUG
        if let p { CatDebugLog.walk.log("setTarget \(p) rootNil=\(self.root == nil)") }
        #endif
    }
    /// 是否已停稳（无目标且速度耗尽）——行为状态机用
    var hasArrived: Bool { target == nil && speed <= 0.02 }
    var catPosition: SIMD3<Float> { root?.position ?? .zero }
    var rootEntity: Entity? { root }
    /// 原地转向看向某点（respondToTap 的"先转头"）
    func faceTowards(_ p: SIMD3<Float>) {
        let d = p - catPosition
        desiredHeading = atan2(d.x, d.z)
        target = nil
    }
    /// 当前移动速度（wander 距离校验用）
    var currentSpeed: Float { speed }

    // MARK: 一次性动作片段（sit_down/lie_down）：整组轨道单次播放，触点回调 + 结束回 idle
    private var oneShot: (stopAt: Float, contactAt: Float?, fired: Bool, onContact: (() -> Void)?, onComplete: (() -> Void)?)?

    /// 取动作名对应的整组轨道（无匹配时回退宿主实体上的全部轨道）
    private func trackSet(_ name: String) -> [AnimationResource] {
        if let set = clips[name], !set.isEmpty { return set }
        guard let host = animationHost else { return [] }
        var out: [AnimationResource] = []
        func collect(_ e: Entity) {
            out.append(contentsOf: e.availableAnimations)
            for c in e.children { collect(c) }
        }
        collect(host)
        return out
    }

    private func stopWalk() { walkControllers.forEach { $0.stop() }; walkControllers = [] }
    private func stopIdle() { idleControllers.forEach { $0.stop() }; idleControllers = [] }

    func playAction(duration: Float, contactAt: Float? = nil,
                    onContact: (() -> Void)? = nil, onComplete: (() -> Void)? = nil,
                    clipName: String = "paw_play") {
        guard let host = animationHost else { return }
        stopWalk(); stopIdle()
        for anim in trackSet(clipName) {
            idleControllers.append(host.playAnimation(anim, transitionDuration: 0.12))
        }
        oneShot = (now + duration, contactAt.map { now + $0 }, false, onContact, onComplete)
    }

    private func playWalk() {
        guard let host = animationHost, walkControllers.isEmpty else { return }
        stopIdle()
        // 显式 .repeat()：.default 模式只播一遍就定格（雕像 bug 的根源）
        for anim in trackSet("walk_normal") {
            walkControllers.append(host.playAnimation(anim.repeat(), transitionDuration: 0.15))
        }
    }

    private func playIdle() {
        guard let host = animationHost, idleControllers.isEmpty else { return }
        stopWalk()
        for anim in trackSet(idleClipName) {
            idleControllers.append(host.playAnimation(anim.repeat(), transitionDuration: 0.25))
        }
    }

    /// 立即按当前 idleClipName 恢复闲置片段（一次性动作结束/趴卧起身时调用）
    func resumeIdle() {
        stopWalk(); stopIdle()
        playIdle()
    }

    // MARK: 每帧回调（RealityView content.subscribe(to: SceneEvents.Update) 注入）

    func update(_ event: SceneEvents.Update) {
        guard let root else { return }
        let dt = Float(event.deltaTime)
        now += dt
        #if DEBUG
        debugTick += dt
        if debugTick > 1 {
            debugTick = 0
            CatDebugLog.walk.log("pos=\(root.position) speed=\(self.speed) idleN=\(self.idleControllers.count) walkN=\(self.walkControllers.count)")
        }
        #endif
        stridePhase = (stridePhase + dt).truncatingRemainder(dividingBy: 1.0) // walk_normal 契约 1s 循环

        // 1) 速度曲线：SmoothDamp 起步/到达减速 + 步态支撑相速度剖面（duty≈0.6，真实猫步）
        let moving = target != nil
        var targetSpeed: Float = 0
        if moving, let t = target {
            let dist = simd_distance(t, root.position)
            targetSpeed = dist > 0.35 ? baseWalkSpeed : baseWalkSpeed * max(dist / 0.35, 0.12) // 到达减速
            if dist < 0.04 { target = nil }
        }
        // SmoothDamp 近似（指数趋近 + 限速，起步平滑）
        let accel = (targetSpeed - speed) * min(1, dt * 5)
        speed += accel
        // 支撑相微速剖面：触地相身体越过支撑爪时减速、摆动相加速（防滑的生物力学来源）
        let dutyWave: Float = Float(1.0) + dutyWaveAmplitude * fsin(stridePhase * 2 * Float.pi - Float(0.9))
        let v = speed * dutyWave
        /// 等效播放速率（RealityKit 公开 API 无 rate 控制；以速度锚定步态相位实现同一效果，
        /// 若后续系统提供 rate，可直接用此值）
        let playbackSpeed = speed / baseWalkSpeed

        // 位移 + 平滑转弯
        if moving, let t = target {
            let dir = t - root.position
            desiredHeading = atan2(dir.x, dir.z)
            // 角度差 → 弹簧阻尼角速度
            var delta = desiredHeading - heading
            while delta > .pi { delta -= 2 * Float.pi }
            while delta < -.pi { delta += 2 * Float.pi }
            let angularAccel = delta * turnSpring - turnVelocity * turnDamping
            turnVelocity += angularAccel * dt
            heading += turnVelocity * dt
            root.orientation = simd_quatf(angle: heading, axis: SIMD3<Float>(0, 1, 0)) // Root 只随整体航向，微分权给脊柱链
            let sh: Float = fsin(heading)
            let ch: Float = fcos(heading)
            let step = SIMD3<Float>(sh, 0, ch) * SIMD3<Float>(v * dt, v * dt, v * dt)
            root.position = root.position + step
        } else if speed > 0.01 {
            speed = max(0, speed - dt * 1.5)
            let sh2: Float = fsin(heading); let ch2: Float = fcos(heading); let sv: Float = speed * dutyWave * dt; root.position = root.position + SIMD3<Float>(sh2 * sv, 0, ch2 * sv)
        } else if idleControllers.isEmpty {
            playIdle()
        }
        let isWalking = (moving ?? false) || speed > 0.02
        if isWalking && walkControllers.isEmpty { playWalk() }

        if proceduralOverridesEnabled {
        // 记录航向历史（尾巴延迟 0.08s/节）
        headingHistory.append((now, heading))
        while let first = headingHistory.first, now - first.t > 0.5 { headingHistory.removeFirst() }
        func headingAt(_ ago: Float) -> Float {
            let t = now - ago
            for i in stride(from: headingHistory.count - 1, through: 1, by: -1) {
                let a = headingHistory[i-1], b = headingHistory[i]
                if a.t <= t && t <= b.t {
                    let f = (t - a.t) / max(b.t - a.t, 0.0001)
                    return a.h + (b.h - a.h) * f
                }
            }
            return headingHistory.first?.h ?? heading
        }

        // 2) 程序化脊柱链：头先转 45% → 颈 30% → 腰 15% → 后腰 10%，弹簧阻尼
        let chainDelta = { () -> Float in
            var d = desiredHeading - heading
            while d > .pi { d -= 2 * Float.pi }
            while d < -.pi { d += 2 * Float.pi }
            return d
        }()
        for (name, weight) in chain {
            let goal = chainDelta * weight
            let cur = chainAngle[name, default: 0]
            let vel = chainVelocity[name, default: 0]
            let a = (goal - cur) * boneSpring - vel * 8
            let nv = vel + a * dt
            chainVelocity[name] = nv
            chainAngle[name] = cur + nv * dt
            boneYaw[name] = chainAngle[name] ?? 0
        }
        // Root 补偿：链已分担大部分转角，Root 最终对齐航向（由上面 heading 驱动，无突变）

        // 3) 尾巴：每节 0.08s 相位延迟的正弦 + 转弯离心情性反向偏移
        let wag: Float = isWalking ? Float(1.0) : Float(0.35)
        for i in 1...5 {
            let name = "Tail\(i)"
            let past = headingAt(Float(i) * 0.08)
            let phaseArg: Float = stridePhase * 2 * Float.pi - Float(i) * Float(0.75)
            let waveAmp: Float = (Float(4.0) + Float(i)) * wag
            var bend: Float = fsin(phaseArg) * waveAmp
            let inertialGain: Float = min(Float(1), abs(turnVelocity) * 6 + Float(0.3))
            let inertial: Float = (heading - past) * Float(55) / Float(i) * inertialGain * Float(-1)
            bend += inertial // 反向离心惯性
            boneRoll[name] = bend
        }

        // 4) Idle 耳朵雷达：3~6s 随机单耳抖动 0.25s
        earTimer -= dt
        if earTimer <= 0 {
            earTimer = Float.random(in: 3...6)
            earActive = (Bool.random() ? "L_Ear" : "R_Ear", 0.25)
        }
        if var (name, t) = earActive {
            t -= dt
            let env = fsin((0.25 - t) / 0.25 * Float.pi)          // 回弹包络
            boneRoll[name] = (boneRoll[name] ?? 0) + fsin(now * 55) * 14 * env
            earActive = t > 0 ? (name, t) : nil
        }

        // MARK: Post-Animation 骨骼覆盖（Update 在动画求值后触发，直接写关节实体变换）
        // 写相对父关节的局部旋转：yaw（水平）与 roll（侧弯）合成
        for (name, yaw) in boneYaw {
            guard let e = bones[name] else { continue }
            let roll = boneRoll[name] ?? 0
            let q = simd_quatf(angle: yaw * Float.pi / 180, axis: SIMD3<Float>(0, 1, 0))
                * simd_quatf(angle: roll * Float.pi / 180, axis: SIMD3<Float>(0, 0, 1))
            e.orientation = q
        }
        for (name, roll) in boneRoll {
            if boneYaw[name] != nil { continue }
            guard let e = bones[name] else { continue }
            let q = simd_quatf(angle: roll * Float.pi / 180, axis: SIMD3<Float>(0, 0, 1))
            e.orientation = q
        }
        } // proceduralOverridesEnabled
        // 一次性动作：触点回调与结束处理
        if var shot = oneShot {
            if let ca = shot.contactAt, !shot.fired, now >= ca {
                shot.fired = true; oneShot = shot
                shot.onContact?()
            }
            if now >= shot.stopAt {
                oneShot = nil
                stopIdle()
                shot.onComplete?()
            } else if shot.fired {
                oneShot = shot
            }
        }
        StylizedCatMaterial.updateLightingForPosition(root.position)

        // 锁死俯仰/侧翻：把模型文件根节点与 MikanRig 对象层的旋转每帧投影为纯 Yaw，
        // 只剥离动画引入的 Pitch/Roll 增量，不动静态基准（含 Blender 轴向补偿），根治"跷跷板"
        if lockPitchRoll {
            for node in root.children { stripPitchRoll(node) }
            if let rigObj = root.findEntity(named: "MikanRig") { stripPitchRoll(rigObj) }
        }
    }

    /// 各锁定节点的基准朝向（attach 后首帧记录），只剥离相对基准的俯仰/侧翻增量
    private var pitchRollBaseline: [ObjectIdentifier: simd_quatf] = [:]

    /// 提取四元数的纯偏航分量（X/Z 旋转清零）；simd_quatf 分量走 .vector
    private func yawOnly(_ q: simd_quatf) -> simd_quatf {
        let v = q.vector
        let yaw = atan2f(2 * (v.w * v.y + v.x * v.z), 1 - 2 * (v.y * v.y + v.x * v.x))
        return simd_quatf(angle: yaw, axis: SIMD3<Float>(0, 1, 0))
    }

    private func stripPitchRoll(_ e: Entity) {
        let id = ObjectIdentifier(e)
        guard let base = pitchRollBaseline[id] else {
            pitchRollBaseline[id] = e.orientation
            return
        }
        let delta = e.orientation * base.inverse
        e.orientation = yawOnly(delta) * base
    }
}

// MARK: - 兼容接口（2D 行为管理器仍在使用）

extension CatLocomotionEngine {
    /// 2D：由累计位移算帧号（防滑步）
    static func frameIndex(distance: CGFloat) -> Int {
        Int((distance / 0.115) * 10.0) % 10
    }
    /// 给定移速（单位/秒）求 walk_normal 播放速率倍率（3D 用）
    static func playbackRate(speed: CGFloat, stride: CGFloat) -> Double {
        guard stride > 0 else { return 1 }
        return Double(speed / stride)
    }
}
