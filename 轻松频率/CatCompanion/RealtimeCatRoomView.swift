import SwiftUI
import RealityKit
import simd

// MARK: - 实时 3D 猫房间（替代离线渲染视频路线）
// 猫 = 逐动作导出的 USDZ 片段库（PBR 贴图 + morph 动画），
// RealityKit 实时渲染：可换视角机位、实时光照阴影、点击地板召唤。
// 结构复用 CatStageView：art-room 背景 → 透明 RealityView → 上层 UI 由 HomeView 叠加。

enum Cat3DClip: String, CaseIterable {
    case idle = "Idle"
    case walk = "Walk"
    case sneak = "Sneak"

    /// 循环片段时长（秒，24fps 帧数换算）， Sneak 较长可作长时间巡逻表演
    var duration: Float {
        switch self {
        case .idle: return 1.96   // 47f
        case .walk: return 1.38   // 33f
        case .sneak: return 2.25  // 54f
        }
    }
}

/// 片段库：每段 morph 动作保留自己的网格宿主，共用站姿校准和运动容器。
@MainActor
final class Cat3DClipLibrary: ObservableObject {
    @Published private(set) var status: String = "loading"
    private(set) var master: Entity?
    private(set) var clipHosts: [String: Entity] = [:]
    private(set) var walkReferenceSpeed: Float = 0.25
    private(set) var groundedMotion: GroundedCatMotion?
    private(set) var groundedSourceScale: Float = 1
    private(set) var groundedSourceOffset = SIMD3<Float>.zero
    /// 每个动作对应一组动画轨道（骨骼/形态键/对象分开导出，必须整组播放）
    private(set) var clips: [String: [AnimationResource]] = [:]

    var isReady: Bool { master != nil && (groundedMotion != nil || !clips.isEmpty) }

    /// 目标可见网格高度（场景单位），以顶点计算，不使用膨胀的动画 bounds。
    static let targetHeight: Float = 0.30 * 1.45
    /// 模型烘焙朝向与引擎 +Z 前向相差 180° 时设为 .pi（munchkin 模型出厂前向即 +Z，故为 0；
    /// 换新模型如果倒着走就调这个）
    static let yawOffset: Float = 0

    func load() async {
        // 走、跑、休息和足部校正共用一份网格，避免同时加载多个动作模型。
        await loadGroundedGaitIfAvailable()
        if isReady { return }
        // 优先：单文件低模骨骼猫（Cat_Low_Poly.usdz，自带动作按名映射）
        if let url = Bundle.main.url(forResource: "Cat_Low_Poly",
                                     withExtension: "usdz", subdirectory: "Cat3D") {
            await loadSingleFile(url)
            if isReady { return }
        }
        // 回退：munchkin morph 三段库
        await loadMunchkinClips()

    }

