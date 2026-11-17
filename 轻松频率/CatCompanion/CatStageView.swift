import SwiftUI
import RealityKit

// MARK: - 点击落点标记的桥接引用（RealityView make 闭包创建锚点，手势闭包往里放标记）
final class CatStageRef {
    var markerAnchor: AnchorEntity?
    var viewportSize: CGSize = .zero
    let cameraPosition = SIMD3<Float>(0, 1.6, 4.2)
    let cameraTarget = SIMD3<Float>(0, 0.85, 0)
    let fieldOfView: Float = 55
    var isActive = true
    var updateSubscription: EventSubscription?

    deinit { updateSubscription?.cancel() }

    var cameraOrientation: simd_quatf {
        let forward = simd_normalize(cameraTarget - cameraPosition)
        let right = simd_normalize(simd_cross(forward, SIMD3<Float>(0, 1, 0)))
        let up = simd_cross(right, forward)
        return simd_quatf(float3x3(columns: (right, up, -forward)))
    }

    // 背景中的空地以屏幕坐标标定；同一相机同时用于点击、漫步和边界约束。
    // 保留猫身/尾巴的边距，底边避开抽屉，不能把图片坐标线性当作世界坐标。
    func floorPoint(at point: CGPoint) -> SIMD3<Float>? {
        guard viewportSize.width > 0, viewportSize.height > 0 else { return nil }
        let tangent = tanf(fieldOfView * .pi / 360)
        let aspect = Float(viewportSize.width / viewportSize.height)
        let ray = cameraOrientation.act(SIMD3<Float>(
            (Float(point.x) * 2 - 1) * tangent * aspect,
            (1 - Float(point.y) * 2) * tangent, -1))
        guard ray.y < -0.001 else { return nil }
        return cameraPosition + ray * (-cameraPosition.y / ray.y)
    }

    func screenPoint(for position: SIMD3<Float>) -> CGPoint? {
        guard viewportSize.height > 0 else { return nil }
        let local = cameraOrientation.inverse.act(position - cameraPosition)
        guard local.z < -0.001 else { return nil }
        let tangent = tanf(fieldOfView * .pi / 360)
        let aspect = Float(viewportSize.width / viewportSize.height)
        return CGPoint(x: CGFloat(0.5 + local.x / (-local.z * tangent * aspect) * 0.5),
                       y: CGFloat(0.5 - local.y / (-local.z * tangent) * 0.5))
    }

    func constrained(_ position: SIMD3<Float>) -> SIMD3<Float> {
        guard let screen = screenPoint(for: position) else { return initialPosition }
        return floorPoint(at: CGPoint(x: min(0.76, max(0.36, screen.x)),
                                      y: min(0.70, max(0.58, screen.y)))) ?? position
    }

    var initialPosition: SIMD3<Float> {
        floorPoint(at: CGPoint(x: 0.56, y: 0.64)) ?? .zero
    }
}

// MARK: - CatStageView（技术规范见 docs/资产契约.md 附录）
// 结构：Image(room_bg) 底层 → 透明 RealityView（3D 猫 + 隐形阴影地板 + 窗光）→ 上层悬浮 UI。
// 不使用 ARView / SceneKit；iOS 18+（RealityView）。

struct CatStageView<Overlay: View>: View {
    /// 上层悬浮 UI（天气/设置/底部抽屉等），由调用方传入
    @ViewBuilder let overlay: () -> Overlay
    /// 3D 猫实体（模型未接入时可传 nil，仅看灯光/网格校准）
    var catEntity: Entity? = nil
    /// 运动学引擎（骨骼覆盖 + 步态同步，Update 每帧驱动）
    let locomotion: CatLocomotionEngine
    /// 3D 行为状态机（自主行为 + 点击响应 + 陪伴听音）
    let behavior: CatBehaviorManager3D
    /// 点击落点标记锚点的桥接（由 RealtimeCatRoomView 持有，保证跨视图重建唯一）
    var stageRef: CatStageRef?

    init(overlay: @escaping () -> Overlay) {
        self.overlay = overlay
        let engine = CatLocomotionEngine()
        self.locomotion = engine
        self.behavior = CatBehaviorManager3D(engine: engine)
    }

