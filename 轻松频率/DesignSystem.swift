import SwiftUI
import CoreText

// MARK: - 设计系统（暖燕麦纸、奶油白、暖陶橘与蜂蜜杏）
// 白天：暖燕麦底 + 实心奶油白棉纸卡 + 暖陶橘呼吸感 + 蜂蜜杏情绪点缀
// 夜间：深胡桃暖黑 + 暖黑卡面 + 柔光橘 + 柔光杏

enum Palette {
    // 基底与卡面
    static let background = adaptive(
        light: Color(red: 0.965, green: 0.945, blue: 0.914), // #F6F1E9 暖燕麦纸
        dark: Color(red: 0.094, green: 0.078, blue: 0.071)   // #181412 深胡桃暖黑
    )
    static let surface = adaptive(
        light: Color(red: 1.000, green: 0.992, blue: 0.984), // #FFFDFB 热牛奶奶油白
        dark: Color(red: 0.165, green: 0.133, blue: 0.118)   // #2A221E 胡桃暖黑卡面
    )
    static let surfaceLight = adaptive(
        light: Color(red: 0.980, green: 0.969, blue: 0.941), // #FAF7F0 浅奶油（卡内次级容器）
        dark: Color(red: 0.125, green: 0.102, blue: 0.090)   // #201A17 次级深色卡面
    )
    static let text = adaptive(
        light: Color(red: 0.216, green: 0.169, blue: 0.129), // #372B21 深烘焙可可棕黑
        dark: Color(red: 0.961, green: 0.925, blue: 0.898)   // #F5ECE5 暖象牙白
    )
    static let muted = adaptive(
        light: Color(red: 0.498, green: 0.427, blue: 0.365), // #806D5D 暖灰褐
        dark: Color(red: 0.667, green: 0.588, blue: 0.529)   // #AB9687 柔和雾灰褐
    )

    // 主色与点缀色（保留API名称，彻底替换掉绿色）
    static let sage = adaptive(
        light: Color(red: 0.800, green: 0.427, blue: 0.275), // #CC6D46 暖陶橘（主强调）
        dark: Color(red: 0.920, green: 0.570, blue: 0.420)   // #EB926B 柔光橘
    )
    static let paperButtonFill = adaptive(light: Color(red: 0.66, green: 0.33, blue: 0.20), dark: sage)
    static let paperButtonInk = adaptive(light: .white, dark: Color(red: 0.15, green: 0.12, blue: 0.10))
    static let peach = adaptive(
        light: Color(red: 0.910, green: 0.651, blue: 0.392), // #E8A664 蜂蜜杏（情绪点缀）
        dark: Color(red: 0.933, green: 0.730, blue: 0.482)   // #EEBA7B 柔光杏
    )

    // 兼容旧调用点（辅助页面用，统一暖色系统）
    static let blue = sage
    static let sky = sage
    static let yellow = peach
    static let orange = sage
    static let green = sage
    static let pink = peach
    static let purple = adaptive(
        light: Color(red: 0.580, green: 0.440, blue: 0.340),
        dark: Color(red: 0.750, green: 0.610, blue: 0.470)
    )
    static let sleepSurface = adaptive(
        light: Color(red: 0.800, green: 0.427, blue: 0.275),
        dark: Color(red: 0.340, green: 0.200, blue: 0.150)
    )
    static let relaxSurface = adaptive(
        light: Color(red: 0.910, green: 0.651, blue: 0.392),
        dark: Color(red: 0.420, green: 0.310, blue: 0.200)
    )

