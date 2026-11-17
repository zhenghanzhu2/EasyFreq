import Foundation
import RealityKit
import simd

// MARK: - 3D 宠物自主行为状态机（串联 Stage/Locomotion）
// 接地模型共用待机、步行和独立跑步；引擎根据距离与支撑相位选择步态。

final class CatBehaviorManager3D {
    enum State {
        case idle, wander, respondToTap, companion
    }

    private let engine: CatLocomotionEngine
    /// 当前视口/相机的地板投影，避免把屏幕比例直接当作世界米数。
    var stage: CatStageRef?
    private var state: State = .idle
    private var nextDecision: Float = 0

    /// 陪伴听音模式
    private var companion = false

    init(engine: CatLocomotionEngine) { self.engine = engine }

    /// 每帧驱动（挂在 SceneEvents.Update 同一订阅里，先于 engine.update 或后均可）
    func update(_ dt: Float) {
        nowTick += dt
        #if DEBUG
        if agileTurnScenarioEnabled {
            updateAgileTurnScenario(dt)
            return
        }
        #endif
        switch state {
        case .idle:
            if nowTick >= nextDecision { decide() }
        case .wander:
            if engine.hasArrived { enter(.idle) }
        case .respondToTap:
            // 目标已立即下发，走到后回闲置
            if engine.hasArrived { enter(.idle) }
        case .companion:
            if engine.hasArrived { /* 已到位陪伴 */ }
        }
    }

    private var nowTick: Float = 0

    #if DEBUG
    // A deterministic, opt-in simulator exercise of the real engine and actual
    // RealityKit weights. It issues ordinary targets and never teleports the cat.
    private let agileTurnScenarioEnabled = ProcessInfo.processInfo.arguments.contains("-CatAgileTurnScenario")
    private var scenarioStep = 0
    private var scenarioElapsed: Float = 0
    private var scenarioTotal: Float = 0
    private var scenarioIdle: Float = 0
    private var scenarioFinished = false

    private func updateAgileTurnScenario(_ dt: Float) {
        guard !scenarioFinished, engine.configuredGroundedGait,
              let stage, let root = engine.rootEntity else { return }
        scenarioElapsed += dt
        scenarioTotal += dt
        scenarioIdle = engine.hasArrived ? scenarioIdle + dt : 0
        let settled = scenarioIdle >= 0.45

        func issue(_ label: String, _ point: SIMD3<Float>?) {
            engine.setTarget(point)
            let event: [String: Any] = ["event": label, "step": scenarioStep,
                "time": scenarioTotal, "position": [engine.catPosition.x, engine.catPosition.y, engine.catPosition.z],
                "target": point.map { [$0.x, $0.y, $0.z] } as Any? ?? NSNull()]
            if let data = try? JSONSerialization.data(withJSONObject: event, options: [.sortedKeys]),
               let json = String(data: data, encoding: .utf8) {
                print("[CatGrounding] agileTurnScenario=\(json)")
            }
            scenarioStep += 1
            scenarioElapsed = 0
            scenarioIdle = 0
        }
        func relativeTarget(_ radians: Float, distance: Float = 0.30) -> SIMD3<Float> {
            let forward = root.orientation.act(SIMD3<Float>(0, 0, 1))
            let direction = simd_quatf(angle: radians, axis: SIMD3<Float>(0, 1, 0)).act(forward)
            return stage.constrained(engine.catPosition + direction * distance)
        }
        func corner(_ x: CGFloat, _ y: CGFloat) -> SIMD3<Float> {
            stage.constrained(stage.floorPoint(at: CGPoint(x: x, y: y)) ?? stage.initialPosition)
        }
        switch scenarioStep {
        case 0 where scenarioElapsed >= 0.6:
            issue("standing_180", relativeTarget(.pi))
        case 1 where settled || scenarioElapsed >= 12:
            issue("standing_left_90", relativeTarget(.pi / 2))
        case 2 where settled || scenarioElapsed >= 10:
            issue("standing_right_180", relativeTarget(-.pi + 0.01))
        case 3 where settled || scenarioElapsed >= 12:
            issue("position_for_run", corner(0.38, 0.60))
        case 4 where settled || scenarioElapsed >= 12:
            issue("long_run", corner(0.74, 0.69))
        case 5 where (engine.currentSpeed > 0.58 && scenarioElapsed > 0.4) || scenarioElapsed >= 8:
            issue("moving_reverse", corner(0.38, 0.60))
        case 6 where scenarioElapsed >= 0.38:
            issue("rapid_retarget", corner(0.72, 0.60))
        case 7 where scenarioElapsed >= 0.42:
            issue("rapid_reverse", corner(0.40, 0.69))
        case 8 where scenarioElapsed >= 0.65:
            issue("cancel", nil)
        case 9 where settled || scenarioElapsed >= 8:
            issue("entry_interrupt_start", relativeTarget(.pi))
        case 10 where scenarioElapsed > 0:
            issue("entry_interrupt_reverse", relativeTarget(0))
        case 11 where scenarioElapsed >= 0.10:
            issue("entry_interrupt_cancel", nil)
        case 12 where settled || scenarioElapsed >= 8:
            issue("finished", nil)
            scenarioFinished = true
            engine.setActive(false)
        default: break
        }
        if scenarioTotal > 85 && !scenarioFinished {
            issue("timeout", nil)
            scenarioFinished = true
            engine.setActive(false)
        }
    }
    #endif