    /// 接地修正版保留 source ground=0 和共同模型尺度，不再逐动作按最低点抬高。
    private func loadGroundedGaitIfAvailable() async {
        guard let motionURL = Bundle.main.url(forResource: "grounded_cat_motion", withExtension: "json", subdirectory: "Cat3D"),
              let modelURL = Bundle.main.url(forResource: "cat_GroundedWalk", withExtension: "usdz", subdirectory: "Cat3D") else { return }
        do {
            let motion = try JSONDecoder().decode(GroundedCatMotion.self, from: Data(contentsOf: motionURL))
            guard motion.referenceHeight.isFinite, motion.referenceHeight > 0,
                  motion.sourceCycleSeconds.isFinite, motion.sourceCycleSeconds > 0,
                  motion.sourceStride.isFinite, motion.sourceStride > 0 else {
                throw NSError(domain: "cat3d", code: 2,
                    userInfo: [NSLocalizedDescriptionKey: "Invalid grounded gait scale or cycle"])
            }
            let entity = try await Entity(contentsOf: modelURL)
            // 在展示前确认形态键实际可写；损坏或不匹配的模型走旧资产回退。
            var availableKeys = Set<String>()
            func collectKeys(_ node: Entity) {
                if let component = node.components[BlendShapeWeightsComponent.self] {
                    for set in component.weightSet { availableKeys.formUnion(set.weightNames) }
                }
                for child in node.children { collectKeys(child) }
            }
            collectKeys(entity)
            var requiredKeys = motion.frameKeys + [motion.restKey]
                + motion.correctiveNames.values.flatMap(\.all)
            requiredKeys += [motion.idleMorphTarget, motion.accelerationForwardKey,
                             motion.accelerationBrakeKey].compactMap { $0 }
            if motion.turnLeftKey != nil || motion.turnRightKey != nil || motion.turnLeadAngleDegrees != nil {
                guard let left = motion.turnLeftKey, let right = motion.turnRightKey,
                      let angle = motion.turnLeadAngleDegrees, angle.isFinite, angle > 0 else {
                    throw NSError(domain: "cat3d", code: 5,
                        userInfo: [NSLocalizedDescriptionKey: "Incomplete turn anticipation metadata"])
                }
                requiredKeys += [left, right]
            }
            if let run = motion.run {
                guard run.sourceStride.isFinite, run.sourceStride > 0,
                      run.sourceCycleSeconds.isFinite, run.sourceCycleSeconds > 0,
                      run.cycleFrames > 1, run.frames.count == run.cycleFrames + 1,
                      run.frameKeys.count == run.frames.count,
                      let walkKeys = motion.canonicalWalkFrameKeys,
                      let walkFrames = motion.canonicalWalkFrames,
                      walkKeys.count == motion.frameKeys.count,
                      walkFrames.count == motion.frames.count else {
                    throw NSError(domain: "cat3d", code: 4,
                        userInfo: [NSLocalizedDescriptionKey: "Incomplete walk/run transition metadata"])
                }
                requiredKeys += run.frameKeys + walkKeys
            }
            if motion.turnLeft != nil || motion.turnRight != nil {
                guard let left = motion.turnLeft, let right = motion.turnRight,
                      Self.validTurnCycle(left, direction: 1),
                      Self.validTurnCycle(right, direction: -1) else {
                    throw NSError(domain: "cat3d", code: 6,
                        userInfo: [NSLocalizedDescriptionKey: "Incomplete dedicated turn metadata"])
                }
                requiredKeys += left.frameKeys + right.frameKeys
            }
            guard motion.version == 1, motion.cycleFrames > 1,
                  motion.frames.count == motion.cycleFrames + 1,
                  motion.frameKeys.count == motion.frames.count,
                  motion.restFrameIndex == 0,
                  requiredKeys.allSatisfy(availableKeys.contains) else {
                throw NSError(domain: "cat3d", code: 3,
                    userInfo: [NSLocalizedDescriptionKey: "Grounded gait morph targets do not match metadata"])
            }
            let scale = Self.targetHeight / motion.referenceHeight
            entity.name = "grounded_cat_host"
            let gaitStatus = (motion.run == nil ? "grounded walk" : "grounded walk + run")
                + (motion.turnLeft == nil ? "" : " + turn")
            finishSetup(entity: entity, clips: [:], statusNote: gaitStatus, manualScale: scale)
            clipHosts = ["Walk": entity, "Idle": entity]
            if motion.run != nil { clipHosts["Run"] = entity }
            groundedMotion = motion
            groundedSourceScale = scale
            groundedSourceOffset = .zero
            status = "OK \(gaitStatus)"
        } catch {
            status = "GROUNDED_LOAD_ERROR: \(error.localizedDescription)"
            #if DEBUG
            print("[CatGrounding] \(status)")
            #endif
        }
    }