    /// 实时 3D：外部注入已加载的猫实体与引擎/行为（模型异步加载完成后才创建本视图）
    init(overlay: @escaping () -> Overlay, catEntity: Entity?,
         locomotion: CatLocomotionEngine, behavior: CatBehaviorManager3D,
         stageRef: CatStageRef? = nil) {
        self.overlay = overlay
        self.catEntity = catEntity
        self.locomotion = locomotion
        self.behavior = behavior
        self.stageRef = stageRef
    }

    // 与导航反投影共用机位，低俯角保留猫的腿部和侧面轮廓。
    private var calibration: CatStageRef { stageRef ?? fallbackStage }
    @State private var fallbackStage = CatStageRef()
    @State private var viewVisible = true
    var isActive = true

    func activeStage(_ active: Bool) -> Self {
        var copy = self
        copy.isActive = active
        return copy
    }

    private func subscribeToUpdates(_ content: RealityViewCameraContent) {
        let stage = calibration
        guard viewVisible, stage.updateSubscription == nil else { return }
        stage.updateSubscription = content.subscribe(to: SceneEvents.Update.self) {
            [weak locomotion, weak behavior, weak stage] event in
            guard let stage, stage.isActive, let locomotion, let behavior else { return }
            behavior.update(Float(min(event.deltaTime, 1.0 / 15)))
            locomotion.update(event)
        }
    }

