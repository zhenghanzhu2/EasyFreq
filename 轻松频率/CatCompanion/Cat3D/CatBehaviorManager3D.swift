import Foundation
import RealityKit
import simd

// MARK: - 3D 宠物自主行为状态机（串联 Stage/Locomotion）
// 新模型（munchkin_cat）可用动作：Idle / Walk / Sneak（Blender 从单条时间轴分割）。

final class CatBehaviorManager3D {
    enum State {
        case idle, wander, respondToTap, companion
    }

    private let engine: CatLocomotionEngine
    private var state: State = .idle
    private var nextDecision: Float = 0

    /// 陪伴听音模式
    private var companion = false
    /// 阳光区中心（世界坐标；单位(0.48,0.68) → 世界，与 StylizedCatMaterial.sunbeamPolygon 一致）
    private let sunspot = SIMD3<Float>(-0.08, 0, 0.84)

    init(engine: CatLocomotionEngine) { self.engine = engine }

    /// 每帧驱动（挂在 SceneEvents.Update 同一订阅里，先于 engine.update 或后均可）
    func update(_ dt: Float) {
        nowTick += dt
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

    // MARK: 状态入口

    private func enter(_ s: State) {
        state = s
        switch s {
        case .idle:
            // 停留 5~12s 后重新决策
            nextDecision = nowTick + Float.random(in: 5...12)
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
        case .respondToTap:
            break // 目标已由 respondToTap 设置
        case .companion:
            engine.setTarget(sunspot)
        }
    }

    private func decide() {
        if companion { enter(.companion); return }
        // 60% 随机散步，40% 继续待着（新模型暂只有 Idle/Walk/Sneak 三个动作）
        if Float.random(in: 0...1) < 0.6 { enter(.wander) }
        else { nextDecision = nowTick + Float.random(in: 3...6) }
    }

    // MARK: 交互

    /// 用户点击地板：最高优先级——立即打断随机漫步，0.1s 内转身直线走向落点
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
        // 先朝向（faceTowards 会清空 target），再下发走路目标；状态锁为 respondToTap，
        // 期间的 decide() 不会触发，随机漫步无法劫持
        engine.faceTowards(target)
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
