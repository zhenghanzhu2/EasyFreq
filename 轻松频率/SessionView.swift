import CoreHaptics
import SwiftUI

// MARK: - 全屏沉浸共听播放页：窗台共坐 2.0 × 可擦除窗雾 × 推窗雨势拉杆 × 一起关灯撕票根

struct SessionView: View {
    @EnvironmentObject private var player: CalmPlayer
    @AppStorage("quietflow.roomLampOn") private var roomLampOn = true
    @EnvironmentObject private var petStore: PetStore
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("quietflow.haptics") private var hapticsEnabled = true
    @AppStorage("quietflow.fadeOut") private var fadeOutEnabled = true
    @AppStorage("quietflow.playerStyle") private var playerStyleRaw: String = "v2"

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Binding var homeNotice: String
    let onClose: () -> Void
    let onOpenJournal: () -> Void
    var contentInsets: EdgeInsets = EdgeInsets()
    var isTransitioning: Bool = false

    @State private var showingQueue = false
    @State private var showingMixer = false
    @State private var showingTicket = false
    @State private var ticketMinutes = 1
    @State private var ticketFromLightsOut = false
    @State private var lightsOut = false
    @State private var lightsOutWork: DispatchWorkItem?
    @State private var zenMode = false
    @State private var sashFraction: Double = 0.56
    @State private var hasWipedFog = false
    @State private var touchingCat = false
    @State private var catBounce = false
    @State private var isPurringHold = false
    @State private var customWhisper: String? = nil
    @State private var purrTimer: Timer?
    @State private var pressDelayWork: DispatchWorkItem?
    @State private var suppressNextCatTap = false

    private var animatesScene: Bool {
        !isTransitioning && scenePhase == .active && !reduceMotion
            && !showingMixer && !showingTicket
    }

    private var activeScene: BossScene { player.activeScene }

    private var isV2: Bool { playerStyleRaw != "v1" }

    private var isDarkSky: Bool {
        !activeScene.fullScreenTopUsesDarkInk || lightsOut
    }

    private var topPrimaryInk: Color {
        isDarkSky ? Color(red: 0.980, green: 0.949, blue: 0.910) : Color(red: 0.169, green: 0.125, blue: 0.094)
    }

    private var topSecondaryInk: Color {
        topPrimaryInk.opacity(isDarkSky ? 0.78 : 0.72)
    }

    private var isLampOn: Bool {
        roomLampOn && !lightsOut
    }

    private var useSleepingCat: Bool {
        let hour = Calendar.current.component(.hour, from: Date())
        return lightsOut || !activeScene.fullScreenTopUsesDarkInk || hour >= 21 || hour < 6
    }

    private var effectiveCatPose: String {
        if isPurringHold { return "KittenHeroSmug" }
        if useSleepingCat { return "KittenSleep" }
        return player.isPlaying ? "KittenHeroEar" : "KittenHero"
    }

    private var whisperLine: String {
        if let customWhisper { return customWhisper }
        if isPurringHold { return "呼噜呼噜……把手机靠在掌心感受呼吸" }
        if lightsOut { return "灯暗下来了，晚安，我陪你睡着" }
        return activeScene.whisper
    }