    // 暖调手账与故事场景次要色系（保持橘子房间整体暖燕麦与陶橘基调）
    static let kraftSoft = adaptive(
        light: Color(red: 0.969, green: 0.925, blue: 0.867), // #F7ECDD 浅牛皮纸
        dark: Color(red: 0.215, green: 0.160, blue: 0.132)
    )
    static let kraftWashTop = adaptive(
        light: Color(red: 0.984, green: 0.949, blue: 0.902), // #FBF2E6 票根副券渐变上
        dark: Color(red: 0.208, green: 0.161, blue: 0.133)
    )
    static let kraftWashBottom = adaptive(
        light: Color(red: 0.957, green: 0.890, blue: 0.808), // #F4E3CE 票根副券渐变下
        dark: Color(red: 0.173, green: 0.129, blue: 0.106)
    )
    static let apricotLight = adaptive(
        light: Color(red: 0.945, green: 0.745, blue: 0.525), // #F1BE86 柔杏橙
        dark: Color(red: 0.867, green: 0.639, blue: 0.416)
    )
    static let oliveLeaf = adaptive(
        light: Color(red: 0.384, green: 0.451, blue: 0.329), // #627354 橄榄叶绿
        dark: Color(red: 0.588, green: 0.686, blue: 0.518)
    )
    static let twilightPlum = adaptive(
        light: Color(red: 0.478, green: 0.361, blue: 0.431), // #7A5C6E 暮色梅紫
        dark: Color(red: 0.722, green: 0.588, blue: 0.671)
    )
    static let calmSage = adaptive(
        light: Color(red: 0.306, green: 0.420, blue: 0.369), // #4E6B5E 沉静苔青
        dark: Color(red: 0.529, green: 0.675, blue: 0.608)
    )
    static let mistSlate = adaptive(
        light: Color(red: 0.329, green: 0.400, blue: 0.482), // #54667B 雾蓝灰
        dark: Color(red: 0.561, green: 0.647, blue: 0.745)
    )
    static let honeyWarm = adaptive(
        light: Color(red: 0.780, green: 0.541, blue: 0.243), // #C78A3E 暖蜂蜜amber
        dark: Color(red: 0.898, green: 0.706, blue: 0.459)
    )

