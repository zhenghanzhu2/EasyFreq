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
        light: Color(red: 0.455, green: 0.384, blue: 0.325), // #746253 暖灰褐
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
        let day = UIColor(light)
        let night = UIColor(dark)
        return Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? night : day
        })
    }
}

private let hasNotoSerifSC: Bool = UIFont(name: "NotoSerifSC-Regular", size: 17) != nil

extension Font {
    private static func textStyle(for size: CGFloat) -> Font.TextStyle {
        switch size {
        case ...11.2: return .caption2
        case ...12.2: return .caption
        case ...13.8: return .footnote
        case ...15.4: return .subheadline
        case ...16.5: return .callout
        case ...18.5: return .body
        case ...20.5: return .title3
        case ...25.0: return .title2
        case ...31.0: return .title
        default: return .largeTitle
        }
    }

    private static func notoSerifPostScriptName(for weight: Font.Weight) -> String {
        switch weight {
        case .black: return "NotoSerifSC-Black"
        case .heavy: return "NotoSerifSC-ExtraBold"
        case .bold: return "NotoSerifSC-Bold"
        case .semibold: return "NotoSerifSC-SemiBold"
        case .medium: return "NotoSerifSC-Medium"
        case .light: return "NotoSerifSC-Light"
        case .thin, .ultraLight: return "NotoSerifSC-ExtraLight"
        default: return "NotoSerifSC-Regular"
        }
    }

    /// 标题字体：真实中文衬线（Noto Serif SC 思源宋体），匹配网页端 Baskerville + Songti SC 质感
    static func display(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        let style = Self.textStyle(for: size)
        if hasNotoSerifSC {
            return .custom(Self.notoSerifPostScriptName(for: weight), size: size, relativeTo: style)
        }
        if size > 34 {
            return .system(size: size, weight: weight, design: .serif)
        }
        return .system(style, design: .serif, weight: weight)
    }

    /// 正文与数字UI字体：圆体 SF Pro Rounded + 清晰字形间距
    static func bodyFont(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(Self.textStyle(for: size), design: .rounded, weight: weight)
    }
}

/// Deliver touch-down feedback without waiting for a scroll gesture to fail.
struct ScrollTouchConfiguration: UIViewRepresentable {
    final class Marker: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            var ancestor = superview
            while let view = ancestor {
                if let scroll = view as? UIScrollView {
                    scroll.delaysContentTouches = false
                }
                ancestor = view.superview
            }
        }
    }

    func makeUIView(context: Context) -> Marker {
        let marker = Marker()
        marker.isUserInteractionEnabled = false
        marker.isAccessibilityElement = false
        return marker
    }

    func updateUIView(_ view: Marker, context: Context) {}
}

/// Observes the single primary vertical scroll view per tab for collapsing the solid bottom bar.
struct SolidBarScrollObserver: Sendable {
    let onPhaseChange: @MainActor @Sendable (ScrollPhase, ScrollPhase, ScrollPhaseChangeContext) -> Void
    let onOffsetChange: @MainActor @Sendable (CGFloat, CGFloat) -> Void
}

private struct SolidBarScrollObserverKey: EnvironmentKey {
    static let defaultValue: SolidBarScrollObserver? = nil
}

extension EnvironmentValues {
    var solidBarScrollObserver: SolidBarScrollObserver? {
        get { self[SolidBarScrollObserverKey.self] }
        set { self[SolidBarScrollObserverKey.self] = newValue }
    }
}

struct ResponsiveScrollView<Content: View>: View {
    @Environment(\.solidBarScrollObserver) private var solidBarScrollObserver

    private let axes: Axis.Set
    private let showsIndicators: Bool
    private let tracksSolidBarCollapse: Bool
    private let content: Content

    init(
        _ axes: Axis.Set = .vertical,
        showsIndicators: Bool = true,
        tracksSolidBarCollapse: Bool = false,
        @ViewBuilder content: () -> Content
    ) {
        self.axes = axes
        self.showsIndicators = showsIndicators
        self.tracksSolidBarCollapse = tracksSolidBarCollapse
        self.content = content()
    }

    var body: some View {
        let base = ScrollView(axes, showsIndicators: showsIndicators) {
            content.background { ScrollTouchConfiguration().frame(width: 0, height: 0) }
        }
        if tracksSolidBarCollapse, let observer = solidBarScrollObserver {
            base
                .onScrollPhaseChange { old, phase, context in
                    observer.onPhaseChange(old, phase, context)
                }
                .onScrollGeometryChange(for: CGFloat.self) {
                    $0.contentOffset.y + $0.contentInsets.top
                } action: { oldOffset, newOffset in
                    observer.onOffsetChange(oldOffset, newOffset)
                }
        } else {
            base
        }
    }
}

/// Keep native release-to-activate and scroll cancellation, with visible feedback while pressed.
struct PressFeedbackButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(!enabled ? 0.5 : (configuration.isPressed ? 0.68 : 1))
    }
}

extension ButtonStyle where Self == PressFeedbackButtonStyle {
    static var pressFeedback: Self { Self() }
}

struct PaperSheetHeader<Trailing: View>: View {
    let title: String
    let close: () -> Void
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 8) {
            Button(action: close) {
                Text("关闭")
                    .font(.bodyFont(13))
                    .foregroundStyle(Palette.muted)
                    .frame(minWidth: 48, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressFeedback)

            Spacer(minLength: 4)

            Text(title)
                .font(.display(18.5, weight: .semibold))
                .foregroundStyle(Palette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 4)

            trailing()
                .frame(minWidth: 48, minHeight: 44, alignment: .trailing)
                .buttonStyle(.pressFeedback)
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
            .background {
                shape.fill(Palette.surface)
                    .shadow(color: Palette.cardShadow.opacity(0.65), radius: 2, y: 1)
                    .shadow(color: Palette.cardShadow, radius: shadowRadius, y: 4)
            }
            .overlay(shape.stroke(strokeGradient, lineWidth: 0.85))
    }
}

