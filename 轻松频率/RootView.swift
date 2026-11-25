import SwiftUI

// MARK: - 应用外壳（全 Tab 统一 iOS 26 原生 Liquid Glass 迷你播放条）

enum AppTab: Hashable {
    case home
    case music
    case profile
}

private enum RootSheet: Identifiable, Equatable {
    case library(LibraryPage)
    case scenes
    case settings
    case science

    var id: String {
        switch self {
        case .library(let page): return "library-\(page.id)"
        case .scenes: return "scenes"
        case .settings: return "settings"
        case .science: return "science"
        }
    }
}

private enum RootCover: String, Identifiable {
    case checkIn
    case petSpace

    var id: String { rawValue }
}

@MainActor
private final class MiniPlayerVisibilityBridge: ObservableObject {
    @Published var isHidden = false
}

struct RootView: View {
    let player: CalmPlayer
    let petStore: PetStore
    @Environment(\.colorScheme) private var inheritedColorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("quietflow.appearance") private var appTheme: AppTheme = .dark

    @State private var selectedTab: AppTab = .home
    @State private var showingPlayer = false
    @State private var mood: Mood = .relax
    @State private var homeNotice = ""
    @State private var activeRootSheet: RootSheet?
    @State private var activeRootCover: RootCover?

    @State private var playerProgress: CGFloat = 0
    @State private var dragDismissOffset: CGFloat = 0
    @State private var isTransitioning = false
    @StateObject private var miniPlayerVisibility = MiniPlayerVisibilityBridge()

    private var activeColorScheme: ColorScheme {
        appTheme.colorScheme ?? inheritedColorScheme
    }

    var body: some View {
        ZStack {
            TabView(selection: $selectedTab) {
                Tab(value: .home) {
                    HomeView(
                        mood: $mood,
                        notice: $homeNotice,
                        sceneVisible: !showingPlayer && activeRootSheet == nil && activeRootCover == nil && selectedTab == .home,
                        onOpenPlayer: { openPlayer() },
                        onOpenMusic: { selectedTab = .music },
                        onGoScenes: { activeRootSheet = .scenes }
                    )
                } label: {
                    Label {
                        Text("房间")
                    } icon: {
                        Image(systemName: "house")
                            .environment(\.symbolVariants, .none)
                    }
                }

                Tab(value: .music) {
                    ScenesFlowView(
                        onPlay: { track, queue in
                            player.selectTrack(track, in: queue, autoPlay: true)
                            openPlayer()
                        },
                        onOpenScene: { scene in
                            player.selectScene(scene, autoPlay: true)
                            openPlayer()
                        },
                        onOpenLibrary: { activeRootSheet = .library($0) }
                    )
                } label: {
                    Label {
                        Text("声景")
                    } icon: {
                        Image(systemName: "rectangle.split.2x2")
                            .environment(\.symbolVariants, .none)
                    }
                }

                Tab(value: .profile) {
                    RhythmView(
                        onOpenSettings: { activeRootSheet = .settings },
                        onOpenScience: { activeRootSheet = .science },
                        onOpenCheckIn: { activeRootCover = .checkIn },
                        onOpenPetSpace: { activeRootCover = .petSpace }
                    )
                } label: {
                    Label {
                        Text("手账")
                    } icon: {
                        Image(systemName: "book.closed")
                            .environment(\.symbolVariants, .none)
                    }
                }
            }
            .tint(Palette.sage)
            .tabBarMinimizeBehavior(.onScrollDown)
            .easyFreqBottomAccessory(isEnabled: true) {
                GlassMiniPlayerBar(
                    visibility: miniPlayerVisibility,
                    onOpen: openPlayer
                )
                .environmentObject(player)
            }
            .sheet(item: $activeRootSheet) { sheet in
                switch sheet {
                case .library(let page):
                    LibraryListView(page: page) { track in
                        player.selectTrack(track, autoPlay: true)
                        activeRootSheet = nil
                        openPlayer()
                    }
                    .environmentObject(player)
                    .preferredColorScheme(activeColorScheme)

                case .scenes:
                    ScenesFlowView(
                        onPlay: { track, queue in
                            player.selectTrack(track, in: queue, autoPlay: true)
                            activeRootSheet = nil
                            openPlayer()
                        },
                        onOpenScene: { scene in
                            player.selectScene(scene, autoPlay: true)
                            activeRootSheet = nil
                            openPlayer()
                        }
                    )
                    .environmentObject(player)
                    .environmentObject(petStore)
                    .preferredColorScheme(activeColorScheme)

                case .settings:
                    SettingsView()
                        .environmentObject(player)
                        .environmentObject(petStore)
                        .preferredColorScheme(activeColorScheme)

                case .science:
                    ScienceLibraryView(onPlay: { track in
                        player.selectTrack(track, autoPlay: true)
                    })
                    .environmentObject(player)
                    .preferredColorScheme(activeColorScheme)
                }
            }
            .fullScreenCover(item: $activeRootCover) { cover in
                switch cover {
                case .checkIn:
                    CheckInContainerView()
                        .environmentObject(player)
                        .preferredColorScheme(activeColorScheme)

                case .petSpace:
                    NavigationStack {
                        PetSpaceView(onClose: { activeRootCover = nil })
                            .environmentObject(petStore)
                            .environmentObject(player)
                    }
                    .preferredColorScheme(activeColorScheme)
                }
            }

            if showingPlayer {
                PlayerOverlayContainer(
                    player: player,
                    petStore: petStore,
                    homeNotice: $homeNotice,
                    colorScheme: activeColorScheme,
                    reduceMotion: reduceMotion,
                    playerProgress: $playerProgress,
                    dragDismissOffset: $dragDismissOffset,
                    isTransitioning: isTransitioning,
                    onClose: { closePlayer() },
                    onOpenJournal: {
                        selectedTab = .profile
                        closePlayer()
                    },
                    onInteractiveDismiss: { dragDistance in
                        completeInteractiveDismiss(dragDistance: dragDistance)
                    }
                )
                .zIndex(50)
            }
        }
        .onOpenURL { url in
            guard url.scheme == "easyfreq", url.host == "open-player" else { return }
            // The link may arrive while a ticket, wardrobe or system share sheet covers the window.
            let windowScene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                .first { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive }
            if let root = windowScene?.keyWindow?.rootViewController, root.presentedViewController != nil {
                root.dismiss(animated: false) { openPlayer() }
            } else {
                openPlayer()
            }
        }
    }

