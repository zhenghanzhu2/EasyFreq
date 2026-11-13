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

    /// 目标肩高（米）：房间地板坐标系约 4m×3m，奶猫站高 0.30m 左右比例合适
    static let targetHeight: Float = 0.30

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
        clips = loaded
        master = container
        status = "OK clips=\(loaded.count)"
    }

    /// 归一化到目标站高，脚底落在 y=0（绑定姿态包围盒推算，动画位移不受影响）
    private func normalizeScale(of entity: Entity) {
        let bounds = entity.visualBounds(relativeTo: nil)
        let h = bounds.extents.y
        guard h > 0.0001 else { return }
        let s = Self.targetHeight / h
        entity.scale = [s, s, s]
        entity.position.y = -bounds.min.y * s
        #if DEBUG
        print("[Cat3D] rawHeight=\(h) scale=\(s) min=\(bounds.min) max=\(bounds.max) pos=\(entity.position)")
        #endif
    }
}

// MARK: - 实时 3D 房间视图（只负责 3D 层；上层 UI 由调用方叠加）

struct RealtimeCatRoomView: View {
    @StateObject private var library = Cat3DClipLibrary()
    /// 运动学引擎（移动/朝向/片段切换）；程序化骨骼覆盖关闭，保留烘焙动画的完整质感
    private let engine: CatLocomotionEngine
    private let behavior: CatBehaviorManager3D

    init() {
        let e = CatLocomotionEngine()
        e.idleClipName = Cat3DClip.idleStand.rawValue
        e.proceduralOverridesEnabled = false
        self.engine = e
        self.behavior = CatBehaviorManager3D(engine: e)
        RoomNavigation.debugGridEnabled = false
    }

    var body: some View {
        Group {
            if library.isReady, let cat = library.master {
                CatStageView(overlay: { EmptyView() }, catEntity: cat,
                             locomotion: engine, behavior: behavior)
            } else {
                // 加载中：只铺背景，不挡上层 UI
                Color.clear
            }
        }
        .task {
            if !library.isReady { await library.load() }
            engine.clips = library.clips
        }
    }
}
