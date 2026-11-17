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
        let yawRadians: Float?
    }
    struct Frame: Decodable {
        let frame: Int
        let time: Float
        let rootDistance: Float
        let feet: [String: Foot]
        let rootYawRadians: Float?
        let rootOffset: [Float]?
    }
    struct GaitCycle: Decodable {
        let frameKeys: [String]
        let frames: [Frame]
        let sourceStride: Float
        let sourceCycleSeconds: Float
        let cycleFrames: Int
        let fps: Float
        let transitionSupportFeet: [String]?
        let entryPhases: [Float]?
        let walkStablePhases: [Float]?
    }
    struct CorrectiveNames: Decodable {
        let xPos, xNeg, yPos, yNeg, zPos, zNeg: String
        let yawSinPos, yawSinNeg, yawCosMinusOne: String
        var all: [String] { [xPos, xNeg, yPos, yNeg, zPos, zNeg, yawSinPos, yawSinNeg, yawCosMinusOne] }
    }
    struct TurnCycle: Decodable {
        let frameKeys: [String]
        let frames: [Frame]
        let cycleFrames: Int
        let fps: Float
        let sourceCycleSeconds: Float
        let sourceYawRadians: Float
        let entryPhases: [Float]?
        let exitPhases: [Float]?
        let pawYawIsBaked: Bool?
        let includesHeadLead: Bool?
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
    let turnLeftKey: String?
    let turnRightKey: String?
    let turnLeadAngleDegrees: Float?
    let canonicalWalkFrameKeys: [String]?
    let canonicalWalkFrames: [Frame]?
    let run: GaitCycle?
    let turnLeft: TurnCycle?
    let turnRight: TurnCycle?
}

