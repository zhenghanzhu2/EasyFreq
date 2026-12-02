import SwiftUI

// MARK: - 应用外壳

enum AppTab: CaseIterable, Hashable {
    case home
    case music
    case profile

    var title: String {
        switch self {
        case .home: "房间"
        case .music: "声景"
        case .profile: "手账"
        }
    }

    func icon(isSelected: Bool) -> String {
        switch self {
        case .home: isSelected ? "house.fill" : "house"
        case .music: "waveform"
        case .profile: isSelected ? "book.fill" : "book"
        }
    }
}

private enum RootSheet: Identifiable, Equatable {
    case library(LibraryPage)
    case scenes
    case science

    var id: String {
        switch self {
        case .library(let page): return "library-\(page.id)"
        case .scenes: return "scenes"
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
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var appTheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @AppStorage(LiquidGlassSettings.enabledKey) private var liquidGlassEnabled = true
    @AppStorage(LiquidGlassSettings.intensityKey) private var liquidGlassIntensity = LiquidGlassSettings.defaultIntensity
    @AppStorage("quietflow.hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @ScaledMetric(relativeTo: .body) private var tabIconSize = 20.0

    @State private var selectedTab: AppTab = .home
    @State private var showingPlayer = false
    @State private var mood: Mood = .relax
    @State private var homeNotice = ""
    @State private var activeRootSheet: RootSheet?
    @State private var activeRootCover: RootCover?
    @State private var solidBarIsCollapsed = false
    @State private var solidScrollStart: CGFloat?
    @State private var bottomSafeAreaInset: CGFloat = 0

    @State private var playerProgress: CGFloat = 0
    @State private var dragDismissOffset: CGFloat = 0
    @State private var isTransitioning = false
    @State private var isClosingPlayer = false
    @State private var transitionID = 0
    @StateObject private var miniPlayerVisibility = MiniPlayerVisibilityBridge()

    private var showingOnboarding: Bool {
        !hasCompletedOnboarding
    }

    private var usesGlass: Bool {
        LiquidGlassSettings.isActive(
            enabled: liquidGlassEnabled,
            intensity: liquidGlassIntensity,
            reduceTransparency: reduceTransparency
        )
    }

    private var nativeTabBarVisibility: Visibility { usesGlass ? .automatic : .hidden }

    var body: some View {
        ZStack {
            TabView(selection: $selectedTab) {
                Tab(value: .home) {
                    tabContent(.home, HomeView(
                        mood: $mood,
                        notice: $homeNotice,
                        sceneVisible: !showingPlayer && activeRootSheet == nil && activeRootCover == nil && selectedTab == .home && !showingOnboarding,
                        onboardingActive: showingOnboarding,
                        onOpenPlayer: { openPlayer() },
                        onOpenMusic: { selectedTab = .music },
                        onGoScenes: { activeRootSheet = .scenes }
                    ))
                } label: {
                    tabLabel(.home)
                }

                Tab(value: .music) {
                    tabContent(.music, ScenesFlowView(
                        onPlay: { track, queue in
                            player.selectTrack(track, in: queue, autoPlay: true)
                            openPlayer()
                        },
                        onOpenScene: { scene in
                            player.selectScene(scene, autoPlay: true)
                            openPlayer()
                        },
                        onOpenLibrary: { activeRootSheet = .library($0) }
                    ))
                } label: {
                    tabLabel(.music)
                }

                Tab(value: .profile) {
                    tabContent(.profile, RhythmView(
                        onOpenScience: { activeRootSheet = .science },
                        onOpenCheckIn: { activeRootCover = .checkIn },
                        onOpenPetSpace: { activeRootCover = .petSpace }
                    ))
                } label: {
                    tabLabel(.profile)
                }
            }
            .tint(Palette.sage)
            .tabBarMinimizeBehavior(.onScrollDown)
            .easyFreqBottomAccessory(isEnabled: usesGlass) {
                miniPlayer
            }
            .accessibilityHidden(showingPlayer || showingOnboarding)
            .sheet(item: $activeRootSheet) { sheet in
                switch sheet {
                case .library(let page):
                    LibraryListView(page: page) { track in
                        if page == .favorites {
                            player.playFavorites(startingAt: track, autoPlay: true)
                        } else {
                            player.selectTrack(track, autoPlay: true)
                        }
                        activeRootSheet = nil
                        openPlayer()
                    }
                    .environmentObject(player)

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

                case .science:
                    ScienceLibraryView(onPlay: { track in
                        player.selectTrack(track, autoPlay: true)
                    })
                    .environmentObject(player)
                }
            }
            .fullScreenCover(item: $activeRootCover) { cover in
                switch cover {
                case .checkIn:
                    CheckInContainerView()
                        .environmentObject(player)

                case .petSpace:
                    NavigationStack {
                        PetSpaceView(onClose: { activeRootCover = nil })
                            .environmentObject(petStore)
                            .environmentObject(player)
                    }
                }
            }

            if showingPlayer {
                PlayerOverlayContainer(
                    player: player,
                    petStore: petStore,
                    homeNotice: $homeNotice,
                    reduceMotion: reduceMotion,
                    playerProgress: $playerProgress,
                    dragDismissOffset: $dragDismissOffset,
                    isTransitioning: isTransitioning,
                    isClosing: isClosingPlayer,
                    onClose: { closePlayer() },
                    onOpenJournal: {
                        selectedTab = .profile
                        closePlayer()
                    },
                    onInteractiveDismiss: { dragDistance in
                        closePlayer(dragDistance: dragDistance)
                    }
                )
                .accessibilityAddTraits(.isModal)
                .zIndex(50)
            }

            if !homeNotice.isEmpty {
                VStack {
                    Button {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                            homeNotice = ""
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "ticket.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Palette.sage)
                            Text(homeNotice)
                                .font(.bodyFont(12.5, weight: .medium))
                                .foregroundStyle(Palette.text)
                                .lineLimit(2)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .warmGlassPill(in: Capsule())
                        .shadow(color: Palette.floatingShadow, radius: 10, y: 4)
                    }
                    .buttonStyle(.pressFeedback)
                    .padding(.horizontal, 20)
                    .padding(.top, 10)

                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(80)
            }

            if showingOnboarding {
                OnboardingView(
                    mode: .firstLaunch,
                    onComplete: { chosenScene in
                        player.selectScene(chosenScene, autoPlay: true)
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.42)) {
                            hasCompletedOnboarding = true
                        }
                    },
                    onSkip: {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.32)) {
                            hasCompletedOnboarding = true
                        }
                    }
                )
                .accessibilityAddTraits(.isModal)
                .transition(.opacity)
                .zIndex(100)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { bottomSafeAreaInset = $0 }
        .onChange(of: selectedTab == .home && !showingPlayer && activeRootSheet != .scenes, initial: true) { _, inLobby in
            player.setLobbyPlayback(inLobby)
        }
        .onChange(of: selectedTab) { _, _ in resetSolidBar() }
        .onChange(of: usesGlass) { _, _ in resetSolidBar() }
        .task(id: homeNotice) {
            guard !homeNotice.isEmpty else { return }
            do {
                try await Task.sleep(for: .seconds(3.2))
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
                    homeNotice = ""
                }
            } catch {}
        }
        #if DEBUG
        .onAppear {
            if ProcessInfo.processInfo.arguments.contains("-debugOpenPlayerSheet"), !showingPlayer {
                player.selectScene(.rain, autoPlay: false)
                playerProgress = 1
                showingPlayer = true
            }
        }
        #endif
        .onOpenURL { url in
            guard !showingOnboarding, url.scheme == "easyfreq", url.host == "open-player" else { return }
            activeRootSheet = nil
            activeRootCover = nil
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

    private func tabContent<Content: View>(_ tab: AppTab, _ content: Content) -> some View {
        content
            .toolbarVisibility(nativeTabBarVisibility, for: .tabBar)
            .environment(
                \.solidBarScrollObserver,
                (!usesGlass && tab == selectedTab && tab != .home) ? makeSolidBarScrollObserver() : nil
            )
            .safeAreaInset(edge: .bottom, spacing: usesGlass ? 0 : (hasHomeIndicator ? -9 : 4)) {
                if !usesGlass {
                    solidBottomBar
                }
            }
    }

    private func makeSolidBarScrollObserver() -> SolidBarScrollObserver {
        SolidBarScrollObserver(
            onPhaseChange: { old, phase, context in
                if phase == .tracking || (phase == .interacting && old != .tracking) {
                    solidScrollStart = context.geometry.contentOffset.y + context.geometry.contentInsets.top
                } else if phase == .idle {
                    solidScrollStart = nil
                }
            },
            onOffsetChange: { _, offset in
                guard let start = solidScrollStart else { return }
                if offset <= 0 {
                    setSolidBarCollapsed(false)
                } else if abs(offset - start) >= 24 {
                    solidScrollStart = offset
                    setSolidBarCollapsed(offset > start)
                }
            }
        )
    }

    private var hasHomeIndicator: Bool { bottomSafeAreaInset >= 20 }

    private func tabLabel(_ tab: AppTab) -> some View {
        Label {
            Text(tab.title)
        } icon: {
            Image(systemName: tab.icon(isSelected: selectedTab == tab))
                .environment(\.symbolVariants, .none)
        }
    }

    private var miniPlayer: some View {
        miniPlayerView(isCompact: false)
    }

    private func miniPlayerView(isCompact: Bool) -> some View {
        MiniPlayerBar(
            visibility: miniPlayerVisibility,
            isOnHomeTab: selectedTab == .home,
            isCompact: isCompact,
            onOpen: openPlayer
        )
        .environmentObject(player)
    }

    private var solidBottomBar: some View {
        TimelineView(.everyMinute) { tick in
            let useRoomDark = selectedTab == .home && appTheme.usesNightLighting(
                colorScheme: colorScheme,
                localTimeIsNight: RoomAmbientLighting.isNightTime(at: tick.date)
            )
            let effectiveScheme: ColorScheme = selectedTab == .home ? (useRoomDark ? .dark : .light) : colorScheme
            Group {
                if solidBarIsCollapsed {
                    HStack(spacing: 10) {
                        Button {
                            resetSolidBar()
                        } label: {
                            Image(systemName: selectedTab.icon(isSelected: true))
                                .font(.system(size: tabIconSize, weight: .medium))
                                .foregroundStyle(Palette.paperButtonFill)
                                .frame(width: 52, height: 52)
                                .background { solidTabBackground }
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.pressFeedback)
                        .accessibilityLabel("展开标签栏，当前\(selectedTab.title)")
                        miniPlayerView(isCompact: true)
                    }
                } else {
                    VStack(spacing: 8) {
                        miniPlayer
                        solidTabItems
                    }
                }
            }
            .environment(\.colorScheme, effectiveScheme)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .padding(.horizontal, 20)
            .padding(.bottom, hasHomeIndicator ? 2 : 8)
            // Follow the native floating bar's overlap with the home-indicator safe area.
            .offset(y: hasHomeIndicator ? 14 : 0)
        }
    }

    private var solidTabItems: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                let selected = selectedTab == tab
                Button {
                    selectedTab = tab
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.icon(isSelected: selected))
                            .font(.system(size: tabIconSize, weight: .medium))
                            .accessibilityHidden(true)
                        Text(tab.title)
                            .font(.caption2.weight(selected ? .semibold : .medium))
                    }
                    .foregroundStyle(selected ? Palette.paperButtonFill : Palette.text)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(selected ? Palette.kraftSoft : .clear, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.pressFeedback)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background { solidTabBackground }
    }

    private var solidTabBackground: some View {
        Capsule()
            .fill(Palette.surface)
            .shadow(color: Palette.floatingShadow, radius: 5, y: 2)
            .overlay {
                Capsule().strokeBorder(Palette.border, lineWidth: 1)
            }
    }

    private func setSolidBarCollapsed(_ collapsed: Bool) {
        guard solidBarIsCollapsed != collapsed else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.24)) {
            solidBarIsCollapsed = collapsed
        }
    }

    private func resetSolidBar() {
        solidScrollStart = nil
        setSolidBarCollapsed(false)
    }

    private func openPlayer() {
        guard !showingPlayer || isClosingPlayer else { return }
        transitionID += 1
        let id = transitionID
        isClosingPlayer = false
        isTransitioning = true
        miniPlayerVisibility.isHidden = true
        if !showingPlayer { playerProgress = 0 }
        showingPlayer = true
        DispatchQueue.main.async {
            guard transitionID == id else { return }
            let animation: Animation = reduceMotion
                ? .easeOut(duration: 0.12)
                : .timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.28)
            withAnimation(animation) {
                playerProgress = 1
                dragDismissOffset = 0
            } completion: {
                if transitionID == id { isTransitioning = false }
            }
        }
    }

    private func closePlayer(dragDistance: CGFloat? = nil) {
        guard showingPlayer, !isClosingPlayer else { return }
        transitionID += 1
        let id = transitionID
        isClosingPlayer = true
        isTransitioning = true
        let animation: Animation = reduceMotion
            ? .easeIn(duration: 0.12)
            : .timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.24)
        withAnimation(animation) {
            if let dragDistance {
                dragDismissOffset = dragDistance
            } else {
                playerProgress = 0
                dragDismissOffset = 0
            }
        } completion: {
            guard transitionID == id else { return }
            showingPlayer = false
            playerProgress = 0
            dragDismissOffset = 0
            miniPlayerVisibility.isHidden = false
            isClosingPlayer = false
            isTransitioning = false
        }
    }
}

