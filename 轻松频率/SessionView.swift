import SwiftUI

// MARK: - 全屏沉浸共听播放页：窗台共坐 2.0 × 可擦除窗雾 × 助眠调光拉杆 × 一起关灯撕票根

struct SessionView: View {
    @EnvironmentObject private var player: CalmPlayer
    @AppStorage("quietflow.sessionLampOn") private var windowLampOn = true
    @EnvironmentObject private var petStore: PetStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var appTheme
    @AppStorage("quietflow.haptics") private var hapticsEnabled = true
    @AppStorage("quietflow.fadeOut") private var fadeOutEnabled = true

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @Binding var homeNotice: String
    let onClose: () -> Void
    let onOpenJournal: () -> Void
    var contentInsets: EdgeInsets = EdgeInsets()
    var isTransitioning: Bool = false

    private enum ControlsPanel { case mixer, queue, library }

    private struct DimmerTier {
        let index: Int
        let title: String
        let symbol: String

        static func from(brightness: Double) -> DimmerTier {
            switch brightness {
            case let b where b > 0.72:
                return DimmerTier(index: 0, title: "明亮", symbol: "sun.max.fill")
            case 0.45...0.72:
                return DimmerTier(index: 1, title: "柔光", symbol: "sun.min.fill")
            case 0.22..<0.45:
                return DimmerTier(index: 2, title: "微光", symbol: "moon.fill")
            default:
                return DimmerTier(index: 3, title: "助眠", symbol: "moon.stars.fill")
            }
        }
    }

    @State private var controlsPanel: ControlsPanel = .mixer
    @State private var showingControls = false
    @State private var showingTicket = false
    @State private var ticketMinutes = 1
    @State private var ticketFromLightsOut = false
    @State private var lightsOut = false
    @State private var windowLampOnWhileLightsOut = false
    @State private var lightsOutWork: DispatchWorkItem?
    @State private var zenMode = false
    @State private var isDraggingDimmer = false
    @State private var lastDimmerTierIndex: Int? = nil
    @State private var hasWipedFog = false
    @State private var touchingCat = false
    @State private var catBounce = false
    @State private var isPurringHold = false
    @State private var customWhisper: CompanionReaction?
    @State private var idleThought: String?
    @State private var pressDelayWork: DispatchWorkItem?
    @State private var suppressNextCatTap = false
    @State private var sillTop: CGFloat?
    @State private var timeIsNight = RoomAmbientLighting.isNightTime(at: .now)

    private var animatesScene: Bool {
        !isTransitioning && scenePhase == .active && !reduceMotion
            && !showingControls && !showingTicket
    }

    private var activeScene: BossScene { player.activeScene }

    private var usesNightLighting: Bool {
        appTheme.usesNightLighting(colorScheme: colorScheme, localTimeIsNight: timeIsNight)
    }

    private var effectiveBrightness: Double {
        min(max(player.sessionBrightnessOverride ?? (usesNightLighting ? 0.75 : 1.0), 0), 1)
    }

    private var dimmerTier: DimmerTier {
        DimmerTier.from(brightness: effectiveBrightness)
    }

    private var isSleepDimmed: Bool {
        effectiveBrightness <= 0.22 && !lightsOut
    }

    private var dimmerDarkness: Double {
        1.0 - effectiveBrightness
    }

    private var isDarkSky: Bool {
        !activeScene.fullScreenTopUsesDarkInk || effectiveBrightness <= 0.78 || lightsOut
    }

    private var roomShadeOpacity: Double {
        if lightsOut { return 0.90 }
        return dimmerDarkness * 0.82
    }

    private var furnitureBrightness: Double {
        if lightsOut { return -0.16 }
        return -dimmerDarkness * 0.18
    }

    private var topPrimaryInk: Color {
        isDarkSky ? Color(red: 0.980, green: 0.949, blue: 0.910) : Color(red: 0.169, green: 0.125, blue: 0.094)
    }

    private var isWindowLampLit: Bool {
        lightsOut ? windowLampOnWhileLightsOut : windowLampOn
    }

    private var effectiveCatPose: String {
        if lightsOut { return "KittenSleep" }
        if isPurringHold { return "KittenHeroSmug" }
        if isSleepDimmed { return "KittenSleep" }
        return player.isPlaying ? "KittenHeroEar" : "KittenHero"
    }

