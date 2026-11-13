import SwiftUI

// MARK: - 家庭场景 + 自主猫行为引擎
// 现用 2D 猫的地面区与透明素材标定见 CatFloorGeometry / CatSpriteRegistration。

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

/// 猫的动作
enum CatAction: String {
    case idle, walk, sleep, scratch, play, litter, eat
}

/// 行为引擎：空闲调度 + 需求权重决策 + 走位 + 动作执行

// MARK: - 2D 地面投影与素材落脚标定

/// 坐标代表脚底的地面点，不是 PNG 的中心。区域取房间前景空地，避开家具。
enum CatFloorGeometry {
    static func constrained(_ point: CGPoint) -> CGPoint {
        let y = min(0.80, max(0.53, point.y))
        let depth = (y - 0.53) / 0.27
        let halfWidth = 0.10 + 0.15 * depth
        return CGPoint(x: min(0.5 + halfWidth, max(0.5 - halfWidth, point.x)), y: y)
    }

    static func catWidth(at point: CGPoint, in viewport: CGSize) -> CGFloat {
        let depth = min(1, max(0, (point.y - 0.50) / 0.32))
        let viewportScale = min(1.3, max(0.4, min(viewport.width / 402, viewport.height / 790)))
        return 140 * viewportScale * (0.76 + 0.36 * depth)
    }
}

/// 当前 1024px 透明素材的 alpha > 160 实体边界，排除透明毛边和孤立弱像素。
/// 换素材时需重新标定；走路帧统一落脚，不再依赖猜测的 floorFactor。
private struct CatSpriteRegistration {
    let bounds: CGRect
    let contacts: [CGPoint]
    var anchor: CGPoint { CGPoint(x: bounds.midX, y: bounds.maxY) }

