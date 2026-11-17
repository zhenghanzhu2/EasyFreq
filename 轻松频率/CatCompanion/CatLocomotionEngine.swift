import Foundation
import RealityKit
import simd

// MARK: - CatLocomotionEngine（SceneEvents.Update 每帧驱动）
// 新模型（munchkin_cat）无骨骼：动画为模型自带的 morph 轨道，本引擎只负责
// 位移/转向/片段切换，不再有任何程序化骨骼代码。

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
    /// 移动速度 m/s（与走路动画迈步节奏的视觉匹配靠微调这个值）
    var baseWalkSpeed: Float = 0.25
    /// 原始动作以1倍播放时的支撑足后移速度，经模型缩放换算。
    var walkReferenceSpeed: Float = 1.46
    var turnSpring: Float = 14              // 转弯弹簧刚度（0.1s 级快速转向）
    var turnDamping: Float = 8              // 转弯阻尼
    /// 由当前机位提供地板边界；目标与每帧实际位置使用同一约束。
    var constrainPosition: ((SIMD3<Float>) -> SIMD3<Float>)?
    /// 锁死俯仰/侧翻：每帧把模型节点旋转中动画引入的 Pitch/Roll 增量剥离（只允许绕 Y 偏航）
    var lockPitchRoll = true

    /// 动画片段库（Blender 从 munchkin_cat.glb 分割导出；每个动作一组轨道，键为动作名）
    var clips: [String: [AnimationResource]] = [:]
    /// Morph 片段保留各自网格和 target 名称；不得把 Walk 权重绑定到 Idle 网格。
    var clipHosts: [String: Entity] = [:]
    /// 闲置时播放的片段名
    var idleClipName = "Idle"

    // MARK: 实体
    private weak var root: Entity?
    /// 动画宿主：层级中第一个自带动画的实体，轨道从它播放绑定最可靠
    private var animationHost: Entity?
    private var walkControllers: [AnimationPlaybackController] = []
    private var idleControllers: [AnimationPlaybackController] = []
    private var isActive = true

    /// 遮挡/后台时同时冻结轨道和位移，恢复后延续当前动作进度。
    func setActive(_ active: Bool) {
        guard active != isActive else { return }
        isActive = active
        for controller in walkControllers + idleControllers {
            if active { controller.resume() } else { controller.pause() }
        }
    }

    // MARK: 运动状态
    private var target: SIMD3<Float>?
    private var heading: Float = 0          // 当前朝向（弧度，绕Y，唯一的旋转自由度）
    private var desiredHeading: Float = 0
    private var turnVelocity: Float = 0
    private var speed: Float = 0
    private var now: Float = 0
    #if DEBUG
    private var debugTick: Float = 0
    #endif

    // MARK: 安装

    func attach(to cat: Entity) {
        root = cat
        animationHost = Self.findAnimationHost(in: cat) ?? cat
        playIdle()
    }

    /// 深度优先找第一个 availableAnimations 非空的实体
    private static func findAnimationHost(in entity: Entity) -> Entity? {
        if !entity.availableAnimations.isEmpty { return entity }
        for child in entity.children {
            if let hit = findAnimationHost(in: child) { return hit }
        }
        return nil
    }

    func setTarget(_ p: SIMD3<Float>?) {
        target = p.map { constrainPosition?($0) ?? $0 }
        #if DEBUG
        if let p { CatDebugLog.walk.log("setTarget \(p) rootNil=\(self.root == nil)") }
        #endif
    }
    /// 是否已停稳（无目标且速度耗尽）——行为状态机用
    var hasArrived: Bool { target == nil && speed <= 0.02 }
    var catPosition: SIMD3<Float> { root?.position ?? .zero }
    var rootEntity: Entity? { root }
    /// 模型是否有指定动作（行为状态机决定能不能安排对应表演）
    func hasClip(_ name: String) -> Bool {
        if let set = clips[name], !set.isEmpty { return true }
        guard let host = clipHosts[name] ?? animationHost else { return false }
        return host.availableAnimations.contains { "\($0.name)".contains(name) }
    }
    /// 原地转向看向某点
    func faceTowards(_ p: SIMD3<Float>) {
        let d = p - catPosition
        desiredHeading = atan2(d.x, d.z)
        target = nil
    }
    /// 当前移动速度（wander 距离校验用）
    var currentSpeed: Float { speed }

    // MARK: 片段播放

    private var oneShot: (stopAt: Float, onComplete: (() -> Void)?)?

    /// 取动作名对应的整组轨道（无匹配时回退宿主实体上的真实轨道，排除空壳默认值）
    private func trackSet(_ name: String) -> [AnimationResource] {
        if let set = clips[name], !set.isEmpty { return set }
        guard let host = clipHosts[name] ?? animationHost else { return [] }
        var out: [AnimationResource] = []
        var seen = Set<ObjectIdentifier>()
        func collect(_ e: Entity) {
            for animation in e.availableAnimations where "\(animation.name)".contains("/Anim[") {
                if seen.insert(ObjectIdentifier(animation)).inserted { out.append(animation) }
            }
            for c in e.children { collect(c) }
        }
        collect(host)
        return out
    }

    /// USD 的轨道绑定相对于 SkelRoot，而不是文件最外层的聚合节点。
    private func trackBindings(_ name: String) -> [(Entity, AnimationResource)] {
        guard let host = clipHosts[name] else {
            return trackSet(name).compactMap { animation in
                animationHost.map { ($0, animation) }
            }
        }
        var bindings: [(Entity, AnimationResource)] = []
        func collect(_ owner: Entity) {
            for animation in owner.availableAnimations where (animation.name ?? "").contains("/Anim[") {
                bindings.append((owner, animation))
            }
            for child in owner.children { collect(child) }
        }
        collect(host)
        return bindings
    }

    /// 只切换可见网格；公共容器的位置、航向、目标和暂停状态保持不变。
    /// 调用前须停止旧控制器，避免隐藏宿主仍继续求值。
    private func activateHost(for name: String) -> Entity? {
        guard let host = clipHosts[name] ?? animationHost else { return nil }
        if clipHosts[name] != nil {
            var seen = Set<ObjectIdentifier>()
            for candidate in clipHosts.values where seen.insert(ObjectIdentifier(candidate)).inserted {
                candidate.isEnabled = candidate === host
            }
        }
        #if DEBUG
        CatDebugLog.walk.log("clipHost=\(name) entity=\(host.name)")
        #endif
        return host
    }

    private func stopWalk() { walkControllers.forEach { $0.stop() }; walkControllers = [] }
    private func stopIdle() { idleControllers.forEach { $0.stop() }; idleControllers = [] }

    /// 一次性动作：整组轨道单次播放，结束自动回 idle
    func playAction(duration: Float, onComplete: (() -> Void)? = nil, clipName: String) {
        stopWalk(); stopIdle()
        guard activateHost(for: clipName) != nil else { return }
        for (owner, anim) in trackBindings(clipName) {
            let controller = owner.playAnimation(anim, transitionDuration: 0.12)
            if !isActive { controller.pause() }
            idleControllers.append(controller)
        }
        oneShot = (now + duration, onComplete)
    }

    private func playWalk() {
        guard walkControllers.isEmpty else { return }
        stopIdle()
        guard activateHost(for: "Walk") != nil else { return }
        // 显式 .repeat()：.default 模式只播一遍就定格（雕像 bug 的根源）
        for (owner, anim) in trackBindings("Walk") {
            let controller = owner.playAnimation(anim.repeat(), transitionDuration: 0.15)
            if !isActive { controller.pause() }
            walkControllers.append(controller)
        }
    }

    private func playIdle() {
        guard idleControllers.isEmpty else { return }
        stopWalk()
        guard activateHost(for: idleClipName) != nil else { return }
        for (owner, anim) in trackBindings(idleClipName) {
            let controller = owner.playAnimation(anim.repeat(), transitionDuration: 0.25)
            if !isActive { controller.pause() }
            idleControllers.append(controller)
        }
    }

    /// 立即按当前 idleClipName 恢复闲置片段（一次性动作结束时调用）
    func resumeIdle() {
        stopWalk(); stopIdle()
        playIdle()
    }

    // MARK: 每帧回调（RealityView content.subscribe(to: SceneEvents.Update) 注入）

    func update(_ event: SceneEvents.Update) {
        guard isActive, let root else { return }
        // 恢复前台时不能把停顿的整段时间一次性积分成位移。
        let dt = min(Float(event.deltaTime), 0.1)
        now += dt
        #if DEBUG
        debugTick += dt
        if debugTick > 1 {
            debugTick = 0
            if !walkControllers.isEmpty, let host = clipHosts["Walk"] {
                func weights(_ entity: Entity) {
                    if let component = entity.components[BlendShapeWeightsComponent.self] {
                        for set in component.weightSet {
                            let active = zip(set.weightNames, set.weights).filter { abs($0.1) > 0.02 }
                            CatDebugLog.walk.log("weights \(entity.name) \(String(describing: active)) time=\(self.walkControllers.first?.time ?? -1) rate=\(self.walkControllers.first?.speed ?? -1)")
                        }
                    }
                    for child in entity.children { weights(child) }
                }
                weights(host)
            }
            CatDebugLog.walk.log("pos=\(root.position) speed=\(self.speed) idleN=\(self.idleControllers.count) walkN=\(self.walkControllers.count)")
        }
        #endif

        // 朝向独立于位移更新，faceTowards 在静止状态也能生效。
        if let t = target {
            let dir = t - root.position
            if simd_length(dir) < 0.04 {
                target = nil
            } else {
                desiredHeading = atan2(dir.x, dir.z)
            }
        }
        var delta = desiredHeading - heading
        while delta > .pi { delta -= 2 * Float.pi }
        while delta < -.pi { delta += 2 * Float.pi }
        let angularAccel = delta * turnSpring - turnVelocity * turnDamping
        turnVelocity += angularAccel * dt
        heading += turnVelocity * dt
        root.orientation = simd_quatf(angle: heading, axis: SIMD3<Float>(0, 1, 0))

        // 转身时先减速，避免朝着旧方向继续跑出地板；接近目标平滑停下。
        var targetSpeed: Float = 0
        if let t = target {
            let distance = simd_distance(t, root.position)
            let alignment = max(0, fcos(desiredHeading - heading))
            targetSpeed = baseWalkSpeed * min(1, max(distance / 0.35, 0.12)) * alignment
        }
        speed += (targetSpeed - speed) * min(1, dt * 5)
        if target == nil { speed = max(0, speed - dt * 1.5) }
        let previousPosition = root.position
        if speed > 0.001 {
            var stepLength = speed * dt
            if let t = target { stepLength = min(stepLength, simd_distance(t, root.position)) }
            let proposed = root.position + SIMD3<Float>(fsin(heading), 0, fcos(heading)) * stepLength
            root.position = constrainPosition?(proposed) ?? proposed
        }
        let isWalking = target != nil || speed > 0.02
        if isWalking {
            if walkControllers.isEmpty { playWalk() }
        } else if oneShot == nil && idleControllers.isEmpty {
            playIdle()
        }

        // 用实际移动距离同步步频；转弯/减速/触碰边界时也不让脚原速蹬地。
        let travelledSpeed = simd_distance(root.position, previousPosition) / max(dt, 0.0001)
        let playbackSpeed = travelledSpeed / max(walkReferenceSpeed, 0.0001)
        for controller in walkControllers { controller.speed = playbackSpeed }

        // 一次性动作：结束自动回 idle
        if let shot = oneShot, now >= shot.stopAt {
            oneShot = nil
            stopIdle()
            shot.onComplete?()
        }

        StylizedCatMaterial.updateLightingForPosition(root.position)

        // 锁死俯仰/侧翻：把模型节点的旋转每帧投影为纯 Yaw，
        // 只剥离动画引入的 Pitch/Roll 增量，不动静态基准，根治"跷跷板"
        if lockPitchRoll {
            for node in root.children { stripPitchRoll(node) }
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
    /// 给定移速（单位/秒）求播放速率倍率
    static func playbackRate(speed: CGFloat, stride: CGFloat) -> Double {
        guard stride > 0 else { return 1 }
        return Double(speed / stride)
    }
}
