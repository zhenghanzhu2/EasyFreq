import SwiftUI
import RealityKit
import simd

// MARK: - 实时 3D 猫房间（替代离线渲染视频路线）
// 猫 = Blender 逐动作导出的 usdz 片段库（真实 PBR 贴图 + 骨骼 + 眨眼 blendshape），
// RealityKit 实时渲染：可换视角机位、实时光照阴影、点击地板召唤。
// 结构复用 CatStageView：art-room 背景 → 透明 RealityView → 上层 UI 由 HomeView 叠加。

enum Cat3DClip: String, CaseIterable {
    case idleStand = "idle_stand"
    case idleSit = "idle_sit"
    case idleLoaf = "idle_loaf"
    case walkNormal = "walk_normal"
    case walkStart = "walk_start"
    case walkStop = "walk_stop"
    case sitDown = "sit_down"
    case lieDown = "lie_down"

    /// Blender 24fps 帧数换算时长（秒）
    var duration: Float {
        switch self {
        case .idleStand, .idleSit, .idleLoaf: return 6.0
        case .walkNormal: return 1.54
        case .walkStart, .walkStop: return 1.05
        case .sitDown, .lieDown: return 3.05
        }
    }
}

/// 片段库：加载全部动作 usdz，主实体取 idle_stand 那份，其余只取动画资源
@MainActor
final class Cat3DClipLibrary: ObservableObject {
    @Published private(set) var status: String = "loading"
    private(set) var master: Entity?
    private(set) var clips: [String: AnimationResource] = [:]

    var isReady: Bool { master != nil && !clips.isEmpty }

    /// 目标肩高（米）：房间地板坐标系约 4m×3m，奶猫站高 0.435m（0.30 基准 × 1.45）比例合适
    static let targetHeight: Float = 0.30 * 1.45

    func load() async {
        var loaded: [String: AnimationResource] = [:]
        var masterEntity: Entity?
        for clip in Cat3DClip.allCases {
            guard let url = Bundle.main.url(forResource: "cat_\(clip.rawValue)",
                                            withExtension: "usdz", subdirectory: "Cat3D") else {
                status = "MISSING: cat_\(clip.rawValue).usdz"
                return
            }
            do {
                let entity = try await Entity.load(contentsOf: url)
                guard let anim = entity.availableAnimations.first else {
                    status = "NO_ANIM: \(clip.rawValue)"
                    return
                }
                // 片段带导出时的前缀名；引擎按 clips 字典键查找，无需改名
                loaded[clip.rawValue] = anim
                if clip == .idleStand { masterEntity = entity }
                #if DEBUG
                print("[Cat3D] loaded \(clip.rawValue) dur=\(anim.definition.duration)")
                #endif
            } catch {
                status = "LOAD_ERROR \(clip.rawValue): \(error.localizedDescription)"
                return
            }
        }
        guard let masterEntity else { status = "NO_MASTER"; return }
        normalizeScale(of: masterEntity)
        // 包一层容器：引擎每帧写容器的位移/航向（绕Y），
        // 避免覆盖模型根节点自身带的校正旋转（Blender 导出轴向），走路时猫翻背的问题
        let container = Entity()
        container.name = "cat_rt_model"
        container.addChild(masterEntity)
        // 接触阴影：径向渐变贴片贴地跟随，弥补模拟器上方向光阴影不落地的问题
        if let shadow = try? await Self.makeContactShadow() {
            shadow.position = [0, 0.004, 0]
            container.addChild(shadow)
        }
        clips = loaded
        master = container
        status = "OK clips=\(loaded.count)"
    }

    /// 接触阴影：128px 径向渐变（中心 #3A2618 30% → 边缘全透），贴地平面薄片跟随猫
    private static func makeContactShadow() async throws -> ModelEntity {
        let img = UIGraphicsImageRenderer(size: CGSize(width: 128, height: 128)).image { ctx in
            let center = CGPoint(x: 64, y: 64)
            let colors = [UIColor(red: 0x3A / 255, green: 0x26 / 255, blue: 0x18 / 255, alpha: 0.30).cgColor,
                          UIColor(red: 0x3A / 255, green: 0x26 / 255, blue: 0x18 / 255, alpha: 0).cgColor] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                     colors: colors, locations: [0, 1]) {
                ctx.cgContext.drawRadialGradient(grad, startCenter: center, startRadius: 6,
                                                 endCenter: center, endRadius: 60, options: [])
            }
        }
        guard let cg = img.cgImage else { throw NSError(domain: "cat3d", code: 1) }
        let tex = try await TextureResource(image: cg, options: .init(semantic: .color))
        var mat = UnlitMaterial(texture: tex)
        // 真·透明混合（opacityThreshold 是剪裁测试，会出抖动网点）
        mat.blending = .transparent(opacity: .init(scale: 1.0))
        return ModelEntity(mesh: .generatePlane(width: 0.62, depth: 0.44), materials: [mat])
    }

    /// 归一化到目标站高，脚底落在 y=0、水平中心对齐实体原点（包围盒推算，动画位移不受影响）
    private func normalizeScale(of entity: Entity) {
        let bounds = entity.visualBounds(relativeTo: nil)
        let h = bounds.extents.y
        guard h > 0.0001 else { return }
        let s = Self.targetHeight / h
        entity.scale = [s, s, s]
        let cx = (bounds.min.x + bounds.max.x) / 2
        let cz = (bounds.min.z + bounds.max.z) / 2
        entity.position = [-cx * s, -bounds.min.y * s, -cz * s]
        #if DEBUG
        print("[Cat3D] rawHeight=\(h) scale=\(s) min=\(bounds.min) max=\(bounds.max) pos=\(entity.position)")
        #endif
    }
}

/// 引擎+行为状态机的唯一持有者（@StateObject 保证视图重建时不新建实例，
/// 否则点击手势拿到的新引擎没attach猫、每帧订阅还是旧引擎，点击必然失灵）
@MainActor
final class CatRig: ObservableObject {
    let engine: CatLocomotionEngine
    let behavior: CatBehaviorManager3D

    init() {
        let e = CatLocomotionEngine()
        e.idleClipName = Cat3DClip.idleStand.rawValue
        e.proceduralOverridesEnabled = false
        // 防滑步：步幅对齐 Blender 烘焙的 walk 循环（0.14m/1.5s × 归一化比例 0.703 ≈ 0.066 m/s），
        // 烘焙动画自带支撑相变化，关掉程序化速度剖面
        e.baseWalkSpeed = 0.066
        e.dutyWaveAmplitude = 0
        self.engine = e
        self.behavior = CatBehaviorManager3D(engine: e)
        RoomNavigation.debugGridEnabled = false
    }
}

// MARK: - 实时 3D 房间视图（只负责 3D 层；上层 UI 由调用方叠加）

struct RealtimeCatRoomView: View {
    @StateObject private var library = Cat3DClipLibrary()
    @StateObject private var rig = CatRig()

    var body: some View {
        Group {
            if library.isReady, let cat = library.master {
                CatStageView(overlay: { EmptyView() }, catEntity: cat,
                             locomotion: rig.engine, behavior: rig.behavior)
            } else {
                // 加载中：只铺背景，不挡上层 UI
                Color.clear
            }
        }
        .task {
            if !library.isReady { await library.load() }
            rig.engine.clips = library.clips
        }
    }
}