    // MARK: 状态入口

    private func enter(_ s: State) {
        state = s
        switch s {
        case .idle:
            // 停留 5~12s 后重新决策
            nextDecision = nowTick + Float.random(in: 5...12)
        case .wander:
            // 在可见空地上采样，再通过当前相机反投影到同一 y=0 平面。
            guard let stage else { enter(.idle); return }
            for _ in 0..<24 {
                let point = CGPoint(x: CGFloat.random(in: 0.40...0.72),
                                    y: CGFloat.random(in: 0.60...0.68))
                guard let floor = stage.floorPoint(at: point) else { continue }
                let world = stage.constrained(floor)
                if simd_distance(world, engine.catPosition) > 0.25 {
                    engine.setTarget(world)
                    return
                }
            }
            enter(.idle)
        case .respondToTap:
            break // 目标已由 respondToTap 设置
        case .companion:
            if let stage, let floor = stage.floorPoint(at: CGPoint(x: 0.56, y: 0.67)) {
                engine.setTarget(stage.constrained(floor))
            }
        }
    }

    private func decide() {
        if companion { enter(.companion); return }
        // 60% 随机移动，40% 继续待着；远近目标的走跑选择由引擎负责。
        if Float.random(in: 0...1) < 0.6 { enter(.wander) }
        else { nextDecision = nowTick + Float.random(in: 3...6) }
    }

    // MARK: 交互

    /// 用户点击地板：打断随机目标，以小步转向落点；到达后四足收稳才返回闲置
    /// 落点先约束回可行走多边形（点在墙上/房间外时收向区域内，不会指令猫撞墙）
    func respondToTap(worldPos: SIMD3<Float>) {
        let cur = engine.catPosition
        guard let stage else { return }
        let target = stage.constrained(worldPos)
        let dist = simd_distance(target, cur)
        guard dist > 0.12 else { return }   // 点在自己脚下=摸摸，不挪窝
        // 只下发目标；引擎以抬脚小步完成转向，不在静止支撑足上原地旋转。
        engine.setTarget(target - simd_normalize(target - cur) * 0.08)
        state = .respondToTap
        #if DEBUG
        CatDebugLog.tap.log("respondToTap 立即下发 target=\(target) cur=\(cur) dist=\(dist)")
        #endif
    }

    /// 陪伴听音：true → 走到阳光区停下陪伴，减少走动
    func companionMode(isListening: Bool) {
        companion = isListening
        if isListening { enter(.companion) }
        else { enter(.idle) }
    }
}