final class CatLocomotionEngine {
    // MARK: 可调参数
    /// 场景长度/秒；由动作源步幅和模型缩放匹配。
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
    private var runDistance: Float = 0
    private var runBlend: Float = 0
    private var isRunningGait = false
    private var runRequestedForTarget = false
    private var gaitTransition = 0 // +1 walk→run, -1 run→walk
    private var transitionElapsed: Float = 0
    private var transitionWalkAmplitude: Float = 1
    private let runAmplitude: Float = 0.70
    private var poseDeltaTime: Float = 0
    private var expectedFlight = false
    private var transitionProgress: Float {
        min(1, transitionElapsed / (gaitTransition > 0 ? 0.16 : 0.18))
    }
    private var hasRunGait: Bool { groundedMotion?.run != nil }
    private var nativeRunSpeed: Float {
        guard let run = groundedMotion?.run else { return baseWalkSpeed }
        return run.sourceStride * groundedScale / run.sourceCycleSeconds
    }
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
        var settleToRest = false
        var earlyLanding = false
        var takeoffContact = false
        var hasLifted = false
        var horizontalReleaseDelay: Float = 0
        var releaseElapsed: Float = 0
        var releaseDuration: Float = 0.14
        var turnLanding: SIMD3<Float>?
        var turnLandingYaw: Float = 0
        var turnStartPosition = SIMD3<Float>.zero
        var turnStartYaw: Float = 0
        var turnSwingStart: Float = 0
    }
    private var footAnchors: [String: FootAnchor] = [:]
    private var maximumFootCorrection: Float = 0
    private var maximumFootYaw: Float = 0
    // 单位为场景长度/秒；这些是与当前猫身高匹配的动画调参，不是生物实测值。
    private var forwardAcceleration: Float { hasRunGait ? 2.0 : 0.42 }
    private var brakingAcceleration: Float { hasRunGait ? 2.5 : 0.60 }
    private var maximumJerk: Float { hasRunGait ? 8.0 : 1.8 }
    private var groundedTime: Float = 0
    private var acceleration: Float = 0
    private var desiredSpeed: Float = 0
    private var pivoting = false
    private var groundedAngularVelocity: Float = 0
    private var groundedAngularAcceleration: Float = 0
    private var groundedAngularBrake: GroundedBrakePlan?
    private var angularBrakeDirection: Float = 1
    private var angularBrakeStartHeading: Float = 0
    private var pivotDirection: Float = 1
    private var turnLead: Float = 0
    private var turnState = "none"
    private var turnStepClock = false
    private var poseTurnError: Float = 0
    private let angularSpeedLimit: Float = 0.85
    private let angularAccelerationLimit: Float = 2.4
    private let angularJerkLimit: Float = 12
    private var dedicatedTurnStage = "none"
    private var dedicatedTurnSide: Float = 1
    private var dedicatedTurnPhase: Float = 0
    private var dedicatedTurnBlend: Float = 0
    private var dedicatedTurnElapsed: Float = 0
    private var dedicatedHalf = 0
    private var dedicatedHalfDuration: Float = 0.4
    private var dedicatedHalfAngle: Float = 0
    private var dedicatedHalfHeading: Float = 0
    private var dedicatedExitStartBlend: Float = 1
    private let dedicatedAngularSpeedLimit: Float = 3.7
    private let dedicatedAngularAccelerationLimit: Float = 24
    private let dedicatedAngularJerkLimit: Float = 400
    private var hasDedicatedTurns: Bool { groundedMotion?.turnLeft != nil && groundedMotion?.turnRight != nil }
    private var dedicatedTurnCycle: GroundedCatMotion.TurnCycle? {
        dedicatedTurnSide > 0 ? groundedMotion?.turnLeft : groundedMotion?.turnRight
    }
    private var activeAngularSpeedLimit: Float { dedicatedTurnStage == "none" ? angularSpeedLimit : dedicatedAngularSpeedLimit }
    private var activeAngularAccelerationLimit: Float { dedicatedTurnStage == "none" ? angularAccelerationLimit : dedicatedAngularAccelerationLimit }
    private var activeAngularJerkLimit: Float { dedicatedTurnStage == "none" ? angularJerkLimit : dedicatedAngularJerkLimit }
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
    private let groundingAuditDense = ProcessInfo.processInfo.arguments.contains("-CatGroundingAuditDense")
    private let groundingAuditEnabled = ProcessInfo.processInfo.arguments.contains("-CatGroundingAudit")
        || ProcessInfo.processInfo.arguments.contains("-CatGroundingAuditDense")
    private var groundedPoseSequence = 0
    private var targetRevision = 0
    private var targetReceivedTime: Float = 0
    private var groundingAuditSample: [String: Any] = [:]
    #endif

    /// 在 attach 前注入；静态归一化不会改变世界足掌锚点。
    func configureGroundedGait(_ motion: GroundedCatMotion, sourceScale: Float,
                              sourceOffset: SIMD3<Float>) {
        groundedMotion = motion
        groundedScale = sourceScale
        groundedOffset = sourceOffset
        gaitDistance = 0
        runDistance = 0
        runBlend = 0
        isRunningGait = false
        gaitTransition = 0
        runRequestedForTarget = false
        gaitRestBlend = 1
        gaitStepAmplitude = 1
        gaitSettling = false
        acceleration = 0
        brakePlan = nil
        pivoting = false
        groundedAngularVelocity = 0
        groundedAngularAcceleration = 0
        groundedAngularBrake = nil
        turnLead = 0
        turnState = "none"
        turnStepClock = false
        dedicatedTurnStage = "none"
        dedicatedTurnBlend = 0
        dedicatedTurnPhase = 0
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
        if let run = motion.run {
            guard run.sourceStride > 0, run.sourceCycleSeconds > 0,
                  run.frames.count == run.cycleFrames + 1, run.frameKeys.count == run.frames.count,
                  motion.canonicalWalkFrameKeys?.count == motion.frameKeys.count,
                  motion.canonicalWalkFrames?.count == motion.frames.count else {
                groundedGaitError = "Invalid run or canonical walk metadata"
                return
            }
        }
        var required = motion.frameKeys
        required += motion.canonicalWalkFrameKeys ?? []
        required += motion.run?.frameKeys ?? []
        required += motion.turnLeft?.frameKeys ?? []
        required += motion.turnRight?.frameKeys ?? []
        required.append(motion.restKey)
        required += motion.correctiveNames.values.flatMap(\.all)
        required += [motion.turnLeftKey, motion.turnRightKey].compactMap { $0 }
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
        #if DEBUG
        targetRevision += 1
        targetReceivedTime = groundedTime
        #endif
        target = p.map { constrainPosition?($0) ?? $0 }
        if configuredGroundedGait {
            runRequestedForTarget = p.map { simd_distance($0, catPosition) >= 0.52 } ?? false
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

    /// 正后方的 atan2 ±π 不是两次不同意图；保持已选方向直到离开歧义区。
    private func turnError() -> Float {
        guard target != nil else { return 0 }
        var angle = wrapAngle(desiredHeading - heading)
        if !pivoting && abs(angle) > .pi / 2 {
            pivotDirection = abs(groundedAngularVelocity) > 0.05
                ? (groundedAngularVelocity > 0 ? 1 : -1) : (angle >= 0 ? 1 : -1)
            pivoting = true
        }
        if pivoting && abs(angle) > .pi - 0.20 { angle = abs(angle) * pivotDirection }
        if pivoting && abs(angle) < 0.22 && abs(groundedAngularVelocity) < 0.35
            && !isRunningGait && gaitTransition == 0 { pivoting = false }
        if hasDedicatedTurns && dedicatedTurnStage == "none" && abs(angle) < .pi / 3
            && !isRunningGait && gaitTransition == 0 { pivoting = false }
        return angle
    }

    /// 真实锚点的扭转/伸长预算只减缓身体，不移动脚。独立步钟会继续换脚，避免锁死。
    private func supportedTurnRate(_ direction: Float) -> Float {
        guard let root, let motion = groundedMotion else { return angularSpeedLimit }
        let frames = motion.canonicalWalkFrames ?? motion.frames
        let pose = sample(frames, distance: gaitDistance)
        var limit = angularSpeedLimit
        var swingPermission: Float = 0
        for (name, anchor) in footAnchors {
            guard let foot = sampleFoot(name, frames: frames, at: pose),
                  let resting = motion.restFeet[name] else { continue }
            if !anchor.planted && !anchor.takeoffContact && anchor.hasLifted {
                swingPermission = max(swingPermission, sinf(.pi * min(1, max(0, foot.swing))))
            }
            guard anchor.planted || anchor.takeoffContact else { continue }
            let yaw = wrapAngle(heading - anchor.yaw) * direction
            let yawRoom = max(0, 0.55 - yaw)
            limit = min(limit, sqrt(2 * angularAccelerationLimit * yawRoom) * 0.80)
            let local = root.orientation.inverse.act(anchor.position - root.position) / groundedScale
            let restCenter = SIMD3<Float>(resting.center[0], resting.center[2], -resting.center[1])
            let center = restCenter + (foot.center - restCenter) * gaitStepAmplitude
                + groundedOffset / groundedScale
            let correction = local - center
            let tangent = SIMD3<Float>(-local.z, 0, local.x) * direction
            let radius = max(0.08, simd_length(SIMD2<Float>(local.x, local.z)))
            if simd_dot(correction, tangent) > 0 {
                // 只预算转向真正增加的伸长分量，不能把与转向垂直的步态偏移全算成扭腿。
                let a = radius * radius, b = simd_dot(correction, tangent)
                let angleRoom = max(0, (-b + sqrt(max(0, b * b
                    + a * (0.14 * 0.14 - simd_length_squared(correction))))) / a)
                limit = min(limit, sqrt(2 * angularAccelerationLimit * angleRoom) * 0.80)
            }
        }
        // 脚先离地，身体才逐渐跟上；四足支撑段只是减速，不强制瞬间停转。
        return limit * (0.90 + 0.10 * swingPermission)
    }

    private func advanceTurn(angle: Float, dt: Float) {
        let waitingForWalk = pivoting && (isRunningGait || gaitTransition != 0)
        let brakingForTurn = pivoting && (speed > 0.03 || brakePlan != nil)
        turnState = brakingForTurn ? "brake" : waitingForWalk ? "waitLanding"
            : pivoting ? "pivot" : (target != nil && abs(angle) > 0.02 ? "align" : "none")
        turnStepClock = !isRunningGait && gaitTransition == 0
            && (pivoting || (speed < baseWalkSpeed * 0.5
                && (abs(angle) > 0.025 || abs(groundedAngularVelocity) > 0.01 || groundedAngularBrake != nil)))
        var rate = angularSpeedLimit
        if turnStepClock { rate = supportedTurnRate(angle >= 0 ? 1 : -1) }
        // 小角度跑动可沿弧线调整；大转向先制动并完成真实落地/走跑桥接。
        let stoppingAngular = waitingForWalk || brakingForTurn || target == nil
            || (hasDedicatedTurns && pivoting && abs(angle) > .pi / 3)
        if stoppingAngular { rate = 0 }
        else { groundedAngularBrake = nil }
        if stoppingAngular, groundedAngularBrake == nil, groundedAngularVelocity != 0 {
            let direction: Float = groundedAngularVelocity > 0 ? 1 : -1
            let velocity = abs(groundedAngularVelocity)
            let signedAcceleration = groundedAngularAcceleration * direction
            // 若已有制动加速度会先穿过0，先按原jerk积分到可行状态，不能截断负速度伪造停转。
            let minimumSpeed = signedAcceleration < 0
                ? signedAcceleration * signedAcceleration / (2 * angularJerkLimit) : 0
            if velocity >= minimumSpeed {
                groundedAngularBrake = GroundedBrakePlan(speed: velocity, acceleration: signedAcceleration,
                    limit: angularAccelerationLimit, jerk: angularJerkLimit)
                angularBrakeDirection = direction
                angularBrakeStartHeading = heading
            }
        }
        if var plan = groundedAngularBrake {
            plan.elapsed = min(plan.elapsed + dt, plan.duration)
            let state = plan.sample(plan.elapsed)
            heading = angularBrakeStartHeading + angularBrakeDirection * state.distance
            groundedAngularVelocity = angularBrakeDirection * state.speed
            groundedAngularAcceleration = angularBrakeDirection * state.acceleration
            groundedAngularBrake = plan.elapsed >= plan.duration ? nil : plan
            return
        }
        let wanted = max(-rate, min(rate, angle * 2.8))
        let wantedAcceleration = max(-angularAccelerationLimit,
            min(angularAccelerationLimit, (wanted - groundedAngularVelocity) / 0.20))
        let oldAcceleration = groundedAngularAcceleration
        groundedAngularAcceleration += max(-angularJerkLimit * dt,
            min(angularJerkLimit * dt, wantedAcceleration - groundedAngularAcceleration))
        let oldVelocity = groundedAngularVelocity
        groundedAngularVelocity += (oldAcceleration + groundedAngularAcceleration) * 0.5 * dt
        heading += (oldVelocity + groundedAngularVelocity) * 0.5 * dt
        if abs(wanted) < 0.00001 && abs(groundedAngularVelocity) < 0.00001
            && abs(groundedAngularAcceleration) <= min(0.0001, angularJerkLimit * dt) {
            groundedAngularVelocity = 0; groundedAngularAcceleration = 0
        }
    }

    private func turnSample(_ cycle: GroundedCatMotion.TurnCycle, phase: Float) -> GaitSample {
        let frame = min(Float(cycle.cycleFrames), max(0, phase) * Float(cycle.cycleFrames))
        let lower = min(cycle.cycleFrames - 1, Int(frame))
        return GaitSample(lower: lower, upper: lower + 1, mix: frame - Float(lower))
    }

    /// 专用转身以安全的半周期交接。每段端点的角速度/角加速度为0，反向指令最多等待当前摆脚。
    private func beginDedicatedHalf(angle: Float) {
        guard let cycle = dedicatedTurnCycle else { return }
        let support = turnSample(cycle, phase: Float(dedicatedHalf) * 0.5 + 0.25)
        var budget = min(abs(angle), 52 * .pi / 180)
        for (name, anchor) in footAnchors {
            guard (sampleFoot(name, frames: cycle.frames, at: support)?.contact ?? 0) >= 0.999 else { continue }
            let remaining = 0.55 + dedicatedTurnSide * wrapAngle(anchor.yaw - heading) - 0.02
            budget = min(budget, max(0, remaining))
        }
        dedicatedHalfAngle = dedicatedTurnSide * budget
        dedicatedHalfHeading = heading
        // Quintic smoothstep 的严格导数上界；不是把旧walk播放倍率直接提高。
        let speedTime = 1.875 * budget / dedicatedAngularSpeedLimit
        let accelerationTime = sqrt(5.774 * budget / dedicatedAngularAccelerationLimit)
        let jerkTime = powf(60 * budget / dedicatedAngularJerkLimit, 1.0 / 3.0)
        dedicatedHalfDuration = max(0.32, max(speedTime, max(accelerationTime, jerkTime)))
        dedicatedTurnElapsed = 0
        dedicatedTurnStage = "segment"
    }

    private func beginDedicatedExit() {
        dedicatedExitStartBlend = dedicatedTurnBlend
        dedicatedTurnStage = "exit"; dedicatedTurnElapsed = 0
        // 完整转身时base权重为0，可以选标准walk接点；partial enter退出必须保留原base相位/幅度。
        if dedicatedTurnBlend >= 0.999 {
            gaitDistance = 0; gaitStepAmplitude = 1
        }
    }

    @discardableResult
    private func updateDedicatedTurn(angle: Float, dt: Float) -> Bool {
        guard hasDedicatedTurns, let root else { return false }
        if dedicatedTurnStage == "none" {
            guard target != nil, abs(angle) > .pi / 3, speed == 0, acceleration == 0,
                  brakePlan == nil, !isRunningGait, gaitTransition == 0,
                  groundedAngularVelocity == 0, groundedAngularAcceleration == 0,
                  footAnchors.count == 4, footAnchors.values.allSatisfy({ $0.planted || $0.takeoffContact }) else { return false }
            dedicatedTurnSide = angle >= 0 ? 1 : -1
            dedicatedHalf = 0; dedicatedTurnPhase = 0; dedicatedTurnBlend = 0
            dedicatedTurnElapsed = 0; dedicatedTurnStage = "enter"
            groundedStopPending = false; settleFeetRemaining = []
            groundedAngularVelocity = 0; groundedAngularAcceleration = 0
            for name in footAnchors.keys {
                guard var anchor = footAnchors[name], !anchor.planted,
                      anchor.takeoffContact, !anchor.hasLifted else { continue }
                // 尚未离地不是一次新落地。保留实际世界足位，不能兑现旧walk预定的未来落点。
                anchor.planted = true; anchor.takeoffContact = false; anchor.earlyLanding = false
                anchor.turnLanding = nil; anchor.settleToRest = false; anchor.settleSwingStart = nil
                anchor.releaseTranslation = .zero; anchor.releaseYaw = 0
                anchor.releaseElapsed = 0; anchor.horizontalReleaseDelay = 0
                footAnchors[name] = anchor
            }
        }
        desiredSpeed = 0; speed = 0; acceleration = 0
        turnStepClock = false
        gaitSettling = true
        switch dedicatedTurnStage {
        case "enter":
            turnState = "turnEnter"
            // 尚未抬脚时反向无需完成旧方向的半步，直接从当前混合量退出。
            if target == nil || angle * dedicatedTurnSide <= 0 || abs(angle) < .pi / 3 {
                beginDedicatedExit()
                return true
            }
            dedicatedTurnElapsed += dt
            dedicatedTurnBlend = min(1, dedicatedTurnElapsed / 0.06)
            if dedicatedTurnBlend >= 1 {
                beginDedicatedHalf(angle: angle)
            }
        case "segment":
            turnState = "turnStep"
            dedicatedTurnElapsed = min(dedicatedHalfDuration, dedicatedTurnElapsed + dt)
            let t = dedicatedTurnElapsed / dedicatedHalfDuration
            let t2 = t * t, t3 = t2 * t
            let q = t3 * (10 + t * (-15 + 6 * t))
            heading = dedicatedHalfHeading + dedicatedHalfAngle * q
            groundedAngularVelocity = dedicatedHalfAngle * 30 * t2 * (1 - t) * (1 - t) / dedicatedHalfDuration
            groundedAngularAcceleration = dedicatedHalfAngle * 60 * t * (1 - t) * (1 - 2 * t)
                / (dedicatedHalfDuration * dedicatedHalfDuration)
            root.orientation = simd_quatf(angle: heading, axis: [0, 1, 0])
            dedicatedTurnPhase = Float(dedicatedHalf) * 0.5 + 0.5 * t
            if t >= 1 {
                groundedAngularVelocity = 0; groundedAngularAcceleration = 0
                // 此帧先让当前摆脚完成实际落地；下一帧才决定下一半步或退出。
                dedicatedTurnStage = "junction"
            }
        case "junction":
            turnState = "turnJunction"
            guard footAnchors.values.allSatisfy({ $0.planted || $0.takeoffContact }) else { return true }
            if target != nil && abs(angle) > 15 * .pi / 180 && angle * dedicatedTurnSide > 0 {
                dedicatedHalf = (dedicatedHalf + 1) % 2
                dedicatedTurnPhase = Float(dedicatedHalf) * 0.5
                beginDedicatedHalf(angle: angle)
            } else {
                beginDedicatedExit()
            }
        case "exit":
            turnState = "turnExit"
            dedicatedTurnElapsed += dt
            dedicatedTurnBlend = dedicatedExitStartBlend * max(0, 1 - dedicatedTurnElapsed / 0.08)
            gaitRestBlend = max(0, gaitRestBlend - dt / 0.08)
            if dedicatedTurnBlend <= 0 {
                dedicatedTurnStage = "none"
                pivoting = false
            }
        default: break
        }
        return true
    }

    private func updateGrounded(dt: Float) {
        groundedTime += dt
        poseDeltaTime = dt
        guard let root, let motion = groundedMotion else { return }
        // Float 的次正规数可能永远不等于0；低于可见运动量且满足本帧jerk容差才归零。
        if target == nil, brakePlan == nil, speed < 0.00001,
           abs(acceleration) <= min(0.0001, maximumJerk * dt) {
            speed = 0; acceleration = 0
        }
        let stride = motion.sourceStride * groundedScale
        let previous = root.position
        var phaseTravel: Float = 0

        if let destination = target {
            let d = destination - root.position
            desiredHeading = atan2f(d.x, d.z)
        }
        let angle = turnError()
        poseTurnError = angle
        if hasDedicatedTurns, abs(angle) > .pi / 3, brakePlan == nil, speed < 0.00001,
           abs(acceleration) <= min(0.0001, maximumJerk * dt) {
            speed = 0; acceleration = 0
        }
        let leadRange = max((motion.turnLeadAngleDegrees ?? 8) * .pi / 180, 0.01)
        let wantedLead = target == nil ? 0 : max(-1, min(1, angle / leadRange))
        turnLead += (wantedLead - turnLead) * (1 - expf(-dt / 0.14))

        if updateDedicatedTurn(angle: angle, dt: dt) {
            applyGroundedPose()
            logGroundedAudit(dt: dt)
            return
        }

        // 起步先从站稳形态回到 cycle 0；足掌仍是同一模板、同一锚点。
        if target != nil && gaitRestBlend > 0 {
            gaitRestBlend = max(0, gaitRestBlend - dt / (hasDedicatedTurns ? 0.08 : 0.24))
            if !hasDedicatedTurns {
                speed = 0
                applyGroundedPose()
                logGroundedAudit(dt: dt)
                return
            }
        }
        if let destination = target,
           simd_distance(destination, root.position) < 0.04,
           speed < 0.001, abs(acceleration) < 0.01, brakePlan == nil,
           abs(groundedAngularVelocity) < 0.01 {
            target = nil
        }
        var phaseScale: Float = 1
        // 极低速被新指令打断时仍让残余加速度按 jerk 回零，再进入站稳形态。
        let physicallyMoving = target != nil || speed > 0.001 || brakePlan != nil || acceleration != 0
            || groundedAngularVelocity != 0 || groundedAngularAcceleration != 0
        if physicallyMoving {
            let destination = target
            let distance = destination.map { simd_distance($0, root.position) } ?? 0
            let alignment = max(0, cosf(angle))
            let brisk = 1 + 0.20 * min(1, max(0, (distance - 0.35) / 0.65))
            let requestRunSpeed = hasRunGait && runRequestedForTarget
            let cruise = requestRunSpeed ? nativeRunSpeed * runAmplitude : baseWalkSpeed * brisk
            desiredSpeed = destination == nil || pivoting ? 0 : cruise * alignment * alignment
            // 等到后足支撑接点前最多轻快走，不能用快放步行冒充跑步。
            if requestRunSpeed && !isRunningGait && gaitTransition == 0 {
                desiredSpeed = min(desiredSpeed, baseWalkSpeed * 1.45)
            }
            if !isRunningGait && gaitTransition == 0 {
                // 缩步必须同时降低前进速度，否则足锁误差越大→步幅越小→步频越快，反而越拉腿。
                desiredSpeed = min(desiredSpeed, baseWalkSpeed * max(gaitStepAmplitude, 0.28) * 1.35)
            }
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
            advanceTurn(angle: angle, dt: dt)
            root.orientation = simd_quatf(angle: heading, axis: [0, 1, 0])
            let proposed = root.position + SIMD3<Float>(sinf(heading), 0, cosf(heading)) * max(0, step)
            root.position = constrainPosition?(proposed) ?? proposed

            // 直行按距离匹配步频；转身按独立抬脚节拍，身体角速受实际支撑足预算约束。
            let speedAmplitude = 0.28 + 0.72 * min(1, speed / max(baseWalkSpeed, 0.001))
            let turnAmplitude = 0.28 + 0.72 * alignment
            var wantedAmplitude = min(speedAmplitude, turnAmplitude)
            if maximumFootCorrection > 0.085 { wantedAmplitude = min(wantedAmplitude, 0.28) }
            if turnStepClock { wantedAmplitude = max(wantedAmplitude, 0.45) }
            gaitStepAmplitude += (wantedAmplitude - gaitStepAmplitude) * min(1, dt * 8)
            if !isRunningGait && gaitTransition == 0 {
                // S形制动尚未消去速度时保留相应步幅；不能在惯性前进中突然缩成原地小步。
                gaitStepAmplitude = max(gaitStepAmplitude, min(1, speed / max(baseWalkSpeed * 1.35, 0.001)))
            }
            phaseScale = max(gaitStepAmplitude, 0.28)
            phaseTravel = simd_distance(root.position, previous)
            if turnStepClock {
                phaseTravel = max(phaseTravel, stride * phaseScale * dt / motion.sourceCycleSeconds)
            }
            gaitSettling = true
            groundedStopPending = false
            settleFeetRemaining = []
        } else {
            turnState = "none"; turnStepClock = false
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

        advanceGait(phaseTravel: phaseTravel, phaseScale: phaseScale,
                    physicallyMoving: physicallyMoving, dt: dt)
        applyGroundedPose()
        logGroundedAudit(dt: dt)
    }

    private func logGroundedAudit(dt: Float) {
        #if DEBUG
        if groundingAuditEnabled {
            let state: [String: Any] = ["engineID": groundingAuditEngineID, "time": groundedTime, "dt": dt, "speed": speed,
                "targetRevision": targetRevision, "targetReceivedTime": targetReceivedTime,
                "acceleration": acceleration, "desiredSpeed": desiredSpeed,
                "accelerationLimit": forwardAcceleration, "brakingLimit": brakingAcceleration, "jerkLimit": maximumJerk,
                "yawVelocity": groundedAngularVelocity, "yawAcceleration": groundedAngularAcceleration,
                "angularBraking": groundedAngularBrake != nil,
                "angularSpeedLimit": activeAngularSpeedLimit, "angularAccelerationLimit": activeAngularAccelerationLimit,
                "angularJerkLimit": activeAngularJerkLimit, "turnState": turnState, "turnStepClock": turnStepClock,
                "desiredHeading": desiredHeading, "targetAngle": poseTurnError,
                "dedicatedTurnStage": dedicatedTurnStage, "dedicatedTurnPhase": dedicatedTurnPhase,
                "dedicatedTurnBlend": dedicatedTurnBlend, "dedicatedTurnSide": dedicatedTurnSide,
                "dedicatedHalfAngle": dedicatedHalfAngle, "dedicatedHalfDuration": dedicatedHalfDuration,
                "position": [catPosition.x, catPosition.y, catPosition.z], "heading": heading,
                "braking": brakePlan != nil, "pivoting": pivoting,
                "runBlend": runBlend, "gaitTransition": gaitTransition,
                "transitionProgress": transitionProgress, "expectedFlight": expectedFlight,
                "target": target.map { [$0.x, $0.y, $0.z] } as Any? ?? NSNull()]
            if let data = try? JSONSerialization.data(withJSONObject: state, options: [.sortedKeys]),
               let line = String(data: data, encoding: .utf8) { print("groundingDynamics=\(line)") }
        }
        debugTick += dt
        guard groundingAuditDense || debugTick >= (groundingAuditEnabled ? 0.5 : 1) else { return }
        if !groundingAuditDense || debugTick >= 1 {
            debugTick = 0
            CatDebugLog.walk.log("grounded phaseDistance=\(self.gaitDistance) rest=\(self.gaitRestBlend) support=\(self.footAnchors.values.filter { $0.planted || $0.takeoffContact }.count) maxCorrection=\(self.maximumFootCorrection) maxYaw=\(self.maximumFootYaw) error=\(self.groundedGaitError ?? "none", privacy: .public)")
        }
        if groundingAuditEnabled,
           let data = try? JSONSerialization.data(withJSONObject: groundingAuditSample, options: [.sortedKeys]),
           let line = String(data: data, encoding: .utf8) {
            if !groundingAuditDense { CatDebugLog.walk.log("groundingAudit=\(line, privacy: .public)") }
            // Unified log truncates a full morph payload; stdout preserves the reviewable sample.
            print("groundingAudit=\(line)")
        }
        #endif
    }

    private struct GaitSample {
        let lower: Int
        let upper: Int
        let mix: Float
    }
    private struct SampledFoot {
        let center: SIMD3<Float>
        let contact: Float
        let swing: Float
        let minHeight: Float
        let yaw: Float
    }
    private func sample(_ frames: [GroundedCatMotion.Frame], distance: Float) -> GaitSample {
        var lower = 0
        while lower + 1 < frames.count - 1 && frames[lower + 1].rootDistance <= distance { lower += 1 }
        let upper = min(lower + 1, frames.count - 1)
        let interval = frames[upper].rootDistance - frames[lower].rootDistance
        let mix = interval > 0 ? min(1, max(0, (distance - frames[lower].rootDistance) / interval)) : 0
        return GaitSample(lower: lower, upper: upper, mix: mix)
    }
    private func sampleFoot(_ name: String, frames: [GroundedCatMotion.Frame], at sample: GaitSample) -> SampledFoot? {
        guard let a = frames[sample.lower].feet[name], let b = frames[sample.upper].feet[name],
              a.center.count == 3, b.center.count == 3 else { return nil }
        let ca = SIMD3<Float>(a.center[0], a.center[2], -a.center[1])
        let cb = SIMD3<Float>(b.center[0], b.center[2], -b.center[1])
        let swingEnd: Float = a.contact < 1 && b.contact >= 1 ? 1 : b.swingProgress
        return SampledFoot(center: ca + (cb - ca) * sample.mix,
            contact: a.contact + (b.contact - a.contact) * sample.mix,
            swing: a.swingProgress + (swingEnd - a.swingProgress) * sample.mix,
            minHeight: (a.minHeight ?? a.center[2])
                + ((b.minHeight ?? b.center[2]) - (a.minHeight ?? a.center[2])) * sample.mix,
            yaw: (a.yawRadians ?? 0) + wrapAngle((b.yawRadians ?? 0) - (a.yawRadians ?? 0)) * sample.mix)
    }
    private func supportPairIsPlanted(frames: [GroundedCatMotion.Frame], distance: Float) -> Bool {
        let pose = sample(frames, distance: distance)
        return ["LH", "RH"].allSatisfy {
            (sampleFoot($0, frames: frames, at: pose)?.contact ?? 0) >= 0.999
                && footAnchors[$0]?.planted == true
        }
    }
    private func runEntryErrors(_ run: GroundedCatMotion.GaitCycle, phase: Float) -> [Float] {
        guard let root, let motion = groundedMotion else { return [.infinity] }
        let pose = sample(run.frames, distance: phase * run.sourceStride)
        // 提前检查桥接终点，不仅比较此刻足位；桥接时根节点仍会前进。
        let futureTravel = speed * 0.16 + 0.5 * forwardAcceleration * 0.16 * 0.16
        return ["LH", "RH"].map { name in
            guard let foot = sampleFoot(name, frames: run.frames, at: pose),
                  let rest = motion.restFeet[name], let anchor = footAnchors[name] else { return .infinity }
            let r = SIMD3<Float>(rest.center[0], rest.center[2], -rest.center[1])
            let center = (r + (foot.center - r) * runAmplitude) * groundedScale + groundedOffset
            let wanted = root.orientation.inverse.act(anchor.position - root.position) - SIMD3<Float>(0, 0, futureTravel)
            return simd_distance(center, wanted) / groundedScale
        }
    }
    private func bestRunEntry(_ run: GroundedCatMotion.GaitCycle) -> Float {
        (run.entryPhases ?? [0]).min { left, right in
            runEntryErrors(run, phase: left).reduce(0) { $0 + $1 * $1 }
                < runEntryErrors(run, phase: right).reduce(0) { $0 + $1 * $1 }
        } ?? 0
    }

    /// 转身落脚只在完整抬脚时计划一次，之后新目标也不撤销空中的落点。
    /// 源动作提供抬脚高度；XZ 朝转弯侧迈出，落点相对名义 touchdown 最多改0.08源单位。
    private func planTurnLanding(name: String, swing: Float, anchor: inout FootAnchor) {
        anchor.turnLanding = nil
        guard turnStepClock, turnState == "pivot", !anchor.settleToRest, !isRunningGait, gaitTransition == 0,
              let root, let motion = groundedMotion, let rest = motion.restFeet[name] else { return }
        let frames = Array((motion.canonicalWalkFrames ?? motion.frames).dropLast())
        let restCenter = SIMD3<Float>(rest.center[0], rest.center[2], -rest.center[1])
        var centerSum = SIMD3<Float>.zero, supportCount: Float = 0, swingCount: Float = 0
        var touchdown: SIMD3<Float>?
        for (index, frame) in frames.enumerated() {
            guard let foot = frame.feet[name] else { continue }
            if foot.contact >= 0.999 {
                let center = SIMD3<Float>(foot.center[0], foot.center[2], -foot.center[1])
                centerSum += center; supportCount += 1
                if (frames[(index + frames.count - 1) % frames.count].feet[name]?.contact ?? 1) < 0.999 {
                    touchdown = center
                }
            } else { swingCount += 1 }
        }
        guard supportCount > 0, let touchdown else { return }
        func bounded(_ delta: SIMD3<Float>) -> SIMD3<Float> {
            delta * min(1, 0.08 / max(simd_length(delta), 0.00001))
        }
        let neutral = restCenter + bounded(centerSum / supportCount - restCenter)
        let nominal = restCenter + (touchdown - restCenter) * gaitStepAmplitude
        let landingCenter = nominal + bounded(neutral - nominal)
        let duration = swingCount / Float(frames.count) * motion.sourceCycleSeconds
        let direction: Float = poseTurnError >= 0 ? 1 : -1
        let predictedTurn = max(0, min(angularSpeedLimit * duration,
            direction * groundedAngularVelocity * duration
                + 0.5 * direction * groundedAngularAcceleration * duration * duration))
        let landingYaw = heading + direction * min(abs(poseTurnError), predictedTurn + 15 * .pi / 180)
        let rotation = simd_quatf(angle: landingYaw, axis: [0, 1, 0])
        var landing = root.position + rotation.act(landingCenter * groundedScale + groundedOffset)
        landing.y = motion.sourceGround * groundedScale + groundedOffset.y
        anchor.turnLanding = landing
        anchor.turnLandingYaw = landingYaw
        anchor.turnStartPosition = anchor.position
        anchor.turnStartYaw = anchor.yaw
        anchor.turnSwingStart = swing
    }
    private func advanceGait(phaseTravel: Float, phaseScale: Float, physicallyMoving: Bool, dt: Float) {
        guard let motion = groundedMotion else { return }
        let walkFrames = motion.canonicalWalkFrames ?? motion.frames
        let enterRun = hasRunGait && runRequestedForTarget && target != nil && !pivoting
            && brakePlan == nil && speed > baseWalkSpeed * 1.08
        let leaveRun = !runRequestedForTarget || target == nil || pivoting || brakePlan != nil
            || speed < baseWalkSpeed * 0.90
        if gaitTransition == 0, let run = motion.run {
            if !isRunningGait && enterRun && supportPairIsPlanted(frames: walkFrames, distance: gaitDistance)
                && !footAnchors.values.contains(where: { !$0.planted && ($0.settleToRest || $0.turnLanding != nil) }) {
                let entry = bestRunEntry(run)
                // 后足虽然都着地，也可能前后交错；等到相容足位再接双后脚跑姿。
                if (runEntryErrors(run, phase: entry).max() ?? .infinity) <= 0.12 {
                    runDistance = entry * run.sourceStride
                    gaitTransition = 1; transitionElapsed = 0
                    transitionWalkAmplitude = gaitStepAmplitude
                }
            } else if isRunningGait && leaveRun && supportPairIsPlanted(frames: run.frames, distance: runDistance) {
                // 先后足着地，再把前足平顺放到共同稳定站姿；不在腾空中切回走路。
                gaitDistance = 0
                gaitTransition = -1; transitionElapsed = 0
                transitionWalkAmplitude = max(0.28, min(1, speed / max(baseWalkSpeed, 0.001)))
            }
        }
        if gaitTransition != 0 {
            transitionElapsed += dt
            let t = transitionProgress
            let blend = t * t * (3 - 2 * t)
            runBlend = gaitTransition > 0 ? blend : 1 - blend
            if t >= 1 {
                isRunningGait = gaitTransition > 0
                runBlend = isRunningGait ? 1 : 0
                gaitTransition = 0
                gaitStepAmplitude = transitionWalkAmplitude
            }
            gaitSettling = true
            groundedStopPending = false
            settleFeetRemaining = []
            return
        }
        if isRunningGait, let run = motion.run {
            var advance = phaseTravel / (groundedScale * runAmplitude)
            // 刹车/改目标不能把腾空相位冻住：完成当前落地，再进入步行收步。
            if leaveRun { advance = max(advance, run.sourceStride * dt / run.sourceCycleSeconds) }
            runDistance = (runDistance + advance).truncatingRemainder(dividingBy: run.sourceStride)
            gaitSettling = true
            groundedStopPending = false
            settleFeetRemaining = []
            return
        }
        var walkAdvance = phaseTravel / (groundedScale * phaseScale)
        if footAnchors.values.contains(where: { !$0.planted && ($0.settleToRest || $0.turnLanding != nil) }) {
            // 新指令刚起速或正在原地转身时，也要完成已承诺的落脚，不能把脚悬在半空。
            walkAdvance = max(walkAdvance, motion.sourceStride * dt / motion.sourceCycleSeconds)
        }
        let next = gaitDistance + walkAdvance
        if !physicallyMoving && gaitSettling && settleFeetRemaining.isEmpty && next >= motion.sourceStride {
            gaitDistance = 0; gaitSettling = false; groundedStopPending = false
        } else { gaitDistance = next.truncatingRemainder(dividingBy: motion.sourceStride) }
    }

    private func applyGroundedPose() {
        guard let root, let motion = groundedMotion, configuredGroundedGait else { return }
        #if DEBUG
        groundedPoseSequence += 1
        #endif
        let frames = motion.canonicalWalkFrames ?? motion.frames
        let walkKeys = motion.canonicalWalkFrameKeys ?? motion.frameKeys
        let walk = sample(frames, distance: gaitDistance)
        let run = motion.run.map { sample($0.frames, distance: runDistance) }
        let turnCycle = dedicatedTurnBlend > 0 ? dedicatedTurnCycle : nil
        let turning = turnCycle.map { turnSample($0, phase: dedicatedTurnPhase) }
        let turnInfluence = dedicatedTurnBlend
        let lower = walk.lower, upper = walk.upper, mix = walk.mix
        let rest = gaitRestBlend
        let walkAmplitude = gaitTransition != 0 ? transitionWalkAmplitude : gaitStepAmplitude
        let walkInfluence = (1 - rest) * (1 - runBlend) * walkAmplitude * (1 - turnInfluence)
        let runInfluence = (1 - rest) * runBlend * runAmplitude * (1 - turnInfluence)
        let restInfluence = 1 - walkInfluence - runInfluence - turnInfluence
        var weights: [String: Float] = [
            walkKeys[lower]: (1 - mix) * walkInfluence,
            walkKeys[upper]: mix * walkInfluence,
            motion.restKey: restInfluence
        ]
        if let run, let cycle = motion.run {
            weights[cycle.frameKeys[run.lower]] = (1 - run.mix) * runInfluence
            weights[cycle.frameKeys[run.upper]] = run.mix * runInfluence
        }
        if let turning, let cycle = turnCycle {
            weights[cycle.frameKeys[turning.lower]] = (1 - turning.mix) * turnInfluence
            weights[cycle.frameKeys[turning.upper]] = turning.mix * turnInfluence
        }
        if let breathKey = motion.idleMorphTarget {
            let period = max(motion.idlePeriodSeconds ?? 4, 1)
            weights[breathKey] = rest * (1 - turnInfluence) * (motion.breathAmplitude ?? 0.18)
                * (0.5 - 0.5 * cosf(now * 2 * .pi / period))
        }
        if let key = motion.accelerationForwardKey { weights[key] = min(1, max(0, acceleration / forwardAcceleration)) }
        if let key = motion.accelerationBrakeKey { weights[key] = min(1, max(0, -acceleration / brakingAcceleration)) }
        let extraLead = turnCycle?.includesHeadLead == true ? 1 - turnInfluence : 1
        if let key = motion.turnLeftKey { weights[key] = max(0, turnLead) * extraLead }
        if let key = motion.turnRightKey { weights[key] = max(0, -turnLead) * extraLead }
        let ground = motion.sourceGround * groundedScale + groundedOffset.y
        maximumFootCorrection = 0; maximumFootYaw = 0
        expectedFlight = isRunningGait && gaitTransition == 0 && turnInfluence == 0
        for name in motion.correctiveNames.keys.sorted() {
            guard let walking = sampleFoot(name, frames: frames, at: walk),
                  let keys = motion.correctiveNames[name], let resting = motion.restFeet[name] else { continue }
            let running = run.flatMap { pose in motion.run.flatMap { sampleFoot(name, frames: $0.frames, at: pose) } } ?? walking
            let turnFoot = turning.flatMap { pose in turnCycle.flatMap { sampleFoot(name, frames: $0.frames, at: pose) } } ?? walking
            let restCenter = SIMD3<Float>(resting.center[0], resting.center[2], -resting.center[1])
            let centerSource = walking.center * walkInfluence + running.center * runInfluence
                + restCenter * restInfluence + turnFoot.center * turnInfluence
            let centerRoot = centerSource * groundedScale + groundedOffset
            let sourceFoot = turnInfluence > 0 ? turnFoot : (isRunningGait ? running : walking)
            let nominalFootYaw = turnInfluence > 0 ? turnFoot.yaw * turnInfluence : 0
            let inBridge = gaitTransition != 0
            var anchor = footAnchors[name] ?? FootAnchor()
            let previouslyHeldTakeoff = anchor.takeoffContact
            anchor.takeoffContact = false
            if sourceFoot.contact >= 0.999 || gaitTransition > 0 { anchor.earlyLanding = false }
            let planted = (rest > 0 && turnInfluence == 0) || anchor.earlyLanding
                || (inBridge ? ["LH", "RH"].contains(name) : sourceFoot.contact >= 0.999)
            if planted { expectedFlight = false }
            var translation = SIMD3<Float>.zero
            var rotation: Float = 0
            func releaseFade(_ elapsed: Float) -> Float {
                let p = min(1, max(0, elapsed / max(anchor.releaseDuration, 0.001)))
                return 1 - p * p * (3 - 2 * p)
            }
            if planted {
                if !anchor.planted {
                    let settle = anchor.settleToRest && !isRunningGait && !inBridge
                    // 过早触地时承接尚未释放的修正，不能在接点直接清零造成横向跳脚。
                    let fade = releaseFade(anchor.releaseElapsed - anchor.horizontalReleaseDelay)
                    let landing = settle ? restCenter * groundedScale + groundedOffset
                        : centerRoot + anchor.releaseTranslation * fade * groundedScale
                    anchor.position = root.position + root.orientation.act(landing)
                    anchor.position.y = ground
                    anchor.yaw = heading + (settle ? 0 : nominalFootYaw + anchor.releaseYaw * fade)
                    if let landing = anchor.turnLanding {
                        anchor.position = landing
                        anchor.yaw = anchor.turnLandingYaw
                    }
                    anchor.hasAnchor = true
                    if settle && groundedStopPending { settleFeetRemaining.remove(name) }
                }
                anchor.planted = true; anchor.settleSwingStart = nil; anchor.settleToRest = false
                anchor.turnLanding = nil
                translation = (root.orientation.inverse.act(anchor.position - root.position) - centerRoot) / groundedScale
                rotation = wrapAngle(anchor.yaw - heading)
            } else {
                if anchor.planted {
                    anchor.releaseTranslation = (root.orientation.inverse.act(anchor.position - root.position) - centerRoot) / groundedScale
                    anchor.releaseYaw = wrapAngle(anchor.yaw - heading - nominalFootYaw)
                    anchor.releaseElapsed = 0
                    anchor.horizontalReleaseDelay = 0
                    anchor.hasLifted = false
                    anchor.releaseDuration = turnInfluence > 0 ? 0.14 : (inBridge ? 0.14 : (isRunningGait ? 0.10 : 0.14))
                    // 落点只在完整抬脚起点选择；已经在空中的脚先完成既有落脚。
                    anchor.settleToRest = target == nil && groundedStopPending && !isRunningGait && !inBridge
                    if turnInfluence == 0 { planTurnLanding(name: name, swing: sourceFoot.swing, anchor: &anchor) }
                }
                anchor.planted = false
                let fade = releaseFade(anchor.releaseElapsed - anchor.horizontalReleaseDelay)
                let verticalFade = releaseFade(anchor.releaseElapsed)
                translation = anchor.releaseTranslation * fade
                translation.y = anchor.releaseTranslation.y * verticalFade
                rotation = nominalFootYaw + anchor.releaseYaw * fade
                anchor.releaseElapsed += poseDeltaTime
                if anchor.settleToRest && !isRunningGait && !inBridge {
                    // 新目标不能撤销本次已经开始的中立落脚；触地后再接新一步。
                    if anchor.settleSwingStart == nil { anchor.settleSwingStart = sourceFoot.swing }
                    let start = anchor.settleSwingStart ?? 0
                    let p = min(1, max(0, (sourceFoot.swing - start) / max(1 - start, 0.001)))
                    translation += (restCenter - centerSource) * p * p * (3 - 2 * p)
                } else { anchor.settleSwingStart = nil; anchor.settleToRest = false }
                if let landing = anchor.turnLanding {
                    let progress = min(1, max(0, (sourceFoot.swing - anchor.turnSwingStart)
                        / max(1 - anchor.turnSwingStart, 0.001)))
                    let blend = progress * progress * (3 - 2 * progress)
                    let wantedWorld = anchor.turnStartPosition + (landing - anchor.turnStartPosition) * blend
                    let wantedLocal = (root.orientation.inverse.act(wantedWorld - root.position) - centerRoot) / groundedScale
                    translation.x = wantedLocal.x; translation.z = wantedLocal.z
                    let wantedYaw = anchor.turnStartYaw + wrapAngle(anchor.turnLandingYaw - anchor.turnStartYaw) * blend
                    rotation = wrapAngle(wantedYaw - heading)
                }
                let minWorldY = root.position.y + groundedOffset.y + groundedScale
                    * (walking.minHeight * walkInfluence + running.minHeight * runInfluence
                       + (resting.minHeight ?? 0) * restInfluence + turnFoot.minHeight * turnInfluence)
                translation.y = max(translation.y, (ground - minWorldY) / groundedScale)
                // 快步/转身会压短摆腿时间。若下降中的整掌先触地，应在真实落点锁住，
                // 不能等 metadata 的下一帧 contact 才把仍在淡出的横向修正清掉。
                let descending = (!inBridge && sourceFoot.swing >= 0.5)
                    || (gaitTransition < 0 && transitionProgress > 0.8)
                let actuallyClear = minWorldY + translation.y * groundedScale > ground + 0.00001
                if motion.canonicalWalkFrames != nil, anchor.hasAnchor,
                   !anchor.hasLifted, !descending, !actuallyClear {
                    // 抬脚最初仍贴地时，横向/偏航保持旧锚点；垂直释放独立继续，才能真正离地。
                    let held = (root.orientation.inverse.act(anchor.position - root.position) - centerRoot) / groundedScale
                    translation = held; rotation = wrapAngle(anchor.yaw - heading)
                    anchor.releaseTranslation.x = held.x; anchor.releaseTranslation.z = held.z
                    anchor.releaseYaw = rotation - nominalFootYaw
                    anchor.horizontalReleaseDelay = anchor.releaseElapsed
                    anchor.takeoffContact = true
                    expectedFlight = false
                } else if motion.canonicalWalkFrames != nil, actuallyClear {
                    if previouslyHeldTakeoff {
                        // 第一帧真实离地仍从原横向位置起步，下一帧才开始平滑横向释放。
                        let held = (root.orientation.inverse.act(anchor.position - root.position) - centerRoot) / groundedScale
                        translation.x = held.x; translation.z = held.z
                        rotation = wrapAngle(anchor.yaw - heading)
                        anchor.releaseTranslation.x = held.x; anchor.releaseTranslation.z = held.z
                        anchor.releaseYaw = rotation - nominalFootYaw
                        anchor.horizontalReleaseDelay = anchor.releaseElapsed
                    }
                    anchor.hasLifted = true
                }
                if motion.canonicalWalkFrames != nil, !anchor.takeoffContact,
                   descending || anchor.hasLifted, !actuallyClear {
                    anchor.position = root.position + root.orientation.act(centerRoot + translation * groundedScale)
                    anchor.position.y = ground
                    anchor.yaw = heading + rotation
                    anchor.planted = true; anchor.earlyLanding = true; anchor.hasAnchor = true
                    let restWorld = root.position + root.orientation.act(restCenter * groundedScale + groundedOffset)
                    if anchor.settleToRest && groundedStopPending
                        && simd_distance(anchor.position, restWorld) < groundedScale * 0.003 {
                        settleFeetRemaining.remove(name)
                    }
                    anchor.settleToRest = false; anchor.settleSwingStart = nil
                    anchor.turnLanding = nil
                    translation = (root.orientation.inverse.act(anchor.position - root.position) - centerRoot) / groundedScale
                    expectedFlight = false
                }
            }
            maximumFootCorrection = max(maximumFootCorrection, simd_length(translation))
            maximumFootYaw = max(maximumFootYaw, abs(rotation))
            weights[keys.xPos] = max(translation.x, 0); weights[keys.xNeg] = max(-translation.x, 0)
            weights[keys.yPos] = max(translation.y, 0); weights[keys.yNeg] = max(-translation.y, 0)
            weights[keys.zPos] = max(translation.z, 0); weights[keys.zNeg] = max(-translation.z, 0)
            let sine = sinf(rotation)
            weights[keys.yawSinPos] = max(sine, 0); weights[keys.yawSinNeg] = max(-sine, 0)
            weights[keys.yawCosMinusOne] = 1 - cosf(rotation)
            footAnchors[name] = anchor
        }
        #if DEBUG
        if groundingAuditEnabled {
            groundingAuditSample = [
                "engineID": groundingAuditEngineID, "poseSequence": groundedPoseSequence,
                "targetRevision": targetRevision, "targetReceivedTime": targetReceivedTime,
                "time": groundedTime, "frameLower": lower, "frameUpper": upper, "mix": mix,
                "phaseDistance": gaitDistance, "rest": rest, "stepAmplitude": gaitStepAmplitude, "heading": heading,
                "runBlend": runBlend, "runAmplitude": runAmplitude, "walkAmplitude": walkAmplitude,
                "runPhaseDistance": runDistance, "gaitTransition": gaitTransition,
                "transitionProgress": transitionProgress, "expectedFlight": expectedFlight,
                "walkFrameLower": lower, "walkFrameUpper": upper, "walkMix": mix,
                "runFrameLower": run?.lower ?? 0, "runFrameUpper": run?.upper ?? 1, "runMix": run?.mix ?? 0,
                "rootPosition": [root.position.x, root.position.y, root.position.z],
                "scale": groundedScale, "offset": [groundedOffset.x, groundedOffset.y, groundedOffset.z],
                "speed": speed, "acceleration": acceleration, "desiredSpeed": desiredSpeed,
                "yawVelocity": groundedAngularVelocity, "yawAcceleration": groundedAngularAcceleration,
                "angularBraking": groundedAngularBrake != nil,
                "angularSpeedLimit": activeAngularSpeedLimit, "angularAccelerationLimit": activeAngularAccelerationLimit,
                "angularJerkLimit": activeAngularJerkLimit, "turnState": turnState, "turnStepClock": turnStepClock,
                "desiredHeading": desiredHeading, "targetAngle": poseTurnError,
                "dedicatedTurnStage": dedicatedTurnStage, "dedicatedTurnPhase": dedicatedTurnPhase,
                "dedicatedTurnBlend": dedicatedTurnBlend, "dedicatedTurnSide": dedicatedTurnSide,
                "dedicatedHalfAngle": dedicatedHalfAngle, "dedicatedHalfDuration": dedicatedHalfDuration,
                "turnFrameLower": turning?.lower ?? 0, "turnFrameUpper": turning?.upper ?? 1,
                "turnMix": turning?.mix ?? 0,
                "turnLead": turnLead,
                "arrivalDistance": target.map { simd_distance($0, root.position) } ?? 0,
                "target": target.map { [$0.x, $0.y, $0.z] } as Any? ?? NSNull(),
                "weights": weights, "maxFootCorrection": maximumFootCorrection,
                "maxFootYaw": maximumFootYaw, "groundedError": groundedGaitError ?? "",
                "anchors": footAnchors.mapValues { anchor -> [String: Any] in
                    ["position": [anchor.position.x, anchor.position.y, anchor.position.z],
                     "yaw": anchor.yaw, "planted": anchor.planted || anchor.takeoffContact,
                     "settleToRest": anchor.settleToRest, "earlyLanding": anchor.earlyLanding,
                     "takeoffContact": anchor.takeoffContact,
                     "turnLanding": anchor.turnLanding.map { [$0.x, $0.y, $0.z] } as Any? ?? NSNull(),
                     "turnLandingYaw": anchor.turnLandingYaw]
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
