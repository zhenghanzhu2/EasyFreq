import Foundation
import RealityKit
import simd

// MARK: - CatLocomotionEngine（SceneEvents.Update 每帧驱动）
// 新模型（munchkin_cat）无骨骼：动画为模型自带的 morph 轨道，本引擎只负责
// 位移/转向与形态权重求值；足掌由世界锚点和离线corrective锁定，不虚构骨骼。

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

/// 离线足掌接触数据。center 保留 Blender Z-up，形态修正轴使用 RealityKit Y-up。
struct GroundedCatMotion: Decodable {
    struct Foot: Decodable {
        let center: [Float]
        let contact: Float
        let swingProgress: Float
        let minHeight: Float?
    }
    struct Frame: Decodable {
        let frame: Int
        let time: Float
        let rootDistance: Float
        let feet: [String: Foot]
    }
    struct CorrectiveNames: Decodable {
        let xPos, xNeg, yPos, yNeg, zPos, zNeg: String
        let yawSinPos, yawSinNeg, yawCosMinusOne: String
        var all: [String] { [xPos, xNeg, yPos, yNeg, zPos, zNeg, yawSinPos, yawSinNeg, yawCosMinusOne] }
    }
    let version: Int
    let fps: Float
    let cycleFrames: Int
    let sourceCycleSeconds: Float
    let sourceStride: Float
    let sourceGround: Float
    let referenceHeight: Float
    let frameKeys: [String]
    let frames: [Frame]
    let correctiveNames: [String: CorrectiveNames]
    let restFrameIndex: Int
    let restKey: String
    let restFeet: [String: Foot]
    let idleMorphTarget: String?
    let idlePeriodSeconds: Float?
    let breathAmplitude: Float?
    let accelerationForwardKey: String?
    let accelerationBrakeKey: String?
}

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

    // MARK: 足掌世界锚点（同一宿主：起步、行走、收步、呼吸）
    private var groundedMotion: GroundedCatMotion?
    private var groundedScale: Float = 1
    private var groundedOffset = SIMD3<Float>.zero
    private(set) var configuredGroundedGait = false
    private(set) var groundedGaitError: String?
    private var gaitDistance: Float = 0
    private var gaitRestBlend: Float = 1
    private var gaitStepAmplitude: Float = 1
    private var gaitSettling = false
    private var groundedStopPending = false
    private var settleFeetRemaining = Set<String>()
    private struct MorphBinding {
        let entity: Entity
        let setIndex: Int
        let names: [String]
    }
    private var groundedBindings: [MorphBinding] = []
    private struct FootAnchor {
        var planted = false
        var hasAnchor = false
        var position = SIMD3<Float>.zero
        var yaw: Float = 0
        var releaseTranslation = SIMD3<Float>.zero
        var releaseYaw: Float = 0
        var settleSwingStart: Float?
    }
    private var footAnchors: [String: FootAnchor] = [:]
    private var maximumFootCorrection: Float = 0
    private var maximumFootYaw: Float = 0
    // 单位为场景长度/秒；这些是与当前猫身高匹配的动画调参，不是生物实测值。
    private let forwardAcceleration: Float = 0.42
    private let brakingAcceleration: Float = 0.60
    private let maximumJerk: Float = 1.8
    private var groundedTime: Float = 0
    private var acceleration: Float = 0
    private var desiredSpeed: Float = 0
    private var pivoting = false
    private var brakePlan: GroundedBrakePlan?

    /// 三段 S 形制动：jerk 降加速度、恒制动、jerk 回零；位移/速度来自同一解析曲线。
    private struct GroundedBrakePlan {
        let initialSpeed: Float
        let initialAcceleration: Float
        let jerk: Float
        let rampDown: Float
        let hold: Float
        let rampUp: Float
        var elapsed: Float = 0
        var duration: Float { rampDown + hold + rampUp }
        init(speed: Float, acceleration: Float, limit: Float, jerk: Float) {
            initialSpeed = speed; initialAcceleration = acceleration; self.jerk = jerk
            let peak = min(limit, sqrt(max(0, jerk * speed + 0.5 * acceleration * acceleration)))
            rampDown = max(0, (acceleration + peak) / jerk)
            let v1 = speed + acceleration * rampDown - 0.5 * jerk * rampDown * rampDown
            hold = max(0, (v1 - peak * peak / (2 * jerk)) / max(peak, 0.00001))
            rampUp = peak / jerk
        }
        func sample(_ time: Float) -> (speed: Float, acceleration: Float, distance: Float) {
            var v = initialSpeed, a = initialAcceleration, d: Float = 0
            var remaining = min(time, duration)
            for (length, j) in [(rampDown, -jerk), (hold, Float(0)), (rampUp, jerk)] {
                let t = min(remaining, length)
                d += v * t + 0.5 * a * t * t + j * t * t * t / 6
                v += a * t + 0.5 * j * t * t
                a += j * t
                remaining -= t
                if remaining <= 0 { break }
            }
            if time >= duration { v = 0; a = 0 }
            return (max(0, v), a, max(0, d))
        }
    }
    #if DEBUG
    private let groundingAuditEngineID = UUID().uuidString
    private let groundingAuditEnabled = ProcessInfo.processInfo.arguments.contains("-CatGroundingAudit")
    private var groundingAuditSample: [String: Any] = [:]
    #endif

    /// 在 attach 前注入；静态归一化不会改变世界足掌锚点。
    func configureGroundedGait(_ motion: GroundedCatMotion, sourceScale: Float,
                              sourceOffset: SIMD3<Float>) {
        groundedMotion = motion
        groundedScale = sourceScale
        groundedOffset = sourceOffset
        gaitDistance = 0
        gaitRestBlend = 1
        gaitStepAmplitude = 1
        gaitSettling = false
        acceleration = 0
        brakePlan = nil
        pivoting = false
        groundedStopPending = false
        settleFeetRemaining = []
        footAnchors = [:]
        if root != nil { prepareGroundedBindings() }
    }

    private func prepareGroundedBindings() {
        configuredGroundedGait = false
        groundedBindings = []
        guard let motion = groundedMotion, let host = clipHosts["Walk"],
              motion.version == 1, motion.sourceStride > 0,
              motion.cycleFrames > 1, motion.frames.count == motion.cycleFrames + 1,
              motion.frameKeys.count == motion.frames.count,
              motion.restFrameIndex == 0, groundedScale > 0 else {
            groundedGaitError = "Invalid grounded gait metadata or missing Walk host"
            return
        }
        var available = Set<String>()
        func collect(_ node: Entity) {
            if let component = node.components[BlendShapeWeightsComponent.self] {
                for index in component.weightSet.indices {
                    let names = component.weightSet[index].weightNames
                    if names.contains(motion.frameKeys[0]) {
                        groundedBindings.append(MorphBinding(entity: node, setIndex: index, names: names))
                        available.formUnion(names)
                    }
                }
            }
            for child in node.children { collect(child) }
        }
        collect(host)
        let required = motion.frameKeys + [motion.restKey] + motion.correctiveNames.values.flatMap(\.all)
        let missing = required.filter { !available.contains($0) }
        guard !groundedBindings.isEmpty, missing.isEmpty else {
            groundedGaitError = "Missing grounded morph targets: " + missing.joined(separator: ",")
            #if DEBUG
            CatDebugLog.walk.error("\(self.groundedGaitError ?? "")")
            #endif
            return
        }
        stopWalk(); stopIdle()
        // Imported USD clips must never overwrite the manually composed pose/corrective weights.
        host.stopAllAnimations(recursive: true)
        _ = activateHost(for: "Walk")
        groundedGaitError = nil
        configuredGroundedGait = true
        applyGroundedPose()
        #if DEBUG
        CatDebugLog.walk.log("grounded gait ready bindings=\(self.groundedBindings.count) stride=\(motion.sourceStride * self.groundedScale)")
        #endif
    }

    // MARK: 安装

    func attach(to cat: Entity) {
        root = cat
        animationHost = Self.findAnimationHost(in: cat) ?? cat
        if groundedMotion != nil { prepareGroundedBindings() }
        if !configuredGroundedGait { playIdle() }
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
        if configuredGroundedGait {
            // 新落点接续现有速度和加速度，重新规划；取消目标也先制动而非瞬停。
            brakePlan = p == nil && speed > 0.001
                ? GroundedBrakePlan(speed: speed, acceleration: acceleration,
                                    limit: brakingAcceleration, jerk: maximumJerk) : nil
        }
        #if DEBUG
        if let p { CatDebugLog.walk.log("setTarget \(p) rootNil=\(self.root == nil)") }
        #endif
    }
    /// 是否已停稳（无目标且速度耗尽）——行为状态机用
    var hasArrived: Bool {
        if configuredGroundedGait { return target == nil && speed <= 0.001 && !gaitSettling && gaitRestBlend >= 0.999 }
        return target == nil && speed <= 0.02
    }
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
        if configuredGroundedGait {
            target = nil
            gaitSettling = gaitRestBlend < 0.999
            return
        }
        stopWalk(); stopIdle()
        playIdle()
    }

    // MARK: 每帧回调（RealityView content.subscribe(to: SceneEvents.Update) 注入）

    func update(_ event: SceneEvents.Update) {
        guard isActive, let root else { return }
        // 恢复前台时不能把停顿的整段时间一次性积分成位移。
        let dt = min(Float(event.deltaTime), 0.1)
        now += dt
        if configuredGroundedGait {
            // 固定上限子步保持低帧率时的制动与接触事件一致；暂停期间不补跑。
            let count = max(1, Int(ceil(dt / (1.0 / 60.0))))
            for _ in 0..<count { updateGrounded(dt: dt / Float(count)) }
            StylizedCatMaterial.updateLightingForPosition(root.position)
            return
        }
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

    // MARK: 手动足锁求值

    private func wrapAngle(_ value: Float) -> Float {
        atan2f(sinf(value), cosf(value))
    }

    private func updateGrounded(dt: Float) {
        groundedTime += dt
        guard let root, let motion = groundedMotion else { return }
        let stride = motion.sourceStride * groundedScale
        let previous = root.position
        let previousHeading = heading
        var phaseTravel: Float = 0

        // 起步先从站稳形态回到 cycle 0；足掌仍是同一模板、同一锚点。
        if target != nil && gaitRestBlend > 0 {
            gaitRestBlend = max(0, gaitRestBlend - dt / 0.24)
            speed = 0
            applyGroundedPose()
            logGroundedAudit(dt: dt)
            return
        }
        if let destination = target,
           simd_distance(destination, root.position) < 0.04,
           speed < 0.001, abs(acceleration) < 0.01, brakePlan == nil {
            target = nil
        }
        var phaseScale: Float = 1
        // 极低速被新指令打断时仍让残余加速度按 jerk 回零，再进入站稳形态。
        let physicallyMoving = target != nil || speed > 0.001 || brakePlan != nil || acceleration != 0
        if physicallyMoving {
            let destination = target
            let distance = destination.map { simd_distance($0, root.position) } ?? 0
            if let destination {
                let d = destination - root.position
                desiredHeading = atan2f(d.x, d.z)
            }
            let angle = wrapAngle(desiredHeading - heading)
            if abs(angle) > .pi / 2 { pivoting = true }
            if abs(angle) < 0.35 { pivoting = false }
            let alignment = max(0, cosf(angle))
            let brisk = 1 + 0.20 * min(1, max(0, (distance - 0.35) / 0.65))
            desiredSpeed = destination == nil || pivoting ? 0 : baseWalkSpeed * brisk * alignment * alignment
            desiredSpeed = min(desiredSpeed, sqrt(max(0, 2 * brakingAcceleration * (distance - 0.015))))

            let predicted = GroundedBrakePlan(speed: speed, acceleration: acceleration,
                                              limit: brakingAcceleration, jerk: maximumJerk)
            let stopDistance = predicted.sample(predicted.duration).distance
            let direction = SIMD3<Float>(sinf(heading), 0, cosf(heading))
            let probeLength = max(0.06, stopDistance + speed * dt + 0.025)
            let probe = root.position + direction * probeLength
            let reachable = constrainPosition?(probe) ?? probe
            let clearance = max(0, simd_dot(reachable - root.position, direction))
            let nearTarget = distance - 0.015 <= stopDistance + speed * dt + 0.003 && alignment > 0.9
            let nearBoundary = clearance < probeLength - 0.001
            if brakePlan == nil && speed > 0.003 && (nearTarget || nearBoundary || pivoting || destination == nil) {
                brakePlan = predicted
            }
            let previousSpeed = speed
            var step: Float
            if var plan = brakePlan {
                let before = plan.sample(plan.elapsed)
                plan.elapsed = min(plan.elapsed + dt, plan.duration)
                let after = plan.sample(plan.elapsed)
                step = after.distance - before.distance
                speed = after.speed; acceleration = after.acceleration; desiredSpeed = 0
                brakePlan = plan.elapsed >= plan.duration ? nil : plan
            } else {
                let wantedAcceleration = max(-brakingAcceleration,
                    min(forwardAcceleration, (desiredSpeed - speed) / 0.28))
                let oldAcceleration = acceleration
                acceleration += max(-maximumJerk * dt, min(maximumJerk * dt, wantedAcceleration - acceleration))
                speed = max(0, speed + (oldAcceleration + acceleration) * 0.5 * dt)
                step = (previousSpeed + speed) * 0.5 * dt
            }
            // 大角度先制动，再以抬脚小步原地转向；没有向旧方向前进的速度下限。
            let yawRate: Float = pivoting && speed < 0.025 ? 1.0 : min(0.8, max(0.45, speed / 0.30))
            let turnStep = max(-yawRate * dt, min(yawRate * dt, angle))
            heading += turnStep
            root.orientation = simd_quatf(angle: heading, axis: [0, 1, 0])
            let proposed = root.position + SIMD3<Float>(sinf(heading), 0, cosf(heading)) * max(0, step)
            root.position = constrainPosition?(proposed) ?? proposed

            // 真实速度决定步幅，弧长决定转身步频；整腿缩步而非只拉动足掌。
            let speedAmplitude = 0.28 + 0.72 * min(1, speed / max(baseWalkSpeed, 0.001))
            let turnAmplitude = 0.28 + 0.72 * alignment
            var wantedAmplitude = min(speedAmplitude, turnAmplitude)
            if maximumFootCorrection > 0.085 { wantedAmplitude = min(wantedAmplitude, 0.28) }
            gaitStepAmplitude += (wantedAmplitude - gaitStepAmplitude) * min(1, dt * 8)
            phaseScale = max(gaitStepAmplitude, 0.28)
            phaseTravel = simd_distance(root.position, previous)
                + abs(wrapAngle(heading - previousHeading)) * 0.16 * groundedScale
            gaitSettling = true
            groundedStopPending = false
            settleFeetRemaining = []
        } else {
            desiredSpeed = 0
            if gaitSettling {
                if !groundedStopPending {
                    groundedStopPending = true
                    settleFeetRemaining = Set(motion.correctiveNames.keys)
                }
                gaitStepAmplitude += (0.28 - gaitStepAmplitude) * min(1, dt * 8)
                phaseTravel = stride * dt / max(motion.sourceCycleSeconds, 0.1)
            } else {
                gaitRestBlend = min(1, gaitRestBlend + dt / 0.30)
            }
        }

        let nextDistance = gaitDistance + phaseTravel / (groundedScale * phaseScale)
        if !physicallyMoving && gaitSettling && settleFeetRemaining.isEmpty && nextDistance >= motion.sourceStride {
            gaitDistance = 0
            gaitSettling = false
            groundedStopPending = false
        } else {
            gaitDistance = nextDistance.truncatingRemainder(dividingBy: motion.sourceStride)
        }
        applyGroundedPose()
        logGroundedAudit(dt: dt)
    }

    private func logGroundedAudit(dt: Float) {
        #if DEBUG
        if groundingAuditEnabled {
            let state: [String: Any] = ["engineID": groundingAuditEngineID, "time": groundedTime, "dt": dt, "speed": speed,
                "acceleration": acceleration, "desiredSpeed": desiredSpeed,
                "position": [catPosition.x, catPosition.y, catPosition.z], "heading": heading,
                "braking": brakePlan != nil, "pivoting": pivoting,
                "target": target.map { [$0.x, $0.y, $0.z] } as Any? ?? NSNull()]
            if let data = try? JSONSerialization.data(withJSONObject: state, options: [.sortedKeys]),
               let line = String(data: data, encoding: .utf8) { print("groundingDynamics=\(line)") }
        }
        debugTick += dt
        guard debugTick >= (groundingAuditEnabled ? 0.5 : 1) else { return }
        debugTick = 0
        CatDebugLog.walk.log("grounded phaseDistance=\(self.gaitDistance) rest=\(self.gaitRestBlend) support=\(self.footAnchors.values.filter { $0.planted }.count) maxCorrection=\(self.maximumFootCorrection) maxYaw=\(self.maximumFootYaw) error=\(self.groundedGaitError ?? "none", privacy: .public)")
        if groundingAuditEnabled,
           let data = try? JSONSerialization.data(withJSONObject: groundingAuditSample, options: [.sortedKeys]),
           let line = String(data: data, encoding: .utf8) {
            CatDebugLog.walk.log("groundingAudit=\(line, privacy: .public)")
            // Unified log truncates a full morph payload; stdout preserves the reviewable sample.
            print("groundingAudit=\(line)")
        }
        #endif
    }

    private func applyGroundedPose() {
        guard let root, let motion = groundedMotion, configuredGroundedGait else { return }
        let frames = motion.frames
        var lower = 0
        while lower + 1 < frames.count - 1 && frames[lower + 1].rootDistance <= gaitDistance { lower += 1 }
        let upper = min(lower + 1, frames.count - 1)
        let interval = frames[upper].rootDistance - frames[lower].rootDistance
        let mix = interval > 0 ? min(1, max(0, (gaitDistance - frames[lower].rootDistance) / interval)) : 0
        let rest = gaitRestBlend
        let cycleInfluence = (1 - rest) * gaitStepAmplitude
        var weights: [String: Float] = [
            motion.frameKeys[lower]: (1 - mix) * cycleInfluence,
            motion.frameKeys[upper]: mix * cycleInfluence,
            motion.restKey: 1 - cycleInfluence
        ]
        if let breathKey = motion.idleMorphTarget {
            let period = max(motion.idlePeriodSeconds ?? 4, 1)
            weights[breathKey] = rest * (motion.breathAmplitude ?? 0.18)
                * (0.5 - 0.5 * cosf(now * 2 * .pi / period))
        }
        if let key = motion.accelerationForwardKey {
            weights[key] = min(1, max(0, acceleration / forwardAcceleration))
        }
        if let key = motion.accelerationBrakeKey {
            weights[key] = min(1, max(0, -acceleration / brakingAcceleration))
        }
        let ground = motion.sourceGround * groundedScale + groundedOffset.y
        maximumFootCorrection = 0
        maximumFootYaw = 0
        for name in motion.correctiveNames.keys.sorted() {
            guard let first = frames[lower].feet[name], let second = frames[upper].feet[name],
                  let keys = motion.correctiveNames[name], first.center.count == 3,
                  second.center.count == 3 else { continue }
            let a = SIMD3<Float>(first.center[0], first.center[2], -first.center[1])
            let b = SIMD3<Float>(second.center[0], second.center[2], -second.center[1])
            let cycleCenter = a + (b - a) * mix
            let restCenterArray = motion.restFeet[name]?.center ?? first.center
            let restCenter = SIMD3<Float>(restCenterArray[0], restCenterArray[2], -restCenterArray[1])
            let centerSource = restCenter + (cycleCenter - restCenter) * cycleInfluence
            let centerRoot = centerSource * groundedScale + groundedOffset
            let contact = first.contact + (second.contact - first.contact) * mix
            // 落地帧的swingProgress重置为0；插值应走向1，不能倒播释放修正。
            let swingEnd = first.contact < 1 && second.contact >= 1 ? Float(1) : second.swingProgress
            let swing = first.swingProgress + (swingEnd - first.swingProgress) * mix
            let planted = contact >= 0.999 || rest > 0
            var anchor = footAnchors[name] ?? FootAnchor()
            var translation = SIMD3<Float>.zero
            var rotation: Float = 0
            if planted {
                if !anchor.planted {
                    // 收步的摆动脚直接落在中立足位，之后混回 rest 不再拖脚。
                    let landingCenter = target == nil && groundedStopPending
                        ? restCenter * groundedScale + groundedOffset : centerRoot
                    anchor.position = root.position + root.orientation.act(landingCenter)
                    anchor.position.y = ground
                    anchor.yaw = heading
                    anchor.hasAnchor = true
                    // 每只脚至少重新落一次短步，再收回休息形态，避免长步旧足位拉伸腿。
                    if target == nil && groundedStopPending { settleFeetRemaining.remove(name) }
                }
                anchor.planted = true
                anchor.settleSwingStart = nil
                translation = (root.orientation.inverse.act(anchor.position - root.position) - centerRoot) / groundedScale
                rotation = wrapAngle(anchor.yaw - heading)
            } else {
                if anchor.planted {
                    // 在抬脚时记录连续的修正量，摆腿前段平滑释放，不瞬间清零脚位。
                    anchor.releaseTranslation = (root.orientation.inverse.act(anchor.position - root.position) - centerRoot) / groundedScale
                    anchor.releaseYaw = wrapAngle(anchor.yaw - heading)
                }
                anchor.planted = false
                let progress = min(1, max(0, swing / 0.45))
                let fade = 1 - progress * progress * (3 - 2 * progress)
                translation = anchor.releaseTranslation * fade
                rotation = anchor.releaseYaw * fade
                if target == nil && groundedStopPending {
                    // 若指令发生在摆腿途中，从当前进度接入，避免把空中脚瞬移到新轨迹。
                    if anchor.settleSwingStart == nil { anchor.settleSwingStart = swing }
                    let start = anchor.settleSwingStart ?? 0
                    let progress = min(1, max(0, (swing - start) / max(1 - start, 0.001)))
                    let landingBlend = progress * progress * (3 - 2 * progress)
                    translation += (restCenter - centerSource) * landingBlend
                } else {
                    anchor.settleSwingStart = nil
                }
                // 按整个足掌最低点保底，不能用足中心代替倾斜脚趾的高度。
                let minimumA = first.minHeight ?? first.center[2]
                let minimumB = second.minHeight ?? second.center[2]
                let minWorldY = root.position.y + groundedOffset.y
                    + ((minimumA + (minimumB - minimumA) * mix) * cycleInfluence
                       + (motion.restFeet[name]?.minHeight ?? 0) * (1 - cycleInfluence)) * groundedScale
                translation.y = max(translation.y, (ground - minWorldY) / groundedScale)
            }
            maximumFootCorrection = max(maximumFootCorrection, simd_length(translation))
            maximumFootYaw = max(maximumFootYaw, abs(rotation))
            weights[keys.xPos] = max(translation.x, 0)
            weights[keys.xNeg] = max(-translation.x, 0)
            weights[keys.yPos] = max(translation.y, 0)
            weights[keys.yNeg] = max(-translation.y, 0)
            weights[keys.zPos] = max(translation.z, 0)
            weights[keys.zNeg] = max(-translation.z, 0)
            let sine = sinf(rotation)
            weights[keys.yawSinPos] = max(sine, 0)
            weights[keys.yawSinNeg] = max(-sine, 0)
            weights[keys.yawCosMinusOne] = 1 - cosf(rotation)
            footAnchors[name] = anchor
        }
        #if DEBUG
        if groundingAuditEnabled {
            groundingAuditSample = [
                "engineID": groundingAuditEngineID, "time": groundedTime, "frameLower": lower, "frameUpper": upper, "mix": mix,
                "phaseDistance": gaitDistance, "rest": rest, "stepAmplitude": gaitStepAmplitude, "heading": heading,
                "rootPosition": [root.position.x, root.position.y, root.position.z],
                "scale": groundedScale, "offset": [groundedOffset.x, groundedOffset.y, groundedOffset.z],
                "speed": speed, "acceleration": acceleration, "desiredSpeed": desiredSpeed,
                "arrivalDistance": target.map { simd_distance($0, root.position) } ?? 0,
                "target": target.map { [$0.x, $0.y, $0.z] } as Any? ?? NSNull(),
                "weights": weights, "maxFootCorrection": maximumFootCorrection,
                "maxFootYaw": maximumFootYaw, "groundedError": groundedGaitError ?? "",
                "anchors": footAnchors.mapValues { anchor -> [String: Any] in
                    ["position": [anchor.position.x, anchor.position.y, anchor.position.z],
                     "yaw": anchor.yaw, "planted": anchor.planted]
                }
            ]
        }
        #endif
        // 同时写入 pose + 足掌平移/旋转，避免动画系统在下一帧覆盖足锁。
        for binding in groundedBindings {
            guard var component = binding.entity.components[BlendShapeWeightsComponent.self],
                  binding.setIndex < component.weightSet.count else { continue }
            var data = component.weightSet[binding.setIndex]
            data.weights = BlendShapeWeights(binding.names.map { weights[$0] ?? 0 })
            component.weightSet[binding.setIndex] = data
            binding.entity.components.set(component)
        }
        #if DEBUG
        if groundingAuditEnabled {
            var assigned: [String: Float] = [:]
            var assignmentError: Float = 0
            var bodyKeyCount = 0
            for binding in groundedBindings {
                guard let component = binding.entity.components[BlendShapeWeightsComponent.self],
                      binding.setIndex < component.weightSet.count else { continue }
                let stored = component.weightSet[binding.setIndex].weights
                if binding.names.contains(motion.correctiveNames.values.first?.xPos ?? "") {
                    bodyKeyCount = binding.names.count
                    for (index, name) in binding.names.enumerated() {
                        let value = stored[index]
                        assigned[name] = value
                        assignmentError = max(assignmentError, abs(value - (weights[name] ?? 0)))
                    }
                }
            }
            groundingAuditSample["weights"] = assigned
            groundingAuditSample["bodyKeyCount"] = bodyKeyCount
            groundingAuditSample["maxAssignedWeightError"] = assignmentError
        }
        #endif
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
