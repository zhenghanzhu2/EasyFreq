import CoreGraphics

// MARK: - 房间导航：可行走多边形 + 家具障碍 + 寻路约束（CatCompanion 模块）

struct RoomNavigation {
    /// 可行走地板多边形（单位坐标，按房间场景图标定；猫爪可落区域）
    static let walkablePolygon: [CGPoint] = [
        CGPoint(x: 0.16, y: 0.46), CGPoint(x: 0.88, y: 0.44),
        CGPoint(x: 0.94, y: 0.80), CGPoint(x: 0.70, y: 0.86),
        CGPoint(x: 0.28, y: 0.86), CGPoint(x: 0.10, y: 0.72)
    ]

    /// 家具障碍（圆心+半径，走到附近时 steer 绕开；与 RoomAnchors 对应）
    static let obstacles: [(center: CGPoint, radius: CGFloat)] = [
        (RoomAnchors.catTree, 0.10), (RoomAnchors.catHouse, 0.11),
        (RoomAnchors.litter, 0.09),  (RoomAnchors.bowl, 0.06),
        (RoomAnchors.scratch, 0.08)
    ]

    /// 点是否在多边形内（射线法）
    static func isInside(_ p: CGPoint) -> Bool {
        let poly = walkablePolygon
        var inside = false
        var j = poly.count - 1
        for i in 0..<poly.count {
            let a = poly[i], b = poly[j]
            if ((a.y > p.y) != (b.y > p.y)) &&
               (p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x) {
                inside.toggle()
            }
            j = i
        }
        return inside
    }

    /// 把目标点约束回可行走区域：先收向形心，再推出障碍
    static func clamp(_ target: CGPoint, from current: CGPoint) -> CGPoint {
        var p = target
        if !isInside(p) {
            // 收向多边形形心直到进入
            let centroid = CGPoint(
                x: walkablePolygon.map(\.x).reduce(0, +) / CGFloat(walkablePolygon.count),
                y: walkablePolygon.map(\.y).reduce(0, +) / CGFloat(walkablePolygon.count))
            for _ in 0..<32 where !isInside(p) {
                p.x += (centroid.x - p.x) * 0.12
                p.y += (centroid.y - p.y) * 0.12
            }
        }
        // 障碍推挤：与障碍圆重叠则沿远离圆心方向推出
        for ob in obstacles {
            let d = hypot(p.x - ob.center.x, p.y - ob.center.y)
            let minD = ob.radius + 0.045
            if d < minD {
                let push = (minD - d) + 0.005
                let dx = d > 0.0001 ? (p.x - ob.center.x) / d : 1
                let dy = d > 0.0001 ? (p.y - ob.center.y) / d : 0
                p.x += dx * push; p.y += dy * push
            }
        }
        return p
    }

    /// 玩具坐标（供拨弄行为取用，与场景图中小老鼠/毛线球位置一致）
    static let toys: [CGPoint] = [
        CGPoint(x: 0.42, y: 0.72),  // 毛线球
        CGPoint(x: 0.62, y: 0.71)   // 小老鼠
    ]
}