// MARK: - 网页同款全屏自底向上滑入播放层容器

private struct PlayerOverlayContainer: View {
    @ObservedObject var player: CalmPlayer
    let petStore: PetStore
    @Binding var homeNotice: String
    let reduceMotion: Bool
    @Binding var playerProgress: CGFloat
    @Binding var dragDismissOffset: CGFloat
    let isTransitioning: Bool
    let isClosing: Bool
    let onClose: () -> Void
    let onOpenJournal: () -> Void
    let onInteractiveDismiss: (CGFloat) -> Void
    @GestureState private var activeDragDismissOffset: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let origin = proxy.frame(in: .global).origin
            let fullSize = CGSize(
                width: proxy.size.width + insets.leading + insets.trailing,
                height: proxy.size.height + insets.top + insets.bottom
            )
            let dragDistance = max(fullSize.height * 0.55, 300)
            let currentOffset = dragDismissOffset + activeDragDismissOffset
            let effectiveProgress = min(
                playerProgress,
                max(0, min(1, 1 - currentOffset / dragDistance))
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
                    }
                    .frame(width: fullSize.width, height: fullSize.height, alignment: .topLeading)
                    .offset(x: -origin.x, y: -origin.y + slideOffsetY)
                    .opacity(overlayOpacity)
                    .allowsHitTesting(!isClosing)
                    .gesture(
                        DragGesture(minimumDistance: 12)
                            .updating($activeDragDismissOffset) { value, state, _ in
                                guard !isClosing else { return }
                                // 仅顶部区域向下滑动时收起，避免与窗玻璃擦雾冲突
                                guard value.startLocation.y < insets.top + 140,
                                      value.translation.height > 0,
                                      abs(value.translation.height) > abs(value.translation.width) * 1.1 else {
                                    state = 0
                                    return
                                }
                                state = max(0, value.translation.height)
                            }
                            .onEnded { value in
                                guard !isClosing else { return }
                                guard value.startLocation.y < insets.top + 140,
                                      value.translation.height > 0,
                                      abs(value.translation.height) > abs(value.translation.width) * 1.1 else {
                                    dragDismissOffset = 0
                                    return
                                }
                                if value.translation.height > 110 || value.predictedEndTranslation.height > 180 {
                                    dragDismissOffset = max(0, value.translation.height)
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
        } else {
            self.tabViewBottomAccessory {
                if isEnabled {
                    content()
                }
            }
        }
    }
}

// MARK: - 迷你播放条

private struct MiniPlayerBar: View {
    @EnvironmentObject private var player: CalmPlayer
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var appTheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("quietflow.roomLampOn") private var roomLampOn = true
    @ObservedObject var visibility: MiniPlayerVisibilityBridge
    let isOnHomeTab: Bool
    var isCompact: Bool = false
    let onOpen: () -> Void