    private static func validTurnCycle(_ cycle: GroundedCatMotion.TurnCycle, direction: Float) -> Bool {
        guard cycle.pawYawIsBaked == false,
              cycle.cycleFrames > 1, cycle.fps.isFinite, cycle.fps > 0,
              cycle.sourceCycleSeconds.isFinite, cycle.sourceCycleSeconds > 0,
              cycle.sourceYawRadians.isFinite, cycle.sourceYawRadians * direction > 0,
              cycle.frames.count == cycle.cycleFrames + 1,
              cycle.frameKeys.count == cycle.frames.count,
              let first = cycle.frames.first, let last = cycle.frames.last,
              let firstYaw = first.rootYawRadians, let lastYaw = last.rootYawRadians,
              abs(firstYaw) < 0.0001,
              abs(lastYaw - cycle.sourceYawRadians) < 0.0001,
              abs(last.time - cycle.sourceCycleSeconds) < 0.0001 else { return false }
        var previousTime: Float = -1
        var previousYaw: Float = 0
        for (index, frame) in cycle.frames.enumerated() {
            guard frame.frame == index, frame.time.isFinite, frame.time > previousTime,
                  let yaw = frame.rootYawRadians, yaw.isFinite,
                  (yaw - previousYaw) * direction >= -0.0001,
                  let offset = frame.rootOffset, offset.count == 3,
                  offset.allSatisfy(\.isFinite),
                  ["LF", "RF", "LH", "RH"].allSatisfy({ name in
                      guard let foot = frame.feet[name], foot.center.count == 3,
                            foot.center.allSatisfy(\.isFinite),
                            foot.contact == 0 || foot.contact == 1,
                            foot.swingProgress.isFinite, (0...1).contains(foot.swingProgress),
                            let height = foot.minHeight, height.isFinite,
                            let footYaw = foot.yawRadians, footYaw.isFinite else { return false }
                      return true
                  }) else { return false }
            previousTime = frame.time
            previousYaw = yaw
        }
        // All four paws are stable at the cycle boundary; a mismatched closing
        // contact cannot be blended into the shared standing/walking template.
        return ["LF", "RF", "LH", "RH"].allSatisfy { name in
            guard let a = first.feet[name], let b = last.feet[name],
                  a.contact == 1, b.contact == 1 else { return false }
            return zip(a.center, b.center).allSatisfy { pair in abs(pair.0 - pair.1) < 0.0001 }
                && abs((a.yawRadians ?? 0) - (b.yawRadians ?? 0)) < 0.0001
        }
    }

    /// 单文件加载：收集全部真实动画轨道（排除空壳默认轨道），按关键词做语义映射
    private func loadSingleFile(_ url: URL) async {
        let entity: Entity
        do {
            entity = try await Entity(contentsOf: url)
        } catch {
            status = "LOAD_ERROR: \(error.localizedDescription)"
            return
        }
        var byName: [String: [AnimationResource]] = [:]
        var seen = Set<ObjectIdentifier>()
        func collect(_ e: Entity) {
            for a in e.availableAnimations {
                guard seen.insert(ObjectIdentifier(a)).inserted else { continue }   // 层级聚合会产生重复引用
                let full = "\(a.name)"
                let short = full.split(separator: "/").last.map(String.init) ?? full
                // 排除空壳默认轨道（default subtree / global scene 等无实际数据）
                let low = short.lowercased()
                guard !low.contains("default"), !low.contains("global") else { continue }
                let key = short.replacingOccurrences(of: #"\[\d+\]$"#, with: "",
                                                     options: .regularExpression)
                byName[key, default: []].append(a)
            }
            for c in e.children { collect(c) }
        }
        collect(entity)

        #if DEBUG
        let allNames = byName.keys.sorted().joined(separator: ", ")
        print("[Cat3D] 模型自带动画（\(byName.count) 个）: \(allNames)")
        CatDebugLog.walk.log("模型自带动画（\(byName.count) 个）: \(allNames)")
        #endif
        guard !byName.isEmpty else {
            status = "NO_ANIM in Cat_Low_Poly.usdz"
            return
        }

        func pick(_ keywords: [String]) -> [AnimationResource] {
            for kw in keywords {
                if let set = byName.first(where: { $0.key.lowercased().contains(kw) })?.value,
                   !set.isEmpty { return set }
            }
            return []
        }
        let allFlat = byName.sorted { $0.key < $1.key }.flatMap { $0.value }
        var mapped = byName
        let idlePick = pick(["idle"])
        mapped["Idle"] = idlePick.isEmpty ? allFlat : idlePick
        let walkPick = pick(["walk"])
        mapped["Walk"] = walkPick.isEmpty ? mapped["Idle"]! : walkPick
        let sneakPick = pick(["sneak", "run", "prowl"])
        mapped["Sneak"] = sneakPick.isEmpty ? mapped["Walk"]! : sneakPick

        // 伴生 _Idle 文件：其绑定动画覆盖 Idle 语义（骨骼模型单文件只能绑一个动画源）
        if let idleURL = Bundle.main.url(forResource: "Cat_Low_Poly_Idle",
                                         withExtension: "usdz", subdirectory: "Cat3D"),
           let idleEntity = try? await Entity(contentsOf: idleURL) {
            var idleTracks: [AnimationResource] = []
            func collectReal(_ e: Entity) {
                for a in e.availableAnimations {
                    let short = "\(a.name)".split(separator: "/").last.map(String.init) ?? ""
                    let low = short.lowercased()
                    if !low.contains("default"), !low.contains("global") {
                        idleTracks.append(a)
                    }
                }
                for c in e.children { collectReal(c) }
            }
            collectReal(idleEntity)
            if !idleTracks.isEmpty {
                mapped["Idle"] = idleTracks
                #if DEBUG
                CatDebugLog.walk.log("Idle 轨道来自 Cat_Low_Poly_Idle.usdz：\(idleTracks.count) 条")
                #endif
            }
        }

        finishSetup(entity: entity, clips: mapped, statusNote: "single clips=\(byName.count)")
    }