    static let assets: [String: CatSpriteRegistration] = [
        "KittenEat": .init(bounds: CGRect(x: 49, y: 19, width: 961, height: 939), contacts: []),
        "KittenHero": .init(bounds: CGRect(x: 206, y: 16, width: 608, height: 991), contacts: [CGPoint(x: 610, y: 904), CGPoint(x: 700, y: 894)]),
        "KittenHeroBlink": .init(bounds: CGRect(x: 251, y: 0, width: 612, height: 971), contacts: [CGPoint(x: 665, y: 865), CGPoint(x: 750, y: 854)]),
        "KittenHeroEar": .init(bounds: CGRect(x: 260, y: 0, width: 622, height: 970), contacts: [CGPoint(x: 675, y: 864), CGPoint(x: 765, y: 853)]),
        "KittenHeroSad": .init(bounds: CGRect(x: 220, y: 7, width: 662, height: 969), contacts: []),
        "KittenHeroSmug": .init(bounds: CGRect(x: 28, y: 0, width: 818, height: 974), contacts: []),
        "KittenPlay": .init(bounds: CGRect(x: 8, y: 92, width: 999, height: 816), contacts: []),
        "KittenScratch": .init(bounds: CGRect(x: 48, y: 9, width: 938, height: 1006), contacts: []),
        "KittenSleep": .init(bounds: CGRect(x: 15, y: 99, width: 1004, height: 898), contacts: []),
        "wc_L_00": .init(bounds: CGRect(x: 45, y: 152, width: 974, height: 624), contacts: [CGPoint(x: 133.5, y: 767), CGPoint(x: 493.5, y: 776), CGPoint(x: 700.5, y: 760), CGPoint(x: 920.0, y: 748)]),
        "wc_L_01": .init(bounds: CGRect(x: 60, y: 207, width: 955, height: 551), contacts: [CGPoint(x: 177.0, y: 747), CGPoint(x: 485.5, y: 758), CGPoint(x: 694.0, y: 743)]),
        "wc_L_02": .init(bounds: CGRect(x: 63, y: 194, width: 935, height: 608), contacts: [CGPoint(x: 110.5, y: 783), CGPoint(x: 449.0, y: 802), CGPoint(x: 640.5, y: 783), CGPoint(x: 897.5, y: 781)]),
        "wc_L_03": .init(bounds: CGRect(x: 46, y: 165, width: 972, height: 592), contacts: [CGPoint(x: 168.5, y: 749), CGPoint(x: 487.0, y: 757), CGPoint(x: 676.5, y: 729), CGPoint(x: 933.0, y: 744)]),
        "wc_L_04": .init(bounds: CGRect(x: 56, y: 241, width: 941, height: 574), contacts: [CGPoint(x: 190.0, y: 815), CGPoint(x: 509.5, y: 815), CGPoint(x: 866.5, y: 815)]),
        "wc_L_05": .init(bounds: CGRect(x: 50, y: 134, width: 969, height: 646), contacts: [CGPoint(x: 185.5, y: 760), CGPoint(x: 448.5, y: 780), CGPoint(x: 923.5, y: 753)]),
        "wc_L_06": .init(bounds: CGRect(x: 63, y: 164, width: 945, height: 596), contacts: [CGPoint(x: 202.5, y: 759), CGPoint(x: 483.0, y: 760), CGPoint(x: 881.5, y: 746)]),
        "wc_L_07": .init(bounds: CGRect(x: 43, y: 200, width: 974, height: 573), contacts: [CGPoint(x: 187.0, y: 773), CGPoint(x: 494.5, y: 766), CGPoint(x: 904.0, y: 756)]),
        "wc_L_08": .init(bounds: CGRect(x: 61, y: 199, width: 946, height: 587), contacts: [CGPoint(x: 214.0, y: 784), CGPoint(x: 447.5, y: 786), CGPoint(x: 872.5, y: 779)]),
        "wc_L_09": .init(bounds: CGRect(x: 40, y: 170, width: 978, height: 626), contacts: [CGPoint(x: 138.0, y: 772), CGPoint(x: 373.5, y: 796), CGPoint(x: 637.5, y: 777), CGPoint(x: 921.5, y: 764)]),
        "wc_R_00": .init(bounds: CGRect(x: 12, y: 242, width: 972, height: 601), contacts: [CGPoint(x: 570.0, y: 843), CGPoint(x: 929.0, y: 836)]),
        "wc_R_01": .init(bounds: CGRect(x: 13, y: 170, width: 983, height: 632), contacts: [CGPoint(x: 403.0, y: 772), CGPoint(x: 592.5, y: 802), CGPoint(x: 903.5, y: 802)]),
        "wc_R_02": .init(bounds: CGRect(x: 20, y: 256, width: 955, height: 601), contacts: [CGPoint(x: 563.5, y: 857), CGPoint(x: 913.0, y: 857)]),
        "wc_R_03": .init(bounds: CGRect(x: 39, y: 170, width: 951, height: 657), contacts: [CGPoint(x: 570.0, y: 824), CGPoint(x: 889.5, y: 827)]),
        "wc_R_04": .init(bounds: CGRect(x: 13, y: 204, width: 983, height: 579), contacts: [CGPoint(x: 620.5, y: 783), CGPoint(x: 897.5, y: 773)]),
        "wc_R_05": .init(bounds: CGRect(x: 8, y: 161, width: 968, height: 607), contacts: [CGPoint(x: 240.5, y: 741), CGPoint(x: 603.5, y: 768), CGPoint(x: 903.5, y: 763)]),
        "wc_R_06": .init(bounds: CGRect(x: 15, y: 267, width: 965, height: 573), contacts: [CGPoint(x: 583.5, y: 840), CGPoint(x: 912.5, y: 836)]),
        "wc_R_07": .init(bounds: CGRect(x: 8, y: 223, width: 973, height: 575), contacts: [CGPoint(x: 329.5, y: 761), CGPoint(x: 647.0, y: 798), CGPoint(x: 899.5, y: 773)]),
        "wc_R_08": .init(bounds: CGRect(x: 9, y: 197, width: 968, height: 610), contacts: [CGPoint(x: 175.5, y: 771), CGPoint(x: 343.5, y: 769), CGPoint(x: 645.5, y: 807), CGPoint(x: 897.0, y: 782)]),
        "wc_R_09": .init(bounds: CGRect(x: 9, y: 162, width: 966, height: 628), contacts: [CGPoint(x: 346.5, y: 765), CGPoint(x: 664.5, y: 790), CGPoint(x: 886.0, y: 778)]),
    ]
}

// MARK: - 房间视图

struct PetRoomView: View {
    @ObservedObject private var store: PetStore
    @StateObject private var brain: CatBehaviorManager
    @Environment(\.scenePhase) private var scenePhase

    init(store: PetStore) {
        _store = ObservedObject(wrappedValue: store)
        _brain = StateObject(wrappedValue: CatBehaviorManager(store: store))
    }

