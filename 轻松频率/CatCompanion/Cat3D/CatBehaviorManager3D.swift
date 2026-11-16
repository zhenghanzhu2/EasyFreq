import Foundation
import RealityKit
import simd

// MARK: - 3D 宠物自主行为状态机（串联 Stage/Material/Locomotion）
// 注：类名 CatBehaviorManager3D 因现网 2D 已占用 CatBehaviorManager；2D 退役后统一改名。

final class CatBehaviorManager3D {
    enum State {
        case idleSit, wander, interactToy, respondToTap, companion
    }

    private let engine: CatLocomotionEngine
    private var state: State = .idleSit
    private var stateTimer: Float = 0
    private var nextDecision: Float = 0

    /// 玩具实体（毛线球/小老鼠）
    private var toys: [String: Entity] = [:]
    private var rolling: (entity: Entity, dir: SIMD3<Float>, v: Float)?

    /// 陪伴听音模式
    private var companion = false
    /// 趴卧/坐姿保持的起身时刻（到点切回 idle_stand）
    private var pendingStandAt: Float?
    /// 点击响应的两阶段：先原地看向（setAt 之前），到点后下发走路目标
    private var respondPhase: (target: SIMD3<Float>, setAt: Float)?
    /// 阳光区中心（世界坐标，来自 StylizedCatMaterial.sunbeamPolygon 中心换算）
    /// 阳光区中心（世界坐标；单位(0.48,0.68) → 世界，与 StylizedCatMaterial.sunbeamPolygon 一致）
    private let sunspot = SIMD3<Float>(-0.08, 0, 0.84)

    init(engine: CatLocomotionEngine) { self.engine = engine }

    func registerToy(_ entity: Entity, name: String) { toys[name] = entity }

    /// 每帧驱动（挂在 SceneEvents.Update 同一订阅里，先于 engine.update 或后均可）
    func update(_ dt: Float) {
        nowTick += dt
        updateRolling(dt)
        switch state {
        case .idleSit:
            if let t = pendingStandAt, nowTick >= t {
                pendingStandAt = nil
                engine.idleClipName = Cat3DClip.idleStand.rawValue
                engine.resumeIdle()
                stateTimer = Float.random(in: 5...12)
                nextDecision = nowTick + stateTimer
            }
            if nowTick >= nextDecision { decide() }
        case .wander:
            if engine.hasArrived { enter(.idleSit) }
        case .interactToy:
            if engine.hasArrived { startPawPlay() }
        case .respondToTap:
            if let rp = respondPhase {
                // 看向阶段结束，正式下发走路目标
                if nowTick >= rp.setAt {
                    respondPhase = nil
                    engine.setTarget(rp.target)
                }
            } else if engine.hasArrived {
                enter(.idleSit)
            }
        case .companion:
            if engine.hasArrived { /* 已趴好，仅呼吸/转头由引擎 idle 细节负责 */ }
        }
    }

    private var nowTick: Float = 0

    // MARK: 状态入口

    private func enter(_ s: State) {
        state = s
        respondPhase = nil   // 离开点击响应时清掉未下发的目标
        switch s {
        case .idleSit:
            stateTimer = Float.random(in: 5...12)   // 停留 5~12s
            nextDecision = nowTick + stateTimer
        case .wander:
            // 多边形内随机目标，距当前 >0.4m
            for _ in 0..<24 {
                let u = CGFloat.random(in: 0.2...0.8), w = CGFloat.random(in: 0.5...0.82)
                let world = SIMD3<Float>(RoomNavigation.worldX(u), 0, RoomNavigation.worldZ(w))
                if simd_distance(world, engine.catPosition) > 0.4 {
                    engine.setTarget(world)
                    return
                }
            }
            engine.setTarget(SIMD3<Float>(0, 0, 0.3))
        case .interactToy:
            guard let toy = toys.randomElement()?.value else { enter(.idleSit); return }
            let dir = simd_normalize(engine.catPosition - toy.position)
            let stopAt = toy.position + dir * 0.15     // 距玩具 0.15m 停下
            engine.setTarget(stopAt)
        case .respondToTap:
            break // 目标已由 respondToTap 设置
        case .companion:
            engine.setTarget(sunspot)
        }
    }