    /// munchkin 三段库（旧资产回退）
    private func loadMunchkinClips() async {
        var loaded: [String: [AnimationResource]] = [:]
        var masterEntity: Entity?
        var entities: [String: Entity] = [:]
        for clip in Cat3DClip.allCases {
            guard let url = Bundle.main.url(forResource: "cat_\(clip.rawValue)",
                                            withExtension: "usdz", subdirectory: "Cat3D") else {
                status = "MISSING: cat_\(clip.rawValue).usdz"
                return
            }
            do {
                let entity = try await Entity(contentsOf: url)
                // 选中真实动画轨道：USD 导出忽略动作名，真实轨道名以 "/Anim[" 结尾，
                // 其余 "default subtree/global scene animation" 是空壳噪声必须排除
                var matched: [AnimationResource] = []
                func collect(_ e: Entity, _ filter: (String) -> Bool) {
                    for a in e.availableAnimations where filter("\(a.name)") {
                        matched.append(a)
                    }
                    for c in e.children { collect(c, filter) }
                }
                collect(entity) { $0.contains("/Anim[") }
                if matched.isEmpty {
                    collect(entity) { _ in true }
                }
                guard !matched.isEmpty else {
                    status = "NO_ANIM: \(clip.rawValue)"
                    return
                }
                loaded[clip.rawValue] = matched
                entities[clip.rawValue] = entity
                if clip == .idle { masterEntity = entity }
                #if DEBUG
                let names = matched.map { "\($0.name)" }.joined(separator: " | ")
                print("[Cat3D] \(clip.rawValue) tracks=\(matched.count): \(names)")
                CatDebugLog.walk.log("[Cat3D] \(clip.rawValue) tracks=\(matched.count): \(names)")
                #endif
            } catch {
                status = "LOAD_ERROR \(clip.rawValue): \(error.localizedDescription)"
                return
            }
        }
        guard let masterEntity else { status = "NO_MASTER"; return }
        finishSetup(entity: masterEntity, clips: loaded, statusNote: "munchkin clips=\(loaded.count)")
        // 每个 USDZ 的 morph target 集合不同，动画只能播放在自己的网格上。
        // 共用站姿校准，避免切换动作时比例/原点跳动；外层容器的位移和朝向保持不变。
        guard let container = master else { return }
        for (name, entity) in entities where name != Cat3DClip.idle.rawValue {
            entity.transform = masterEntity.transform
            entity.isEnabled = false
            container.addChild(entity)
        }
        clipHosts = entities
        // 四爪支撑窗逐帧顶点拟合，源速度1.36021251单位/s；不是猜测的屏幕移速。
        walkReferenceSpeed = 1.36021251 * masterEntity.scale.x
    }