    private var catImage: String {
        switch brain.action {
        case .walk:
            return "wc_\(brain.facingRight ? "R" : "L")_\(String(format: "%02d", brain.walkFrame))"
        case .sleep: return "KittenSleep"
        case .play: return "KittenPlay"
        case .scratch: return "KittenScratch"
        case .eat: return "KittenEat"
        default:
            switch brain.face {
            case .blink: return "KittenHeroBlink"
            case .ear: return "KittenHeroEar"
            default: return "KittenHero"
            }
        }
    }

    /// 坐姿和走姿的素材构图不同：按身体可见尺寸标定，避免停下时突然变大。
    private func spriteWidth(reference: CGFloat, registration: CatSpriteRegistration) -> CGFloat {
        switch brain.action {
        case .walk: return reference
        case .sleep: return reference * 0.75 * 1024 / registration.bounds.width
        case .play: return reference * 0.90 * 1024 / registration.bounds.width
        case .scratch: return reference * 0.85 * 1024 / registration.bounds.height
        case .eat: return reference * 0.80 * 1024 / registration.bounds.width
        default: return reference * 0.66 * 1024 / registration.bounds.height
        }
    }

    var body: some View {
        GeometryReader { geo in
            let ground = CGPoint(x: brain.pos.x * geo.size.width, y: brain.pos.y * geo.size.height)
            let reference = CatFloorGeometry.catWidth(at: brain.pos, in: geo.size)
            let registration = CatSpriteRegistration.assets[catImage]!
            let width = spriteWidth(reference: reference, registration: registration)
            let pixelScale = width / 1024
            let anchor = registration.anchor
            let shadowWidth = brain.action == .walk ? reference * 0.70 : reference * 0.43

            ZStack(alignment: .topLeading) {
                // 窗光来自左上：投影向右下延伸，接触阴影始终贴着脚底地面。
                // 阴影单独画在地面，不给猫的轮廓套模糊光晕。
                ZStack {
                    Ellipse()
                        .fill(Color(red: 0.25, green: 0.18, blue: 0.10).opacity(0.19))
                        .frame(width: shadowWidth * 1.12, height: reference * 0.15)
                        .blur(radius: reference * 0.035)
                        .offset(x: reference * 0.08, y: reference * 0.025)
                    Ellipse()
                        .fill(Color(red: 0.20, green: 0.14, blue: 0.08).opacity(0.24))
                        .frame(width: shadowWidth, height: reference * 0.065)
                        .blur(radius: reference * 0.016)
                        .offset(y: -reference * (brain.action == .idle ? 0.07 : 0.01))
                }
                .position(ground)
                .allowsHitTesting(false)

                // 只给本帧接近地面的脚爪加紧贴的小阴影，不在抬起的脚下画黑点。
                ForEach(Array(registration.contacts.enumerated()), id: \.offset) { _, foot in
                    Ellipse()
                        .fill(Color(red: 0.18, green: 0.12, blue: 0.07).opacity(0.30))
                        .frame(width: width * 0.075, height: width * 0.025)
                        .blur(radius: width * 0.009)
                        .position(x: ground.x + (foot.x - anchor.x) * pixelScale,
                                  y: ground.y + (foot.y - anchor.y) * pixelScale)
                        .allowsHitTesting(false)
                }

                bundleArtwork(catImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: width, height: width)
                    .saturation(0.88)
                    .brightness(-0.025)
                    .position(x: ground.x + (512 - anchor.x) * pixelScale,
                              y: ground.y + (512 - anchor.y) * pixelScale)
                    // 帧自身已有步态起伏；不再整张旋转、弹跳或对帧做交叉淡化。
                    .onTapGesture { brain.userTapped(at: brain.pos, onCat: true) }

                if let bubble = brain.bubble {
                    Text(bubble)
                        .font(.bodyFont(13, weight: .medium))
                        .foregroundStyle(Palette.text)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.white.opacity(0.95), in: Capsule())
                        .overlay(Capsule().stroke(Palette.border, lineWidth: 1))
                        .position(x: ground.x, y: ground.y - registration.bounds.height * pixelScale - 22)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .onTapGesture { loc in
                brain.userTapped(at: CGPoint(x: loc.x / geo.size.width, y: loc.y / geo.size.height), onCat: false)
            }
            .onAppear {
                brain.updateViewport(size: geo.size)
                brain.start()
            }
            .onChange(of: geo.size) { _, size in brain.updateViewport(size: size) }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { brain.start() } else { brain.stop() }
            }
            .onDisappear { brain.stop() }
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