    private func decide() {
        if companion { enter(.companion); return }
        let r = Float.random(in: 0...1)
        if r < 0.5 { enter(.wander) }
        else if r < 0.75 { rest(down: Cat3DClip.sitDown.rawValue, idle: Cat3DClip.idleSit.rawValue) }
        else { rest(down: Cat3DClip.lieDown.rawValue, idle: Cat3DClip.idleLoaf.rawValue) }
    }

    /// 趴下/坐下：先播一次性 down 片段，再循环对应 idle；保持 6~14s 后起身回站立
    private func rest(down: String, idle: String) {
        engine.idleClipName = idle
        let downDur = Cat3DClip(rawValue: down)?.duration ?? 3.0
        engine.playAction(duration: downDur, onComplete: { [weak self] in
            self?.engine.resumeIdle()
        }, clipName: down)
        pendingStandAt = nowTick + downDur + Float.random(in: 6...14)
        nextDecision = nowTick + downDur + 60   // 保底，防 pendingStandAt 漏触发卡死
    }

    // MARK: 交互

    /// 用户点击地板：中断闲置，先转头看向点击处，再走过去坐下
    /// 落点先约束回可行走多边形（点在墙上/房间外时收向区域内，不会指令猫撞墙）
    func respondToTap(worldPos: SIMD3<Float>) {
        let cur = engine.catPosition
        var u = CGFloat((worldPos.x + 2) / 4), v = CGFloat((worldPos.z + 1.2) / 3)
        u = min(1, max(0, u)); v = min(1, max(0, v))
        let p = RoomNavigation.clamp(CGPoint(x: u, y: v),
                                      from: CGPoint(x: CGFloat((cur.x + 2) / 4),
                                                    y: CGFloat((cur.z + 1.2) / 3)))
        let target = SIMD3<Float>(RoomNavigation.worldX(p.x), 0, RoomNavigation.worldZ(p.y))
        let dist = simd_distance(target, cur)
        guard dist > 0.12 else { return }   // 点在自己脚下=摸摸，不挪窝
        engine.faceTowards(target)          // 头先转（看向阶段）
        state = .respondToTap
        // 走近后在点附近停下（不精确落点，保持自然）
        let dir = simd_normalize(target - cur)
        let stopAt = target - dir * 0.08
        // 0.45s 看向后再走过去（两阶段在 update 里推进，不能被 idleSit 判定打断）
        respondPhase = (stopAt, nowTick + 0.45)
        #if DEBUG
        CatDebugLog.tap.log("respondToTap target=\(target) cur=\(cur) dist=\(dist)")
        #endif
    }

    /// 陪伴听音：true → 走到阳光区趴下（idle_loaf），减少走动
    func companionMode(isListening: Bool) {
        companion = isListening
        if isListening { enter(.companion) }
        else { enter(.idleSit) }
    }

    // MARK: 拨弄玩具

    private func startPawPlay() {
        guard let (name, toy) = toys.randomElement() else { enter(.idleSit); return }
        engine.faceTowards(toy.position)
        engine.playAction(
            duration: 1.2, contactAt: 0.35,
            onContact: { [weak self] in self?.rollToy(name) },
            onComplete: { [weak self] in self?.enter(.idleSit) }
        )
    }

    /// 玩具滚动：沿地板方向给初速，指数阻尼停下
    private func rollToy(_ name: String) {
        guard let toy = toys[name] else { return }
        let dir = simd_normalize(toy.position - engine.catPosition)
        rolling = (toy, SIMD3<Float>(dir.x, 0, dir.z), 1.4)
    }

    private func updateRolling(_ dt: Float) {
        guard var r = rolling else { return }
        r.entity.position = r.entity.position + r.dir * (r.v * dt)
        r.v *= Float(Foundation.exp(Double(-3.2 * dt)))   // 阻尼
        if r.v < 0.05 { rolling = nil; return }
        rolling = r
    }
}
