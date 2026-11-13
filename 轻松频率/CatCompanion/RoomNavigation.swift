import CoreGraphics
import RealityKit
import simd

// MARK: - 房间导航：可行走多边形 + 家具障碍 + 寻路约束（CatCompanion 模块）

struct RoomNavigation {
    /// 透视校准开关：开启后在 y=0.001 渲染红色网格 + 可行走多边形（模拟器里调相机用）
    static var debugGridEnabled = false

    /// 单位坐标 → 3D 世界坐标（x 同向，y 为深度，地板 y=0）
    static func worldX(_ u: CGFloat) -> Float { Float(u * 4 - 2) }   // 0...1 → -2...2 米
    static func worldZ(_ v: CGFloat) -> Float { Float(v * 3 - 1.2) } // 0...1 → -1.2...1.8 米

    /// 校准网格实体组：10×10 红线 + 可行走多边形描边，全部贴地 y=0.001
    static func makeDebugGrid() -> [Entity] {
        var out: [Entity] = []
        let mat = SimpleMaterial(color: .red.withAlphaComponent(0.35), isMetallic: false)
        let y: Float = 0.001
        // 网格线：沿 x/z 各 11 条，覆盖多边形外接范围
        let xRange: [Float] = stride(from: -2.0, through: 2.01, by: 0.4).map { $0 }
        let zRange: [Float] = stride(from: -1.2, through: 1.81, by: 0.3).map { $0 }
        for x in xRange {
            let bar = ModelEntity(mesh: .generateBox(size: [0.005, 0.001, 3.0]), materials: [mat])
            bar.position = [x, y, 0.3]
            out.append(bar)
        }
        for z in zRange {
            let bar = ModelEntity(mesh: .generateBox(size: [4.0, 0.001, 0.005]), materials: [mat])
            bar.position = [0, y, z]
            out.append(bar)
        }
        // 可行走多边形描边（红线加粗）
        let poly = walkablePolygon
        for i in 0..<poly.count {
            let a = poly[i], b = poly[(i + 1) % poly.count]
            let ax = worldX(a.x), az = worldZ(a.y)
            let bx = worldX(b.x), bz = worldZ(b.y)
            let len = hypot(bx - ax, bz - az)
            let bar = ModelEntity(mesh: .generateBox(size: [len, 0.002, 0.02]), materials: [
                SimpleMaterial(color: .red.withAlphaComponent(0.8), isMetallic: false)
            ])
            bar.position = [(ax + bx) / 2, y, (az + bz) / 2]
            bar.orientation = simd_quatf(angle: -atan2(bz - az, bx - ax), axis: [0, 1, 0])
            out.append(bar)
        }
        let anchor = AnchorEntity(world: [0, 0, 0])
        for e in out { anchor.addChild(e) }
        return [anchor]
    }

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
