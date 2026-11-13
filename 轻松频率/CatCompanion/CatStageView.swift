import SwiftUI
import RealityKit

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

    init(overlay: @escaping () -> Overlay) {
        self.overlay = overlay
        let engine = CatLocomotionEngine()
        self.locomotion = engine
        self.behavior = CatBehaviorManager3D(engine: engine)
    }

    /// 虚拟相机参数：在模拟器里微调这三项使透视与木地板重合
    var cameraPitchDegrees: Float = 58      // 俯角（值越大越俯视）
    var cameraHeight: Float = 2.2         // 相机高度（米）
    var cameraFieldOfView: Float = 50     // 垂直视场角

    var body: some View {
        ZStack(alignment: .top) {
            // 底层：2.5D 房间背景
            bundleArtwork("art-room")
                .resizable()
                .scaledToFill()
                .allowsHitTesting(false)

            // 中层：透明 RealityView（3D 内容层）
            RealityView { content in
                // 虚拟相机：放在房间中轴后方上方，俯角朝向地板
                let camera = PerspectiveCamera()
                camera.camera.fieldOfViewInDegrees = cameraFieldOfView
                camera.orientation = simd_quatf(angle: -cameraPitchDegrees * .pi / 180, axis: [1, 0, 0])
                camera.position = [0, cameraHeight, cameraHeight * tan(cameraPitchDegrees * .pi / 180)]
                let camAnchor = AnchorEntity(world: .zero)
                camAnchor.addChild(camera)
                content.add(camAnchor)

                // 隐形阴影接收地面：y=0，透明但接收动态阴影（透出底层木地板）
                let floor = ModelEntity(
                    mesh: .generatePlane(width: 20, depth: 20),
                    materials: [OcclusionMaterial(receivesDynamicLighting: true)]
                )
                floor.position = [0, 0, 0]
                floor.generateCollisionShapes(recursive: false)
                let floorAnchor = AnchorEntity(world: [0, 0, 0])
                floorAnchor.addChild(floor)
                content.add(floorAnchor)

                // 窗边斜射光：左上方暖白 DirectionalLight + 阴影
                let light = DirectionalLight()
                light.light.intensity = 1.2
                light.light.color = .init(red: 1.0, green: 0.95, blue: 0.86, alpha: 1.0) // 暖白
                light.shadow = DirectionalLightComponent.Shadow() // 实体级阴影，默认即柔和投影
                let lightEntity = Entity()
                lightEntity.components.set(light.light)
                // 与房间左侧窗户入射角一致：从左上前方斜向右下后方
                lightEntity.orientation = simd_quatf(angle: -50 * .pi / 180, axis: [1, 0, 0])
                    * simd_quatf(angle: -35 * .pi / 180, axis: [0, 1, 0])
                let lightAnchor = AnchorEntity(world: [-3, 4, 2])
                lightAnchor.addChild(lightEntity)
                content.add(lightAnchor)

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
                    let catAnchor = AnchorEntity(world: [0, 0, 0])
                    catAnchor.addChild(catEntity)
                    content.add(catAnchor)
                    locomotion.attach(to: catEntity)
                    StylizedCatMaterial.apply(to: catEntity)
                }
            }
            .background(Color.clear)

            // 上层：悬浮 UI
            overlay()
        }
        // 点击地板：屏幕 2D 点 → 虚拟相机射线 → 与 y=0 平面求交 → 行为状态机
        .gesture(SpatialTapGesture().onEnded { value in
            let bounds = UIScreen.main.bounds
            let ndcX = Float(value.location.x / bounds.width) * 2 - 1
            let ndcY = 1 - Float(value.location.y / bounds.height) * 2
            let tanV = tanf(cameraFieldOfView * .pi / 360)
            let aspect = Float(bounds.width / bounds.height)
            let dirCam = SIMD3<Float>(ndcX * tanV * aspect, ndcY * tanV, -1)
            // 相机世界变换：由 pitch/高度重建（与 make 闭包里一致）
            let pitch = -cameraPitchDegrees * .pi / 180
            let cy = cosf(pitch), sy = sinf(pitch)
            let fwd = SIMD3<Float>(0, sy, -cy) * -1
            let right = SIMD3<Float>(1, 0, 0)
            let up = SIMD3<Float>(0, cy, sy)
            let camPos = SIMD3<Float>(0, cameraHeight, cameraHeight * tanf(cameraPitchDegrees * .pi / 180))
            let dirWorld = right * dirCam.x + up * dirCam.y + fwd * (-dirCam.z)
            guard abs(dirWorld.y) > 0.001 else { return }
            let t = -camPos.y / dirWorld.y
            guard t > 0 else { return }
            let hit = camPos + dirWorld * t
            behavior.respondToTap(worldPos: hit)
        })
    }
}