    // 细描边与自适应柔阴影（彻底告别白天模式脏黑阴影）
    static let border = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.96, green: 0.93, blue: 0.90, alpha: 0.11)
            : UIColor(red: 0.216, green: 0.169, blue: 0.129, alpha: 0.10)
    })
    static let cardShadow = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor.black.withAlphaComponent(0.35)
            : UIColor(red: 0.216, green: 0.169, blue: 0.129, alpha: 0.065)
    })
    static let floatingShadow = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor.black.withAlphaComponent(0.42)
            : UIColor(red: 0.216, green: 0.169, blue: 0.129, alpha: 0.11)
    })

    private static func adaptive(light: Color, dark: Color) -> Color {
        Color(uiColor: UIColor { traits in
            UIColor(traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

extension Font {
    /// 标题字体：真实中文衬线（Noto Serif SC 思源宋体），匹配网页端 Baskerville + Songti SC 质感
    static func display(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        let psName: String
        let wghtVal: CGFloat
        switch weight {
        case .bold, .heavy, .black:
            psName = "NotoSerifSC-Bold"; wghtVal = 700
        case .semibold:
            psName = "NotoSerifSC-SemiBold"; wghtVal = 600
        case .medium:
            psName = "NotoSerifSC-Medium"; wghtVal = 500
        case .light, .thin, .ultraLight:
            psName = "NotoSerifSC-Light"; wghtVal = 300
        default:
            psName = "NotoSerifSC-Regular"; wghtVal = 400
        }
        if let named = UIFont(name: psName, size: size) {
            return Font(named)
        }
        let desc = UIFontDescriptor(fontAttributes: [
            .family: "Noto Serif SC",
            kCTFontVariationAttribute as UIFontDescriptor.AttributeName: [
                NSNumber(value: 0x77676874): wghtVal
            ]
        ])
        let ctFont = CTFontCreateWithFontDescriptor(desc, size, nil)
        let ctFamily = CTFontCopyFamilyName(ctFont) as String
        if ctFamily.contains("Noto Serif") {
            return Font(ctFont)
        }
        return .system(size: size, weight: weight, design: .serif)
    }

    /// 正文与数字UI字体：圆体 SF Pro Rounded + 清晰字形间距
    static func bodyFont(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

struct PaperSheetHeader<Trailing: View>: View {
    let title: String
    let close: () -> Void
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        ZStack {
            Text(title)
                .font(.display(18.5, weight: .semibold))
                .foregroundStyle(Palette.text)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button(action: close) {
                    Text("关闭")
                        .font(.bodyFont(13))
                        .foregroundStyle(Palette.muted)
                        .frame(minWidth: 48, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                Spacer()
                trailing()
                    .frame(minWidth: 48, minHeight: 44, alignment: .trailing)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 7)
        .padding(.bottom, 2)
    }
}

// MARK: - 统一棉纸卡片样式（亮暗自适应阴影 + 干净边界）

struct PaperCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var cornerRadius: CGFloat = 22
    var shadowRadius: CGFloat = 12

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let strokeGradient = LinearGradient(
            colors: [
                Color.white.opacity(colorScheme == .dark ? 0.14 : 0.70),
                Palette.border
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        content
            .background(Palette.surface, in: shape)
            .overlay(shape.stroke(strokeGradient, lineWidth: 0.85))
            .shadow(color: Palette.cardShadow.opacity(0.65), radius: 2, y: 1)
            .shadow(color: Palette.cardShadow, radius: shadowRadius, y: 4)
    }
}

extension View {
    func paperCard(cornerRadius: CGFloat = 22, shadowRadius: CGFloat = 12) -> some View {
        modifier(PaperCardModifier(cornerRadius: cornerRadius, shadowRadius: shadowRadius))
    }
}

// MARK: - 品牌标识

struct BrandView: View {
    var body: some View {
        HStack(spacing: 10) {
            Image("BrandLogo")
                .resizable()
                .aspectRatio(1, contentMode: .fit)
                .frame(width: 32, height: 32)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text("轻松频率")
                .font(.bodyFont(17, weight: .semibold))
                .tracking(2)
        }
        .foregroundStyle(Palette.text)
    }
}

private struct BrandMark: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 32, sy = rect.height / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy) }
        var path = Path()
        path.move(to: p(2, 12))
        path.addLine(to: p(6, 12))
        path.addLine(to: p(9, 5))
        path.addLine(to: p(14, 20))
        path.addLine(to: p(19, 2))
        path.addLine(to: p(24, 12))
        path.addLine(to: p(30, 12))
        return path
    }
}

struct CompanionStatus: View {
    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(Palette.sage)
                .frame(width: 6, height: 6)
                .shadow(color: Palette.sage, radius: 6)
            Text("小频在这里")
                .font(.bodyFont(12))
                .tracking(1)
        }
        .foregroundStyle(Palette.text.opacity(0.72))
    }
}

// MARK: - 通用组件

struct GreetingLabel: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.bodyFont(13, weight: .medium))
            .tracking(1.6)
            .foregroundStyle(Palette.sage)
    }
}

// 大标题：font-size: clamp(29px, 8vw, 35px); line-height: 1.38
struct BossDisplayTitle: ViewModifier {
    private var screenWidth: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.screen }
            .first?.bounds.width ?? 390
    }

    func body(content: Content) -> some View {
        let size = min(35, max(29, screenWidth * 0.08))
        content
            .font(.display(size))
            .lineSpacing(size * 0.38)
    }
}

extension View {
    func bossDisplayTitle() -> some View { modifier(BossDisplayTitle()) }
}

struct PageHeaderBar: View {
    let title: String
    let onBack: () -> Void
    var trailing: (() -> AnyView)?

