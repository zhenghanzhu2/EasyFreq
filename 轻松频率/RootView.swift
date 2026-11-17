import SwiftUI

// MARK: - 应用外壳

private enum HomeChromeLayout {
    static let navigationHeight: CGFloat = 72
    static let navigationBottomPadding: CGFloat = 4
    static let contentBottomSpacing: CGFloat = 14
    static let navigationReserve: CGFloat = navigationHeight + navigationBottomPadding + contentBottomSpacing
    static let miniPlayerHeight: CGFloat = 58
    static let miniPlayerSpacing: CGFloat = 5
    static let pageBottomReserve: CGFloat = navigationReserve + miniPlayerHeight + miniPlayerSpacing
    static let drawerHeaderHeight: CGFloat = 64
}

struct RootView: View {
    @EnvironmentObject private var player: CalmPlayer
    @EnvironmentObject private var petStore: PetStore
    @Environment(\.colorScheme) private var inheritedColorScheme
    @AppStorage("quietflow.appearance") private var appTheme: AppTheme = .dark
    @State private var selectedTab = 0
    @State private var showingPlayer = false
    @State private var mood: Mood = .relax
    @State private var homeNotice = ""
    @State private var activeLibraryPage: LibraryPage?
    @State private var showingSettings = false
    @State private var showingScience = false
    @State private var showingCheckIn = false
    @State private var showingPet = false
    @State private var showingScenes = false
    @State private var setupScreen: SetupScreen?