    var body: some View {
        TimelineView(.everyMinute) { tick in
            let useRoomDark = isOnHomeTab && appTheme.usesNightLighting(
                colorScheme: colorScheme,
                localTimeIsNight: RoomAmbientLighting.isNightTime(at: tick.date)
            )
            let effectiveScheme: ColorScheme = isOnHomeTab ? (useRoomDark ? .dark : .light) : colorScheme
            let dimOpacity: Double = (isOnHomeTab && !roomLampOn) ? (useRoomDark ? 0.16 : 0.06) : 0
            bar(isDark: effectiveScheme == .dark)
                .adaptiveGlass(in: Capsule(), interactive: false)
                .environment(\.colorScheme, effectiveScheme)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .overlay {
                    Capsule().fill(.black.opacity(dimOpacity))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.42), value: dimOpacity)
                .opacity(visibility.isHidden ? 0 : 1)
                .accessibilityHidden(visibility.isHidden)
        }
    }

    private func bar(isDark: Bool) -> some View {
        let ink = isDark
            ? Color(red: 0.961, green: 0.925, blue: 0.898)
            : Color(red: 0.216, green: 0.169, blue: 0.129)
        let muted = isDark
            ? Color(red: 0.667, green: 0.588, blue: 0.529)
            : Color(red: 0.498, green: 0.427, blue: 0.365)
        let accent = isDark
            ? Color(red: 0.920, green: 0.570, blue: 0.420)
            : Color(red: 0.800, green: 0.427, blue: 0.275)

        return HStack(spacing: 6) {
            Button(action: onOpen) {
                HStack(spacing: 10) {
                    DeferredArtwork(name: player.activeScene.artworkName, pixels: 320) {
                        BossSceneArt(scene: player.activeScene, active: false, painterly: true)
                    }
                    .frame(width: 36, height: 36)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(ink.opacity(0.10), lineWidth: 0.7)
                    )

                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(player.currentTrack.title)
                            .font(.bodyFont(13.5, weight: .semibold))
                            .foregroundStyle(ink)
                            .lineLimit(1)
                        HStack(spacing: 4.5) {
                            if player.isPlaying {
                                Circle()
                                    .fill(accent)
                                    .frame(width: 5, height: 5)
                            }
                            Text(player.isPlaying ? player.activeScene.whisper : "点一下推开这扇窗")
                                .font(.bodyFont(10.5))
                                .foregroundStyle(muted)
                                .lineLimit(1)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressFeedback)
            .accessibilityLabel("打开播放界面，\(player.currentTrack.title)")

            Button {
                HapticFeedback.light()
                player.playPause()
            } label: {
                Image(systemName: player.playButtonIcon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressFeedback)
            .accessibilityLabel(player.playButtonLabel)

            if !isCompact {
                Button(action: player.nextTrack) {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(player.canSkipTrack ? ink.opacity(0.85) : ink.opacity(0.25))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressFeedback)
                .disabled(!player.canSkipTrack)
                .accessibilityLabel("下一首")
            }
        }
        .padding(.horizontal, isCompact ? 10 : 13)
        .padding(.vertical, 2)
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
    @AppStorage("quietflow.roomLampOn") private var roomLampOn = true
    @EnvironmentObject private var petStore: PetStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var appTheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var weather: WeatherService
    @Binding var mood: Mood
    @Binding var notice: String
    let sceneVisible: Bool
    let onboardingActive: Bool
    let onOpenPlayer: () -> Void
    let onOpenMusic: () -> Void
    let onGoScenes: () -> Void

    private enum HomeSheet: String, Identifiable {
        case weather
        case wardrobe
        case music
        case quickWindow
        case export

        var id: String { rawValue }
    }

    @State private var activeSheet: HomeSheet?
    @State private var externalCatBubble: String? = nil
    @State private var playedRoomToy: RoomFloorToy?
    @State private var catSleeping = false
    @State private var curtainClosed = false
    @AppStorage("quietflow.autoWeatherSync") private var autoWeatherSync = true

    private var greeting: (String, String) { HomeGreeting.parts }

    private var isRoomVisible: Bool {
        sceneVisible && scenePhase == .active && activeSheet == nil
    }

    private var isStageAnimating: Bool { isRoomVisible && !reduceMotion }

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
        TimelineView(.everyMinute) { tick in
            let lighting = RoomAmbientLighting(theme: appTheme,
                                               colorScheme: colorScheme,
                                               weather: autoWeatherSync ? currentWeatherSnapshot : nil,
                                               isLampOn: roomLampOn, date: tick.date)
            ZStack(alignment: .top) {
                // 1. 全屏房间背景（居中窗框 + 隔板牛腿支架台灯唱片机 + 隔板正下方同步明信片框）
                DynamicRoomBackdropView(
                    scene: activeScene,
                    stage: petStore.stage,
                    isPlaying: player.isActivelyPlayingOrTransitioning,
                    isActive: isStageAnimating,
                    latestMemory: petStore.memories.first,
                    onTapPostcard: {
                        activeSheet = .export
                    },
                    onSelectScene: selectBossScene,
                    weatherSnapshot: autoWeatherSync ? currentWeatherSnapshot : nil,
                    lighting: lighting,
                    onToggleLamp: {
                        roomLampOn.toggle()
                        if roomLampOn {
                            externalCatBubble = "台灯亮了，屋里暖了一点 ♪"
                        } else {
                            externalCatBubble = lighting.isNight
                                ? "灯关了，我蜷起来陪你。"
                                : "台灯关了，我还在这儿陪你。"
                        }
                    },
                    onTapWindow: {
                        activeSheet = .quickWindow
                    },
                    onPlayToy: { toy in
                        playedRoomToy = toy
                    },
                    onToggleRecord: {
                        RoomSound.play(.needle)
                        player.playPause()
                    },
                    curtainClosed: curtainClosed,
                    onToggleCurtain: { curtainClosed.toggle() },
                    onCatchMeteor: { externalCatBubble = "我替你把愿望记下来啦" }
                )

                // 2. 2D 橘白猫 Mikan 陪伴舞台（落在开阔橡木地板上，避开地上玩具）
                CompanionCat2DStageView(
                    scene: activeScene,
                    isPlaying: player.isActivelyPlayingOrTransitioning,
                    isActive: isStageAnimating,
                    isVisible: isRoomVisible,
                    lighting: lighting,
                    externalBubble: $externalCatBubble,
                    playedRoomToy: $playedRoomToy,
                    isSleeping: $catSleeping,
                    onTapRadio: player.nextTrack
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // 3. 顶栏（对齐网页版磨砂乳白胶囊样式、晴雨温度与线框图标）
                let topInk = lighting.isNight
                    ? Color(red: 0.961, green: 0.925, blue: 0.898)
                    : Color(red: 0.216, green: 0.169, blue: 0.129)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .center, spacing: 0) {
                        HStack(alignment: .center, spacing: 8) {
                            Text(greeting.0)
                                .font(.display(25, weight: .semibold))
                                .foregroundStyle(topInk)
                                .shadow(
                                    color: lighting.isNight ? Color.black.opacity(0.35) : Palette.background.opacity(0.65),
                                    radius: 4,
                                    y: 1
                                )
                            weatherPill(isDark: lighting.isNight)
                        }
                        .fixedSize(horizontal: true, vertical: false)

                        Spacer(minLength: 6)

                        HStack(spacing: 6) {
                            CurrentTrackChip(title: player.currentTrack.title) {
                                HapticFeedback.light()
                                activeSheet = .music
                            }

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
                                .foregroundStyle(topInk)
                                .padding(.horizontal, 10)
                                .frame(height: 34)
                                .contentShape(Capsule())
                                .warmGlassPill(in: Capsule())
                                .fixedSize()
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.pressFeedback)
                            .accessibilityLabel("打开小猫纪念衣橱")
                        }
                    }

                    Text(greeting.1)
                        .font(.bodyFont(12.5))
                        .foregroundStyle(topInk.opacity(0.78))
                        .shadow(
                            color: lighting.isNight ? Color.black.opacity(0.30) : Palette.background.opacity(0.65),
                            radius: 3,
                            y: 1
                        )
                        .lineLimit(1)
                }
                .environment(\.colorScheme, lighting.isNight ? .dark : .light)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .padding(.horizontal, 20)
                .padding(.top, 4)
            }
        }
        .onAppear {
            mood = HomeGreeting.autoMood
            if !onboardingActive {
                weather.refreshIfNeeded()
            }
        }
        .onChange(of: onboardingActive) { _, isActive in
            if !isActive {
                weather.refreshIfNeeded()
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .weather:
                weatherDetailSheet

            case .wardrobe:
                CatWardrobeSheet()
                    .environmentObject(petStore)
                    .presentationDetents([.medium, .large])

            case .music:
                PlaybackQueueView(includesLibrary: true)
                    .environmentObject(player)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)

            case .quickWindow:
                quickWindowPickerSheet
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)

            case .export:
                RoomExportView(initialScene: activeScene)
                    .environmentObject(player)
                    .environmentObject(petStore)
                    .presentationDragIndicator(.visible)
            }
        }
    }

    private func selectBossScene(_ chosen: BossScene) {
        player.selectScene(chosen, autoPlay: true)
    }

    private var quickWindowPickerSheet: some View {
        NavigationStack {
            ResponsiveScrollView(showsIndicators: false) {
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
                                    BossSceneArt(scene: item, active: false, painterly: true, maxPixelSize: 320, defersArtwork: true)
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
                            .buttonStyle(.pressFeedback)
                        }
                    }

                    Button {
                        activeSheet = nil
                        onOpenMusic()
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
                    .buttonStyle(.pressFeedback)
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

    private func weatherPill(isDark: Bool) -> some View {
        let ink = isDark
            ? Color(red: 0.961, green: 0.925, blue: 0.898)
            : Color(red: 0.216, green: 0.169, blue: 0.129)
        let muted = isDark
            ? Color(red: 0.667, green: 0.588, blue: 0.529)
            : Color(red: 0.498, green: 0.427, blue: 0.365)

        return Button {
            HapticFeedback.light()
            switch weather.state {
            case .idle, .failed, .denied:
                weather.refresh(userInitiated: true)
            case .loaded:
                if weather.isCacheStale {
                    weather.refresh(userInitiated: true)
                }
            case .locating:
                break
            }
            activeSheet = .weather
        } label: {
            HStack(spacing: 4.5) {
                switch weather.state {
                case .loaded(let snapshot, _):
                    Image(systemName: snapshot.symbol)
                        .symbolRenderingMode(.hierarchical)
                        .font(.system(size: 13))
                        .foregroundStyle(
                            snapshot.effectiveIsDay && snapshot.code <= 1 ? Palette.honeyWarm : Palette.mistSlate
                        )
                    Text("\(Int(snapshot.temperature.rounded()))°")
                        .font(.bodyFont(11.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(ink)
                case .locating:
                    ProgressView()
                        .scaleEffect(0.55)
                case .denied:
                    Image(systemName: "location.slash")
                        .font(.system(size: 11))
                        .foregroundStyle(muted)
                default:
                    Image(systemName: "cloud")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(muted)
                }
            }
            .padding(.horizontal, 10)
            .frame(minWidth: 50, minHeight: 34)
            .contentShape(Capsule())
            .warmGlassPill(in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressFeedback)
        .accessibilityLabel(currentWeatherSnapshot.map {
            "此刻天气，\($0.city)\($0.description)，\(Int($0.temperature.rounded()))度"
        } ?? "此刻天气")
    }

    private var weatherDetailSheet: some View {
        let recommended = recommendedScene(for: currentWeatherSnapshot)
        return RoomWeatherSheet(
            state: weather.state,
            timeLabel: chineseTimePeriodLabel,
            recommended: recommended,
            isRefreshing: weather.isRefreshing,
            followsWeather: $autoWeatherSync,
            onRefresh: { weather.refresh(userInitiated: true) },
            onPlay: {
                HapticFeedback.light()
                activeSheet = nil
                player.selectScene(recommended, autoPlay: true)
                onOpenPlayer()
            }
        )
    }
}