    var body: some View {
        let scene = activeScene
        let darkSky = isDarkSky

        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let sillHeight: CGFloat = 162 + contentInsets.bottom
            let glassHeight = max(240, h - sillHeight)

            ZStack(alignment: .top) {
                // 1. 全屏无缝铺满窗户外的厚涂夜景/清晨风景（无任何粗棕色手机外框）
                BossSceneArt(
                    scene: scene,
                    active: player.isPlaying && animatesScene,
                    painterly: true,
                    portrait: true,
                    fps: 24,
                    intensity: 0.30 + sashFraction * 0.90,
                    defersArtwork: true
                )
                .frame(width: w, height: h)
                .clipped()

                // 2. 推窗程度雾气漫射 + 2.0 单根半透明玻璃接缝反光
                Rectangle()
                    .fill(
                        darkSky
                            ? Color(red: 0.10, green: 0.06, blue: 0.09).opacity((1.0 - sashFraction) * 0.18)
                            : Color(red: 0.98, green: 0.96, blue: 0.93).opacity((1.0 - sashFraction) * 0.14)
                    )
                    .frame(width: w, height: glassHeight)
                    .allowsHitTesting(false)

                if isV2 {
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [
                                    .clear,
                                    (darkSky ? Color(red: 1.0, green: 0.97, blue: 0.93) : Color(red: 0.24, green: 0.17, blue: 0.12))
                                        .opacity(darkSky ? 0.13 : 0.10),
                                    .clear
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 1.2, height: max(120, glassHeight * 0.85))
                        .position(x: w * 0.38, y: glassHeight * 0.56)
                        .allowsHitTesting(false)
                }

                // 3. 顶部文字高对比柔光渐变遮罩
                LinearGradient(
                    colors: darkSky
                        ? [Color(red: 0.06, green: 0.04, blue: 0.06).opacity(0.56), Color(red: 0.06, green: 0.04, blue: 0.06).opacity(0.20), .clear]
                        : [Color(red: 0.99, green: 0.97, blue: 0.94).opacity(0.72), Color(red: 0.99, green: 0.97, blue: 0.94).opacity(0.26), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: contentInsets.top + 175)
                .allowsHitTesting(false)

                // 4. 2.0 可划擦窗雾层 + 空白净屏触控
                WipeableWindow(isV2: isV2, heavyMist: scene == .rain || scene == .snow,
                               topInset: contentInsets.top + 118, hasWiped: $hasWipedFog) {
                    withAnimation(.easeInOut(duration: 0.25)) { zenMode.toggle() }
                }
                .frame(width: w, height: glassHeight)

                // 5. 1.0 推窗模式底部柔和暗幕
                if !isV2 {
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        LinearGradient(
                            stops: [
                                .init(color: Color(red: 0.078, green: 0.055, blue: 0.055).opacity(0), location: 0),
                                .init(color: Color(red: 0.078, green: 0.055, blue: 0.055).opacity(0.56), location: 0.44),
                                .init(color: Color(red: 0.063, green: 0.039, blue: 0.039).opacity(0.84), location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 230 + contentInsets.bottom)
                    }
                    .allowsHitTesting(false)
                }

                // 6. 一起关灯仪式的渐暗暖夜光
                RadialGradient(
                    colors: [
                        Color(red: 1.0, green: 0.66, blue: 0.34).opacity(0.14),
                        Color(red: 0.06, green: 0.04, blue: 0.03).opacity(0.86),
                        Color(red: 0.04, green: 0.02, blue: 0.02).opacity(0.96)
                    ],
                    center: UnitPoint(x: 0.72, y: 0.76),
                    startRadius: 14,
                    endRadius: max(w, h) * 0.85
                )
                .opacity(lightsOut ? 1 : 0)
                .animation(.easeInOut(duration: 2.2), value: lightsOut)
                .allowsHitTesting(false)

                // 7. 前景交互层：顶栏 + 天空排版 + 右侧推窗拉杆 + 实体橡木窗台与底座控件
                VStack(spacing: 0) {
                    topHeaderBar(darkSky: darkSky)
                        .opacity(zenMode ? 0.14 : 1.0)

                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(player.currentTrack.streamURL == nil ? scene.name : player.currentTrack.title)
                                .lineLimit(2)
                                .font(.display(29, weight: .semibold))
                                .tracking(0.6)
                                .foregroundStyle(topPrimaryInk)
                                .shadow(
                                    color: darkSky ? Color.black.opacity(0.42) : Color.white.opacity(0.75),
                                    radius: 6,
                                    y: 1
                                )
                                .allowsHitTesting(false)

                            HStack(spacing: 10) {
                                Menu {
                                    Toggle(isOn: $fadeOutEnabled) {
                                        Label("结束时渐弱淡出", systemImage: "waveform.path.ecg")
                                    }
                                    Divider()
                                    ForEach([0, 8, 15, 30, 45], id: \.self) { minutes in
                                        Button {
                                            player.setDuration(minutes)
                                        } label: {
                                            Label(
                                                minutes == 0 ? "持续播放" : "\(minutes) 分钟后停止",
                                                systemImage: player.selectedMinutes == minutes ? "checkmark" : "clock"
                                            )
                                        }
                                    }
                                    if isV2 && hasWipedFog {
                                        Divider()
                                        Button {
                                            withAnimation(.easeOut(duration: 0.3)) { hasWipedFog = false }
                                        } label: {
                                            Label("重新起一层窗雾", systemImage: "cloud.fog")
                                        }
                                    }
                                } label: {
                                    SessionTimerInlineLabel(clock: player.clock, color: topPrimaryInk.opacity(0.88))
                                }
                                .allowsHitTesting(!zenMode)
                                .accessibilityLabel("调整共听定时与窗雾")

                                if isV2 {
                                    Text("可划擦窗雾 · 点空白净屏")
                                        .font(.bodyFont(11.5, weight: .medium))
                                        .foregroundStyle(topSecondaryInk)
                                        .allowsHitTesting(false)
                                }
                            }
                        }
                        Spacer(minLength: 8)
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 14)
                    .opacity(zenMode ? 0.14 : 1.0)

                    HStack {
                        Spacer(minLength: 0)
                        sashControlSlider(darkSky: darkSky, accent: scene.accentColor)
                            .fixedSize()
                            .padding(.trailing, 18)
                            .opacity(zenMode ? 0.14 : 1.0)
                            .allowsHitTesting(!zenMode)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)

                    // 2.0 实体橡木窗台台面 + 底座控件 / 1.0 推窗极简底栏
                    if isV2 {
                        VStack(spacing: 0) {
                            ZStack(alignment: .bottom) {
                                Rectangle()
                                    .fill(
                                        LinearGradient(
                                            colors: darkSky
                                                ? [Color(red: 0.384, green: 0.271, blue: 0.200), Color(red: 0.282, green: 0.192, blue: 0.137)]
                                                : [Color(red: 0.541, green: 0.400, blue: 0.290), Color(red: 0.408, green: 0.290, blue: 0.204)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                    .frame(height: 42)
                                    .overlay(alignment: .top) {
                                        Rectangle()
                                            .fill(Color(red: 1.0, green: 0.95, blue: 0.88).opacity(darkSky ? 0.20 : 0.42))
                                            .frame(height: 2)
                                    }
                                    .shadow(color: Color(red: 0.07, green: 0.04, blue: 0.02).opacity(0.26), radius: 10, y: -4)
                                    .brightness(lightsOut ? -0.35 : 0)
                                    .animation(.easeInOut(duration: 2.2), value: lightsOut)
                                    .background(alignment: .topLeading) {
                                        if isLampOn && !lightsOut {
                                            RadialGradient(
                                                colors: [
                                                    Color(red: 1.0, green: 0.75, blue: 0.45).opacity(darkSky ? 0.34 : 0.20),
                                                    .clear
                                                ],
                                                center: UnitPoint(x: 0.28, y: 0.65),
                                                startRadius: 8,
                                                endRadius: 120
                                            )
                                            .frame(width: 220, height: 180)
                                            .offset(x: -18, y: -115)
                                            .allowsHitTesting(false)
                                        }
                                    }

                                windowsillForegroundItems(darkSky: darkSky)
                                    .padding(.bottom, 15)
                            }

                            VStack(alignment: .leading, spacing: 10) {
                                Text(whisperLine)
                                    .font(.bodyFont(12.5, weight: .medium))
                                    .foregroundStyle(Color(red: 0.980, green: 0.949, blue: 0.910).opacity(0.94))
                                    .shadow(color: Color.black.opacity(0.55), radius: 5, y: 1)
                                    .lineLimit(1)
                                    .opacity(zenMode ? 0.14 : 1.0)

                                Rectangle()
                                    .fill(Color(red: 1.0, green: 0.96, blue: 0.92).opacity(0.16))
                                    .frame(height: 0.8)

                                bottomSmokedDock
                                    .opacity(zenMode ? 0.14 : 1.0)
                            }
                            .padding(.horizontal, 20)
                            .padding(.top, 10)
                            .padding(.bottom, max(18, contentInsets.bottom + 8))
                            .background(
                                LinearGradient(
                                    colors: darkSky
                                        ? [Color(red: 0.196, green: 0.129, blue: 0.090), Color(red: 0.129, green: 0.082, blue: 0.059)]
                                        : [Color(red: 0.290, green: 0.200, blue: 0.141), Color(red: 0.204, green: 0.133, blue: 0.094)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                                .brightness(lightsOut ? -0.35 : 0)
                                .animation(.easeInOut(duration: 2.2), value: lightsOut)
                            )
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            windowsillForegroundItems(darkSky: darkSky)
                                .padding(.bottom, 4)

                            Text(whisperLine)
                                .font(.bodyFont(12.5, weight: .medium))
                                .foregroundStyle(Color(red: 0.980, green: 0.949, blue: 0.910).opacity(0.94))
                                .shadow(color: Color.black.opacity(0.55), radius: 5, y: 1)
                                .lineLimit(1)
                                .opacity(zenMode ? 0.14 : 1.0)

                            bottomSmokedDock
                                .opacity(zenMode ? 0.14 : 1.0)
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 10)
                        .padding(.bottom, max(18, contentInsets.bottom + 8))
                    }
                }
            }
        }
        .ignoresSafeArea()
        .onAppear {
            sashFraction = player.rainLayerVolume > 0.02
                ? min(1.0, player.rainLayerVolume / 0.85)
                : 0.56
        }
        .onDisappear {
            lightsOutWork?.cancel()
            stopPurrHold()
        }
        .sheet(isPresented: $showingMixer) {
            Group {
                if showingQueue {
                    PlaybackQueueView()
                } else {
                    RoomMixerSheet(catName: petStore.profile.name, onOpenQueue: { showingQueue = true })
                }
            }
            .environmentObject(player)
            .preferredColorScheme(colorScheme)
            .presentationDetents(showingQueue ? [.medium, .large] : [.large, .fraction(0.78)])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingTicket) {
            SessionTicketSheet(
                scene: activeScene,
                elapsedMinutes: ticketMinutes,
                fromLightsOut: ticketFromLightsOut,
                onShowJournal: {
                    lightsOut = false
                    showingTicket = false
                    homeNotice = "今夜票根已夹进「手账 · 共听票根墙」。"
                    onOpenJournal()
                }
            )
            .environmentObject(player)
            .environmentObject(petStore)
            .preferredColorScheme(colorScheme)
            .presentationDetents([.height(590), .large])
            .presentationDragIndicator(.visible)
        }
        .alert(
            "这首声音暂时无法播放",
            isPresented: Binding(
                get: { player.playbackIssue != nil },
                set: { if !$0 { player.dismissPlaybackIssue() } }
            )
        ) {
            Button("知道了", role: .cancel) { player.dismissPlaybackIssue() }
        } message: {
            Text(player.playbackIssue ?? "请检查音频文件后重试。")
        }
    }

    // MARK: 顶栏与天空排版控件

    private func topHeaderBar(darkSky: Bool) -> some View {
        let btnBg = darkSky
            ? Color(red: 0.08, green: 0.055, blue: 0.07).opacity(0.58)
            : Color(red: 1.0, green: 0.992, blue: 0.984).opacity(0.82)
        let btnBorder = darkSky
            ? Color(red: 1.0, green: 0.96, blue: 0.92).opacity(0.24)
            : Color.white.opacity(0.92)

        return HStack {
            Button {
                HapticFeedback.light()
                onClose()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(topPrimaryInk)
                    .frame(width: 38, height: 38)
                    .background(btnBg, in: Circle())
                    .overlay(Circle().stroke(btnBorder, lineWidth: 0.9))
            }
            .buttonStyle(.pressFeedback)
            .accessibilityLabel("收起播放器")

            Spacer()

            HStack(spacing: 7) {
                Button {
                    HapticFeedback.light()
                    withAnimation(.easeInOut(duration: 0.25)) {
                        playerStyleRaw = isV2 ? "v1" : "v2"
                    }
                } label: {
                    Text(isV2 ? "窗台共坐 2.0" : "推窗 1.0")
                        .font(.bodyFont(11, weight: .semibold))
                        .foregroundStyle(topPrimaryInk)
                        .padding(.horizontal, 11)
                        .frame(height: 34)
                        .background(btnBg, in: Capsule())
                        .overlay(Capsule().stroke(btnBorder, lineWidth: 0.9))
                }
                .buttonStyle(.pressFeedback)
                .accessibilityLabel(isV2 ? "当前窗台共坐 2.0，点击切换推窗 1.0" : "当前推窗 1.0，点击切换窗台共坐 2.0")

                Button {
                    HapticFeedback.light()
                    player.toggleFavorite()
                } label: {
                    Image(systemName: player.isFavorite(player.currentTrack) ? "heart.fill" : "heart")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(player.isFavorite(player.currentTrack) ? Palette.peach : topPrimaryInk)
                        .frame(width: 38, height: 38)
                        .background(btnBg, in: Circle())
                        .overlay(Circle().stroke(btnBorder, lineWidth: 0.9))
                }
                .buttonStyle(.pressFeedback)
                .accessibilityLabel("收藏当前声景")
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, max(12, contentInsets.top + 8))
    }

    // MARK: 右侧推窗雨势细线拉杆

    private func sashControlSlider(darkSky: Bool, accent: Color) -> some View {
        let trackH: CGFloat = 176
        let pctInt = Int((sashFraction * 100).rounded())

        return HStack(spacing: 6) {
            Text("\(pctInt)%")
                .font(.bodyFont(11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(topPrimaryInk)
                .shadow(color: darkSky ? .black.opacity(0.5) : .white.opacity(0.85), radius: 4)

            ZStack(alignment: .bottom) {
                Capsule()
                    .fill(darkSky ? Color(red: 1.0, green: 0.98, blue: 0.96).opacity(0.32) : Color(red: 0.169, green: 0.125, blue: 0.094).opacity(0.24))
                    .frame(width: 2.2, height: trackH)

                Capsule()
                    .fill(accent)
                    .frame(width: 2.4, height: max(4, trackH * sashFraction))

                Circle()
                    .fill(Color(red: 1.0, green: 0.992, blue: 0.984))
                    .frame(width: 14, height: 14)
                    .overlay(Circle().stroke(accent, lineWidth: 2))
                    .shadow(color: Color.black.opacity(0.25), radius: 4, y: 1)
                    .offset(y: -(trackH - 14) * sashFraction)
            }
            .frame(width: 26, height: trackH, alignment: .bottom)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let frac = 1.0 - min(max(value.location.y / trackH, 0), 1)
                        sashFraction = frac
                        player.setRainLayerVolume(frac * 0.85)
                    }
            )
        }
        .accessibilityLabel("推窗雨势强弱 \(pctInt)%")
    }

    // MARK: 实体橡木窗台贴合底座物体（严格坐实无悬空）

    private func windowsillForegroundItems(darkSky: Bool) -> some View {
        HStack(alignment: .bottom, spacing: 0) {
            if isV2 {
                // 左侧：窗台台灯 + 磨砂胶囊标签 + 可选温热牛奶瓷杯
                HStack(alignment: .bottom, spacing: 10) {
                    Button {
                        HapticFeedback.light()
                        lightsOutWork?.cancel()
                        roomLampOn = !isLampOn
                        lightsOut = false
                        customWhisper = nil
                    } label: {
                        HStack(alignment: .bottom, spacing: 7) {
                            VStack(spacing: 0) {
                                PaperLampShadeShape()
                                    .fill(isLampOn ? Color(red: 0.988, green: 0.898, blue: 0.745) : Color(red: 0.620, green: 0.549, blue: 0.490))
                                    .frame(width: 30, height: 14)
                                    .overlay {
                                        PaperLampShadeShape()
                                            .stroke(Color(red: 0.604, green: 0.447, blue: 0.310), lineWidth: 1.1)
                                    }
                                Rectangle()
                                    .fill(Color(red: 0.502, green: 0.369, blue: 0.263))
                                    .frame(width: 2.5, height: 10)
                                Capsule()
                                    .fill(Color(red: 0.502, green: 0.369, blue: 0.263))
                                    .frame(width: 17, height: 4)
                            }

                            // 清晰易读的磨砂圆角胶囊标签
                            Text(isLampOn ? "暖灯微亮" : "轻点开灯")
                                .font(.bodyFont(11.5, weight: .medium))
                                .tracking(0.4)
                                .foregroundStyle(isLampOn ? Color(red: 1.0, green: 0.961, blue: 0.902) : Color(red: 0.980, green: 0.949, blue: 0.910).opacity(0.92))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(
                                    isLampOn ? Color(red: 0.988, green: 0.898, blue: 0.745).opacity(0.20) : Color.white.opacity(0.14),
                                    in: Capsule()
                                )
                                .overlay(
                                    Capsule().stroke(
                                        isLampOn ? Color(red: 0.988, green: 0.898, blue: 0.745).opacity(0.36) : Color.white.opacity(0.24),
                                        lineWidth: 0.9
                                    )
                                )
                                .padding(.bottom, 4)
                        }
                    }
                    .buttonStyle(.pressFeedback)
                    .accessibilityLabel(isLampOn ? "关掉窗台暖灯" : "点亮窗台暖灯")

                    if petStore.milkSupporter || petStore.milkServedTonight {
                        Button {
                            HapticFeedback.soft()
                            petStore.serveWarmMilkRitual()
                            customWhisper = "热牛奶端过来啦，橘子正贴在温瓷杯旁轻声呼噜。"
                        } label: {
                            SteamingMilkCupView(animated: animatesScene)
                                .padding(.bottom, 2)
                        }
                        .buttonStyle(.pressFeedback)
                        .accessibilityLabel("再温一口热牛奶给橘子")
                    }
                }
            }

            Spacer(minLength: 8)

            // 右侧：紧贴窗台台面的橘子与收音机（无悬空阴影隙）
            ZStack(alignment: .bottom) {
                Ellipse()
                    .fill(Color(red: 0.06, green: 0.04, blue: 0.03).opacity(0.46))
                    .frame(width: 102, height: 14)
                    .blur(radius: 5)
                    .offset(y: 4)

                MikanWholeCatSprite(
                    poseName: effectiveCatPose,
                    equipped: petStore.equippedSkins,
                    spriteSize: 130,
                    isPlaying: player.isPlaying,
                    compactThumbnail: false,
                    sleepRadioOnLeft: true
                )
            }
            .frame(width: 132, height: 112, alignment: .bottom)
            .brightness(lightsOut ? -0.18 : (darkSky ? -0.05 : 0))
            .scaleEffect(touchingCat ? 0.98 : (catBounce ? 1.06 : 1.0), anchor: .bottom)
            .offset(y: useSleepingCat ? 8 : 2) // 坐实到橡木窗台台面上，同时避免尾巴压到下方裙板接缝
            .contentShape(Rectangle())
            .onTapGesture {
                if suppressNextCatTap {
                    suppressNextCatTap = false
                    return
                }
                if hapticsEnabled { HapticFeedback.soft() }
                petStore.pat()
                customWhisper = petStore.voiceStyle.purrLines.randomElement() ?? "呼噜… 在窗台陪着你"
                withAnimation(.spring(response: 0.24, dampingFraction: 0.56)) { catBounce = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.72)) { catBounce = false }
                }
            }
            .onLongPressGesture(minimumDuration: 0.25, maximumDistance: 44, pressing: { pressing in
                touchingCat = pressing
                if pressing {
                    suppressNextCatTap = false
                    pressDelayWork?.cancel()
                    let work = DispatchWorkItem { startPurrHold() }
                    pressDelayWork = work
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
                } else {
                    pressDelayWork?.cancel()
                    if isPurringHold {
                        suppressNextCatTap = true
                        stopPurrHold()
                    }
                }
            }, perform: {})
            .accessibilityLabel("窗台上的橘子，轻点安抚，长按感受呼噜共振")
        }
        .padding(.horizontal, 20)
    }

    private var bottomSmokedDock: some View {
        let dockBg = Color(red: 0.086, green: 0.059, blue: 0.051).opacity(0.64)
        let dockBorder = Color(red: 1.0, green: 0.965, blue: 0.925).opacity(0.24)
        let dockInk = Color(red: 0.980, green: 0.949, blue: 0.910)

        return HStack(spacing: 6) {
            Button {
                HapticFeedback.medium()
                player.playPause()
            } label: {
                Image(systemName: player.playButtonIcon)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(dockInk)
                    .frame(width: 34, height: 32)
                    .background(dockBg, in: Circle())
                    .overlay(Circle().stroke(dockBorder, lineWidth: 0.9))
            }
            .buttonStyle(.pressFeedback)
            .accessibilityLabel(player.playButtonLabel)

            Button {
                HapticFeedback.light()
                player.togglePurrLayer()
            } label: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(Color(red: 0.922, green: 0.573, blue: 0.420))
                        .opacity(player.purrLayerVolume > 0.01 ? 1.0 : 0.28)
                        .frame(width: 6, height: 6)
                    Text("呼噜")
                        .font(.bodyFont(11.5, weight: .medium))
                }
                .foregroundStyle(dockInk)
                .padding(.horizontal, 11)
                .frame(height: 32)
                .background(dockBg, in: Capsule())
                .overlay(Capsule().stroke(dockBorder, lineWidth: 0.9))
            }
            .buttonStyle(.pressFeedback)

            Button {
                HapticFeedback.light()
                showingQueue = false
                showingMixer = true
            } label: {
                Text("调音台")
                    .font(.bodyFont(11.5, weight: .medium))
                    .foregroundStyle(dockInk)
                    .padding(.horizontal, 11)
                    .frame(height: 32)
                    .background(dockBg, in: Capsule())
                    .overlay(Capsule().stroke(dockBorder, lineWidth: 0.9))
            }
            .buttonStyle(.pressFeedback)

            Button {
                HapticFeedback.soft()
                startLightsOutCeremony()
            } label: {
                Text("一起关灯")
                    .font(.bodyFont(11.5, weight: .medium))
                    .foregroundStyle(dockInk)
                    .padding(.horizontal, 11)
                    .frame(height: 32)
                    .background(dockBg, in: Capsule())
                    .overlay(Capsule().stroke(dockBorder, lineWidth: 0.9))
            }
            .buttonStyle(.pressFeedback)

            Spacer(minLength: 4)

            Button {
                HapticFeedback.medium()
                presentTicket(fromLightsOut: false)
            } label: {
                Text("结束共听")
                    .font(.bodyFont(11.5, weight: .semibold))
                    .foregroundStyle(Color(red: 1.0, green: 0.992, blue: 0.984))
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(Palette.sage, in: Capsule())
                    .shadow(color: Color.black.opacity(0.28), radius: 6, y: 2)
            }
            .buttonStyle(.pressFeedback)
        }
    }

    private func presentTicket(fromLightsOut: Bool) {
        ticketMinutes = max(1, Int(ceil(player.sessionListeningSeconds / 60)))
        ticketFromLightsOut = fromLightsOut
        showingTicket = true
    }

    private func startLightsOutCeremony() {
        lightsOutWork?.cancel()
        withAnimation(.easeInOut(duration: 1.6)) {
            lightsOut = true
        }
        customWhisper = "灯暗下来了，晚安，我陪你睡着"
        let work = DispatchWorkItem {
            presentTicket(fromLightsOut: true)
        }
        lightsOutWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4, execute: work)
    }