extension View {
    func paperCard(cornerRadius: CGFloat = 22, shadowRadius: CGFloat = 12) -> some View {
        modifier(PaperCardModifier(cornerRadius: cornerRadius, shadowRadius: shadowRadius))
    }
}

// MARK: - 通用组件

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
        .buttonStyle(.pressFeedback)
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
            .foregroundStyle(Palette.paperButtonInk)
            .background(Palette.paperButtonFill, in: Capsule())
            .overlay(Capsule().stroke(Palette.paperButtonFill, lineWidth: 1))
        }
        .buttonStyle(.pressFeedback)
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
    var scene: BossScene? = nil

    var body: some View {
        let scene = scene ?? track.bossScene
        let shape = RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
        DeferredArtwork(name: scene.artworkName, pixels: 320) {
            BossSceneArt(scene: scene, active: false, painterly: true)
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .contentShape(shape)
        .overlay(
            shape.stroke(Color.white.opacity(colorScheme == .dark ? 0.14 : 0.32), lineWidth: 0.75)
        )
        .overlay(
            shape.stroke(Palette.text.opacity(0.10), lineWidth: 0.8)
        )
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

// MARK: - 可调液态玻璃
enum LiquidGlassSettings {
    static let enabledKey = "quietflow.liquidGlass"
    static let intensityKey = "quietflow.liquidGlassIntensity"
    static let defaultIntensity = 0.55

    static func isActive(enabled: Bool, intensity: Double, reduceTransparency: Bool) -> Bool {
        enabled && intensity > 0 && !reduceTransparency
    }
}

private struct NonInteractiveGlassBackdrop<S: Shape>: View {
    let shape: S
    let tint: Color
    let strokeColor: Color

    var body: some View {
        shape
            .fill(.clear)
            .glassEffect(Glass.regular.tint(tint), in: shape)
            .overlay(shape.stroke(strokeColor, lineWidth: 0.8))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct AdaptiveGlassModifier<S: Shape>: ViewModifier {
    @AppStorage(LiquidGlassSettings.enabledKey) private var enabled = true
    @AppStorage(LiquidGlassSettings.intensityKey) private var intensity = LiquidGlassSettings.defaultIntensity
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    let shape: S
    let interactive: Bool

    func body(content: Content) -> some View {
        let amount = min(1, max(0, intensity))
        let dim = colorScheme == .dark
        let backing = dim
            ? Color(red: 0.165, green: 0.133, blue: 0.118)
            : Color(red: 1, green: 0.992, blue: 0.984)

        if LiquidGlassSettings.isActive(enabled: enabled, intensity: amount, reduceTransparency: reduceTransparency) {
            let tint = backing.opacity((dim ? 0.88 : 0.82) - amount * 0.61)
            let strokeColor = Color.white.opacity(dim ? 0.08 + 0.14 * amount : 0.36 + 0.37 * amount)
            if interactive {
                let glass = Glass.regular.tint(tint)
                content
                    .glassEffect(glass.interactive(), in: shape)
                    .overlay(shape.stroke(strokeColor, lineWidth: 0.8))
            } else {
                content
                    .background {
                        NonInteractiveGlassBackdrop(shape: shape, tint: tint, strokeColor: strokeColor)
                    }
            }
        } else {
            content
                .background(backing, in: shape)
                .overlay(shape.stroke(Palette.border, lineWidth: 0.9))
                .shadow(color: .black.opacity(dim ? 0.22 : 0.06), radius: 5, y: 2)
        }
    }
}

extension View {
    func adaptiveGlass<S: Shape>(in shape: S, interactive: Bool = true) -> some View {
        modifier(AdaptiveGlassModifier(shape: shape, interactive: interactive))
    }

    func warmGlassPill<S: Shape>(in shape: S) -> some View {
        adaptiveGlass(in: shape, interactive: false)
    }
}

struct CurrentTrackChip: View {
    struct SolidBackdrop {
        let fill: Color
        let border: Color
        let ink: Color
        let accent: Color
    }

    @Environment(\.colorScheme) private var colorScheme
    let title: String
    var solidBackdrop: SolidBackdrop? = nil
    let action: () -> Void

    var body: some View {
        let isDark = colorScheme == .dark
        let resolvedInk = solidBackdrop?.ink ?? (isDark
            ? Color(red: 0.961, green: 0.925, blue: 0.898)
            : Color(red: 0.216, green: 0.169, blue: 0.129))
        let resolvedAccent = solidBackdrop?.accent ?? (isDark
            ? Color(red: 0.920, green: 0.570, blue: 0.420)
            : Color(red: 0.800, green: 0.427, blue: 0.275))

        Button(action: action) {
            let pill = HStack(spacing: 5) {
                Image(systemName: "music.note")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(resolvedAccent)
                Text(title)
                    .font(.bodyFont(11.5, weight: .semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
            }
            .foregroundStyle(resolvedInk)
            .padding(.horizontal, 9)
            .frame(height: 34)

            Group {
                if let backdrop = solidBackdrop {
                    pill
                        .background(backdrop.fill, in: Capsule())
                        .overlay(Capsule().stroke(backdrop.border, lineWidth: 0.9))
                } else {
                    pill
                        .warmGlassPill(in: Capsule())
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressFeedback)
        .accessibilityLabel("切换音乐，当前\(title)")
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
