import AVFoundation
import SwiftUI

// MARK: - 独立出版棉纸绘本开场引导（三幕画册 × 双纸材自适应 × 隔离试听）

enum OnboardingMode {
    case firstLaunch
    case replay
}

private struct OnboardingPaperTheme {
    let isDark: Bool
    let deskBackground: Color
    let deskGlow: Color
    let deskInk: Color
    let deskMutedInk: Color
    let paperTop: Color
    let paperBottom: Color
    let paperBorderHighlight: Color
    let paperBorderEdge: Color
    let paperShadow: Color
    let ticketFill: Color
    let kraftFill: Color
    let primaryInk: Color
    let secondaryInk: Color
    let mutedInk: Color
    let hairline: Color
    let stampInk: Color
    let deskCTAFill: Color
    let deskCTAInk: Color
    let windowFrameLight: Color
    let windowFrameDark: Color

    static func resolved(for colorScheme: ColorScheme) -> OnboardingPaperTheme {
        let isDark = colorScheme == .dark
        if isDark {
            return OnboardingPaperTheme(
                isDark: true,
                deskBackground: Palette.background, // #181412 深胡桃暖黑桌布
                deskGlow: Color(red: 0.92, green: 0.67, blue: 0.42).opacity(0.14),
                deskInk: Color(red: 0.961, green: 0.925, blue: 0.898),      // #F5ECE5
                deskMutedInk: Color(red: 0.722, green: 0.647, blue: 0.588), // #B8A596
                paperTop: Color(red: 0.886, green: 0.839, blue: 0.765),     // #E2D6C3 低眩光羊皮纸
                paperBottom: Color(red: 0.843, green: 0.784, blue: 0.698),  // #D7C8B2
                paperBorderHighlight: Color.white.opacity(0.24),
                paperBorderEdge: Color(red: 0.173, green: 0.129, blue: 0.102).opacity(0.22),
                paperShadow: Color.black.opacity(0.48),
                ticketFill: Color(red: 0.937, green: 0.902, blue: 0.847),   // #EFE6D8 票根微亮暖纸
                kraftFill: Color(red: 0.804, green: 0.737, blue: 0.643),    // #CDBCA4
                primaryInk: Color(red: 0.173, green: 0.129, blue: 0.098),   // #2C2119 深烘焙可可墨
                secondaryInk: Color(red: 0.361, green: 0.294, blue: 0.243), // #5C4B3E
                mutedInk: Color(red: 0.349, green: 0.286, blue: 0.235),     // #59493C
                hairline: Color(red: 0.173, green: 0.129, blue: 0.098).opacity(0.15),
                stampInk: Color(red: 0.549, green: 0.231, blue: 0.110),     // #8C3B1C 暖陶印泥
                deskCTAFill: Palette.sage,                                  // #EB926B 柔光橘
                deskCTAInk: Palette.paperButtonInk,                         // #1F1713
                windowFrameLight: Color(red: 0.46, green: 0.34, blue: 0.24),
                windowFrameDark: Color(red: 0.31, green: 0.22, blue: 0.15)
            )
        } else {
            return OnboardingPaperTheme(
                isDark: false,
                deskBackground: Palette.background, // #F6F1E9 暖燕麦纸
                deskGlow: Color(red: 0.96, green: 0.82, blue: 0.65).opacity(0.22),
                deskInk: Palette.text,              // #372B21
                deskMutedInk: Palette.muted,        // #806D5D
                paperTop: Color(red: 1.000, green: 0.992, blue: 0.984),     // #FFFDFB 奶油棉纸
                paperBottom: Color(red: 0.984, green: 0.965, blue: 0.933),  // #FBF6EE
                paperBorderHighlight: Color.white.opacity(0.82),
                paperBorderEdge: Color(red: 0.216, green: 0.169, blue: 0.129).opacity(0.11),
                paperShadow: Color(red: 0.216, green: 0.169, blue: 0.129).opacity(0.10),
                ticketFill: Color(red: 1.000, green: 0.994, blue: 0.986),
                kraftFill: Color(red: 0.961, green: 0.914, blue: 0.851),    // #F5E9D9
                primaryInk: Color(red: 0.216, green: 0.169, blue: 0.129),   // #372B21
                secondaryInk: Color(red: 0.459, green: 0.384, blue: 0.322), // #756252
                mutedInk: Color(red: 0.427, green: 0.357, blue: 0.298),     // #6D5B4C
                hairline: Color(red: 0.216, green: 0.169, blue: 0.129).opacity(0.12),
                stampInk: Palette.paperButtonFill,                          // #A85433 暖陶印泥
                deskCTAFill: Palette.paperButtonFill,
                deskCTAInk: .white,
                windowFrameLight: Color(red: 0.55, green: 0.41, blue: 0.30),
                windowFrameDark: Color(red: 0.39, green: 0.28, blue: 0.20)
            )
        }
    }
}