    private var whisperLine: String {
        if lightsOut { return "灯暗下来了，橘子在窗台蜷成一团" }
        if let customWhisper { return customWhisper.text }
        if isPurringHold { return "把手机靠在掌心，一拍一拍慢下来" }
        if isSleepDimmed { return "光线调暗了，橘子蜷在窗台陪你眯一会儿" }
        return idleThought ?? activeScene.whisper
    }

    private var canShareThought: Bool {
        scenePhase == .active && !isTransitioning && !zenMode && !showingControls && !showingTicket
            && !lightsOut && !isSleepDimmed && !isDraggingDimmer && !touchingCat && !isPurringHold && customWhisper == nil
    }

    var body: some View {
        let scene = activeScene
        let darkSky = isDarkSky

        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let estimatedGlassHeight = max(0, h - 162 - contentInsets.bottom)
            let glassHeight = min(h, max(0, (sillTop ?? estimatedGlassHeight) + 1))

            ZStack(alignment: .top) {
                // 1. 全屏无缝铺满窗户外的厚涂夜景/清晨风景（无任何粗棕色手机外框）
                BossSceneArt(
                    scene: scene,
                    active: player.isPlaying && animatesScene,
                    painterly: true,
                    portrait: true,
                    fps: 24,
                    intensity: 0.78,
                    defersArtwork: true
                )
                .frame(width: w, height: h)
                .clipped()

                // 2. 单根半透明玻璃接缝反光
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

                // 4. 可划擦窗雾层 + 空白净屏触控
                WipeableWindow(heavyMist: scene == .rain || scene == .snow,
                               topInset: contentInsets.top + 118, hasWiped: $hasWipedFog) {
                    withAnimation(.easeInOut(duration: 0.25)) { zenMode.toggle() }
                }
                .frame(width: w, height: glassHeight)

                // 6. 暖夜色护眼调光 & 一起关灯仪式的渐暗暖夜光
                Color(red: 0.15, green: 0.08, blue: 0.04)
                    .opacity(lightsOut ? 0.36 : dimmerDarkness * 0.32)
                    .animation(
                        reduceMotion || isDraggingDimmer ? nil : .easeInOut(duration: lightsOut ? 1.9 : 0.35),
                        value: lightsOut ? 0.36 : dimmerDarkness
                    )
                    .allowsHitTesting(false)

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
                .opacity(roomShadeOpacity)
                .animation(
                    reduceMotion || isDraggingDimmer ? nil : .easeInOut(duration: lightsOut ? 1.9 : 0.45),
                    value: roomShadeOpacity
                )
                .allowsHitTesting(false)

                // 7. 前景交互层：顶栏 + 天空排版 + 右侧助眠调光拉杆 + 实体橡木窗台与底座控件
                VStack(spacing: 0) {
                    topHeaderBar(darkSky: darkSky)
                        .opacity(zenMode ? 0.14 : 1.0)

                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(scene.name)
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
                                if hasWipedFog {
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
                        }
                        Spacer(minLength: 8)
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 14)
                    .opacity(zenMode ? 0.14 : 1.0)

                    HStack {
                        Spacer(minLength: 0)
                        sleepDimmerSlider(darkSky: darkSky)
                            .fixedSize()
                            .padding(.trailing, 10)
                            .opacity(zenMode ? 0.14 : (lightsOut ? 0.25 : 1.0))
                            .allowsHitTesting(!zenMode && !lightsOut)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)

                    // 实体橡木窗台台面与底座控件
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
                                .brightness(furnitureBrightness)
                                .animation(reduceMotion ? nil : .easeInOut(duration: 0.48), value: furnitureBrightness)
                                .onGeometryChange(for: CGFloat.self) { proxy in
                                    proxy.frame(in: .named("sessionCanvas")).minY
                                } action: { top in
                                    sillTop = top
                                }
                                .background(alignment: .topLeading) {
                                    RadialGradient(
                                        colors: [
                                            Color(red: 1.0, green: 0.75, blue: 0.45).opacity(darkSky ? 0.24 : 0.16),
                                            .clear
                                        ],
                                        center: UnitPoint(x: 0.44, y: 0.56),
                                        startRadius: 4,
                                        endRadius: 64
                                    )
                                    .frame(width: 136, height: 126)
                                    .offset(x: -24, y: -73)
                                    .opacity(isWindowLampLit ? (0.48 + 0.52 * effectiveBrightness) : 0)
                                    .animation(
                                        reduceMotion || isDraggingDimmer ? nil : .easeInOut(duration: 0.25),
                                        value: isWindowLampLit ? effectiveBrightness : 0
                                    )
                                    .allowsHitTesting(false)
                                }

                            windowsillForegroundItems
                                .padding(.bottom, 15)
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            Text(whisperLine)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(Color(red: 0.980, green: 0.949, blue: 0.910).opacity(0.94))
                                .shadow(color: Color.black.opacity(0.55), radius: 5, y: 1)
                                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1, reservesSpace: true)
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
                            .brightness(furnitureBrightness)
                            .animation(reduceMotion ? nil : .easeInOut(duration: 0.48), value: furnitureBrightness)
                        )
                    }
                }
            }
            .coordinateSpace(name: "sessionCanvas")
        }
        .ignoresSafeArea()
        .onDisappear {
            lightsOutWork?.cancel()
            stopPurrHold()
        }
        .onChange(of: isSleepDimmed) { _, dimmed in
            if dimmed { idleThought = nil }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { stopPurrHold() }
        }
        .onChange(of: isTransitioning) { _, transitioning in
            if transitioning { stopPurrHold() }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                timeIsNight = RoomAmbientLighting.isNightTime(at: .now)
                do { try await Task.sleep(for: .seconds(30)) }
                catch { return }
            }
        }
        .task(id: isPurringHold && hapticsEnabled && scenePhase == .active && !isTransitioning) {
            guard isPurringHold, hapticsEnabled, scenePhase == .active, !isTransitioning else { return }
            await HapticFeedback.playCatHeartbeat()
        }
        .modifier(OccasionalCompanionThought(
            lines: [
                "玻璃上起雾了，用指尖划开一点看看？",
                "在我身上长按，能摸到心跳。",
                "觉得光线亮的话，把右边的拉杆往下拨一点。",
                "想换首歌吗？点一下右上角的歌名。",
                "点时间就能设好多久停，我陪你听到那会儿。",
                "点点玻璃空白处，就能只看窗外。",
                "点「一起关灯」，我给你留一张票根。"
            ],
            isActive: canShareThought,
            text: $idleThought
        ))
        .task(id: customWhisper) {
            guard customWhisper != nil else { return }
            do {
                try await Task.sleep(for: .seconds(5))
                customWhisper = nil
            } catch { return }
        }
        .sheet(isPresented: $showingControls) {
            Group {
                switch controlsPanel {
                case .mixer:
                    RoomMixerSheet(catName: petStore.profile.name, onOpenQueue: { controlsPanel = .queue })
                case .queue, .library:
                    PlaybackQueueView(includesLibrary: controlsPanel == .library)
                }
            }
            .environmentObject(player)
            .preferredColorScheme(colorScheme)
            .presentationDetents(controlsPanel == .mixer ? [.large, .fraction(0.78)] : [.medium, .large])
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
            .preferredColorScheme(lightsOut ? .dark : colorScheme)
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
                CurrentTrackChip(title: player.currentTrack.title) {
                    HapticFeedback.light()
                    controlsPanel = .library
                    showingControls = true
                }
                .frame(maxWidth: 230, alignment: .trailing)
                .environment(\.colorScheme, darkSky ? .dark : .light)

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

    // MARK: 右侧窗边助眠调光细线拉杆

    private func sleepDimmerSlider(darkSky: Bool) -> some View {
        let trackH: CGFloat = 164
        let iconH: CGFloat = 18
        let iconSpacing: CGFloat = 8
        let trackTopOffset = iconH + iconSpacing
        let brightness = effectiveBrightness
        let tier = dimmerTier
        let warmCandle = Color(red: 0.933, green: 0.710, blue: 0.435)

        return VStack(spacing: iconSpacing) {
            Group {
                if reduceMotion {
                    Image(systemName: tier.symbol)
                } else {
                    Image(systemName: tier.symbol)
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(topPrimaryInk.opacity(0.90))
            .shadow(color: darkSky ? .black.opacity(0.48) : .white.opacity(0.85), radius: 4)
            .frame(width: 44, height: iconH)

            ZStack(alignment: .bottom) {
                Capsule()
                    .fill(darkSky ? Color(red: 1.0, green: 0.98, blue: 0.96).opacity(0.32) : Color(red: 0.169, green: 0.125, blue: 0.094).opacity(0.24))
                    .frame(width: 2.4, height: trackH)

                Capsule()
                    .fill(warmCandle)
                    .frame(width: 2.6, height: max(4, trackH * brightness))

                Circle()
                    .fill(Color(red: 1.0, green: 0.992, blue: 0.984))
                    .frame(width: 15, height: 15)
                    .overlay(Circle().stroke(warmCandle, lineWidth: 2))
                    .shadow(color: Color.black.opacity(0.25), radius: 4, y: 1)
                    .overlay(alignment: .trailing) {
                        Text(tier.title)
                            .font(.bodyFont(11.5, weight: .medium))
                            .foregroundStyle(Color(red: 0.980, green: 0.949, blue: 0.910))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color(red: 0.10, green: 0.07, blue: 0.06).opacity(0.76), in: Capsule())
                            .overlay(Capsule().stroke(Color(red: 1.0, green: 0.965, blue: 0.925).opacity(0.28), lineWidth: 0.8))
                            .fixedSize()
                            .offset(x: -24)
                            .opacity(isDraggingDimmer ? 1 : 0)
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: isDraggingDimmer)
                            .allowsHitTesting(false)
                    }
                    .offset(y: -(trackH - 15) * brightness)
            }
            .frame(width: 44, height: trackH, alignment: .bottom)
        }
        .frame(width: 44, height: trackH + 28, alignment: .top)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    if !isDraggingDimmer {
                        isDraggingDimmer = true
                    }
                    let frac = 1.0 - min(max((value.location.y - trackTopOffset) / trackH, 0), 1)
                    player.sessionBrightnessOverride = frac
                    let newTierIndex = DimmerTier.from(brightness: frac).index
                    if let prev = lastDimmerTierIndex, prev != newTierIndex, hapticsEnabled {
                        HapticFeedback.soft(intensity: 0.45)
                    }
                    lastDimmerTierIndex = newTierIndex
                }
                .onEnded { _ in
                    isDraggingDimmer = false
                    lastDimmerTierIndex = nil
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("助眠调光")
        .accessibilityValue("\(Int((brightness * 100).rounded()))%，\(tier.title)")
        .accessibilityAdjustableAction { direction in
            let step = 0.10
            let current = effectiveBrightness
            switch direction {
            case .increment:
                player.sessionBrightnessOverride = min(1.0, current + step)
            case .decrement:
                player.sessionBrightnessOverride = max(0.0, current - step)
            @unknown default:
                break
            }
        }
    }

    // MARK: 实体橡木窗台贴合底座物体（严格坐实无悬空）

    private var windowsillForegroundItems: some View {
        HStack(alignment: .bottom, spacing: 0) {
            // 左侧：窗台台灯 + 磨砂胶囊标签 + 可选温热牛奶瓷杯
            HStack(alignment: .bottom, spacing: 10) {
                Button {
                    HapticFeedback.light()
                    if lightsOut {
                        windowLampOnWhileLightsOut.toggle()
                    } else {
                        windowLampOn.toggle()
                    }
                } label: {
                    HStack(alignment: .bottom, spacing: 7) {
                        VStack(spacing: 0) {
                            PaperLampShadeShape()
                                .fill(isWindowLampLit ? Color(red: 0.988, green: 0.898, blue: 0.745) : Color(red: 0.620, green: 0.549, blue: 0.490))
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
                        Text(isWindowLampLit ? "台灯已开" : "台灯已关")
                            .font(.bodyFont(11.5, weight: .medium))
                            .tracking(0.4)
                            .foregroundStyle(isWindowLampLit ? Color(red: 1.0, green: 0.961, blue: 0.902) : Color(red: 0.980, green: 0.949, blue: 0.910).opacity(0.92))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(
                                isWindowLampLit ? Color(red: 0.988, green: 0.898, blue: 0.745).opacity(0.20) : Color.white.opacity(0.14),
                                in: Capsule()
                            )
                            .overlay(
                                Capsule().stroke(
                                    isWindowLampLit ? Color(red: 0.988, green: 0.898, blue: 0.745).opacity(0.36) : Color.white.opacity(0.24),
                                    lineWidth: 0.9
                                )
                            )
                            .padding(.bottom, 4)
                    }
                    .frame(minHeight: 44, alignment: .bottom)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressFeedback)
                .accessibilityLabel(isWindowLampLit ? "关掉窗台台灯" : "打开窗台台灯")
                .accessibilityHint("调节窗台附近的光")

                if petStore.milkSupporter || petStore.milkServedTonight {
                    Button {
                        HapticFeedback.soft()
                        petStore.serveWarmMilkRitual()
                        customWhisper = CompanionReaction(text: "热牛奶端来啦，杯子暖暖的。")
                    } label: {
                        SteamingMilkCupView(animated: animatesScene)
                            .padding(.bottom, 2)
                    }
                    .buttonStyle(.pressFeedback)
                    .accessibilityLabel("再温一口热牛奶给橘子")
                }
            }

            Spacer(minLength: 8)

            let spriteSize: CGFloat = 130
            let catBrightness = lightsOut ? -0.17 : furnitureBrightness * 0.62
            let sleepingPose = lightsOut || (isSleepDimmed && !isPurringHold)
            let sprite = MikanWholeCatSprite(
                poseName: effectiveCatPose,
                equipped: petStore.equippedSkins,
                spriteSize: spriteSize,
                isPlaying: player.isPlaying,
                compactThumbnail: false,
                sleepRadioOnLeft: true,
                animatesPoses: true
            )
            ZStack(alignment: .bottom) {
                ZStack(alignment: .bottom) {
                    Ellipse()
                        .fill(Color(red: 0.06, green: 0.04, blue: 0.03).opacity(0.38))
                        .frame(width: sleepingPose ? 101 : 73, height: 13)
                        .blur(radius: 4.5)
                        .offset(y: 5)
                    Ellipse()
                        .fill(Color(red: 0.06, green: 0.04, blue: 0.03).opacity(0.51))
                        .frame(width: sleepingPose ? 76 : 52, height: 5)
                        .blur(radius: 1.8)
                        .offset(y: 2)
                }
                .brightness(catBrightness)

                sprite
                    .brightness(catBrightness)
                    .overlay {
                        let warmLight = Color(red: 1.0, green: 0.89, blue: 0.69)
                        LinearGradient(
                            stops: [
                                .init(color: warmLight.opacity(0.53), location: 0),
                                .init(color: warmLight.opacity(0.39), location: 0.35),
                                .init(color: warmLight.opacity(0.12), location: 0.65),
                                .init(color: .clear, location: 0.86)
                            ],
                            startPoint: UnitPoint(x: 0, y: 0.72),
                            endPoint: UnitPoint(x: 0.87, y: 0.42)
                        )
                        .opacity(isWindowLampLit ? (isDarkSky ? 1 : 0.55) : 0)
                        .blendMode(.sourceAtop)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: isWindowLampLit)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                    .compositingGroup()
                    .offset(y: (1 - sprite.groundContactFraction) * spriteSize)
            }
            .frame(width: 132, height: 112, alignment: .bottom)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: catBrightness)
            .scaleEffect(touchingCat ? 0.985 : (catBounce ? 1.025 : 1.0), anchor: .bottom)
            .contentShape(Rectangle())
            .onTapGesture {
                if suppressNextCatTap {
                    suppressNextCatTap = false
                    return
                }
                if hapticsEnabled { HapticFeedback.soft() }
                petStore.pat()
                customWhisper = CompanionReaction(text: petStore.voiceStyle.purrLines.randomElement() ?? "呼噜… 在窗台陪着你")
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
            .allowsHitTesting(!lightsOut)
            .accessibilityLabel(
                lightsOut
                    ? "橘子在窗台躺着休息"
                    : (isSleepDimmed ? "窗台上蜷睡的橘子，轻点安抚，长按感受掌心心跳" : "窗台上的橘子，轻点安抚，长按感受掌心心跳")
            )
        }
        .padding(.horizontal, 20)
    }

    private var bottomSmokedDock: some View {
        let dockBg = Color(red: 0.086, green: 0.059, blue: 0.051).opacity(0.64)
        let dockBorder = Color(red: 1.0, green: 0.965, blue: 0.925).opacity(0.24)
        let dockInk = Color(red: 0.980, green: 0.949, blue: 0.910)
        let endButtonFill = lightsOut
            ? Color(red: 0.60, green: 0.34, blue: 0.25)
            : (usesNightLighting ? Color(red: 0.68, green: 0.39, blue: 0.28) : Palette.sage)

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
                controlsPanel = .mixer
                showingControls = true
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
                if lightsOut {
                    restoreSessionLighting()
                } else {
                    startLightsOutCeremony()
                }
            } label: {
                Text(lightsOut ? "一起开灯" : "一起关灯")
                    .font(.bodyFont(11.5, weight: .medium))
                    .foregroundStyle(dockInk)
                    .padding(.horizontal, 11)
                    .frame(height: 32)
                    .background(dockBg, in: Capsule())
                    .overlay(Capsule().stroke(dockBorder, lineWidth: 0.9))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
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
                    .background(endButtonFill, in: Capsule())
                    .shadow(color: Color.black.opacity(0.28), radius: 6, y: 2)
            }
            .buttonStyle(.pressFeedback)
        }
    }

    private func presentTicket(fromLightsOut: Bool) {
        lightsOutWork?.cancel()
        lightsOutWork = nil
        ticketMinutes = max(1, Int(ceil(player.sessionListeningSeconds / 60)))
        ticketFromLightsOut = fromLightsOut
        showingTicket = true
    }

    private func startLightsOutCeremony() {
        stopPurrHold()
        windowLampOnWhileLightsOut = false
        lightsOut = true
        customWhisper = nil
        let work = DispatchWorkItem {
            presentTicket(fromLightsOut: true)
        }
        lightsOutWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4, execute: work)
    }

    private func restoreSessionLighting() {
        lightsOutWork?.cancel()
        lightsOutWork = nil
        lightsOut = false
    }

    private func startPurrHold() {
        guard !isPurringHold else { return }
        isPurringHold = true
        petStore.purr()
    }

    private func stopPurrHold() {
        pressDelayWork?.cancel()
        pressDelayWork = nil
        touchingCat = false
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

private struct WindowWipeStroke {
    static let hold: TimeInterval = 5
    static let recovery: TimeInterval = 4

    let points: [CGPoint]
    let liftedAt: Date

    var expiresAt: Date { liftedAt.addingTimeInterval(Self.hold + Self.recovery) }

    func opacity(at date: Date) -> Double {
        let progress = min(1, max(0, (date.timeIntervalSince(liftedAt) - Self.hold) / Self.recovery))
        return 1 - progress * progress * (3 - 2 * progress)
    }
}

private struct WipeableWindow: View {
    let heavyMist: Bool
    let topInset: CGFloat
    @Binding var hasWiped: Bool
    let onTap: () -> Void

    @State private var completed: [WindowWipeStroke] = []
    @State private var current: [CGPoint] = []
    @GestureState private var fingerIsDown = false

    var body: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: completed.isEmpty)) { tick in
                WindowFogOverlay(heavyMist: heavyMist, completed: completed, current: current, now: tick.date)
            }
            .allowsHitTesting(false)

            Color.clear
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .updating($fingerIsDown) { _, down, _ in down = true }
                    .onChanged { value in
                        guard hypot(value.translation.width, value.translation.height) > 6 else { return }
                        if current.isEmpty {
                            current.append(canvasPoint(value.startLocation))
                            hasWiped = true
                        }
                        append(value.location)
                    }
                    .onEnded { value in
                        if !current.isEmpty {
                            append(value.location)
                            finish()
                        } else if hypot(value.translation.width, value.translation.height) <= 6 {
                            onTap()
                        }
                    })
                .padding(.top, topInset)
        }
        .onChange(of: fingerIsDown) { _, down in
            if !down { finish() }
        }
        .onChange(of: hasWiped) { _, wiped in
            if !wiped {
                current.removeAll()
                completed.removeAll()
            }
        }
        .task(id: completed.first?.expiresAt) {
            guard let expiration = completed.first?.expiresAt else { return }
            do { try await Task.sleep(for: .seconds(max(0, expiration.timeIntervalSinceNow))) }
            catch { return }
            let now = Date.now
            completed.removeAll { $0.expiresAt <= now }
            if completed.isEmpty && current.isEmpty { hasWiped = false }
        }
    }

    private func canvasPoint(_ location: CGPoint) -> CGPoint {
        CGPoint(x: location.x, y: location.y + topInset)
    }

    private func append(_ location: CGPoint) {
        let point = canvasPoint(location)
        if let last = current.last, hypot(last.x - point.x, last.y - point.y) < 5 { return }
        current.append(point)
    }

    private func finish() {
        guard !current.isEmpty else { return }
        completed.append(WindowWipeStroke(points: current, liftedAt: .now))
        current.removeAll(keepingCapacity: true)
    }
}

