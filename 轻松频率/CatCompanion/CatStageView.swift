import SwiftUI
import RealityKit

// MARK: - 点击落点标记的桥接引用（RealityView make 闭包创建锚点，手势闭包往里放标记）
final class CatStageRef {
    var markerAnchor: AnchorEntity?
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

    /// 虚拟相机参数：在模拟器里微调这三项使透视与木地板重合
    var cameraPosition: SIMD3<Float> = [0, 3.2, 2.6]   // 相机位置（米）
    var cameraTarget: SIMD3<Float> = [0, 0, 0.3]       // 视线落点（房间中部地板）
    var cameraFieldOfView: Float = 55                  // 垂直视场角

    /// 点击落点提示：0.7 秒双层放大涟漪，确保用户明确感知点击生效
    private func spawnTapMarker(at worldPos: SIMD3<Float>) {
        guard let anchor = stageRef?.markerAnchor else { return }
        var mat = UnlitMaterial(color: .init(white: 1.0, alpha: 0.45))
        mat.blending = .transparent(opacity: .init(scale: 1.0))
        // 外圈（压扁的环，不是球）
        let outer = ModelEntity(mesh: .generateSphere(radius: 0.09), materials: [mat])
        outer.position = [worldPos.x, 0.010, worldPos.z]
        outer.transform.scale = [0.3, 0.045, 0.3]
        anchor.addChild(outer)
        outer.move(to: Transform(scale: [2.4, 0.08, 2.4]), relativeTo: anchor,
                   duration: 0.7, timingFunction: .easeOut)
        // 内圈（延迟一点跟上，形成双环）
        let inner = ModelEntity(mesh: .generateSphere(radius: 0.06), materials: [mat])
        inner.position = [worldPos.x, 0.012, worldPos.z]
        inner.transform.scale = [0.2, 0.035, 0.2]
        anchor.addChild(inner)
        inner.move(to: Transform(scale: [1.6, 0.06, 1.6]), relativeTo: anchor,
                   duration: 0.55, timingFunction: .easeOut)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.72) {
            outer.removeFromParent()
            inner.removeFromParent()
        }
    }

    /// 相机朝向：标准 lookAt（前向 = -Z 局部；right = fwd × worldUp 保证右手系）
    private var cameraOrientation: simd_quatf {
        let fwd = simd_normalize(cameraTarget - cameraPosition)
        var right = simd_cross(fwd, SIMD3<Float>(0, 1, 0))
        if simd_length(right) < 0.0001 { right = [1, 0, 0] }
        right = simd_normalize(right)
        let up = simd_cross(right, fwd)
        let m = float4x4(columns: (
            SIMD4<Float>(right, 0), SIMD4<Float>(up, 0), SIMD4<Float>(-fwd, 0), SIMD4<Float>(0, 0, 0, 1)
        ))
        return simd_quatf(m)
    }

    var body: some View {
        GeometryReader { geo in
        ZStack(alignment: .top) {
            // 底层：2.5D 房间背景
            bundleArtwork("art-room")
                .resizable()
                .scaledToFill()
                .allowsHitTesting(false)

            // 中层：透明 RealityView（3D 内容层）
            RealityView { content in
                // 虚拟相机：必须显式切到 .virtual，否则 PerspectiveCamera 实体被忽略
                content.camera = .virtual
                let camera = PerspectiveCamera()
                camera.camera.fieldOfViewInDegrees = cameraFieldOfView
                camera.orientation = cameraOrientation
                camera.position = cameraPosition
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
                light.light.intensity = 1.35
                light.light.color = .init(red: 1.0, green: 0.957, blue: 0.878, alpha: 1.0) // #FFF4E0 暖阳光
                light.shadow = DirectionalLightComponent.Shadow() // 实体级阴影，默认即柔和投影
                let lightEntity = Entity()
                lightEntity.components.set(light.light)
                // 与房间左侧窗户入射角一致：从左上前方斜向右下后方
                lightEntity.orientation = simd_quatf(angle: -50 * .pi / 180, axis: [1, 0, 0])
                    * simd_quatf(angle: -35 * .pi / 180, axis: [0, 1, 0])
                let lightAnchor = AnchorEntity(world: [-3, 4, 2])
                lightAnchor.addChild(lightEntity)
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

                // 订阅每帧更新：动画求值后写骨骼，实现 Post-Animation Override
                _ = content.subscribe(to: SceneEvents.Update.self) { [locomotion, behavior] event in
                    behavior.update(Float(event.deltaTime))
                    locomotion.update(event)
                }

                // 3D 猫（契约见 docs/资产契约.md；模型缺失时跳过，2D 层继续兜底）
                if let catEntity {
                    catEntity.name = "cat_rt"
                    let catAnchor = AnchorEntity(world: [0, 0, 0])
                    catAnchor.name = "cat_rt_anchor"
                    catAnchor.addChild(catEntity)
                    content.add(catAnchor)
                    locomotion.attach(to: catEntity)
                    StylizedCatMaterial.apply(to: catEntity)
                }
            } update: { content in
                // 实时 3D：实体异步加载完成后补挂（make 闭包早于加载执行）
                if let catEntity, !content.entities.contains(where: { $0.name == "cat_rt_anchor" }) {
                    catEntity.name = "cat_rt"
                    let catAnchor = AnchorEntity(world: [0, 0, 0])
                    catAnchor.name = "cat_rt_anchor"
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
                        let size = geo.size
                        let loc = value.location          // RealityView 本地坐标
                        let ndcX = Float(loc.x / size.width) * 2 - 1
                        let ndcY = 1 - Float(loc.y / size.height) * 2
                        let tanV = tanf(cameraFieldOfView * .pi / 360)
                        let aspect = Float(size.width / size.height)
                        let dirCam = SIMD3<Float>(ndcX * tanV * aspect, ndcY * tanV, -1)
                        // 相机世界变换：与 make 闭包同一组常量（局部 -Z 前向）
                        let dirWorld = simd_normalize(cameraOrientation.act(dirCam))
                        let camPos = cameraPosition
                        guard abs(dirWorld.y) > 0.001 else { return }
                        let t = -camPos.y / dirWorld.y
                        guard t > 0, t < 50 else { return }
                        let hit = camPos + dirWorld * t
                        spawnTapMarker(at: hit)
                        behavior.respondToTap(worldPos: hit)
                    }
            )
            .background(Color.clear)

            // 上层：悬浮 UI
            overlay()
        }
        }
    }
}