    private func startPurrHold() {
        guard !isPurringHold else { return }
        isPurringHold = true
        petStore.purr()
        if hapticsEnabled { HapticFeedback.soft(intensity: 0.85) }
        purrTimer?.invalidate()
        purrTimer = Timer.scheduledTimer(withTimeInterval: 0.22, repeats: true) { _ in
            Task { @MainActor in
                if hapticsEnabled { HapticFeedback.soft(intensity: 0.65) }
            }
        }
    }

    private func stopPurrHold() {
        pressDelayWork?.cancel()
        purrTimer?.invalidate()
        purrTimer = nil
        isPurringHold = false
    }
}

// MARK: - 独立时钟副View（只订阅 PlaybackClock）

private struct SessionTimerInlineLabel: View {
    @EnvironmentObject private var player: CalmPlayer
    @ObservedObject var clock: PlaybackClock
    let color: Color

    var body: some View {
        let display = player.stopCountdown ?? clock.elapsed
        Text(CalmPlayer.timeLabel(display))
            .font(.display(14.5, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(color)
    }
}

// MARK: - 可划擦窗雾覆盖层

private struct WipeableWindow: View {
    let isV2: Bool
    let heavyMist: Bool
    let topInset: CGFloat
    @Binding var hasWiped: Bool
    let onTap: () -> Void
    @State private var points: [CGPoint] = []

    var body: some View {
        ZStack {
            if isV2 {
                WindowFogOverlay(heavyMist: heavyMist, wipePoints: points)
                    .allowsHitTesting(false)
            }
            Color.clear
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard isV2, hypot(value.translation.width, value.translation.height) > 6 else { return }
                        let point = CGPoint(x: value.location.x, y: value.location.y + topInset)
                        if let last = points.last, hypot(last.x - point.x, last.y - point.y) < 14 { return }
                        if points.count == 140 { points.removeFirst() }
                        points.append(point)
                        if !hasWiped { hasWiped = true }
                    }
                    .onEnded { value in
                        if hypot(value.translation.width, value.translation.height) <= 6 { onTap() }
                    })
                .padding(.top, topInset)
        }
        .onChange(of: hasWiped) { _, wiped in
            if !wiped { points.removeAll() }
        }
    }
}