    /// 单文件低模骨骼猫：visualBounds 会把骨架节点 spread 算进去（量出 2.26m 谎报），
    /// 该文件用固定缩放（按首次实测网格高 0.82m 标定），绕过 bounds
    static let manualScale: Float = 0.53

    /// 共用收尾：朝向修正 → 归一化 → 打印 → 容器+阴影
    private func finishSetup(entity masterEntity: Entity, clips loaded: [String: [AnimationResource]], statusNote: String, manualScale: Float? = nil) {
        // 朝向修正：模型烘焙前向与引擎 +Z 前向相反（倒着走），先转正再归一化
        masterEntity.orientation = simd_quatf(angle: Self.yawOffset, axis: [0, 1, 0]) * masterEntity.orientation
        if let ms = manualScale {
            masterEntity.scale = [ms, ms, ms]
            masterEntity.position = [0, 0, 0]
        } else {
            normalizeScale(of: masterEntity)
        }
        #if DEBUG
        CatDebugLog.walk.log("scale mode: \(manualScale != nil ? "manual \(manualScale!)" : "auto bounds")")
        dumpAnimations(masterEntity)
        #endif
        // 包一层容器：引擎每帧写容器的位移/航向（绕Y），
        // 避免覆盖模型根节点自身带的校正旋转（Blender 导出轴向），走路时猫翻背的问题
        let container = Entity()
        container.name = "cat_rt_model"
        container.addChild(masterEntity)
        // 接触阴影：径向渐变贴片贴地跟随，弥补模拟器上方向光阴影不落地的问题
        Task {
            if let shadow = try? await Self.makeContactShadow() {
                shadow.position = [0, 0.0005, 0]
                container.addChild(shadow)
            }
        }
        clips = loaded
        master = container
        status = "OK \(statusNote)"
    }

    /// 接触阴影：128px 径向渐变（中心 #3A2618 30% → 边缘全透），贴地平面薄片跟随猫
    private static func makeContactShadow() async throws -> ModelEntity {
        // 显式灰度 opacity 贴图：不能把颜色贴图的 alpha 当作不透明度纹理。
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let img = UIGraphicsImageRenderer(size: CGSize(width: 128, height: 128), format: format).image { ctx in
            UIColor.black.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 128, height: 128))
            let colors = [UIColor.white.cgColor, UIColor.black.cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: colors, locations: [0, 1]) {
                ctx.cgContext.drawRadialGradient(gradient,
                    startCenter: CGPoint(x: 64, y: 64), startRadius: 0,
                    endCenter: CGPoint(x: 64, y: 64), endRadius: 62, options: [])
            }
        }
        guard let cg = img.cgImage else { throw NSError(domain: "cat3d", code: 1) }
        let tex = try await TextureResource(image: cg, options: .init(semantic: .raw))
        var mat = UnlitMaterial(color: .init(red: 0.08, green: 0.05, blue: 0.03, alpha: 1))
        mat.blending = .transparent(opacity: .init(scale: 0.32, texture: .init(tex)))
        let shadow = ModelEntity(mesh: .generatePlane(width: 0.44, depth: 0.82), materials: [mat])
        shadow.name = "cat_contact_shadow"
        return shadow
    }

    /// 递归打印整个层级的动画轨道（Xcode 控制台 + 统一日志），排查"雕像"（没绑定/没循环）
    private func dumpAnimations(_ entity: Entity, depth: Int = 0) {
        let names = entity.availableAnimations.map { "\($0.name)" }
        let pad = String(repeating: "  ", count: depth)
        let msg = "[\(entity.name)] anims=\(entity.availableAnimations.count): \(names.joined(separator: ", "))"
        print("[Cat3DAnim] \(pad)\(msg)")
        #if DEBUG
        CatDebugLog.walk.log("\(pad)\(msg)")
        #endif
        for child in entity.children {
            dumpAnimations(child, depth: depth + 1)
        }
    }

    /// 归一化到目标站高，脚底落在 y=0、水平中心对齐实体原点（包围盒推算，动画位移不受影响）
    private func normalizeScale(of entity: Entity) {
        // visualBounds(recursive:) 包含 USD 骨架的占位 extent，导致猫缩小、脚被抬高。
        // 只累计真正可绘制的顶点；mesh.bounds 本身也可能是膨胀的动画包围盒。
        var minimum = SIMD3<Float>(repeating: .greatestFiniteMagnitude)
        var maximum = SIMD3<Float>(repeating: -.greatestFiniteMagnitude)
        var meshCount = 0
        func collect(_ node: Entity) {
            if let model = node.components[ModelComponent.self] {
                let contents = model.mesh.contents
                for meshModel in contents.models {
                    let instances = contents.instances.filter { $0.model == meshModel.id }
                    let transforms = instances.isEmpty ? [matrix_identity_float4x4] : instances.map(\.transform)
                    for part in meshModel.parts {
                        for point in part.positions {
                            for transform in transforms {
                                let local = transform * SIMD4<Float>(point, 1)
                                let world = node.convert(position: SIMD3(local.x, local.y, local.z), to: nil)
                                minimum = simd_min(minimum, world)
                                maximum = simd_max(maximum, world)
                            }
                        }
                    }
                }
                meshCount += 1
            }
            for child in node.children { collect(child) }
        }
        collect(entity)
        guard meshCount > 0 else { return }
        let bounds = BoundingBox(min: minimum, max: maximum)
        let h = bounds.extents.y
        guard h > 0.0001 else { return }
        let s = Self.targetHeight / h
        entity.scale = [s, s, s]
        let cx = (bounds.min.x + bounds.max.x) / 2
        let cz = (bounds.min.z + bounds.max.z) / 2
        entity.position = [-cx * s, -bounds.min.y * s, -cz * s]
        #if DEBUG
        print("[Cat3D] rawHeight=\(h) scale=\(s) min=\(bounds.min) max=\(bounds.max) pos=\(entity.position)")
        CatDebugLog.walk.log("rawHeight=\(h) scale=\(s) min=\(bounds.min) max=\(bounds.max)")
        #endif
    }
}