    private var activeColorScheme: ColorScheme {
        appTheme.colorScheme ?? inheritedColorScheme
    }

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()
            if showingPlayer {
                SessionView(homeNotice: $homeNotice, onClose: {
                    withAnimation(.spring(response: 0.42)) { showingPlayer = false }
                })
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                ZStack(alignment: .bottom) {
                    Group {
                        switch selectedTab {
                        case 1:
                            PetSpaceView(onOpenScenes: { showingScenes = true })
                                .environmentObject(petStore)
                        case 2:
                            RhythmView(
                                onPlay: { track, queue in
                                    player.selectTrack(track, in: queue)
                                    showingPlayer = true
                                },
                                onOpenLibrary: { activeLibraryPage = $0 },
                                onOpenSettings: { showingSettings = true },
                                onOpenScience: { showingScience = true },
                                onOpenCheckIn: { showingCheckIn = true }
                            )
                        default:
                            HomeView(
                                mood: $mood,
                                notice: $homeNotice,
                                sceneVisible: !showingSettings && !showingScenes && activeLibraryPage == nil,
                                onOpenPlayer: { showingPlayer = true },
                                onGoScenes: { showingScenes = true },
                                onOpenSettings: { showingSettings = true },
                                onOpenPet: { selectedTab = 1 }
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        // 首页抽屉自带导航占位；其他页按同一底栏的实际高度预留内容空间。
                        Color.clear.frame(height: selectedTab == 0 ? 0 : HomeChromeLayout.pageBottomReserve)
                    }
                    VStack(spacing: 0) {
                        // 首页底部卡自带播放行，不再叠全局迷你播放条
                        if selectedTab != 0 {
                            miniPlayer
                        }
                        bottomNav
                    }
                    // 三个页面共用安全区底边，迷你播放条只向上增加高度。
                }
                .transition(.opacity)
            }
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.9), value: showingPlayer)
        .sheet(item: $activeLibraryPage) { page in
            LibraryListView(page: page) { track in
                player.selectTrack(track)
                activeLibraryPage = nil
                showingPlayer = true
            }
            .environmentObject(player)
            .preferredColorScheme(activeColorScheme)
        }
        .sheet(isPresented: $showingScenes) {
            ScenesFlowView(onPlay: { track, queue in
                player.selectTrack(track, in: queue)
                showingScenes = false
                showingPlayer = true
            })
            .preferredColorScheme(activeColorScheme)
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView()
                .environmentObject(player)
                .preferredColorScheme(activeColorScheme)
        }
        .sheet(isPresented: $showingScience) {
            ScienceLibraryView(onPlay: { track in
                player.selectTrack(track)
                if !player.isPlaying { player.playPause() }
            })
            .environmentObject(player)
            .preferredColorScheme(activeColorScheme)
        }
        .fullScreenCover(isPresented: $showingCheckIn) {
            CheckInContainerView()
                .environmentObject(player)
                .preferredColorScheme(activeColorScheme)
        }
        .fullScreenCover(isPresented: $showingPet) {
            SongSongView()
                .environmentObject(player)
                .preferredColorScheme(activeColorScheme)
        }
        .fullScreenCover(item: $setupScreen) { screen in
            Group {
                switch screen {
                case .sleep:
                    SleepSetupView(onBack: { setupScreen = nil }) {
                        setupScreen = nil
                        showingPlayer = true
                    }
                case .focus:
                    FocusSetupView(onBack: { setupScreen = nil }) {
                        setupScreen = nil
                        showingPlayer = true
                    }
                }
            }
            .environmentObject(player)
            .preferredColorScheme(activeColorScheme)
        }
    }

    // MARK: 迷你播放条（保留功能，换老板版语言）

    private var miniPlayer: some View {
        HStack(spacing: 8) {
            Button {
                showingPlayer = true
            } label: {
                HStack(spacing: 11) {
                    TrackArtwork(track: player.currentTrack, size: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(player.currentTrack.title)
                            .font(.bodyFont(14, weight: .medium))
                            .lineLimit(1)
                        Text(player.isPlaying ? "声音正在陪你" : player.currentTrack.scene)
                            .font(.bodyFont(11))
                            .foregroundStyle(Palette.text.opacity(0.6))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("打开播放界面，\(player.currentTrack.title)")

            Button {
                player.playPause()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Palette.sage)
                    .frame(width: 38, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(player.isPlaying ? "暂停" : "播放")

            Button(action: player.nextTrack) {
                Image(systemName: "forward.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(player.canSkipTrack ? Palette.text : Palette.text.opacity(0.25))
                    .frame(width: 34, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!player.canSkipTrack)
            .accessibilityLabel("下一首")
        }
        .foregroundStyle(Palette.text)
        .padding(.horizontal, 14)
        .frame(height: HomeChromeLayout.miniPlayerHeight)
        .background(navMaterial(cornerRadius: 29))
        .padding(.horizontal, 16)
        .padding(.bottom, HomeChromeLayout.miniPlayerSpacing)
    }

    // MARK: 底部导航（首页 / 宠物空间 / 我的）

    private var bottomNav: some View {
        HStack(spacing: 4) {
            tabItem(icon: "house.fill", label: "首页", index: 0)
            tabItem(icon: "pawprint.fill", label: "宠物空间", index: 1)
            tabItem(icon: "person.fill", label: "我的", index: 2)
        }
        .padding(6)
        .frame(height: HomeChromeLayout.navigationHeight)
        .background(navMaterial(cornerRadius: 26))
        .padding(.horizontal, 16)
        .padding(.bottom, HomeChromeLayout.navigationBottomPadding)
    }

    private func tabItem(icon: String, label: String, index: Int) -> some View {
        Button {
            selectedTab = index
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: selectedTab == index ? .semibold : .regular))
                Text(label)
                    .font(.bodyFont(11, weight: selectedTab == index ? .semibold : .regular))
            }
            .foregroundStyle(selectedTab == index ? Palette.sage : Palette.text.opacity(0.6))
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background {
                if selectedTab == index {
                    RoundedRectangle(cornerRadius: 20)
                        .fill(Palette.sage.opacity(0.13))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func navMaterial(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return ZStack {
            shape.fill(.regularMaterial)
            shape.fill(Palette.surface.opacity(0.72))
        }
        .overlay(shape.stroke(Palette.border, lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
    }
}

// MARK: - 此刻（首页，对齐老板版）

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

private struct MoodCopy {
    let greeting: String
    let title: String
    let note: String
    let cta: String
}

private let moodCopy: [Mood: MoodCopy] = [
    .relax: MoodCopy(
        greeting: "今天也辛苦了",
        title: "把紧绷，慢慢放下。",
        note: "小频为你留了三分钟。不用深呼吸得很标准，只要按照自己的节奏。",
        cta: "开始 3 分钟松弛"
    ),
    .sleep: MoodCopy(
        greeting: "夜已经安静了",
        title: "今晚，不用急着睡着。",
        note: "先把明天放到一边。声音会陪你慢慢降速，然后在合适的时候退场。",
        cta: "进入睡前降落"
    ),
    .focus: MoodCopy(
        greeting: "留一点时间给自己",
        title: "这一刻，只做眼前的事。",
        note: "没有消息，没有突然的旋律。稳定的声音会替你守住这段空间。",
        cta: "布置专注空间"
    ),
    .accompany: MoodCopy(
        greeting: "什么都不说，也可以",
        title: "我在这里，陪你待一会儿。",
        note: "不需要描述心情，也不需要马上好起来。你可以只听一会儿海。",
        cta: "让小频陪我一会儿"
    ),
]

struct HomeView: View {
    @EnvironmentObject private var player: CalmPlayer
    @EnvironmentObject private var petStore: PetStore
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var weather = WeatherService()
    @Binding var mood: Mood
    @Binding var notice: String
    let sceneVisible: Bool
    let onOpenPlayer: () -> Void
    let onGoScenes: () -> Void
    let onOpenSettings: () -> Void
    let onOpenPet: () -> Void

    @State private var showWeatherDetail = false
    @State private var sheetExpanded = false
    @GestureState(resetTransaction: Transaction(animation: .spring(response: 0.38, dampingFraction: 1)))
    private var dragOffset: CGFloat = 0

    /// 当前时段心情对应的场景（该板块第一首）
    private var sceneTrack: SoundTrack {
        let tracks = SoundTrack.all.filter { $0.category == mood.category }
        return tracks.first ?? player.currentTrack
    }

    private var greeting: (String, String) { HomeGreeting.parts }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                // 小猫在控件下方。优先级：实时 3D（RealityKit 渲染）→ 离线渲染视频 → 2D 兜底。
                if Bundle.main.url(forResource: "cat_GroundedWalk", withExtension: "usdz", subdirectory: "Cat3D") != nil
                    || Bundle.main.url(forResource: "Cat_Low_Poly", withExtension: "usdz", subdirectory: "Cat3D") != nil
                    || Bundle.main.url(forResource: "cat_Idle", withExtension: "usdz", subdirectory: "Cat3D") != nil {
                    RealtimeCatRoomView(isActive: sceneVisible && scenePhase == .active && !sheetExpanded && !showWeatherDetail)
                        .frame(width: geo.size.width, height: geo.size.height)
                } else if Bundle.main.url(forResource: "kitten_idle", withExtension: "mov", subdirectory: "Photoreal") != nil {
                    PhotorealPetRoomView(
                        isActive: sceneVisible && scenePhase == .active && !sheetExpanded && !showWeatherDetail,
                        onCatTap: { petStore.pat() }
                    )
                    .frame(width: geo.size.width, height: geo.size.height)
                } else {
                    PetRoomView(store: petStore)
                        .frame(width: geo.size.width, height: geo.size.height)
                }

                // 顶部栏：品牌 + 天气 + 设置
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10) {
                        BrandView()
                        Spacer()
                        weatherPill
                        Button(action: onOpenSettings) {
                            Image(systemName: "gearshape.fill")
                                .font(.system(size: 15))
                                .foregroundStyle(Palette.text.opacity(0.85))
                                .frame(width: 34, height: 34)
                                .background(Palette.surface.opacity(0.72), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("设置")
                    }
                    .frame(height: 40)

                    // 问候
                    VStack(alignment: .leading, spacing: 3) {
                        Text(greeting.0)
                            .font(.bodyFont(12))
                            .foregroundStyle(Palette.text.opacity(0.75))
                        Text(greeting.1)
                            .font(.display(20))
                            .foregroundStyle(Palette.text)
                    }
                    .padding(.top, 6)
                }
                .padding(.horizontal, 22)
                .padding(.top, 8)

                // 名牌（右上）
                .overlay(alignment: .topTrailing) {
                    Button(action: onOpenPet) {
                        PetNamePlate()
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("打开宠物空间")
                    .padding(.top, 148)
                    .padding(.trailing, 22)
                }

            }
            // 底部功能抽屉：默认半隐藏，上拉展开（放 overlay 里，不撑大页面布局）
            .overlay(alignment: .bottom) {
                bottomSheet(geo: geo)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .background {
                // 背景单独使用全屏坐标；猫、抽屉和顶部控件仍使用安全区坐标。
                GeometryReader { backdrop in
                    bundleArtwork("art-room")
                        .resizable()
                        .scaledToFill()
                        .frame(width: backdrop.size.width, height: backdrop.size.height)
                        .clipped()
                        .overlay(alignment: .top) {
                            LinearGradient(
                                colors: [Color.black.opacity(0.35), .clear],
                                startPoint: .top, endPoint: .bottom
                            )
                            .frame(height: 170)
                        }
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }
        }
        .onAppear {
            mood = HomeGreeting.autoMood
            weather.refresh()
            petStore.syncListeningEarnings(history: player.listeningHistory)
        }
        .onReceive(player.$elapsed) { _ in
            petStore.syncListeningEarnings(history: player.listeningHistory)
        }
        .sheet(isPresented: $showWeatherDetail) {
            weatherDetailSheet
        }
    }

    // MARK: 底部可拉抽屉

    private func toggleSheet() {
        withAnimation(.spring(response: 0.38, dampingFraction: 1)) {
            sheetExpanded.toggle()
        }
    }

    private func bottomSheet(geo: GeometryProxy) -> some View {
        // 把手、摘要和导航分别占位，不让悬浮导航覆盖抽屉的正文。
        let collapsedHeight = HomeChromeLayout.drawerHeaderHeight + HomeChromeLayout.navigationReserve
        let expandedHeight = max(collapsedHeight, min(540, geo.size.height - 12))
        let restingHeight = sheetExpanded ? expandedHeight : collapsedHeight
        let visibleHeight = min(expandedHeight, max(collapsedHeight, restingHeight - dragOffset))
        let shape = UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26)
        let headerDrag = DragGesture(coordinateSpace: .global)
            .updating($dragOffset) { value, offset, transaction in
                transaction.animation = nil
                offset = value.translation.height
            }
            .onEnded { value in
                let travel = expandedHeight - collapsedHeight
                withAnimation(.spring(response: 0.38, dampingFraction: 1)) {
                    if sheetExpanded {
                        sheetExpanded = !(value.predictedEndTranslation.height > 140 || value.translation.height > travel * 0.35)
                    } else {
                        sheetExpanded = value.predictedEndTranslation.height < -140 || value.translation.height < -travel * 0.35
                    }
                }
            }

        return VStack(spacing: 0) {
            HomeBottomCardHeader(isExpanded: sheetExpanded, onToggle: toggleSheet)
                .frame(height: HomeChromeLayout.drawerHeaderHeight)
                .fixedSize(horizontal: false, vertical: true)
                .simultaneousGesture(headerDrag)

            ScrollView {
                HomeBottomCard(
                    notice: $notice,
                    sceneTrack: sceneTrack,
                    onContinue: continueListening,
                    onGoScenes: onGoScenes,
                    onOpenPlayer: onOpenPlayer
                )
                .padding(.top, 8)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .scrollDisabled(!sheetExpanded)
            .allowsHitTesting(sheetExpanded)
            .accessibilityHidden(!sheetExpanded)
            .padding(.bottom, HomeChromeLayout.navigationReserve)
        }
        .frame(height: visibleHeight, alignment: .top)
        .clipShape(shape)
        .background {
            shape.fill(Palette.surface)
                .ignoresSafeArea(edges: .bottom)
        }
        .shadow(color: .black.opacity(0.22), radius: 24, y: -6)
    }

    /// 顶栏天气胶囊
    private var weatherPill: some View {
        Button {
            showWeatherDetail = true
        } label: {
            HStack(spacing: 4) {
                switch weather.state {
                case .loaded(let snapshot, _):
                    Image(systemName: snapshot.symbol)
                        .font(.system(size: 13))
                    Text("\(Int(snapshot.temperature.rounded()))°")
                        .font(.bodyFont(12, weight: .medium))
                case .locating:
                    ProgressView()
                        .scaleEffect(0.55)
                case .denied:
                    Image(systemName: "location.slash")
                        .font(.system(size: 12))
                default:
                    Image(systemName: "cloud.sun")
                        .font(.system(size: 12))
                }
            }
            .foregroundStyle(Palette.text.opacity(0.8))
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Palette.surface.opacity(0.72), in: Capsule())
            .overlay(Capsule().stroke(Palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("此刻天气")
    }

    /// 天气详情（底部弹层）
    private var weatherDetailSheet: some View {
        VStack(spacing: 0) {
            HStack {
                Text("此刻环境")
                    .font(.bodyFont(14, weight: .medium))
                    .foregroundStyle(Palette.text)
                Spacer()
                Button {
                    weather.refresh()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.sage)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 4)

            ContextCardView(service: weather) { category in
                showWeatherDetail = false
                guard let track = SoundTrack.all.first(where: { $0.category == category }) else { return }
                player.selectTrack(track)
                if !player.isPlaying { player.playPause() }
                onOpenPlayer()
            }
            Spacer()
        }
        .padding(18)
        .background(Palette.background)
        .presentationDetents([.height(330)])
    }

    /// 「继续听一会儿」：播放当前时段对应的场景
    private func continueListening() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        player.selectTrack(sceneTrack)
        if !player.isPlaying { player.playPause() }
    }
}

// MARK: - 番茄钟圆环（松松居中，划动调时长）

struct TimerRingView: View {
    @Binding var minutes: Int
    let onTapPet: () -> Void

    private let size: CGFloat = 296
    private var center: CGFloat { size / 2 }
    /// 选值弧半径（介于装饰环之间）
    private let arcRadius: CGFloat = 126
    /// 时长 → 角度：12 点方向为起点，顺时针
    private var angleForSelection: Angle {
        let progress = Double(minutes - 3) / 57.0
        return .degrees(progress * 360)
    }

    @State private var petPose: PetActivity = .sitting
    @State private var breathe: CGFloat = 1
    @State private var bobA: CGFloat = 0
    @State private var bobB: CGFloat = 0

    private let poseTimer = Timer.publish(every: 4.6, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            // 同心装饰环
            ForEach([146, 137, 93, 84], id: \.self) { r in
                Circle()
                    .stroke(Palette.border.opacity(0.7), lineWidth: 1)
                    .frame(width: r * 2, height: r * 2)
            }

            // 选值弧：从 12 点顺时针到当前时长
            ArcShape(endAngle: angleForSelection)
                .stroke(Palette.sage, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .frame(width: arcRadius * 2, height: arcRadius * 2)

            // 弧末端圆点
            Circle()
                .fill(Palette.sage)
                .frame(width: 10, height: 10)
                .offset(y: -arcRadius)
                .rotationEffect(angleForSelection)

            // 12 点固定小刻点
            Circle()
                .fill(Palette.text.opacity(0.4))
                .frame(width: 5, height: 5)
                .offset(y: -146)

            // 时长刻度标签
            ForEach([(3, 210), (10, 268), (25, 330)], id: \.0) { value, deg in
                Text("\(value)m")
                    .font(.bodyFont(11, weight: .medium))
                    .foregroundStyle(minutes == value ? Palette.sage : Palette.text.opacity(0.5))
                    .offset(y: -137)
                    .rotationEffect(.degrees(Double(deg)))
            }

            // 顶部当前值
            Text("\(minutes)m")
                .font(.display(16))
                .foregroundStyle(Palette.text)
                .offset(y: -172)

            // 中心松松（呼吸 + 偶尔换姿势，点一下去互动）
            Image(petPose.imageName)
                .resizable()
                .scaledToFit()
                .frame(width: 118, height: 118)
                .scaleEffect(breathe)
                .shadow(color: Palette.sage.opacity(0.25), radius: 12, y: 6)
                .onTapGesture(perform: onTapPet)
                .accessibilityLabel("和松松聊聊，让它为你推荐")
                .onReceive(poseTimer) { _ in
                    withAnimation(.easeInOut(duration: 0.35)) {
                        petPose = PetActivity.idlePoses.randomElement() ?? .sitting
                    }
                }

            // 漂浮小装饰：雨滴（右上）与木屋（左下）
            floatingBadge(icon: "cloud.rain.fill", angle: 52, radius: 146, bob: bobA)
            floatingBadge(icon: "house.fill", angle: 208, radius: 146, bob: bobB)
        }
        .frame(width: size, height: size)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let dx = value.location.x - center
                    let dy = value.location.y - center
                    var deg = atan2(dx, -dy) * 180 / .pi
                    if deg < 0 { deg += 360 }
                    let m = 3 + Int((deg / 360 * 57).rounded())
                    let clamped = min(60, max(3, m))
                    if clamped != minutes {
                        minutes = clamped
                        let s = UISelectionFeedbackGenerator()
                        s.selectionChanged()
                    }
                }
        )
        .onAppear {
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                breathe = 1.045
            }
            withAnimation(.easeInOut(duration: 3.1).repeatForever(autoreverses: true)) {
                bobA = 7
            }
            withAnimation(.easeInOut(duration: 3.7).repeatForever(autoreverses: true)) {
                bobB = -6
            }
        }
    }

    private func floatingBadge(icon: String, angle: Double, radius: CGFloat, bob: CGFloat) -> some View {
        Image(systemName: icon)
            .font(.system(size: 15))
            .foregroundStyle(Palette.sage)
            .frame(width: 40, height: 40)
            .background(
                Circle()
                    .fill(Palette.background.opacity(0.9))
                    .shadow(color: Palette.sage.opacity(0.18), radius: 8, y: 3)
            )
            .overlay(Circle().stroke(Palette.border, lineWidth: 1))
            .offset(y: -radius + bob)
            .rotationEffect(.degrees(angle))
    }
}

/// 从 12 点方向顺时针绘制的圆弧
private struct ArcShape: Shape {
    var endAngle: Angle

    var animatableData: Double {
        get { endAngle.degrees }
        set { endAngle = .degrees(newValue) }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        path.addArc(
            center: center,
            radius: min(rect.width, rect.height) / 2,
            startAngle: .degrees(-90),
            endAngle: .degrees(-90) + endAngle,
            clockwise: false
        )
        return path
    }
}

// MARK: - 长按融入此刻

struct ImmersionButton: View {
    let action: () -> Void
    @State private var pressing = false

    var body: some View {
        Text("长按融入此刻 🌿")
            .font(.bodyFont(15, weight: .medium))
            .foregroundStyle(pressing ? Palette.background : Palette.text)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(pressing ? Palette.sage : Palette.surface.opacity(0.45), in: Capsule())
            .overlay(Capsule().stroke(pressing ? Color.clear : Palette.border, lineWidth: 1))
            .scaleEffect(pressing ? 0.97 : 1)
            .animation(.easeOut(duration: 0.18), value: pressing)
            .contentShape(Capsule())
            .gesture(
                LongPressGesture(minimumDuration: 0.55)
                    .onChanged { pressing = $0 }
                    .onEnded { _ in
                        pressing = false
                        action()
                    }
            )
    }
}

// MARK: - 养成系松松（在首页溜达的小狗）
// PetActivity 定义在 SongSongView.swift，两个页面共用

struct RoamingPetView: View {
    let onTap: () -> Void

    @State private var activity: PetActivity = PetActivity.idlePoses.randomElement() ?? .sitting
    @State private var x: CGFloat = 0
    @State private var facingRight = true
    @State private var walkFrame = 0
    @State private var bob: CGFloat = 0

    // 换姿势的连贯过渡：下蹲预备 → 换图 → 弹回
    @State private var squash: CGFloat = 1
    @State private var dip: CGFloat = 0
    @State private var lean: Double = 0
    // 待机呼吸浮动
    @State private var breathe: CGFloat = 1

    private let petSize: CGFloat = 74
    /// 车道收窄：让松松始终在播放按钮左侧活动，不挡按钮
    private var laneWidth: CGFloat { UIScreen.main.bounds.width - 198 }

    private let walkTimer = Timer.publish(every: 0.13, on: .main, in: .common).autoconnect()

    private var currentImage: String {
        switch activity {
        case .walking: return "PetWalk\(walkFrame + 1)"
        case .running: return "PetRunning"
        case .sitting: return "PetHero"
        case .waving: return "PetWave"
        case .lying: return "PetLying"
        case .rolling: return "PetRolling"
        case .stretching: return "PetStretching"
        case .begging: return "PetBegging"
        case .wink: return "PetWink"
        case .tilt: return "PetTilt"
        case .napping: return "PetCurled"
        }
    }

    var body: some View {
        Image(currentImage)
            .resizable()
            .scaledToFit()
            .frame(height: activity == .lying || activity == .napping ? petSize * 0.72 : petSize)
            .animation(.spring(response: 0.4, dampingFraction: 0.7), value: activity)
            .scaleEffect(breathe)
            .scaleEffect(x: (facingRight ? -1 : 1) * (1 + (1 - squash) * 0.9), y: squash)
            .rotationEffect(.degrees(lean))
            .offset(x: x, y: bob + dip)
            .shadow(color: .black.opacity(0.28), radius: 8, y: 4)
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)
            .accessibilityLabel("松松")
            .accessibilityHint("点一下和松松互动")
            .onAppear {
                withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) {
                    breathe = 1.02
                }
                Task { await behave() }
            }
            .onReceive(walkTimer) { _ in
                switch activity {
                case .walking:
                    walkFrame = (walkFrame + 1) % 2
                    bob = walkFrame == 1 ? -3 : 0
                case .running:
                    bob = bob == 0 ? -5 : 0
                default:
                    bob = 0
                }
            }
    }

    /// 连贯换姿势：下蹲蓄力 → 最低点换图 → 弹回（像真动物调整身体的动作）
    private func morph(to newActivity: PetActivity) async {
        guard newActivity != activity else { return }
        withAnimation(.easeIn(duration: 0.15)) {
            squash = 0.85
            dip = 5
            lean = -4
        }
        try? await Task.sleep(nanoseconds: 150_000_000)
        activity = newActivity
        withAnimation(.spring(response: 0.42, dampingFraction: 0.58)) {
            squash = 1
            dip = 0
            lean = 0
        }
        try? await Task.sleep(nanoseconds: 420_000_000)
    }

    /// 行为循环：溜达/小跑 → 随机姿势（坐下、挥手、趴下、打滚、伸懒腰、拜拜、眨眼、歪头、打盹）
    private func behave() async {
        try? await Task.sleep(nanoseconds: 1_200_000_000)
        while !Task.isCancelled {
            let roll = Double.random(in: 0...1)
            if roll < 0.42 {
                await stroll(running: false)
            } else if roll < 0.58 {
                await stroll(running: true)
            } else {
                await morph(to: PetActivity.idlePoses.randomElement() ?? .sitting)
                try? await Task.sleep(nanoseconds: UInt64(Double.random(in: activity.durationRange) * 1_000_000_000))
            }
        }
    }

    private func stroll(running: Bool) async {
        await morph(to: running ? .running : .walking)
        let newTarget = CGFloat.random(in: -(laneWidth / 2)...(laneWidth / 2))
        facingRight = newTarget > x
        let distance = abs(newTarget - x)
        let speed: CGFloat = running ? 130 : 55
        let duration = max(distance / speed, 0.25)
        withAnimation(.linear(duration: duration)) { x = newTarget }
        try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
        await morph(to: PetActivity.idlePoses.randomElement() ?? .sitting)
        try? await Task.sleep(nanoseconds: UInt64(Double.random(in: 1.5...4) * 1_000_000_000))
    }
}

// MARK: - 频率球（老板版核心视觉）

struct FrequencyOrb: View {
    let playing: Bool
    let onToggle: () -> Void
    var caption: String = "轻触，听此刻的频率"

    @State private var spinning = false

    var body: some View {
        Button(action: onToggle) {
            ZStack {
                // 外圈细环＋环绕光点（正转）
                ZStack {
                    Circle()
                        .stroke(Palette.sage.opacity(playing ? 0.32 : 0.16), lineWidth: 1)
                    Circle()
                        .fill(Palette.sage.opacity(playing ? 0.8 : 0.4))
                        .frame(width: 5, height: 5)
                        .offset(y: -95)
                }
                .frame(width: 190, height: 190)
                .rotationEffect(.degrees(spinning ? 360 : 0))

                // 内圈细环＋环绕光点（反转）
                ZStack {
                    Circle()
                        .stroke(Palette.sage.opacity(playing ? 0.42 : 0.26), lineWidth: 1)
                    Circle()
                        .fill(Palette.peach.opacity(playing ? 0.85 : 0.45))
                        .frame(width: 4, height: 4)
                        .offset(y: -75)
                }
                .frame(width: 150, height: 150)
                .rotationEffect(.degrees(spinning ? -360 : 0))

                // 播放中的外扩声波环
                if playing {
                    Circle()
                        .stroke(Palette.sage.opacity(breathing ? 0.04 : 0.24), lineWidth: 1)
                        .frame(width: 118, height: 118)
                        .scaleEffect(breathing ? 1.35 : 1.0)
                        .animation(.easeInOut(duration: 2.5).repeatForever(autoreverses: true), value: breathing)
                    Circle()
                        .stroke(Palette.sage.opacity(breathing ? 0.22 : 0.04), lineWidth: 1)
                        .frame(width: 118, height: 118)
                        .scaleEffect(breathing ? 1.0 : 1.35)
                        .animation(.easeInOut(duration: 2.5).repeatForever(autoreverses: true), value: breathing)
                }

                // 核心（与播放页主按钮同风格：纯色圆＋暗色图标）
                ZStack {
                    Palette.sage
                    RadialGradient(
                        colors: [Color.white.opacity(0.5), Color.clear],
                        center: UnitPoint(x: 0.34, y: 0.26),
                        startRadius: 2,
                        endRadius: 42
                    )
                }
                .clipShape(Circle())
                .frame(width: 96, height: 96)
                .shadow(color: Palette.sage.opacity(playing ? 0.4 : 0.22), radius: 30)
                .scaleEffect(playing ? (breathing ? 1.05 : 0.97) : 1.0)
                .animation(.easeInOut(duration: 2.5).repeatForever(autoreverses: true), value: breathing)
                .overlay {
                    Image(systemName: playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(Palette.background)
                        .offset(x: playing ? 0 : 2)
                }

                // 底部文案
                VStack {
                    Spacer()
                    Text(playing ? "声音正在陪你" : caption)
                        .font(.bodyFont(12))
                        .tracking(1)
                        .foregroundStyle(Palette.text.opacity(0.7))
                        .padding(.bottom, 8)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(playing ? "暂停声音" : "播放声音")
        .onAppear {
            withAnimation(.linear(duration: 14).repeatForever(autoreverses: false)) {
                spinning = true
            }
            withAnimation(.easeInOut(duration: 2.5).repeatForever(autoreverses: true)) {
                breathing = true
            }
        }
    }

    @State private var breathing = false
}