private struct WindowFogOverlay: View {
    let heavyMist: Bool
    let wipePoints: [CGPoint]

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            guard w > 10, h > 10 else { return }

            context.drawLayer { layer in
                layer.fill(
                    Path(CGRect(origin: .zero, size: size)),
                    with: .radialGradient(
                        Gradient(stops: [
                            .init(color: Color(red: 0.96, green: 0.94, blue: 0.90).opacity(heavyMist ? 0.04 : 0.01), location: 0.0),
                            .init(color: Color(red: 0.96, green: 0.94, blue: 0.90).opacity(heavyMist ? 0.16 : 0.05), location: 0.55),
                            .init(color: Color(red: 0.92, green: 0.88, blue: 0.84).opacity(heavyMist ? 0.34 : 0.14), location: 1.0)
                        ]),
                        center: CGPoint(x: w * 0.45, y: h * 0.36),
                        startRadius: 40,
                        endRadius: w * 0.86
                    )
                )

                let sillMistRect = CGRect(x: 0, y: max(0, h - 136), width: w, height: min(h, 136))
                layer.fill(
                    Path(sillMistRect),
                    with: .linearGradient(
                        Gradient(colors: [
                            .clear,
                            Color(red: 0.96, green: 0.94, blue: 0.90).opacity(heavyMist ? 0.28 : 0.10)
                        ]),
                        startPoint: CGPoint(x: 0, y: sillMistRect.minY),
                        endPoint: CGPoint(x: 0, y: sillMistRect.maxY)
                    )
                )

                var sheen = Path()
                sheen.move(to: CGPoint(x: w * 0.62, y: 0))
                sheen.addLine(to: CGPoint(x: w * 0.24, y: h))
                layer.stroke(
                    sheen,
                    with: .color(Color.white.opacity(heavyMist ? 0.12 : 0.07)),
                    style: StrokeStyle(lineWidth: 20, lineCap: .round)
                )

                if !wipePoints.isEmpty {
                    layer.blendMode = .destinationOut
                    for pt in wipePoints {
                        let rect = CGRect(x: pt.x - 32, y: pt.y - 32, width: 64, height: 64)
                        layer.fill(
                            Path(ellipseIn: rect),
                            with: .radialGradient(
                                Gradient(colors: [
                                    Color.black.opacity(0.95),
                                    Color.black.opacity(0.55),
                                    Color.black.opacity(0)
                                ]),
                                center: pt,
                                startRadius: 4,
                                endRadius: 32
                            )
                        )
                    }
                }
            }
        }
    }
}