/// 引擎+行为状态机的唯一持有者（@StateObject 保证视图重建时不新建实例，
/// 否则点击手势拿到的新引擎没attach猫、每帧订阅还是旧引擎，点击必然失灵）
@MainActor
final class CatRig: ObservableObject {
    let engine: CatLocomotionEngine
    let behavior: CatBehaviorManager3D
    /// 点击落点标记锚点桥接（RealityView make 时填充）
    let stageRef = CatStageRef()

    init() {
        let e = CatLocomotionEngine()
        e.idleClipName = Cat3DClip.idle.rawValue
        // 房间内缓步前进；播放倍率由实际位移 / 原动作接触速度实时计算。
        e.baseWalkSpeed = 0.55
        self.engine = e
        self.behavior = CatBehaviorManager3D(engine: e)
        RoomNavigation.debugGridEnabled = false
    }
}

// MARK: - 实时 3D 房间视图（只负责 3D 层；上层 UI 由调用方叠加）

struct RealtimeCatRoomView: View {
    var isActive = true
    @StateObject private var library = Cat3DClipLibrary()
    @StateObject private var rig = CatRig()
    @State private var rigReady = false

    var body: some View {
        Group {
            if rigReady, library.isReady, let cat = library.master {
                CatStageView(overlay: { EmptyView() }, catEntity: cat,
                             locomotion: rig.engine, behavior: rig.behavior,
                             stageRef: rig.stageRef)
                    .activeStage(isActive)
            } else {
                // 加载中：只铺背景，不挡上层 UI
                Color.clear
            }
        }
        .task {
            guard !rigReady else { return }
            if !library.isReady { await library.load() }
            rig.engine.clips = library.clips
            rig.engine.clipHosts = library.clipHosts
            rig.engine.walkReferenceSpeed = library.walkReferenceSpeed
            if let motion = library.groundedMotion {
                rig.engine.baseWalkSpeed = motion.sourceStride * library.groundedSourceScale / motion.sourceCycleSeconds
                rig.engine.configureGroundedGait(motion,
                    sourceScale: library.groundedSourceScale,
                    sourceOffset: library.groundedSourceOffset)
            }
            rigReady = true
        }
    }
}