    var body: some View {
        HStack {
            IconCircleButton(icon: "chevron.left", action: onBack)
                .accessibilityLabel("返回")
            Spacer()
            Text(title)
                .font(.bodyFont(14, weight: .medium))
                .tracking(1)
                .foregroundStyle(Palette.text)
            Spacer()
            if let trailing {
                trailing()
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
        }
        .frame(minHeight: 48)
    }
}

struct IconCircleButton: View {
    let icon: String
    var active: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(active ? Palette.peach : Palette.text)
                .frame(width: 44, height: 44)
                .background(Palette.surface, in: Circle())
                .overlay(Circle().stroke(Palette.border, lineWidth: 1))
                .shadow(color: Palette.cardShadow, radius: 6, y: 2)
        }
        .buttonStyle(.plain)
    }
}

struct PrimaryPillButton: View {
    let title: String
    var systemImage: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 15, weight: .semibold))
                }
                Text(title)
                    .font(.bodyFont(15, weight: .semibold))
                Image(systemName: "arrow.right")
                    .font(.system(size: 14, weight: .medium))
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 52)
            .padding(.horizontal, 18)
            .foregroundStyle(Palette.background)
            .background(Palette.sage, in: Capsule())
            .overlay(Capsule().stroke(Palette.sage, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

struct SecondaryPillButton: View {
    let title: String
    var systemImage: String? = nil
    var checked: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 15))
                }
                Text(title)
                    .font(.bodyFont(14))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: checked ? "checkmark" : "chevron.right")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(checked ? Palette.sage : Palette.muted)
            }
            .foregroundStyle(Palette.text)
            .frame(minHeight: 52)
            .padding(.horizontal, 18)
            .background(Palette.surface, in: Capsule())
            .overlay(Capsule().stroke(Palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

struct TextLinkButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Text(title)
                    .font(.bodyFont(13))
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(Palette.text.opacity(0.72))
            .frame(minHeight: 44)
            .padding(.horizontal, 12)
        }
        .buttonStyle(.plain)
    }
}

struct FilterChip: View {
    let title: String
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.bodyFont(13, weight: active ? .medium : .regular))
                .foregroundStyle(active ? Palette.background : Palette.text.opacity(0.75))
                .frame(minWidth: 52, minHeight: 36)
                .padding(.horizontal, 14)
                .background(active ? Palette.sage : Palette.surface, in: Capsule())
                .overlay(Capsule().stroke(active ? Palette.sage : Palette.border, lineWidth: 1))
                .shadow(color: active ? Palette.sage.opacity(0.22) : Palette.cardShadow, radius: 5, y: 2)
        }
        .buttonStyle(.plain)
    }
}

struct OptionChip: View {
    let title: String
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if active {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                }
                Text(title)
                    .font(.bodyFont(12))
            }
            .foregroundStyle(active ? Palette.sage : Palette.text.opacity(0.72))
            .frame(minHeight: 46)
            .frame(maxWidth: .infinity)
            .background(active ? Palette.sage.opacity(0.10) : Palette.surface, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(active ? Palette.sage : Palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// 不规则“光晕/核心”轮廓
struct BlobOutline: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width, h = rect.height
        let cx = rect.midX, cy = rect.midY
        let rx = w / 2 * 1.02, ry = h / 2 * 0.985
        path.move(to: CGPoint(x: cx, y: cy - ry))
        path.addCurve(to: CGPoint(x: cx + rx, y: cy),
                      control1: CGPoint(x: cx + rx * 0.42, y: cy - ry),
                      control2: CGPoint(x: cx + rx, y: cy - ry * 0.44))
        path.addCurve(to: CGPoint(x: cx, y: cy + ry),
                      control1: CGPoint(x: cx + rx, y: cy + ry * 0.46),
                      control2: CGPoint(x: cx + rx * 0.40, y: cy + ry))
        path.addCurve(to: CGPoint(x: cx - rx, y: cy),
                      control1: CGPoint(x: cx - rx * 0.44, y: cy + ry),
                      control2: CGPoint(x: cx - rx, y: cy + ry * 0.42))
        path.addCurve(to: CGPoint(x: cx, y: cy - ry),
                      control1: CGPoint(x: cx - rx, y: cy - ry * 0.46),
                      control2: CGPoint(x: cx - rx * 0.40, y: cy - ry))
        path.closeSubpath()
        return path
    }
}