private struct PaperLampShadeShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.width * 0.24, y: 0))
        p.addLine(to: CGPoint(x: rect.width * 0.76, y: 0))
        p.addLine(to: CGPoint(x: rect.width, y: rect.height))
        p.addLine(to: CGPoint(x: 0, y: rect.height))
        p.closeSubpath()
        return p
    }
}

private struct SteamingMilkCupView: View {
    let animated: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: !animated)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let offset1 = (t.truncatingRemainder(dividingBy: 2.6)) / 2.6
            let offset2 = ((t + 1.3).truncatingRemainder(dividingBy: 2.6)) / 2.6
            Canvas { ctx, _ in
                for (u, x) in [(offset1, 8.0), (offset2, 13.0)] {
                    let dy = -u * 6.0
                    let alpha = sin(u * .pi) * 0.72
                    var wisp = Path()
                    wisp.move(to: CGPoint(x: x, y: 6 + dy))
                    wisp.addCurve(
                        to: CGPoint(x: x, y: 1 + dy),
                        control1: CGPoint(x: x - 1.5, y: 4.5 + dy),
                        control2: CGPoint(x: x + 1.5, y: 2.5 + dy)
                    )
                    ctx.opacity = alpha
                    ctx.stroke(wisp, with: .color(Color(red: 1.0, green: 0.97, blue: 0.93)), style: StrokeStyle(lineWidth: 1.15, lineCap: .round))
                }
                ctx.opacity = 1
                var cup = Path()
                cup.move(to: CGPoint(x: 5, y: 10))
                cup.addLine(to: CGPoint(x: 16, y: 10))
                cup.addLine(to: CGPoint(x: 16, y: 17.5))
                cup.addQuadCurve(to: CGPoint(x: 10.5, y: 21), control: CGPoint(x: 16, y: 20.5))
                cup.addQuadCurve(to: CGPoint(x: 5, y: 17.5), control: CGPoint(x: 5, y: 20.5))
                cup.closeSubpath()
                ctx.fill(cup, with: .color(Color(red: 0.973, green: 0.953, blue: 0.922)))
                ctx.stroke(cup, with: .color(Color(red: 0.714, green: 0.639, blue: 0.569)), lineWidth: 0.9)
                let rim = Path(ellipseIn: CGRect(x: 5, y: 8.4, width: 11, height: 3.2))
                ctx.fill(rim, with: .color(Color(red: 1.0, green: 0.992, blue: 0.976)))
                ctx.stroke(rim, with: .color(Color(red: 0.780, green: 0.714, blue: 0.647)), lineWidth: 0.8)
                var handle = Path()
                handle.move(to: CGPoint(x: 16, y: 12.2))
                handle.addCurve(to: CGPoint(x: 16, y: 16.8), control1: CGPoint(x: 18.8, y: 12.2), control2: CGPoint(x: 19, y: 16.5))
                ctx.stroke(handle, with: .color(Color(red: 0.898, green: 0.851, blue: 0.792)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            }
            .frame(width: 24, height: 24)
        }
    }
}