private struct WindowFogOverlay: View {
    let heavyMist: Bool
    let completed: [WindowWipeStroke]
    let current: [CGPoint]
    let now: Date

    var body: some View {
        Canvas { context, size in
            guard size.width > 10, size.height > 10 else { return }
            context.drawLayer { fog in
                drawMist(in: &fog, size: size)
                fog.blendMode = .destinationOut
                if !completed.isEmpty || !current.isEmpty {
                    fog.drawLayer { featheredMask in
                        featheredMask.addFilter(.blur(radius: 5))
                        featheredMask.drawLayer { brush in
                            for stroke in completed {
                                let opacity = stroke.opacity(at: now)
                                if opacity > 0 { erase(stroke.points, opacity: opacity, in: &brush) }
                            }
                            erase(current, opacity: 1, in: &brush)
                        }
                    }
                }
            }
        }
    }

    private func drawMist(in fog: inout GraphicsContext, size: CGSize) {
        let pane = CGRect(origin: .zero, size: size)
        let mist = Color(red: 0.96, green: 0.93, blue: 0.88)
        fog.fill(Path(pane), with: .radialGradient(
            Gradient(colors: [mist.opacity(heavyMist ? 0.06 : 0.025),
                              mist.opacity(heavyMist ? 0.16 : 0.075),
                              mist.opacity(heavyMist ? 0.28 : 0.14)]),
            center: CGPoint(x: size.width * 0.46, y: size.height * 0.37),
            startRadius: 25, endRadius: size.width * 0.90
        ))

        let bottom = CGRect(x: 0, y: max(0, size.height - 205), width: size.width, height: min(205, size.height))
        fog.fill(Path(bottom), with: .linearGradient(
            Gradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: mist.opacity(heavyMist ? 0.13 : 0.07), location: 0.52),
                .init(color: mist.opacity(heavyMist ? 0.40 : 0.23), location: 1)
            ]),
            startPoint: CGPoint(x: 0, y: bottom.minY), endPoint: CGPoint(x: 0, y: bottom.maxY)
        ))

        var reflection = Path()
        reflection.move(to: CGPoint(x: size.width * 0.62, y: 0))
        reflection.addLine(to: CGPoint(x: size.width * 0.24, y: size.height))
        fog.stroke(reflection, with: .color(.white.opacity(heavyMist ? 0.09 : 0.045)),
                   style: StrokeStyle(lineWidth: 15, lineCap: .round))
    }

    private func erase(_ points: [CGPoint], opacity: Double, in brush: inout GraphicsContext) {
        guard let first = points.first else { return }
        let color = Color.black.opacity(0.94 * opacity)
        if points.count == 1 {
            brush.fill(Path(ellipseIn: CGRect(x: first.x - 25, y: first.y - 25, width: 50, height: 50)),
                       with: .color(color))
        } else {
            var path = Path()
            path.addLines(points)
            brush.stroke(path, with: .color(color),
                         style: StrokeStyle(lineWidth: 50, lineCap: .round, lineJoin: .round))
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
                        PlaybackModeMenu(compact: false)
                            .paperCard(cornerRadius: 15, shadowRadius: 4)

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

private struct PlaybackModeMenu: View {
    @EnvironmentObject private var player: CalmPlayer
    var compact = true

    var body: some View {
        Menu {
            Picker("播放顺序", selection: Binding(
                get: { player.playbackMode },
                set: { player.setPlaybackMode($0) }
            )) {
                ForEach(PlaybackMode.allCases) { mode in
                    Label(mode.title, systemImage: mode.icon).tag(mode)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: player.playbackMode.icon)
                    .foregroundStyle(Palette.sage)
                Text(player.playbackMode.title)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
            }
            .font(.bodyFont(12, weight: .medium))
            .foregroundStyle(Palette.text)
            .frame(maxWidth: compact ? nil : .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("播放顺序，当前\(player.playbackMode.title)")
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
                        Text("当前队列 · \(player.playbackQueue.count) 首")
                            .font(.bodyFont(12))
                            .foregroundStyle(Palette.muted)
                        Spacer()
                        PlaybackModeMenu()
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