    private func openPlayer() {
        guard !showingPlayer else { return }
        miniPlayerVisibility.isHidden = true
        isTransitioning = true
        playerProgress = 0
        dragDismissOffset = 0
        showingPlayer = true

        // 与网页端 .player-overlay 一致的自底向上平滑滑入与渐显（cubic-bezier(0.22, 1, 0.36, 1)）
        DispatchQueue.main.async {
            let animation: Animation = reduceMotion
                ? .easeOut(duration: 0.22)
                : .timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.44)
            withAnimation(animation) {
                playerProgress = 1
            } completion: {
                isTransitioning = false
            }
        }
    }

    private func closePlayer() {
        guard showingPlayer, !isTransitioning else { return }
        isTransitioning = true

        let animation: Animation = reduceMotion
            ? .easeIn(duration: 0.20)
            : .timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.36)
        withAnimation(animation) {
            playerProgress = 0
            dragDismissOffset = 0
        } completion: {
            showingPlayer = false
            miniPlayerVisibility.isHidden = false
            isTransitioning = false
        }
    }

    private func completeInteractiveDismiss(dragDistance: CGFloat) {
        guard showingPlayer, !isTransitioning else { return }
        isTransitioning = true

        let animation: Animation = reduceMotion
            ? .easeIn(duration: 0.18)
            : .timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.32)
        withAnimation(animation) {
            dragDismissOffset = dragDistance
        } completion: {
            showingPlayer = false
            playerProgress = 0
            dragDismissOffset = 0
            miniPlayerVisibility.isHidden = false
            isTransitioning = false
        }
    }
}

// MARK: - 网页同款全屏自底向上滑入播放层容器