    /// 点击落点提示：0.7 秒双层放大涟漪，确保用户明确感知点击生效
    private func spawnTapMarker(at worldPos: SIMD3<Float>) {
        guard let anchor = stageRef?.markerAnchor else { return }
        var mat = UnlitMaterial(color: .white)
        mat.blending = .transparent(opacity: .init(scale: 0.45))
        // 外圈（压扁的环，不是球）
        let outer = ModelEntity(mesh: .generateSphere(radius: 0.09), materials: [mat])
        outer.position = [worldPos.x, 0.010, worldPos.z]
        outer.transform.scale = [0.3, 0.045, 0.3]
        anchor.addChild(outer)
        var outerEnd = outer.transform
        outerEnd.scale = [2.4, 0.08, 2.4]
        outer.move(to: outerEnd, relativeTo: anchor,
                   duration: 0.7, timingFunction: .easeOut)
        // 内圈（延迟一点跟上，形成双环）
        let inner = ModelEntity(mesh: .generateSphere(radius: 0.06), materials: [mat])
        inner.position = [worldPos.x, 0.012, worldPos.z]
        inner.transform.scale = [0.2, 0.035, 0.2]
        anchor.addChild(inner)
        var innerEnd = inner.transform
        innerEnd.scale = [1.6, 0.06, 1.6]
        inner.move(to: innerEnd, relativeTo: anchor,
                   duration: 0.55, timingFunction: .easeOut)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.72) {
            outer.removeFromParent()
            inner.removeFromParent()
        }
    }

    var body: some View {
        GeometryReader { geo in
        ZStack(alignment: .top) {
            // 中层：透明 RealityView（3D 内容层）
            RealityView { content in
                calibration.viewportSize = geo.size
                calibration.isActive = isActive && viewVisible
                calibration.updateSubscription?.cancel()
                calibration.updateSubscription = nil
                behavior.stage = calibration
                let stage = calibration
                locomotion.constrainPosition = { [weak stage] position in
                    stage?.constrained(position) ?? position
                }
                // 虚拟相机：必须显式切到 .virtual，否则 PerspectiveCamera 实体被忽略
                content.camera = .virtual
                let camera = PerspectiveCamera()
                camera.camera.fieldOfViewInDegrees = calibration.fieldOfView
                camera.orientation = calibration.cameraOrientation
                camera.position = calibration.cameraPosition
                let camAnchor = AnchorEntity(world: .zero)
                camAnchor.addChild(camera)
                content.add(camAnchor)

                // 隐形阴影接收地面：y=0，透明但接收动态阴影（透出底层木地板）
                let floor = ModelEntity(
                    mesh: .generatePlane(width: 20, depth: 20),
                    materials: [OcclusionMaterial(receivesDynamicLighting: true)]
                )
                floor.name = "cat_floor"
                floor.position = [0, 0, 0]
                // 供 targetedToAnyEntity 点击射线检测（碰撞盒 + 输入目标）
                floor.components.set(CollisionComponent(shapes: [
                    .generateBox(width: 10, height: 0.01, depth: 10)
                ]))
                floor.components.set(InputTargetComponent())
                let floorAnchor = AnchorEntity(world: [0, 0, 0])
                floorAnchor.addChild(floor)
                content.add(floorAnchor)

                // 窗边斜射光：左上方暖白 DirectionalLight + 阴影
                let light = DirectionalLight()
                light.light.intensity = 1200
                light.light.color = .init(red: 1.0, green: 0.957, blue: 0.878, alpha: 1.0) // #FFF4E0 暖阳光
                light.shadow = DirectionalLightComponent.Shadow() // 实体级阴影，默认即柔和投影
                // 添加 DirectionalLight 本身，保留 Shadow 组件；不要只复制 light 组件丢掉阴影。
                light.look(at: [0, 0, 0], from: [-3, 4, 2], relativeTo: nil)
                let lightAnchor = AnchorEntity(world: .zero)
                lightAnchor.addChild(light)
                content.add(lightAnchor)

                // 点击落点标记锚点（手势闭包经 stageRef 访问）
                let markerAnchor = AnchorEntity(world: [0, 0, 0])
                markerAnchor.name = "cat_tap_marker_anchor"
                content.add(markerAnchor)
                stageRef?.markerAnchor = markerAnchor

                // 透视校准辅助（开发期）
                if RoomNavigation.debugGridEnabled {
                    for e in RoomNavigation.makeDebugGrid() {
                        content.add(e)
                    }
                }

                // 保存并取消订阅；弱捕获避免离开首页后旧场景仍持有引擎继续运行。
                subscribeToUpdates(content)

                // 3D 猫（契约见 docs/资产契约.md；模型缺失时跳过，2D 层继续兜底）
                if let catEntity {
                    catEntity.name = "cat_rt"
                    let catAnchor = AnchorEntity(world: [0, 0, 0])
                    catAnchor.name = "cat_rt_anchor"
                    // RealityView 重建时沿用同一只猫的位置，避免旧足锚点被突然拉回出生点。
                    if locomotion.rootEntity !== catEntity {
                        catEntity.position = calibration.initialPosition
                    }
                    catAnchor.addChild(catEntity)
                    content.add(catAnchor)
                    locomotion.attach(to: catEntity)
                    StylizedCatMaterial.apply(to: catEntity)
                }
            } update: { content in
                calibration.viewportSize = geo.size
                calibration.isActive = isActive && viewVisible
                locomotion.setActive(calibration.isActive)
                subscribeToUpdates(content)
                // 实时 3D：实体异步加载完成后补挂（make 闭包早于加载执行）
                if let catEntity, !content.entities.contains(where: { $0.name == "cat_rt_anchor" }) {
                    catEntity.name = "cat_rt"
                    let catAnchor = AnchorEntity(world: [0, 0, 0])
                    catAnchor.name = "cat_rt_anchor"
                    if locomotion.rootEntity !== catEntity {
                        catEntity.position = calibration.initialPosition
                    }
                    catAnchor.addChild(catEntity)
                    content.add(catAnchor)
                    locomotion.attach(to: catEntity)
                    StylizedCatMaterial.apply(to: catEntity)
                }
            }
            // 点击地板：RealityKit 实体靶向射线（地板带碰撞盒+输入目标才会命中），
            // 命中后把屏幕点换算成 y=0 平面的精确世界坐标
            .gesture(
                SpatialTapGesture()
                    .targetedToAnyEntity()
                    .onEnded { value in
                        #if DEBUG
                        CatDebugLog.tap.log("gesture fired entity=\(value.entity.name)")
                        #endif
                        guard value.entity.name == "cat_floor" else { return }
                        guard calibration.isActive else { return }
                        let loc = value.location
                        guard let rawHit = calibration.floorPoint(at: CGPoint(
                            x: loc.x / geo.size.width, y: loc.y / geo.size.height)) else { return }
                        let hit = calibration.constrained(rawHit)
                        spawnTapMarker(at: hit)
                        behavior.respondToTap(worldPos: hit)
                    }
            )
            .frame(width: geo.size.width, height: geo.size.height)
            .background(Color.clear)

            // 上层：悬浮 UI
            overlay()
        }
        .frame(width: geo.size.width, height: geo.size.height)
        .clipped()
        }
        .onAppear {
            viewVisible = true
            calibration.isActive = isActive
            locomotion.setActive(isActive)
        }
        .onDisappear {
            viewVisible = false
            calibration.isActive = false
            locomotion.setActive(false)
            calibration.updateSubscription?.cancel()
            calibration.updateSubscription = nil
        }
    }
}