// MARK: - 弹层容器

struct ModalSheet<Content: View>: View {
    let title: String
    let onClose: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
            VStack {
                Spacer()
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(title)
                            .font(.display(23))
                            .foregroundStyle(Palette.text)
                        Spacer()
                        IconCircleButton(icon: "xmark", action: onClose)
                            .accessibilityLabel("关闭")
                    }
                    content
                }
                .padding(22)
                .background(Palette.background, in: RoundedRectangle(cornerRadius: 28))
                .overlay(RoundedRectangle(cornerRadius: 28).stroke(Palette.border, lineWidth: 1))
                .shadow(color: Palette.floatingShadow, radius: 32, y: 14)
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
        }
    }
}

// MARK: - 兼容组件（供 Session / 设置页使用）

func placeholderState(icon: String, title: String, message: String) -> some View {
    VStack(spacing: 13) {
        Image(systemName: icon)
            .font(.system(size: 31))
            .foregroundStyle(Palette.sage)
        Text(title)
            .font(.bodyFont(18, weight: .semibold))
            .foregroundStyle(Palette.text)
        Text(message)
            .font(.bodyFont(13))
            .foregroundStyle(Palette.muted)
            .multilineTextAlignment(.center)
            .lineSpacing(3)
    }
    .frame(maxWidth: .infinity)
    .padding(.horizontal, 24)
    .padding(.vertical, 38)
    .paperCard(cornerRadius: 22)
}

struct TrackArtwork: View {
    @Environment(\.colorScheme) private var colorScheme
    let track: SoundTrack
    let size: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
        Group {
            if let snapshot = BossSceneSnapshotCache.image(for: track.bossScene, colorScheme: colorScheme) {
                Image(uiImage: snapshot)
                    .resizable()
                    .scaledToFill()
            } else {
                BossSceneArt(scene: track.bossScene, active: false, painterly: true)
            }
        }
        .clipShape(shape)
        .contentShape(shape)
        .overlay(
            shape.stroke(Color.white.opacity(colorScheme == .dark ? 0.14 : 0.32), lineWidth: 0.75)
        )
        .overlay(
            shape.stroke(Palette.text.opacity(0.10), lineWidth: 0.8)
        )
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

func trackColor(_ track: SoundTrack) -> Color {
    switch track.category {
    case "01 睡眠": Palette.peach
    case "02 专注": Palette.sage
    case "04 雨声": Palette.sage // 原为green，统一为sage(暖陶橘)
    default: Palette.purple
    }
}

/// 细轨道滑杆（音量/进度）
struct QuietSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let tint: Color
    let label: String
    let valueText: String
    let step: Double

    var body: some View {
        GeometryReader { proxy in
            let usableWidth = max(proxy.size.width - 16, 0)
            let progress = min(max((value - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Palette.text.opacity(0.14))
                    .frame(width: usableWidth, height: 4)
                Capsule()
                    .fill(tint)
                    .frame(width: max(usableWidth * progress, 3), height: 4)
                Circle()
                    .fill(tint)
                    .frame(width: 9, height: 9)
                    .shadow(color: tint.opacity(0.35), radius: 5)
                    .offset(x: usableWidth * progress - 4.5)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        let fraction = min(max((gesture.location.x - 8) / max(usableWidth, 1), 0), 1)
                        value = range.lowerBound + fraction * (range.upperBound - range.lowerBound)
                    }
            )
        }
        .frame(height: 32)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(Text(valueText))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(value + step, range.upperBound)
            case .decrement: value = max(value - step, range.lowerBound)
            @unknown default: break
            }
        }
    }
}

// MARK: - 液态玻璃自适应开关（同时支持 App 内置开关 + 系统原生「降低透明度」）