private struct PlayerOverlayContainer: View {
    @ObservedObject var player: CalmPlayer
    let petStore: PetStore
    @Binding var homeNotice: String
    let colorScheme: ColorScheme
    let reduceMotion: Bool
    @Binding var playerProgress: CGFloat
    @Binding var dragDismissOffset: CGFloat
    let isTransitioning: Bool
    let onClose: () -> Void
    let onOpenJournal: () -> Void
    let onInteractiveDismiss: (CGFloat) -> Void

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let origin = proxy.frame(in: .global).origin
            let fullSize = CGSize(
                width: proxy.size.width + insets.leading + insets.trailing,
                height: proxy.size.height + insets.top + insets.bottom
            )
            let dragDistance = max(fullSize.height * 0.55, 300)
            let effectiveProgress = min(
                playerProgress,
                max(0, min(1, 1 - dragDismissOffset / dragDistance))
            )
            let slideOffsetY = (1 - effectiveProgress) * fullSize.height * 1.04
            let overlayOpacity = min(1.0, Double(effectiveProgress) * 1.55)

            Color.clear
                .overlay(alignment: .topLeading) {
                    ZStack {
                        SessionView(
                            homeNotice: $homeNotice,
                            onClose: onClose,
                            onOpenJournal: onOpenJournal,
                            contentInsets: EdgeInsets(
                                top: insets.top,
                                leading: insets.leading,
                                bottom: insets.bottom,
                                trailing: insets.trailing
                            ),
                            isTransitioning: isTransitioning
                        )
                        .environmentObject(player)
                        .environmentObject(petStore)
                        .preferredColorScheme(colorScheme)
                    }
                    .frame(width: fullSize.width, height: fullSize.height, alignment: .topLeading)
                    .offset(x: -origin.x, y: -origin.y + slideOffsetY)
                    .opacity(overlayOpacity)
                    .allowsHitTesting(effectiveProgress > 0.82)
                    .gesture(
                        DragGesture(minimumDistance: 12)
                            .onChanged { value in
                                guard !isTransitioning else { return }
                                // 仅顶部区域向下滑动时收起，避免与窗玻璃擦雾冲突
                                guard value.startLocation.y < insets.top + 140,
                                      value.translation.height > 0,
                                      abs(value.translation.height) > abs(value.translation.width) * 1.1 else { return }
                                dragDismissOffset = max(0, value.translation.height)
                            }
                            .onEnded { value in
                                guard !isTransitioning else { return }
                                guard value.startLocation.y < insets.top + 140 else {
                                    dragDismissOffset = 0
                                    return
                                }
                                if value.translation.height > 110 || value.predictedEndTranslation.height > 180 {
                                    onInteractiveDismiss(dragDistance)
                                } else {
                                    withAnimation(
                                        reduceMotion
                                            ? .easeOut(duration: 0.20)
                                            : .timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.30)
                                    ) {
                                        dragDismissOffset = 0
                                    }
                                }
                            }
                    )
                }
        }
    }
}

private extension View {
    @ViewBuilder
    func easyFreqBottomAccessory<Accessory: View>(
        isEnabled: Bool,
        @ViewBuilder content: () -> Accessory
    ) -> some View {
        if #available(iOS 26.1, *) {
            self.tabViewBottomAccessory(isEnabled: isEnabled, content: content)
        } else if isEnabled {
            self.safeAreaInset(edge: .bottom, spacing: 4) {
                content()
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .padding(.horizontal, 12)
            }
        } else {
            self
        }
    }
}

// MARK: - Apple Music 风格液态玻璃迷你播放条

private struct GlassMiniPlayerBar: View {
    @EnvironmentObject private var player: CalmPlayer
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var visibility: MiniPlayerVisibilityBridge
    let onOpen: () -> Void

