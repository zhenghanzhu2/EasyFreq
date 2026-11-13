import SwiftUI

// MARK: - 家庭场景 + 自主猫行为引擎（对标 QQ宠物 Machine + Idle 调度）
// 素材为占位图：锚点坐标按生成图布局标定，换正式场景图后只需微调 RoomAnchors。

/// 房间锚点（单位坐标，x/y ∈ 0...1，相对于全屏场景图）
enum RoomAnchors {
    /// 地面活动区中心
    static let floorMid = CGPoint(x: 0.50, y: 0.66)
    /// 猫爬架前
    static let catTree = CGPoint(x: 0.26, y: 0.52)
    /// 猫屋门口
    static let catHouse = CGPoint(x: 0.86, y: 0.54)
    /// 猫爪板前
    static let scratch = CGPoint(x: 0.30, y: 0.76)
    /// 玩具
    static let toy = CGPoint(x: 0.52, y: 0.74)
    /// 猫砂盆
    static let litter = CGPoint(x: 0.72, y: 0.46)
    /// 食盆
    static let bowl = CGPoint(x: 0.44, y: 0.60)
    /// 地面随机点的活动范围
    static let floorRect = CGRect(x: 0.24, y: 0.48, width: 0.52, height: 0.32)
}

/// 猫的动作（v1 占位素材全部用坐姿态，靠气泡+移动区分行为）
enum CatAction: String {
    case idle, walk, sleep, scratch, play, litter, eat
}

/// 行为引擎：空闲调度 + 需求权重决策 + 走位 + 动作执行

// MARK: - 房间视图

/// 全屏家庭场景 + 自由活动的猫
struct PetRoomView: View {
    @ObservedObject private var store: PetStore
    @StateObject private var brain: CatBehaviorManager

    init(store: PetStore) {
        _store = ObservedObject(wrappedValue: store)
        _brain = StateObject(wrappedValue: CatBehaviorManager(store: store))
    }

    /// 猫的显示尺寸（走位时 smaller 更像在空间内活动）
    private let catSize: CGFloat = 150

    /// 动作 → 占位姿势图（正式素材到位后同名替换）
    /// 待机表情：眨眼/转耳 优先，其次按心情映射（得意/低落）
    private var idleImage: String {
        switch brain.face {
        case .blink: return "KittenHeroBlink"
        case .ear: return "KittenHeroEar"
        case .smug: return "KittenHeroSmug"
        case .sad: return "KittenHeroSad"
        default:
            if store.profile.mood >= 85 { return "KittenHeroSmug" }
            if store.profile.mood < 45 { return "KittenHeroSad" }
            return "KittenHero"
        }
    }

    private var catImage: String {
        switch brain.action {
        case .sleep: return "KittenSleep"
        case .play: return "KittenPlay"
        case .scratch: return "KittenScratch"
        case .eat: return "KittenEat"
        case .walk:
            return "KittenHero" // 走路由外层真实步态帧渲染，此处仅兜底
        default: return idleImage
        }
    }

    /// 各姿势的落地因子（趴睡/低头吃饭贴地更低）
    private var floorFactor: CGFloat {
        switch brain.action {
        case .sleep: return 0.16
        case .play, .eat: return 0.24
        case .scratch, .walk: return 0.30
        default: return 0.32
        }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                // 行为气泡
                if let bubble = brain.bubble {
                    Text(bubble)
                        .font(.bodyFont(13, weight: .medium))
                        .foregroundStyle(Palette.text)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.white.opacity(0.95), in: Capsule())
                        .overlay(Capsule().stroke(Palette.border, lineWidth: 1))
                        .position(
                            x: brain.pos.x * geo.size.width,
                            y: brain.pos.y * geo.size.height - catSize * 0.62
                        )
                        .transition(.opacity)
                }

