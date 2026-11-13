import SwiftUI
import RealityKit

// MARK: - 3D 猫形象（契约见 docs/资产契约.md）
// 模型 cat_rigged.usdz 加入 Bundle 后即自动启用；缺失时调用方应回退 2D（本视图显示诊断信息）。

struct CatAvatar3DView: View {
    /// 当前要播放的动画片段名（契约第二节），如 "idle_sit" / "walk_normal"
    let clip: String
    /// 绑定校验与加载状态回执
    @State private(set) var diagnostics: String = "loading"

    /// 契约要求的骨骼（docs/资产契约.md 第一节）
    private let requiredBones = [
        "Root", "Pelvis", "Spine1", "Spine2", "Chest", "Neck", "Head",
        "L_Ear", "R_Ear", "Tail1", "Tail2", "Tail3", "Tail4", "Tail5"
    ]

    private var modelURL: URL? {
        Bundle.main.url(forResource: "cat_rigged", withExtension: "usdz")
    }

    var body: some View {
        CatAvatar3DContainer(clip: clip, diagnostics: $diagnostics)
    }

    private func play(named name: String, on entity: Entity) {
        // 优先按契约名精确匹配，缺失时回退到首个片段（不停摆，保证演示可控）
        let target = entity.availableAnimations.first(where: { $0.name == name })
            ?? entity.availableAnimations.first
        if let target {
            entity.playAnimation(target, transitionDuration: 0.18)
        }
    }

    /// 当前模型的弱持有（片段切换用； RealityView 重建时重新赋值）
    nonisolated(unsafe) private static var holder: Entity?
}

// MARK: - 片段名速查（契约第二节，写死防止拼写漂移）

enum CatClip {
    static let idleSit = "idle_sit"
    static let idleLoaf = "idle_loaf"
    static let walkSlow = "walk_slow"
    static let walkNormal = "walk_normal"
    static let pawPlay = "paw_play"
}


// MARK: ARView 容器（iOS 17 兼容，替代 iOS 18 的 RealityView）

private struct CatAvatar3DContainer: UIViewRepresentable {
    let clip: String
    @Binding var diagnostics: String

    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero)
        view.backgroundColor = .clear
        Task { await load(into: view) }
        return view
    }

    func updateUIView(_ uiView: ARView, context: Context) {
        if let entity = uiView.scene.findEntity(named: "cat_root") {
            play(named: clip, on: entity)
        }
    }

    private func play(named name: String, on entity: Entity) {
        let target = entity.availableAnimations.first(where: { $0.name == name })
            ?? entity.availableAnimations.first
        if let target {
            entity.playAnimation(target, transitionDuration: 0.18)
        }
    }

    private func load(into view: ARView) async {
        guard let url = Bundle.main.url(forResource: "cat_rigged", withExtension: "usdz") else {
            await MainActor.run { diagnostics = "MISSING_USDZ" }
            return
        }
        do {
            let entity = try await Entity.load(contentsOf: url)
            entity.name = "cat_root"
            let required = ["Root","Pelvis","Spine1","Spine2","Chest","Neck","Head",
                            "L_Ear","R_Ear","Tail1","Tail2","Tail3","Tail4","Tail5"]
            let missing = required.filter { entity.findEntity(named: $0) == nil }
            let clips = entity.availableAnimations.compactMap { $0.name }
            await MainActor.run {
                diagnostics = missing.isEmpty
                    ? "OK clips=[\(clips.joined(separator: ","))]"
                    : "MISSING_BONES: \(missing.joined(separator: ","))"
            }
            view.scene.addAnchor(AnchorEntity(world: .zero))
            if let anchor = view.scene.anchors.first {
                anchor.addChild(entity)
            }
            play(named: clip, on: entity)
        } catch {
            await MainActor.run { diagnostics = "LOAD_ERROR: \(error.localizedDescription)" }
        }
    }
}