// MARK: - 房间调音台 Sheet（空间拓扑图 + 4 轨水平暖麻布滑轨 + 配方管理 + 合集队列）

struct RoomMixerSheet: View {
    @EnvironmentObject private var player: CalmPlayer
    @Environment(\.dismiss) private var dismiss
    @Environment(\.layoutDirection) private var layoutDirection

    let catName: String
    var onOpenQueue: (() -> Void)? = nil

    @State private var showingQueue = false

    private struct Channel: Identifiable {
        var id: String { title }
        let title: String
        let icon: String
        let tint: Color
        let position: CGPoint
        let level: Binding<Double>
    }

    private func level(_ key: KeyPath<CalmPlayer, Double>, set: @escaping (Double) -> Void) -> Binding<Double> {
        Binding(get: { player[keyPath: key] }, set: { value in
            set(value)
            if player.activeRecipeName != "自定义" { player.activeRecipeName = "自定义" }
        })
    }

    private var channels: [Channel] {
        [
            Channel(title: "音乐", icon: "music.note", tint: Palette.sage, position: CGPoint(x: 0.18, y: 0.50),
                    level: level(\.volume, set: player.setVolume)),
            Channel(title: "雨声", icon: "cloud.rain", tint: Palette.oliveLeaf, position: CGPoint(x: 0.40, y: 0.36),
                    level: level(\.rainLayerVolume, set: player.setRainLayerVolume)),
            Channel(title: "炉火", icon: "flame", tint: Palette.peach, position: CGPoint(x: 0.62, y: 0.62),
                    level: level(\.hearthLayerVolume, set: player.setHearthLayerVolume)),
            Channel(title: "呼噜", icon: "pawprint", tint: Palette.twilightPlum, position: CGPoint(x: 0.83, y: 0.50),
                    level: level(\.purrLayerVolume, set: player.setPurrLayerVolume))
        ]
    }

    var body: some View {
        NavigationStack {
            ResponsiveScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    let tracks = channels
                    spatialRadarDiagram(tracks)
                        .accessibilityHidden(true)

                    VStack(spacing: 0) {
                        ForEach(tracks) { channel in
                            mixerRow(channel)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 3)
                    .background(Palette.surfaceLight, in: RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Palette.border, lineWidth: 0.8))

                    // 已存房间配方
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("我的配方")
                                .font(.bodyFont(12))
                                .foregroundStyle(Palette.muted)
                            Spacer()
                            Button {
                                HapticFeedback.light()
                                player.saveCurrentRecipe()
                            } label: {
                                Label("保存配方", systemImage: "plus")
                                    .font(.bodyFont(12, weight: .semibold))
                                    .foregroundStyle(Palette.sage)
                                    .frame(minHeight: 44)
                            }
                            .buttonStyle(.pressFeedback)
                        }

                        FlowRecipeChips(recipes: player.recipes, activeName: player.activeRecipeName) { recipe in
                            HapticFeedback.light()
                            player.applyRecipe(recipe)
                        }
                    }

                    // 保留播放模式与当前合集入口
                    HStack(spacing: 10) {
                        Button {
                            HapticFeedback.light()
                            player.cyclePlaybackMode()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: player.playbackMode.icon)
                                    .foregroundStyle(Palette.sage)
                                Text(player.playbackMode.title)
                                    .font(.bodyFont(12, weight: .medium))
                                    .foregroundStyle(Palette.text)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .paperCard(cornerRadius: 15, shadowRadius: 4)
                        }
                        .buttonStyle(.pressFeedback)