                // 猫（占位素材：坐姿；移动时上下小弹跳模拟步伐）
                Group {
                    if brain.action == .walk {
                        bundleArtwork("wc_\(brain.facingRight ? "R" : "L")_\(String(format: "%02d", brain.walkFrame))")
                            .resizable()
                            .scaledToFit()
                            .frame(width: catSize)
                            .id("walk\(brain.walkFrame)") // 硬切
                    } else {
                        bundleArtwork(catImage)
                            .resizable()
                            .scaledToFit()
                            .frame(width: catSize)
                    }
                }
                .frame(width: catSize, height: catSize)
                    .id(catImage) // 换姿势时干净切换
                    /* 不做镜像：左朝向使用专用帧集 */
                    .rotationEffect(.degrees(brain.action == .walk ? (brain.walkFrame % 2 == 0 ? 2.0 : -2.0) : 0))
                    .offset(y: brain.action == .walk && brain.walkFrame % 2 == 1 ? -2.5 : 0)
                // 逐帧动画必须硬切：不加动画修饰器，避免帧间交叉淡化
                    .shadow(color: .black.opacity(0.22), radius: 10, y: 5)
                    .position(
                        x: brain.pos.x * geo.size.width,
                        y: brain.pos.y * geo.size.height - catSize * floorFactor
                    )
                    .onTapGesture {
                        brain.userTapped(at: brain.pos, onCat: true)
                    }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .onTapGesture { loc in
                brain.userTapped(at: CGPoint(x: loc.x / geo.size.width, y: loc.y / geo.size.height), onCat: false)
            }
            .onAppear {
                if brain.pos.y > 1 {
                    brain.start()
                }
            }
        }
    }
}

// MARK: - 木偶猫 v2（沿腹线切割部件，manifest 驱动，无接缝）

struct PuppetPartM: Codable {
    let img: String
    let x, y, w, h, px, py: Int
}

private func loadPuppetManifest() -> [String: [String: PuppetPartM]] {
    guard let url = Bundle.main.url(forResource: "puppet", withExtension: "json"),
          let data = try? Data(contentsOf: url),
          let decoded = try? JSONDecoder().decode([String: [String: PuppetPartM]].self, from: data) else {
        return [:]
    }
    return decoded
}

/// 走路木偶：前后腿块对角摆动 + 身体起伏 + 头稳定 + 尾巴摆
struct CatPuppetView: View {
    let facingRight: Bool
    let phase: Double
    let blink: Bool

    private static let manifest = loadPuppetManifest()
    private let drawOrder = ["rearLeg", "frontLeg", "tail", "torso", "head"]

    var body: some View {
        let φ = phase
        let angles: [String: Double] = [
            "rearLeg": sin(φ) * 20,
            "frontLeg": sin(φ + .pi) * 20,
            "tail": sin(φ + .pi / 2) * 9,
            "head": blink ? 0 : -sin(φ) * 1.5,
        ]
        let bob = -3.0 * (0.5 - 0.5 * cos(2 * φ))
        let pitch = sin(φ) * 1.2
        let headBob = 2.0 * (0.5 - 0.5 * cos(2 * φ + 0.6))
        let set = CatPuppetView.manifest[facingRight ? "R" : "L"] ?? [:]

        ZStack(alignment: .topLeading) {
            ForEach(drawOrder, id: \.self) { key in
                if let m = set[key == "head" && blink ? "headblink" : key] {
                    bundleArtwork(m.img.replacingOccurrences(of: ".png", with: ""))
                        .resizable()
                        .frame(width: CGFloat(m.w), height: CGFloat(m.h))
                        .rotationEffect(.degrees(angles[key] ?? 0),
                                        anchor: UnitPoint(x: Double(m.px) / Double(m.w), y: Double(m.py) / Double(m.h)))
                        .offset(x: CGFloat(m.x), y: CGFloat(m.y) + (key == "head" ? headBob : 0))
                        .frame(width: 1024, height: 1024, alignment: .topLeading)
                }
            }
        }
        .frame(width: 1024, height: 1024)
        .rotationEffect(.degrees(pitch))
        .offset(y: bob)
        .scaleEffect(150 / 1024)
        .frame(width: 150, height: 150)
    }
}