    private var miniTitle: String {
        if player.currentTrack.id == player.activeScene.tracks.first?.id {
            return player.activeScene.name
        }
        return player.currentTrack.title
    }

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onOpen) {
                HStack(spacing: 10) {
                    Group {
                        if let snapshot = BossSceneSnapshotCache.image(for: player.activeScene, colorScheme: colorScheme) {
                            Image(uiImage: snapshot)
                                .resizable()
                                .scaledToFill()
                        } else {
                            BossSceneArt(scene: player.activeScene, active: false, painterly: true)
                        }
                    }
                    .frame(width: 36, height: 36)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(Palette.text.opacity(0.10), lineWidth: 0.7)
                    )

                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(miniTitle)
                            .font(.bodyFont(13.5, weight: .semibold))
                            .foregroundStyle(Palette.text)
                            .lineLimit(1)
                        HStack(spacing: 4.5) {
                            if player.isPlaying {
                                Circle()
                                    .fill(Palette.sage)
                                    .frame(width: 5, height: 5)
                            }
                            Text(player.isPlaying ? player.activeScene.whisper : "点一下推开这扇窗")
                                .font(.bodyFont(10.5))
                                .foregroundStyle(Palette.muted)
                                .lineLimit(1)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("打开播放界面，\(miniTitle)")

            Button {
                HapticFeedback.light()
                player.playPause()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Palette.sage)
                    .frame(width: 34, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(player.isPlaying ? "暂停" : "播放")

            Button(action: player.nextTrack) {
                Image(systemName: "forward.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(player.canSkipTrack ? Palette.text.opacity(0.85) : Palette.text.opacity(0.25))
                    .frame(width: 30, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!player.canSkipTrack)
            .accessibilityLabel("下一首")
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 6)
        .opacity(visibility.isHidden ? 0 : 1)
    }
}

// MARK: - 此刻（首页）

enum Mood: String, CaseIterable, Identifiable {
    case relax, sleep, focus, accompany

    var id: String { rawValue }

    var label: String {
        switch self {
        case .relax: "松一松"
        case .sleep: "准备入睡"
        case .focus: "专心一会儿"
        case .accompany: "只是陪陪我"
        }
    }

    var icon: String {
        switch self {
        case .relax: "feather"
        case .sleep: "moon.stars"
        case .focus: "scope"
        case .accompany: "heart"
        }
    }

    var category: String {
        switch self {
        case .relax: "03 深度放松"
        case .sleep: "01 睡眠"
        case .focus: "02 专注"
        case .accompany: "04 雨声"
        }
    }
}

struct HomeView: View {
    @EnvironmentObject private var player: CalmPlayer
    @EnvironmentObject private var petStore: PetStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var weather: WeatherService
    @Binding var mood: Mood
    @Binding var notice: String
    let sceneVisible: Bool
    let onOpenPlayer: () -> Void
    let onOpenMusic: () -> Void
    let onGoScenes: () -> Void

    private enum HomeSheet: String, Identifiable {
        case weather
        case wardrobe
        case quickWindow
        case export

        var id: String { rawValue }
    }

    @State private var activeSheet: HomeSheet?
    @State private var externalCatBubble: String? = nil
    @AppStorage("quietflow.autoWeatherSync") private var autoWeatherSync = true

    private var greeting: (String, String) { HomeGreeting.parts }

    private var isStageAnimating: Bool {
        sceneVisible && scenePhase == .active && activeSheet == nil && !reduceMotion
    }

    private var activeScene: BossScene {
        player.activeScene
    }

    private var currentWeatherSnapshot: WeatherSnapshot? {
        if case .loaded(let snap, _) = weather.state {
            return snap
        }
        return nil
    }

    var body: some View {
        ZStack(alignment: .top) {
            TimelineView(.everyMinute) { tick in
                let lighting = RoomAmbientLighting(colorScheme: colorScheme,
                                                   weather: autoWeatherSync ? currentWeatherSnapshot : nil,
                                                   isLampOn: player.hearthLayerVolume > 0.05, date: tick.date)
                ZStack {
                    // 1. 全屏房间背景（居中窗框 + 隔板牛腿支架台灯唱片机 + 隔板正下方同步明信片框）
                    DynamicRoomBackdropView(
                        scene: activeScene,
                        stage: petStore.stage,
                        isPlaying: player.isPlaying,
                        isActive: isStageAnimating,
                        latestMemory: petStore.memories.first,
                        onTapPostcard: {
                            HapticFeedback.light()
                            activeSheet = .export
                        },
                        onSelectScene: selectBossScene,
                        weatherSnapshot: autoWeatherSync ? currentWeatherSnapshot : nil,
                        lighting: lighting,
                        onToggleLamp: {
                            player.toggleHearthLayer()
                            externalCatBubble = player.hearthLayerVolume > 0.05
                                ? "台灯亮起来了，屋里添了一点温暖微光 ♪"
                                : "先把台灯调暗，让眼睛歇一会儿。"
                        },
                        onTapWindow: {
                            HapticFeedback.light()
                            activeSheet = .quickWindow
                        }
                    )

                    // 2. 2D 橘白猫 Mikan 陪伴舞台（落在开阔橡木地板上，避开地上玩具）
                    CompanionCat2DStageView(
                        scene: activeScene,
                        isPlaying: player.isPlaying,
                        isActive: isStageAnimating,
                        lighting: lighting,
                        externalBubble: $externalCatBubble
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }

            // 3. 顶栏（对齐网页版磨砂乳白胶囊样式、晴雨温度与线框图标）
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 8) {
                    HStack(alignment: .center, spacing: 8) {
                        Text(greeting.0)
                            .font(.display(25, weight: .semibold))
                            .foregroundStyle(Palette.text)
                            .shadow(
                                color: colorScheme == .dark ? Color.black.opacity(0.35) : Palette.background.opacity(0.65),
                                radius: 4,
                                y: 1
                            )
                        weatherPill
                    }

                    Spacer(minLength: 6)

                    HStack(spacing: 6) {
                        Button {
                            HapticFeedback.light()
                            activeSheet = .quickWindow
                        } label: {
                            Text(activeScene.name)
                                .font(.bodyFont(11.5, weight: .semibold))
                                .foregroundStyle(Palette.text)
                                .padding(.horizontal, 11)
                                .frame(height: 34)
                                .contentShape(Capsule())
                                .warmGlassPill(in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("切换声景，当前\(activeScene.name)")

                        Button {
                            HapticFeedback.light()
                            activeSheet = .wardrobe
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "tshirt")
                                    .font(.system(size: 12.5, weight: .medium))
                                Text("衣橱")
                                    .font(.bodyFont(11.5, weight: .semibold))
                            }
                            .foregroundStyle(Palette.text)
                            .padding(.horizontal, 10)
                            .frame(height: 34)
                            .contentShape(Capsule())
                            .warmGlassPill(in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("打开小猫纪念衣橱")
                    }
                }

                Text(greeting.1)
                    .font(.bodyFont(12.5))
                    .foregroundStyle(Palette.text.opacity(0.78))
                    .shadow(
                        color: colorScheme == .dark ? Color.black.opacity(0.30) : Palette.background.opacity(0.65),
                        radius: 3,
                        y: 1
                    )
                    .lineLimit(1)
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
        }
        .onAppear {
            mood = HomeGreeting.autoMood
            weather.refresh()
            petStore.syncListeningEarnings(history: player.listeningHistory, currentSceneName: activeScene.name)
        }
        .onChange(of: player.isPlaying) { _, playing in
            if !playing {
                petStore.syncListeningEarnings(history: player.listeningHistory, currentSceneName: activeScene.name)
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .weather:
                weatherDetailSheet
                    .preferredColorScheme(colorScheme)

            case .wardrobe:
                CatWardrobeSheet()
                    .environmentObject(petStore)
                    .preferredColorScheme(colorScheme)
                    .presentationDetents([.medium, .large])

            case .quickWindow:
                quickWindowPickerSheet
                    .preferredColorScheme(colorScheme)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)

            case .export:
                RoomExportView(initialScene: activeScene)
                    .environmentObject(player)
                    .environmentObject(petStore)
                    .preferredColorScheme(colorScheme)
                    .presentationDragIndicator(.visible)
            }
        }
    }

    private func selectBossScene(_ chosen: BossScene) {
        player.selectScene(chosen, autoPlay: true)
    }

    private var quickWindowPickerSheet: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(BossScene.allCases) { item in
                            let selected = item == activeScene
                            Button {
                                HapticFeedback.light()
                                selectBossScene(item)
                                activeSheet = nil
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    BossSceneArt(scene: item, active: false, painterly: true)
                                        .frame(height: 76)
                                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                        .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                    Text(item.name)
                                        .font(.display(15.5, weight: .semibold))
                                        .foregroundStyle(Palette.text)
                                    Text(item.isSeasonal ? "季风限定窗景" : "核心陪伴窗景")
                                        .font(.bodyFont(11))
                                        .foregroundStyle(Palette.muted)
                                }
                                .padding(10)
                                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(selected ? Palette.sage : Palette.border, lineWidth: selected ? 1.6 : 0.9)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Button {
                        activeSheet = nil
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                            onOpenMusic()
                        }
                    } label: {
                        HStack {
                            Image(systemName: "slider.horizontal.3")
                            Text("去「声景」调整房间配方")
                                .font(.bodyFont(13, weight: .semibold))
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(Palette.sage)
                        .padding(14)
                        .paperCard(cornerRadius: 16, shadowRadius: 6)
                    }
                    .buttonStyle(.plain)
                }
                .padding(20)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("切换木窗声景")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { activeSheet = nil }
                        .foregroundStyle(Palette.sage)
                }
            }
        }
    }

    private func recommendedScene(for snapshot: WeatherSnapshot?) -> BossScene {
        guard let snapshot else {
            let h = Calendar.current.component(.hour, from: Date())
            return (h >= 21 || h < 6) ? .space : .sea
        }
        if snapshot.isRainy { return .rain }
        if snapshot.isSnowy { return .snow }
        if snapshot.code == 3 || snapshot.code == 45 || snapshot.code == 48 { return .forest }
        return snapshot.effectiveIsDay ? .sea : .space
    }

    private var chineseTimePeriodLabel: String {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case 5..<9: return "清晨"
        case 9..<12: return "上午"
        case 12..<18: return "午后"
        case 18..<22: return "傍晚"
        default: return "深夜"
        }
    }

    private var weatherPill: some View {
        Button {
            HapticFeedback.light()
            if case .idle = weather.state {
                weather.refresh()
            } else if case .failed = weather.state {
                weather.refresh()
            }
            activeSheet = .weather
        } label: {
            HStack(spacing: 4.5) {
                switch weather.state {
                case .loaded(let snapshot, _):
                    Image(systemName: snapshot.symbol)
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: 13))
                    Text("\(Int(snapshot.temperature.rounded()))°")
                        .font(.bodyFont(11.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.text)
                case .locating:
                    ProgressView()
                        .scaleEffect(0.55)
                case .denied:
                    Image(systemName: "location.slash")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.muted)
                default:
                    Image(systemName: "sun.max.fill")
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: 13))
                    Text("12°")
                        .font(.bodyFont(11.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.text)
                }
            }
            .padding(.horizontal, 10)
            .frame(minWidth: 50, minHeight: 34)
            .contentShape(Capsule())
            .warmGlassPill(in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("此刻天气")
    }

    private var weatherDetailSheet: some View {
        let snapshot = currentWeatherSnapshot
        let recScene = recommendedScene(for: snapshot)
        let titleLine: String = {
            if let snapshot {
                return "\(snapshot.city) \(Int(snapshot.temperature.rounded()))° \(snapshot.description)"
            }
            return "本地天气 · \(chineseTimePeriodLabel)"
        }()

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("此刻窗外天气")
                    .font(.display(21, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Spacer()
                Button("关闭") {
                    activeSheet = nil
                }
                .font(.bodyFont(13))
                .foregroundStyle(Palette.muted)
            }
            .padding(.top, 4)

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(titleLine)
                        .font(.display(24, weight: .semibold))
                        .foregroundStyle(Palette.text)
                    Spacer()
                    Text(chineseTimePeriodLabel)
                        .font(.bodyFont(12))
                        .foregroundStyle(Palette.muted)
                }

                Text("外面的天气刚刚好，橘子推荐你此刻推开「\(recScene.name)」的窗。")
                    .font(.bodyFont(12.5))
                    .foregroundStyle(Palette.muted)
                    .lineSpacing(4)

                Button {
                    HapticFeedback.light()
                    activeSheet = nil
                    player.selectScene(recScene, autoPlay: true)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                        onOpenPlayer()
                    }
                } label: {
                    Text("打开「\(recScene.name)」陪你听")
                        .font(.bodyFont(13, weight: .semibold))
                        .foregroundStyle(Color(red: 1.0, green: 0.992, blue: 0.984))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Palette.sage, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
            .padding(16)
            .paperCard(cornerRadius: 20)

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("跟随窗外真实天气变化")
                        .font(.bodyFont(13.5, weight: .semibold))
                        .foregroundStyle(Palette.text)
                    Text("下雨或降雪时，房间木窗与橘子穿搭会默契同步")
                        .font(.bodyFont(11.5))
                        .foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 8)
                Toggle("", isOn: $autoWeatherSync)
                    .labelsHidden()
                    .tint(Palette.sage)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .paperCard(cornerRadius: 18)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .background(Palette.background.ignoresSafeArea())
        .presentationDetents([.height(330), .medium])
        .presentationDragIndicator(.visible)
    }
}