                        Button {
                            if let onOpenQueue {
                                onOpenQueue()
                            } else {
                                showingQueue = true
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "list.bullet")
                                    .foregroundStyle(Palette.sage)
                                Text("当前合集 · \(player.playbackQueue.count) 首")
                                    .font(.bodyFont(12, weight: .medium))
                                    .foregroundStyle(Palette.text)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .paperCard(cornerRadius: 15, shadowRadius: 4)
                        }
                        .buttonStyle(.pressFeedback)
                    }
                    .padding(.top, 4)
                }
                .padding(20)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("房间调音台")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .foregroundStyle(Palette.sage)
                }
            }
            .sheet(isPresented: $showingQueue) {
                PlaybackQueueView()
                    .environmentObject(player)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
        }
    }

    private func spatialRadarDiagram(_ channels: [Channel]) -> some View {
        return GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Palette.surfaceLight)
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Palette.border, lineWidth: 1))

                Canvas { ctx, size in
                    var axis = Path()
                    axis.move(to: CGPoint(x: 18, y: size.height * 0.5))
                    axis.addLine(to: CGPoint(x: size.width - 18, y: size.height * 0.5))
                    ctx.stroke(axis, with: .color(Palette.muted.opacity(0.18)), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))

                    let orbit = Path(ellipseIn: CGRect(x: 24, y: 14, width: max(40, size.width - 48), height: max(30, size.height - 28)))
                    ctx.stroke(orbit, with: .color(Palette.muted.opacity(0.16)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }

                VStack {
                    HStack {
                        Text("窗外")
                        Spacer()
                        Text("\(catName)身边")
                    }
                    .font(.bodyFont(9.5))
                    .foregroundStyle(Palette.muted.opacity(0.8))
                    .padding(.horizontal, 14)
                    .padding(.top, 10)
                    Spacer()
                }

                ForEach(channels) { node in
                    let ringSize = CGFloat(20 + node.level.wrappedValue * 34)
                    VStack(spacing: 3) {
                        ZStack {
                            Circle()
                                .fill(node.tint.opacity(0.14 + node.level.wrappedValue * 0.24))
                                .frame(width: ringSize, height: ringSize)
                                .overlay(Circle().stroke(node.tint, lineWidth: 1))
                            Circle()
                                .fill(node.tint)
                                .frame(width: 7, height: 7)
                        }
                        Text(node.title)
                            .font(.bodyFont(10))
                            .foregroundStyle(Palette.text.opacity(0.82))
                    }
                    .position(x: w * node.position.x, y: h * node.position.y)
                }
            }
        }
        .frame(height: 108)
    }

    private func mixerRow(_ channel: Channel) -> some View {
        HStack(spacing: 10) {
            Image(systemName: channel.icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(channel.tint)
                .frame(width: 21)
                .accessibilityHidden(true)
            Text(channel.title)
                .font(.bodyFont(14, weight: .semibold))
                .foregroundStyle(Palette.text)
                .fixedSize()
                .accessibilityHidden(true)
            GeometryReader { rail in
                Slider(value: channel.level, in: 0...1) {
                    Text("\(channel.title)音量")
                }
                .labelsHidden()
                .tint(channel.tint)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                    let thumbInset: CGFloat = 16
                    let span = max(1, rail.size.width - 2 * thumbInset)
                    let fraction = min(1, max(0, (tap.location.x - thumbInset) / span))
                    channel.level.wrappedValue = layoutDirection == .rightToLeft ? 1 - fraction : fraction
                })
            }
            .frame(height: 44)
            Text(channel.level.wrappedValue, format: .percent.precision(.fractionLength(0)))
                .font(.bodyFont(12, weight: .medium).monospacedDigit())
                .foregroundStyle(Palette.text)
                .frame(minWidth: 35, alignment: .trailing)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 48)
    }
}

private struct FlowRecipeChips: View {
    let recipes: [RoomRecipe]
    let activeName: String
    let onSelect: (RoomRecipe) -> Void

    var body: some View {
        ResponsiveScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(recipes) { recipe in
                    let active = recipe.name == activeName
                    Button {
                        onSelect(recipe)
                    } label: {
                        Text(recipe.name)
                            .font(.bodyFont(12, weight: active ? .semibold : .regular))
                            .foregroundStyle(active ? Color.white : Palette.text)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 7)
                            .background(active ? Palette.sage : Palette.surfaceLight, in: Capsule())
                            .overlay(Capsule().stroke(active ? Palette.sage : Palette.border, lineWidth: 1))
                    }
                    .buttonStyle(.pressFeedback)
                }
            }
        }
    }
}

// MARK: - 共听结束撕票根弹窗（棉纸缺口票根 × 情绪盖章 × 保存至手账）

private struct SessionTicketSheet: View {
    @EnvironmentObject private var player: CalmPlayer
    @EnvironmentObject private var petStore: PetStore
    @EnvironmentObject private var weather: WeatherService
    @Environment(\.dismiss) private var dismiss

    let scene: BossScene
    let elapsedMinutes: Int
    let fromLightsOut: Bool
    let onShowJournal: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stubHeight: CGFloat = 0
    @State private var selectedStamp = "松弛"
    @State private var torn = false
    @State private var savedMemory: ListeningMemory?
    @State private var showingExport = false

    private let stamps = ["松弛", "放空", "安眠", "专注"]

    private func stampColor(_ stamp: String) -> Color {
        switch stamp {
        case "专注": return Palette.oliveLeaf
        case "放空", "安眠": return Palette.twilightPlum
        default: return Palette.sage
        }
    }

