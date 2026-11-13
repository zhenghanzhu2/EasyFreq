import SwiftUI

// MARK: - 舞台容器：背景 + 猫层(2D现网/3D插槽) + UI 叠加（CatCompanion 模块）

struct CatStageView<CatLayer: View, Overlay: View>: View {
    let backgroundName: String
    @ViewBuilder let catLayer: () -> CatLayer
    @ViewBuilder let overlay: () -> Overlay
    /// 透视校准调试网格（开发期开，上架关）
    var showDebugGrid = false

    var body: some View {
        ZStack(alignment: .top) {
            bundleArtwork(backgroundName)
                .resizable().scaledToFill()
                .allowsHitTesting(false)
                .ignoresSafeArea(edges: .top)
            catLayer()
            overlay()
            if showDebugGrid {
                RoomDebugGrid()
                    .allowsHitTesting(false)
            }
        }
    }
}

/// 透视校准网格 + 锚点/障碍/玩具标记（对接 RoomNavigation）
struct RoomDebugGrid: View {
    var body: some View {
        GeometryReader { geo in
            Path { p in
                // 可行走多边形
                let pts = RoomNavigation.walkablePolygon.map {
                    CGPoint(x: $0.x * geo.size.width, y: $0.y * geo.size.height)
                }
                p.addLines(pts); p.closeSubpath()
            }
            .stroke(Color.green.opacity(0.7), lineWidth: 1.5)

            ForEach(RoomNavigation.obstacles.indices, id: \.self) { i in
                Circle()
                    .stroke(Color.red.opacity(0.6), lineWidth: 1)
                    .frame(width: RoomNavigation.obstacles[i].radius * 2 * geo.size.width,
                           height: RoomNavigation.obstacles[i].radius * 2 * geo.size.width)
                    .position(x: RoomNavigation.obstacles[i].center.x * geo.size.width,
                              y: RoomNavigation.obstacles[i].center.y * geo.size.height)
            }
            ForEach(RoomNavigation.toys.indices, id: \.self) { i in
                Circle().fill(Color.blue.opacity(0.7)).frame(width: 8, height: 8)
                    .position(x: RoomNavigation.toys[i].x * geo.size.width,
                              y: RoomNavigation.toys[i].y * geo.size.height)
            }
        }
    }
}
