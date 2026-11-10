import SwiftUI

// MARK: - 设计系统（对齐 OKComputer 老板版视觉）
// 暗色 = 森林绿主主题；浅色 = 同语言的米白变体（保留“白天/夜间/跟随系统”功能）

enum Palette {
    // 基底
    static let background = adaptive(
        light: Color(red: 0.996, green: 0.992, blue: 0.973), // #fffdf6 米白
        dark: Color(red: 0.047, green: 0.192, blue: 0.039)   // #0c310a 森林
    )
    static let surface = adaptive(
        light: Color(red: 0.925, green: 0.937, blue: 0.871),
        dark: Color(red: 0.239, green: 0.302, blue: 0.125)   // #3d4d20 深橄榄
    )
    static let surfaceLight = adaptive(
        light: Color(red: 0.886, green: 0.902, blue: 0.812),
        dark: Color(red: 0.173, green: 0.263, blue: 0.094)   // 介于森林与深橄榄之间
    )
    static let text = adaptive(
        light: Color(red: 0.078, green: 0.153, blue: 0.051),
        dark: Color(red: 1.0, green: 0.992, blue: 0.965)     // #fffdf6 奶油
    )
    static let muted = adaptive(
        light: Color(red: 0.33, green: 0.40, blue: 0.27),
        dark: Color(red: 0.62, green: 0.64, blue: 0.58)
    )

    // 品牌色
    static let sage = adaptive(
        light: Color(red: 0.341, green: 0.467, blue: 0.180), // #57772e 橄榄
        dark: Color(red: 0.835, green: 0.906, blue: 0.596)   // #d5e798 鼠尾草
    )
    static let peach = Color(red: 0.988, green: 0.753, blue: 0.675) // #fcc0ac

    // 兼容旧调用点（辅助页面用）
    static let blue = sage
    static let sky = sage
    static let yellow = adaptive(light: Color(red: 0.76, green: 0.48, blue: 0.35), dark: peach)
    static let orange = adaptive(light: Color(red: 0.72, green: 0.42, blue: 0.30), dark: Color(red: 0.94, green: 0.65, blue: 0.55))
    static let green = adaptive(light: Color(red: 0.341, green: 0.467, blue: 0.180), dark: Color(red: 0.561, green: 0.702, blue: 0.314))
    static let pink = peach
    static let purple = adaptive(light: Color(red: 0.48, green: 0.57, blue: 0.28), dark: Color(red: 0.66, green: 0.75, blue: 0.50))
    static let sleepSurface = adaptive(light: green, dark: Color(red: 0.30, green: 0.42, blue: 0.16))
    static let relaxSurface = adaptive(light: orange, dark: Color(red: 0.42, green: 0.48, blue: 0.19))

    static let border = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.816, green: 0.831, blue: 0.784, alpha: 0.20)
            : UIColor(red: 0.35, green: 0.42, blue: 0.28, alpha: 0.22)
    })

    private static func adaptive(light: Color, dark: Color) -> Color {
        Color(uiColor: UIColor { _ in
            UIColor(UITraitCollection.current.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

extension Font {
    /// 老板版标题字体：衬线（Songti SC）
    static func display(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    /// 正文：PingFang
    static func bodyFont(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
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

// 老板版大标题：font-size: clamp(29px, 8vw, 35px); line-height: 1.38
struct BossDisplayTitle: ViewModifier {
    func body(content: Content) -> some View {
        let size = min(35, max(29, UIScreen.main.bounds.width * 0.08))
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
                .background(Palette.surface.opacity(0.24), in: Circle())
                .overlay(Circle().stroke(Palette.border, lineWidth: 1))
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
            .background(Palette.surface.opacity(0.32), in: Capsule())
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
                .font(.bodyFont(13))
                .foregroundStyle(active ? Palette.background : Palette.text.opacity(0.72))
                .frame(minWidth: 52, minHeight: 44)
                .padding(.horizontal, 12)
                .background(active ? Palette.sage : Color.clear, in: Capsule())
                .overlay(Capsule().stroke(active ? Palette.sage : Palette.border, lineWidth: 1))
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
            .background(active ? Palette.sage.opacity(0.10) : Color.clear, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(active ? Palette.sage : Palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// 老板版不规则“光晕/核心”轮廓（CSS border-radius 47/53 近似）
struct BlobOutline: Shape {
    func path(in rect: CGRect) -> Path {
        // 轻微不规则的超椭圆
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

// MARK: - 弹层容器（老板版底部抽屉）

struct ModalSheet<Content: View>: View {
    let title: String
    let onClose: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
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
                .shadow(color: .black.opacity(0.4), radius: 40, y: 20)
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
    .background(Palette.surface.opacity(0.35), in: RoundedRectangle(cornerRadius: 22))
}

struct TrackArtwork: View {
    let track: SoundTrack
    let size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28)
                .fill(
                    LinearGradient(
                        colors: [trackColor(track).opacity(0.30), Palette.surface.opacity(0.9)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            RoundedRectangle(cornerRadius: size * 0.28)
                .stroke(trackColor(track).opacity(0.35), lineWidth: 0.8)
            SoundGlyph(track: track, tint: trackColor(track))
                .padding(size * 0.10)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

func trackColor(_ track: SoundTrack) -> Color {
    switch track.category {
    case "01 睡眠": Palette.peach
    case "02 专注": Palette.sage
    case "04 雨声": Palette.green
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