struct AdaptiveGlassModifier<S: Shape>: ViewModifier {
    @AppStorage("quietflow.liquidGlass") private var liquidGlassEnabled = true
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let shape: S
    let interactive: Bool

    private var shouldUseGlass: Bool {
        liquidGlassEnabled && !reduceTransparency
    }

    func body(content: Content) -> some View {
        if shouldUseGlass {
            content.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            content
                .background(Palette.surface.opacity(0.92), in: shape)
                .overlay(shape.stroke(Palette.border, lineWidth: 0.9))
                .shadow(color: Color.black.opacity(0.06), radius: 5, y: 2)
        }
    }
}

struct WarmGlassPillModifier<S: Shape>: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let shape: S

    func body(content: Content) -> some View {
        let fill = colorScheme == .dark
            ? Color(red: 0.165, green: 0.133, blue: 0.118).opacity(0.82)
            : Color(red: 1.000, green: 0.992, blue: 0.984).opacity(0.78)
        let stroke = colorScheme == .dark
            ? Color.white.opacity(0.16)
            : Color.white.opacity(0.90)
        let shadow = colorScheme == .dark
            ? Color.black.opacity(0.28)
            : Color(red: 0.165, green: 0.122, blue: 0.090).opacity(0.10)

        content
            .background(.ultraThinMaterial.opacity(colorScheme == .dark ? 0.35 : 0.25), in: shape)
            .background(fill, in: shape)
            .overlay(shape.stroke(stroke, lineWidth: 1))
            .shadow(color: shadow, radius: 9, y: 3)
    }
}

extension View {
    func adaptiveGlass<S: Shape>(in shape: S, interactive: Bool = true) -> some View {
        modifier(AdaptiveGlassModifier(shape: shape, interactive: interactive))
    }

    func warmGlassPill<S: Shape>(in shape: S) -> some View {
        modifier(WarmGlassPillModifier(shape: shape))
    }
}

// MARK: - 全屏播放页场景自适应氛围主题

struct SessionVisualTheme {
    let isDarkCanvas: Bool
    let glassColorScheme: ColorScheme
    let primaryInk: Color
    let secondaryInk: Color
    let tertiaryInk: Color
    let accentInk: Color
    let grabberFill: Color
    let trackBackground: Color
    let scrimBase: Color
    let artworkShadow: Color
    let artworkBorder: Color

    static func resolved(for scene: BossScene, colorScheme: ColorScheme) -> SessionVisualTheme {
        let isDarkCanvas = (colorScheme == .dark) || !scene.fullScreenTopUsesDarkInk
        let primaryInk = isDarkCanvas
            ? Color(red: 0.98, green: 0.95, blue: 0.91)
            : Color(red: 0.20, green: 0.15, blue: 0.12)
        return SessionVisualTheme(
            isDarkCanvas: isDarkCanvas,
            glassColorScheme: isDarkCanvas ? .dark : .light,
            primaryInk: primaryInk,
            secondaryInk: primaryInk.opacity(isDarkCanvas ? 0.74 : 0.68),
            tertiaryInk: primaryInk.opacity(isDarkCanvas ? 0.56 : 0.54),
            accentInk: isDarkCanvas ? Color(red: 0.94, green: 0.62, blue: 0.44) : Palette.sage,
            grabberFill: primaryInk.opacity(isDarkCanvas ? 0.34 : 0.24),
            trackBackground: primaryInk.opacity(isDarkCanvas ? 0.22 : 0.16),
            scrimBase: isDarkCanvas ? Color(red: 0.08, green: 0.06, blue: 0.10) : Palette.background,
            artworkShadow: isDarkCanvas
                ? Color.black.opacity(0.42)
                : Color(red: 0.22, green: 0.15, blue: 0.10).opacity(0.20),
            artworkBorder: isDarkCanvas
                ? Color.white.opacity(0.22)
                : Color.white.opacity(0.65)
        )
    }
}