/// 轻量程序化棉纸肌理叠层（只读 Canvas，不阻塞交互）
private struct PaperGrainOverlay: View {
    let opacity: Double

    var body: some View {
        Canvas { context, size in
            let cols = 22
            let rows = 30
            let cellW = size.width / CGFloat(cols)
            let cellH = size.height / CGFloat(rows)
            for r in 0..<rows {
                for c in 0..<cols {
                    let seed = (r * 73 + c * 151) % 97
                    let x = (CGFloat(c) + CGFloat(seed % 11) / 11.0) * cellW
                    let y = (CGFloat(r) + CGFloat((seed * 7) % 13) / 13.0) * cellH
                    let isLightSpeck = seed.isMultiple(of: 3)
                    let radius: CGFloat = seed.isMultiple(of: 5) ? 0.95 : 0.6
                    let color = isLightSpeck
                        ? Color.white.opacity(opacity * 1.4)
                        : Color(red: 0.28, green: 0.20, blue: 0.14).opacity(opacity)
                    context.fill(
                        Path(ellipseIn: CGRect(x: x, y: y, width: radius * 2, height: radius * 2)),
                        with: .color(color)
                    )
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 引导页隔离试听器：直接播放随包本地声景文件，不写入 CalmPlayer 聆听历史或小组件
@MainActor
private final class OnboardingAudioPreviewer: ObservableObject {
    @Published private(set) var isPlaying = false
    @Published private(set) var activeScene: BossScene?

    private var player: AVAudioPlayer?
    private var playTask: Task<Void, Never>?
    private var playGeneration = 0

    func toggle(scene: BossScene) {
        if isPlaying, activeScene == scene {
            stop()
        } else {
            play(scene: scene)
        }
    }

    func play(scene: BossScene) {
        guard let url = scene.tracks.first?.audioURL else {
            stop()
            return
        }
        if isPlaying, activeScene == scene, player?.isPlaying == true {
            return
        }
        stop(keepSession: true)
        playGeneration += 1
        let gen = playGeneration
        playTask = Task.detached(priority: .userInitiated) { [weak self] in
            let active = await AudioSessionActivator.shared.ensureActive()
            guard !Task.isCancelled else { return }
            let audio = try? AVAudioPlayer(contentsOf: url)
            audio?.numberOfLoops = -1
            audio?.volume = 0
            let prepared = audio?.prepareToPlay() ?? false
            await MainActor.run { [weak self] in
                guard let self, self.playGeneration == gen, !Task.isCancelled else { return }
                self.playTask = nil
                guard active, prepared, let audio else {
                    self.player = nil
                    self.activeScene = nil
                    self.isPlaying = false
                    return
                }
                audio.play()
                audio.setVolume(0.55, fadeDuration: 0.6)
                self.player = audio
                self.activeScene = scene
                self.isPlaying = true
            }
        }
    }

    func stop(keepSession: Bool = false) {
        playGeneration += 1
        playTask?.cancel()
        playTask = nil
        if let audio = player {
            audio.stop()
            player = nil
        }
        isPlaying = false
        activeScene = nil
        if !keepSession {
            // Leave session state intact for CalmPlayer handoff when entering the room.
        }
    }
}

struct OnboardingView: View {
    let mode: OnboardingMode
    let onComplete: (BossScene) -> Void
    let onSkip: () -> Void

    @EnvironmentObject private var player: CalmPlayer
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var currentPage: Int
    @State private var selectedScene: BossScene
    @State private var hasGreetedCat: Bool
    @State private var catBlinking = false
    @State private var catBounce = false
    @State private var catRipple = false
    @State private var rippleVisible = false
    @State private var catResetWork: DispatchWorkItem?
    @StateObject private var previewer = OnboardingAudioPreviewer()

    private let featuredScenes: [BossScene] = [.rain, .sea, .forest, .space]

    init(
        mode: OnboardingMode,
        onComplete: @escaping (BossScene) -> Void,
        onSkip: @escaping () -> Void
    ) {
        self.mode = mode
        self.onComplete = onComplete
        self.onSkip = onSkip

        let hour = Calendar.current.component(.hour, from: Date())
        let defaultScene: BossScene = (hour >= 19 || hour < 6) ? .rain : .sea

        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        let debugPage: Int = {
            if let idx = args.firstIndex(of: "-onboardingDebugPage"),
               idx + 1 < args.count,
               let parsed = Int(args[idx + 1]),
               (0...2).contains(parsed) {
                return parsed
            }
            return 0
        }()
        let debugScene: BossScene = {
            if let idx = args.firstIndex(of: "-onboardingDebugScene"),
               idx + 1 < args.count,
               let parsed = BossScene(rawValue: args[idx + 1]) {
                return parsed
            }
            return defaultScene
        }()
        let debugGreeted = args.contains("-onboardingDebugGreeted")
        _currentPage = State(initialValue: debugPage)
        _selectedScene = State(initialValue: debugScene)
        _hasGreetedCat = State(initialValue: debugGreeted)
        #else
        _currentPage = State(initialValue: 0)
        _selectedScene = State(initialValue: defaultScene)
        _hasGreetedCat = State(initialValue: false)
        #endif
    }

    var body: some View {
        let theme = OnboardingPaperTheme.resolved(for: colorScheme)

        ZStack {
            deskBackdrop(theme: theme)

            VStack(spacing: 0) {
                topBar(theme: theme)

                TabView(selection: $currentPage) {
                    actOneFolio(theme: theme)
                        .tag(0)
                    actTwoFolio(theme: theme)
                        .tag(1)
                    actThreeFolio(theme: theme)
                        .tag(2)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: currentPage)

                bottomBar(theme: theme)
            }
        }
        .onChange(of: currentPage) { _, newPage in
            if newPage != 1 && previewer.isPlaying {
                previewer.stop()
            }
        }
        .onChange(of: selectedScene) { _, newScene in
            if previewer.isPlaying {
                if player.isPlaying {
                    player.playPause()
                }
                previewer.play(scene: newScene)
            }
        }
        .onDisappear {
            catResetWork?.cancel()
            previewer.stop()
        }
    }

    // MARK: - 书桌底层与顶底栏

    private func deskBackdrop(theme: OnboardingPaperTheme) -> some View {
        ZStack {
            theme.deskBackground.ignoresSafeArea()
            RadialGradient(
                colors: [theme.deskGlow, .clear],
                center: UnitPoint(x: 0.5, y: 0.14),
                startRadius: 20,
                endRadius: 380
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func topBar(theme: OnboardingPaperTheme) -> some View {
        HStack {
            Text("轻松频率")
                .font(.display(16, weight: .semibold))
                .tracking(1.2)
                .foregroundStyle(theme.deskInk)

            Spacer()

            Button {
                HapticFeedback.light()
                previewer.stop()
                onSkip()
            } label: {
                Text(mode == .replay ? "关闭" : "跳过")
                    .font(.bodyFont(14, weight: .medium))
                    .foregroundStyle(theme.deskMutedInk)
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressFeedback)
            .accessibilityLabel(mode == .replay ? "关闭开场绘本" : "跳过开场介绍，直接进入房间")
        }
        .padding(.horizontal, 22)
        .padding(.top, 4)
        .padding(.bottom, 4)
    }

    private func bottomBar(theme: OnboardingPaperTheme) -> some View {
        HStack(spacing: 16) {
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { index in
                    let active = currentPage == index
                    Capsule(style: .continuous)
                        .fill(active ? theme.deskCTAFill : theme.deskMutedInk.opacity(0.35))
                        .frame(width: active ? 22 : 7, height: 3)
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: currentPage)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("第 \(currentPage + 1) 页，共 3 页")

            Spacer()

            Button {
                HapticFeedback.light()
                if currentPage < 2 {
                    if reduceMotion {
                        currentPage += 1
                    } else {
                        withAnimation(.easeInOut(duration: 0.30)) {
                            currentPage += 1
                        }
                    }
                } else {
                    previewer.stop()
                    if mode == .replay {
                        onSkip()
                    } else {
                        onComplete(selectedScene)
                    }
                }
            } label: {
                Text(currentPage < 2 ? "下一页" : (mode == .replay ? "回到设置" : "推门进入房间"))
                    .font(.bodyFont(15, weight: .semibold))
                    .foregroundStyle(theme.deskCTAInk)
                    .padding(.horizontal, 24)
                    .frame(minHeight: 48)
                    .background(theme.deskCTAFill, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.pressFeedback)
        }
        .padding(.horizontal, 22)
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    // MARK: - 实体棉纸绘本书页外壳

    private func folioLeaf<Content: View>(
        theme: OnboardingPaperTheme,
        @ViewBuilder content: @escaping (CGSize) -> Content
    ) -> some View {
        GeometryReader { proxy in
            let leafShape = RoundedRectangle(cornerRadius: 24, style: .continuous)
            let innerContent = content(proxy.size)
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 18)

            ResponsiveScrollView(showsIndicators: dynamicTypeSize.isAccessibilitySize) {
                innerContent
                    .frame(minHeight: max(0, proxy.size.height), alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
            .clipShape(leafShape)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background {
                leafShape
                    .fill(
                        LinearGradient(
                            colors: [theme.paperTop, theme.paperBottom],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay {
                        PaperGrainOverlay(opacity: theme.isDark ? 0.025 : 0.022)
                            .clipShape(leafShape)
                    }
                    .shadow(color: theme.paperShadow, radius: theme.isDark ? 22 : 14, y: theme.isDark ? 12 : 6)
            }
            .overlay {
                leafShape.stroke(
                    LinearGradient(
                        colors: [theme.paperBorderHighlight, theme.paperBorderEdge],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.9
                )
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 6)
    }

    private func editorialHairline(theme: OnboardingPaperTheme) -> some View {
        Rectangle()
            .fill(theme.hairline)
            .frame(height: 0.6)
    }

    // MARK: - 第一幕：小屋与橘子初见

    private func actOneFolio(theme: OnboardingPaperTheme) -> some View {
        folioLeaf(theme: theme) { leafSize in
            let isCompactLeaf = leafSize.height < 560
            let plateHeight = isCompactLeaf
                ? min(max(leafSize.height * 0.48, 185), 355)
                : min(max(leafSize.height * 0.56, 235), 355)
            let catSize = min(max(plateHeight * 0.62, 130), 210)

            VStack(alignment: .leading, spacing: 0) {
                // 主视觉画幅：暖屋 + 戴耳机的橘子 + 暖屋印戳
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(theme.kraftFill)

                    GeometryReader { artProxy in
                        ZStack(alignment: .bottom) {
                            bundleArtwork("art-room-clean", maxPixelSize: 960)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFill()
                                .frame(width: artProxy.size.width, height: artProxy.size.height)
                                .overlay {
                                    LinearGradient(
                                        colors: [
                                            Color(red: 1.0, green: 0.92, blue: 0.78).opacity(0.14),
                                            .clear,
                                            Color(red: 0.18, green: 0.12, blue: 0.08).opacity(0.18)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                }
                                .clipped()

                            // 地面柔和接触影
                            Ellipse()
                                .fill(Color(red: 0.16, green: 0.10, blue: 0.06).opacity(0.28))
                                .frame(width: catSize * 0.56, height: catSize * 0.11)
                                .blur(radius: 4)
                                .offset(y: -plateHeight * 0.055)

                            Button {
                                greetCat()
                            } label: {
                                ZStack {
                                    if !reduceMotion {
                                        Circle()
                                            .stroke(theme.stampInk.opacity(0.55), lineWidth: 1.6)
                                            .frame(width: catSize * 0.68, height: catSize * 0.68)
                                            .scaleEffect(catRipple ? 1.32 : 0.78)
                                            .opacity(rippleVisible ? (catRipple ? 0 : 0.85) : 0)
                                            .allowsHitTesting(false)
                                    }
                                    MikanWholeCatSprite(
                                        poseName: catBlinking ? "KittenHeroBlink" : "KittenHero",
                                        equipped: [.head: .sageHeadphones],
                                        spriteSize: catSize,
                                        animatesPoses: true,
                                        bodyScale: CGSize(
                                            width: catBounce ? 1.04 : 1.0,
                                            height: catBounce ? 0.96 : 1.0
                                        )
                                    )
                                }
                                .frame(width: max(catSize, 120), height: max(catSize, 120))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.pressFeedback)
                            .offset(y: -plateHeight * 0.025)
                            .accessibilityLabel("轻点橘子打招呼")
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .padding(6)

                    // 右上角印泥邮戳
                    VStack {
                        HStack {
                            Spacer()
                            roundPostmarkStamp(text: "暖屋", theme: theme)
                                .padding(14)
                        }
                        Spacer()
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
                .frame(height: plateHeight)

                editorialHairline(theme: theme)
                    .padding(.top, 18)
                    .padding(.bottom, 16)

                Text("橘子的小屋，为你留着灯")
                    .font(.display(25, weight: .semibold))
                    .foregroundStyle(theme.primaryInk)
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)

                Text("房间光影会随昼夜和天气慢慢变化。这里没有打卡任务，只有一只爱听声音的小猫陪你歇一会儿。")
                    .font(.bodyFont(14.5))
                    .foregroundStyle(theme.secondaryInk)
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)

                Spacer(minLength: 12)

                HStack(spacing: 8) {
                    Image(systemName: hasGreetedCat ? "heart.fill" : "pawprint.fill")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(theme.stampInk)
                    Text(hasGreetedCat ? "「呼噜……屋里暖暖的，随时可以进来。」" : "轻点橘子，打个招呼")
                        .font(.bodyFont(13, weight: .medium))
                        .foregroundStyle(hasGreetedCat ? theme.stampInk : theme.mutedInk)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.kraftFill.opacity(hasGreetedCat ? 0.72 : 0.45), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(hasGreetedCat ? theme.stampInk.opacity(0.32) : theme.hairline, lineWidth: 0.8)
                )
            }
        }
    }

    private func roundPostmarkStamp(text: String, theme: OnboardingPaperTheme) -> some View {
        ZStack {
            Circle()
                .fill(theme.paperTop.opacity(0.76))
                .frame(width: 40, height: 40)
            Circle()
                .stroke(theme.stampInk.opacity(0.75), lineWidth: 1.0)
                .frame(width: 40, height: 40)
            Circle()
                .stroke(theme.stampInk.opacity(0.45), style: StrokeStyle(lineWidth: 0.7, dash: [2, 2]))
                .frame(width: 33, height: 33)
            Text(text)
                .font(.display(10.5, weight: .semibold))
                .foregroundStyle(theme.stampInk)
        }
        .rotationEffect(.degrees(-10))
        .dynamicTypeSize(.large)
    }

    private func greetCat() {
        HapticFeedback.light()
        catResetWork?.cancel()
        hasGreetedCat = true
        catBlinking = true

        if !reduceMotion {
            var resetTransaction = Transaction()
            resetTransaction.disablesAnimations = true
            withTransaction(resetTransaction) {
                rippleVisible = true
                catRipple = false
            }
            DispatchQueue.main.async {
                withAnimation(.easeOut(duration: 0.7)) {
                    catRipple = true
                }
            }
            withAnimation(.spring(response: 0.24, dampingFraction: 0.56)) {
                catBounce = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.70)) {
                    catBounce = false
                }
            }
        }

        let work = DispatchWorkItem {
            catBlinking = false
            catRipple = false
            rippleVisible = false
        }
        catResetWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9, execute: work)
    }

    // MARK: - 第二幕：推开动态声景窗

    private func actTwoFolio(theme: OnboardingPaperTheme) -> some View {
        folioLeaf(theme: theme) { leafSize in
            let isCompactLeaf = leafSize.height < 560
            let windowHeight = isCompactLeaf
                ? min(max(leafSize.height * 0.42, 165), 295)
                : min(max(leafSize.height * 0.47, 195), 295)

            let playingThis = previewer.isPlaying && previewer.activeScene == selectedScene
            let sceneCaption = Text(scenePurposeCaption(selectedScene))
                .font(.bodyFont(12.5, weight: .medium))
                .foregroundStyle(theme.secondaryInk)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(0.88)
            let previewButton = Button {
                HapticFeedback.light()
                if !playingThis && player.isPlaying {
                    player.playPause()
                }
                previewer.toggle(scene: selectedScene)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: playingThis ? "speaker.wave.2.fill" : "speaker.slash")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text(playingThis ? "静音" : "听一下")
                        .font(.bodyFont(12, weight: .semibold))
                }
                .foregroundStyle(playingThis ? .white : theme.stampInk)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .frame(minHeight: 32)
                .background(
                    playingThis ? theme.stampInk : theme.kraftFill.opacity(0.68),
                    in: Capsule()
                )
                .overlay(
                    Capsule().stroke(playingThis ? theme.stampInk : theme.stampInk.opacity(0.32), lineWidth: 0.9)
                )
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressFeedback)
            .accessibilityLabel(playingThis ? "关闭试听声音" : "试听当前窗景声音")

            return VStack(alignment: .leading, spacing: 0) {
                // 真实木窗框 + 实时动态 BossSceneArt
                woodenWindowPlate(scene: selectedScene, theme: theme)
                    .frame(height: windowHeight)

                // 窗台图注与可选试听按钮
                Group {
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 8) {
                            sceneCaption
                            previewButton
                        }
                    } else {
                        HStack(spacing: 10) {
                            sceneCaption
                            Spacer(minLength: 6)
                            previewButton
                        }
                    }
                }
                .padding(.top, 6)

                // 4 扇核心窗景文字选项卡
                sceneTabStrip(theme: theme)
                    .padding(.top, 4)

                editorialHairline(theme: theme)
                    .padding(.top, 14)
                    .padding(.bottom, 15)

                Text("推开窗，听见此刻的声景")
                    .font(.display(25, weight: .semibold))
                    .foregroundStyle(theme.primaryInk)
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)

                Text("收录入睡、专注与雨声等原创音乐，还能叠加雨声、壁炉与橘子呼噜，调出合心意的房间配方。")
                    .font(.bodyFont(14.5))
                    .foregroundStyle(theme.secondaryInk)
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)

                Spacer(minLength: 0)
            }
        }
    }

    private func woodenWindowPlate(scene: BossScene, theme: OnboardingPaperTheme) -> some View {
        let outerShape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let innerShape = RoundedRectangle(cornerRadius: 10, style: .continuous)

        return ZStack {
            BossSceneArt(
                scene: scene,
                active: currentPage == 1 && !reduceMotion,
                painterly: true,
                maxPixelSize: 720,
                defersArtwork: false
            )
            .clipShape(innerShape)
            .overlay {
                // 木窗十字棂
                GeometryReader { geo in
                    let mullionColor = theme.windowFrameDark.opacity(0.92)
                    ZStack {
                        Rectangle()
                            .fill(mullionColor)
                            .frame(width: 3.5)
                            .position(x: geo.size.width / 2, y: geo.size.height / 2)
                        Rectangle()
                            .fill(mullionColor)
                            .frame(height: 3.5)
                            .position(x: geo.size.width / 2, y: geo.size.height / 2)
                    }
                    .allowsHitTesting(false)
                }
                .clipShape(innerShape)
            }
            .overlay {
                innerShape
                    .stroke(Color.black.opacity(0.22), lineWidth: 1.5)
                    .blur(radius: 1.5)
                    .clipShape(innerShape)
            }
        }
        .padding(7)
        .background {
            outerShape
                .fill(
                    LinearGradient(
                        colors: [theme.windowFrameLight, theme.windowFrameDark],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: Color.black.opacity(theme.isDark ? 0.28 : 0.14), radius: 8, y: 4)
        }
        .overlay(
            outerShape.stroke(Color.white.opacity(0.18), lineWidth: 0.7)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("动态窗景，\(scene.name)")
    }

    private func sceneTabStrip(theme: OnboardingPaperTheme) -> some View {
        let buttons = ForEach(featuredScenes) { scene in
            let selected = selectedScene == scene
            Button {
                HapticFeedback.light()
                selectedScene = scene
            } label: {
                Text(scene.name)
                    .font(.bodyFont(12, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? theme.stampInk : theme.secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .background(
                        selected ? theme.stampInk.opacity(0.11) : theme.kraftFill.opacity(0.42),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(selected ? theme.stampInk : theme.hairline, lineWidth: selected ? 1.2 : 0.75)
                    )
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressFeedback)
            .accessibilityAddTraits(selected ? .isSelected : [])
        }

        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)],
                    spacing: 6
                ) {
                    buttons
                }
            } else {
                HStack(spacing: 6) {
                    buttons
                }
            }
        }
    }

    private func scenePurposeCaption(_ scene: BossScene) -> String {
        switch scene {
        case .rain: "雨声，窗外细雨与壁炉暖光"
        case .sea: "放松，缓慢浪潮与柔和微风"
        case .forest: "专注，沉静松林与木质底噪"
        case .space: "入睡，低频星轨与空间白噪"
        case .snow: "助眠，厚雪与壁炉木柴声"
        case .tram: "放空，穿过夜雨的末班电车"
        }
    }

    // MARK: - 第三幕：共听票根与推门入室

    private func actThreeFolio(theme: OnboardingPaperTheme) -> some View {
        folioLeaf(theme: theme) { leafSize in
            let compactHeight = leafSize.height < 560
            let ticketArtworkHeight: CGFloat = compactHeight ? 102 : 138

            VStack(alignment: .leading, spacing: 0) {
                // 实体票根样本（随下方选窗联动变化）
                ticketSpecimen(scene: selectedScene, artworkHeight: ticketArtworkHeight, theme: theme)
                    .frame(maxWidth: .infinity)
                    .padding(.top, compactHeight ? 4 : 12)

                editorialHairline(theme: theme)
                    .padding(.top, compactHeight ? 16 : 24)
                    .padding(.bottom, compactHeight ? 12 : 18)

                Text("每次共听，都留一张票根")
                    .font(.display(25, weight: .semibold))
                    .foregroundStyle(theme.primaryInk)
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)

                Text("听完一段声音，撕下记着时长与天气的纸质票根，收进手账。音频全在本机，无需注册或订阅。")
                    .font(.bodyFont(14.5))
                    .foregroundStyle(theme.secondaryInk)
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)

                Spacer(minLength: 8)

                // 入房选窗器
                VStack(alignment: .leading, spacing: 6) {
                    Text(mode == .replay ? "点选窗景，预览票根样式" : "先挑一扇此刻想推开的窗")
                        .font(.bodyFont(12, weight: .medium))
                        .foregroundStyle(theme.mutedInk)

                    sceneTabStrip(theme: theme)
                }
            }
        }
    }

    private func ticketSpecimen(scene: BossScene, artworkHeight: CGFloat, theme: OnboardingPaperTheme) -> some View {
        let notchFromBottom: CGFloat = 38
        let ticketShape = VerticalPosterTicketShape(
            notchFromBottom: notchFromBottom,
            notchRadius: 6.5,
            cornerRadius: 14
        )

        return VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomTrailing) {
                BossSceneArt(
                    scene: scene,
                    active: false,
                    painterly: true,
                    maxPixelSize: 480,
                    defersArtwork: false
                )
                .frame(height: artworkHeight)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                MikanWholeCatSprite(
                    poseName: "KittenHero",
                    equipped: [.head: .sageHeadphones],
                    spriteSize: 54,
                    compactThumbnail: true
                )
                .offset(x: -4, y: 5)
            }
            .padding(.horizontal, 10)
            .padding(.top, 10)

            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2.5) {
                    Text(scene.name)
                        .font(.display(16.5, weight: .semibold))
                        .foregroundStyle(theme.primaryInk)
                    Text("今晚 · 15 分钟 · 与橘子共听")
                        .font(.bodyFont(11))
                        .foregroundStyle(theme.secondaryInk)
                }

                Spacer(minLength: 6)

                Text(ticketStampTitle(for: scene))
                    .font(.bodyFont(11, weight: .semibold))
                    .foregroundStyle(theme.stampInk)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(theme.stampInk.opacity(0.08), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(theme.stampInk.opacity(0.75), lineWidth: 1.1)
                    )
                    .rotationEffect(.degrees(-5))
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 12)

            // 撕票齿孔虚线
            PosterDashedRule()
                .stroke(theme.mutedInk.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3.5, 3.5]))
                .frame(height: 1)
                .padding(.horizontal, 10)

            Text("把喧嚣关在窗外一小会儿，已经足够好了。")
                .font(.bodyFont(10.5))
                .foregroundStyle(theme.mutedInk)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .frame(height: notchFromBottom - 1)
        }
        .frame(maxWidth: 300)
        .background(ticketShape.fill(theme.ticketFill))
        .overlay(ticketShape.stroke(theme.hairline, lineWidth: 0.9))
        .shadow(color: Color.black.opacity(theme.isDark ? 0.18 : 0.08), radius: 10, y: 5)
        .rotationEffect(.degrees(-1.2))
        .dynamicTypeSize(.large)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("共听票根示例，\(scene.name)，与橘子共听 15 分钟")
    }

    private func ticketStampTitle(for scene: BossScene) -> String {
        switch scene {
        case .rain: "雨夜"
        case .sea: "松弛"
        case .forest: "专注"
        case .space: "安眠"
        case .snow: "暖屋"
        case .tram: "放空"
        }
    }
}