    private static let ticketDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 HH:mm"
        return f
    }()

    private var ticketShape: VerticalPosterTicketShape {
        VerticalPosterTicketShape(notchFromBottom: stubHeight + 0.5, notchRadius: 7, cornerRadius: 18)
    }

    private var ticketNote: String {
        fromLightsOut
            ? "灯暗了之后你也安稳睡着了吗，明天见。"
            : "把喧嚣关在窗外一小会儿，已经足够好了。"
    }

    var body: some View {
        VStack(spacing: 0) {
            PaperSheetHeader(title: "共听票根", close: { dismiss() }) { EmptyView() }
            ResponsiveScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    Text(fromLightsOut ? "灯熄了，橘子替你留着今晚的窗景。" : "橘子替你留了一张窗景。")
                        .font(.bodyFont(12.5))
                        .foregroundStyle(Palette.muted)
                        .padding(.top, 4)

                    // 棉纸票根卡
                    VStack(spacing: 0) {
                        // 上联票面
                        VStack(alignment: .leading, spacing: 10) {
                            ZStack(alignment: .bottomTrailing) {
                                BossSceneArt(scene: scene, active: false, painterly: true)
                                    .frame(height: 126)
                                    .frame(maxWidth: .infinity)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                                MikanWholeCatSprite(
                                    poseName: fromLightsOut ? "KittenSleep" : "KittenHeroSmug",
                                    equipped: petStore.equippedSkins,
                                    spriteSize: 88,
                                    isPlaying: false,
                                    compactThumbnail: true
                                )
                                .offset(x: -6, y: 4)
                            }

                            HStack(alignment: .bottom) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(scene.name)
                                        .font(.display(23, weight: .semibold))
                                        .foregroundStyle(Palette.text)
                                    Text(Self.ticketDateFormatter.string(from: savedMemory?.date ?? Date()))
                                        .font(.bodyFont(12)).monospacedDigit()
                                        .foregroundStyle(Palette.muted)
                                    if let summary = torn ? savedMemory?.weatherSummary : weather.ticketSummary {
                                        Text(summary)
                                            .font(.bodyFont(12, weight: .medium))
                                            .foregroundStyle(Palette.text)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text("\(elapsedMinutes)")
                                        .font(.display(26, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(Palette.sage)
                                    Text("分钟")
                                        .font(.bodyFont(10))
                                        .foregroundStyle(Palette.muted)
                                }
                            }

                            Divider().overlay(Palette.border)

                            Text(ticketNote)
                                .font(.bodyFont(12))
                                .lineSpacing(4)
                                .foregroundStyle(Palette.text.opacity(0.84))

                            HStack {
                                Text(petStore.wornSummaryLine)
                                    .font(.bodyFont(11))
                                    .foregroundStyle(Palette.muted)
                                Spacer()
                                let tint = stampColor(selectedStamp)
                                Text(selectedStamp)
                                    .font(.bodyFont(11.5, weight: .semibold))
                                    .foregroundStyle(tint)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 3.5)
                                    .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(tint, lineWidth: 1.4))
                                    .rotationEffect(.degrees(-8))
                            }
                            .padding(.top, 2)
                        }
                        .padding(16)
                        .background(Palette.surface)

                        PosterDashedRule()
                            .stroke(Palette.muted.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                            .frame(height: 1)
                            .padding(.horizontal, 12)
                            .background(Palette.surfaceLight)

                        Group {
                            if !torn {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("给这段共听盖个章")
                                        .font(.bodyFont(11))
                                        .foregroundStyle(Palette.muted)

                                    HStack(spacing: 7) {
                                        ForEach(stamps, id: \.self) { stamp in
                                            let active = selectedStamp == stamp
                                            let tint = stampColor(stamp)
                                            Button {
                                                HapticFeedback.light()
                                                withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.7)) {
                                                    selectedStamp = stamp
                                                }
                                            } label: {
                                                Text(stamp)
                                                    .font(.bodyFont(12, weight: active ? .semibold : .regular))
                                                    .foregroundStyle(active ? tint : Palette.text)
                                                    .frame(maxWidth: .infinity)
                                                    .padding(.vertical, 8)
                                                    .background(active ? tint.opacity(0.12) : Palette.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(active ? tint : Palette.border, lineWidth: 1))
                                            }
                                            .buttonStyle(.pressFeedback)
                                        }
                                    }

                                    Button {
                                        HapticFeedback.medium()
                                        tearAndSaveTicket()
                                    } label: {
                                        Text("沿齿孔撕下存进手账")
                                            .font(.bodyFont(13.5, weight: .semibold))
                                            .foregroundStyle(Palette.paperButtonInk)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 12)
                                            .background(Palette.paperButtonFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    }
                                    .buttonStyle(.pressFeedback)
                                }
                                .padding(16)
                                .background(Palette.surfaceLight)
                            } else {
                                VStack(spacing: 12) {
                                    Text("已夹进手账的共听票根墙")
                                        .font(.bodyFont(13, weight: .semibold))
                                        .foregroundStyle(Palette.sage)

                                    HStack(spacing: 10) {
                                        Button {
                                            showingExport = true
                                        } label: {
                                            Text("导出明信片 PNG")
                                                .font(.bodyFont(12.5, weight: .semibold))
                                                .foregroundStyle(Palette.text)
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 11)
                                                .paperCard(cornerRadius: 12, shadowRadius: 4)
                                        }
                                        .buttonStyle(.pressFeedback)

                                        Button {
                                            dismiss()
                                            onShowJournal()
                                        } label: {
                                            Text("去手账看看")
                                                .font(.bodyFont(12.5, weight: .semibold))
                                                .foregroundStyle(Palette.paperButtonInk)
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 11)
                                                .background(Palette.paperButtonFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        }
                                        .buttonStyle(.pressFeedback)
                                    }
                                }
                                .padding(16)
                                .background(Palette.surfaceLight)
                            }
                        }
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { stubHeight = $0 }
                    }
                    .clipShape(ticketShape)
                    .overlay(ticketShape.stroke(Palette.border, lineWidth: 1))
                    .shadow(color: Palette.cardShadow, radius: 14, y: 6)
                }
                .frame(maxWidth: 460)
                .padding(20)
                .frame(maxWidth: .infinity)
            }
            .onAppear { weather.refreshIfNeeded() }
            .sheet(isPresented: $showingExport) {
                RoomExportView(initialScene: scene, initialMemory: savedMemory)
                    .environmentObject(player)
                    .environmentObject(petStore)
            }
        }
        .background(Palette.background.ignoresSafeArea())
    }

    private func tearAndSaveTicket() {
        guard !torn else { return }
        petStore.recordSessionTicket(
            scene: scene,
            minutes: elapsedMinutes,
            moodStamp: selectedStamp,
            weatherSummary: weather.ticketSummary,
            note: ticketNote
        )
        savedMemory = petStore.memories.first
        player.endSession()
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.32)) {
            torn = true
        }
    }
}

// MARK: - 当前合集（列表）

struct PlaybackQueueView: View {
    @EnvironmentObject private var player: CalmPlayer
    @Environment(\.dismiss) private var dismiss

    var includesLibrary = false

    private var otherTracks: [SoundTrack] {
        let queued = Set(player.playbackQueue.map(\.id))
        return SoundTrack.all.filter { !queued.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            ResponsiveScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 13) {
                    HStack {
                        Text(includesLibrary ? "当前合集" : "按当前板块顺序播放")
                            .font(.bodyFont(12))
                            .foregroundStyle(Palette.text.opacity(0.6))
                        Spacer()
                        Label(player.playbackMode.title, systemImage: player.playbackMode.icon)
                            .font(.bodyFont(11, weight: .medium))
                            .foregroundStyle(Palette.text.opacity(0.6))
                    }
                    .padding(.bottom, 3)

                    trackRows(player.playbackQueue, queue: player.playbackQueue)
                    if includesLibrary {
                        let more = otherTracks
                        if !more.isEmpty {
                            Text("更多音乐")
                                .font(.display(16, weight: .semibold))
                                .foregroundStyle(Palette.text)
                                .padding(.top, 8)
                            trackRows(more, queue: nil)
                        }
                    }
                }
                .padding(20)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle(includesLibrary ? "切换音乐" : "当前合集 · \(player.playbackQueue.count) 首")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func trackRows(_ tracks: [SoundTrack], queue: [SoundTrack]?) -> some View {
        ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
            let isCurrent = track.id == player.currentTrack.id
            let scene = isCurrent ? player.activeScene : track.bossScene
            Button {
                player.selectTrack(track, in: queue, autoPlay: includesLibrary ? true : nil)
                dismiss()
            } label: {
                HStack(spacing: 13) {
                    TrackArtwork(track: track, size: 54, scene: scene)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(track.title)
                            .font(.display(16))
                            .foregroundStyle(Palette.text)
                        Text(scene.name)
                            .font(.bodyFont(11))
                            .foregroundStyle(Palette.text.opacity(0.6))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if isCurrent {
                        Image(systemName: "waveform")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Palette.sage)
                    } else {
                        Text("\(index + 1)")
                            .font(.bodyFont(12).monospacedDigit())
                            .foregroundStyle(Palette.text.opacity(0.45))
                    }
                }
                .padding(13)
                .background(isCurrent ? Palette.sage.opacity(0.12) : Palette.surface.opacity(0.35), in: RoundedRectangle(cornerRadius: 19))
                .overlay(
                    RoundedRectangle(cornerRadius: 19)
                        .stroke(isCurrent ? Palette.sage.opacity(0.25) : Color.clear, lineWidth: 1)
                )
            }
            .buttonStyle(.pressFeedback)
        }
    }
}
