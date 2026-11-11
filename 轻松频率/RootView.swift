import SwiftUI

// MARK: - 应用外壳

struct RootView: View {
    @EnvironmentObject private var player: CalmPlayer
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
                            ScenesFlowView(onPlay: { track, queue in
                                player.selectTrack(track, in: queue)
                                showingPlayer = true
                            })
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
                                onOpenPlayer: { showingPlayer = true },
                                onGoScenes: { selectedTab = 1 },
                                onOpenPet: { showingPet = true },
                                onSetup: { setupScreen = $0 }
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        Color.clear.frame(height: 172)
                    }
                    VStack(spacing: 0) {
                        miniPlayer
                        bottomNav
                    }
                    .offset(y: 16)

                    // 养成系松松：脚踩迷你播放条顶边走路（仅首页）
                    if selectedTab == 0 {
                        RoamingPetView(onTap: { showingPet = true })
                            .padding(.bottom, 112)
                            .transition(.opacity)
                            .allowsHitTesting(true)
                    }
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
        .sheet(isPresented: $showingPet) {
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
        .frame(height: 58)
        .background(navMaterial(cornerRadius: 29))
        .padding(.horizontal, 16)
        .padding(.bottom, 5)
    }

    // MARK: 底部导航（老板版：此刻 / 场景 / 节奏）

    private var bottomNav: some View {
        HStack(spacing: 4) {
            tabItem(icon: "house.fill", label: "此刻", index: 0)
            tabItem(icon: "safari.fill", label: "场景", index: 1)
            tabItem(icon: "waveform", label: "节奏", index: 2)
        }
        .padding(6)
        .frame(height: 72)
        .background(navMaterial(cornerRadius: 26))
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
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
    @Binding var mood: Mood
    @Binding var notice: String
    let onOpenPlayer: () -> Void
    let onGoScenes: () -> Void
    let onOpenPet: () -> Void
    let onSetup: (SetupScreen) -> Void

    private var copy: MoodCopy { moodCopy[mood] ?? moodCopy[.relax]! }

    /// 当前心情对应的场景（该板块第一首）
    private var sceneTrack: SoundTrack {
        let tracks = SoundTrack.all.filter { $0.category == mood.category }
        return tracks.first ?? player.currentTrack
    }

    private var sceneName: String {
        mood.bossScene.name
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                // 品牌栏
                HStack {
                    BrandView()
                    Spacer()
                    Button(action: onOpenPet) {
                        HStack(spacing: 6) {
                            Image("PetWave")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 30, height: 30)
                                .shadow(color: Palette.sage.opacity(0.3), radius: 6, y: 2)
                            Text("松松在这里")
                                .font(.bodyFont(12))
                                .tracking(1)
                        }
                        .foregroundStyle(Palette.text.opacity(0.72))
                        .padding(.trailing, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("和松松聊聊，让它为你推荐")
                }
                .frame(minHeight: 48)
                .padding(.top, 22)

                // 问候与标题
                VStack(alignment: .leading, spacing: 8) {
                    GreetingLabel(text: copy.greeting)
                    Text(copy.title)
                        .bossDisplayTitle()
                        .foregroundStyle(Palette.text)
                }
                .padding(.top, 26)

                // 心情选择
                HStack(spacing: 6) {
                    ForEach(Mood.allCases) { item in
                        Button {
                            withAnimation(.easeOut(duration: 0.18)) {
                                mood = item
                                notice = ""
                            }
                        } label: {
                            VStack(spacing: 4) {
                                Image(systemName: item.icon)
                                    .font(.system(size: 17))
                                Text(item.label)
                                    .font(.bodyFont(11))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            .foregroundStyle(mood == item ? Palette.background : Palette.text.opacity(0.68))
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 58)
                            .background(mood == item ? Palette.sage : Color.clear, in: RoundedRectangle(cornerRadius: 15))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(5)
                .background(Palette.surface.opacity(0.28), in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(Palette.border, lineWidth: 1))
                .padding(.top, 24)

                // 此刻声场 + 频率球
                VStack(spacing: 0) {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("此刻声场")
                                .font(.bodyFont(11))
                                .tracking(2)
                                .foregroundStyle(Palette.text.opacity(0.62))
                            Text(sceneName)
                                .font(.bodyFont(14, weight: .medium))
                                .foregroundStyle(Palette.text)
                        }
                        Spacer()
                    }
                    .padding(.top, 18)

                    FrequencyOrb(
                        playing: player.isPlaying,
                        onToggle: {
                            player.selectTrack(sceneTrack)
                            player.playPause()
                        }
                    )
                    .frame(height: 228)

                    Text(copy.note)
                        .font(.bodyFont(13))
                        .lineSpacing(8)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Palette.text.opacity(0.78))
                        .frame(maxWidth: 310)
                        .padding(.bottom, 20)
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: 318)
                .background(
                    RadialGradient(
                        colors: [Palette.surface.opacity(0.55), Color.clear],
                        center: .center,
                        startRadius: 20,
                        endRadius: 210
                    )
                )
                .overlay(alignment: .top) {
                    Rectangle().fill(Palette.border).frame(height: 1)
                }
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Palette.border).frame(height: 1)
                }
                .padding(.top, 18)

                // 提示条（反馈/签到回执）
                if !notice.isEmpty {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.top, 2)
                        Text(notice)
                            .font(.bodyFont(12))
                            .lineSpacing(4)
                    }
                    .foregroundStyle(Palette.sage)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Palette.sage.opacity(0.06))
                    .overlay(alignment: .leading) {
                        Rectangle().fill(Palette.sage).frame(width: 1)
                    }
                    .padding(.top, 16)
                }

                // 行动区
                VStack(spacing: 8) {
                    PrimaryPillButton(title: copy.cta) {
                        switch mood {
                        case .sleep: onSetup(.sleep)
                        case .focus: onSetup(.focus)
                        default:
                            player.selectTrack(sceneTrack)
                            player.setDuration(mood == .relax ? 3 : 10)
                            onOpenPlayer()
                        }
                    }
                    TextLinkButton(title: "换个声音场景", action: onGoScenes)
                    let recommendation = player.dailyRecommendation
                    TextLinkButton(title: "今日推荐 ·《\(recommendation.track.title)》") {
                        player.selectTrack(recommendation.track)
                        onOpenPlayer()
                    }
                }
                .padding(.top, 20)

                Text("不必马上好起来，先让自己舒服一点。")
                    .font(.display(12))
                    .tracking(1)
                    .foregroundStyle(Palette.text.opacity(0.52))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
            }
            .padding(.horizontal, 22)
        }
        .background(Palette.background)
    }
}

// MARK: - 养成系松松（在首页溜达的小狗）

private enum PetActivity: String, CaseIterable {
    case walking, running, sitting, waving, lying, rolling
    case stretching, begging, wink, tilt, napping

    /// 静态姿势（不移动），走动/奔跑单独处理
    static let idlePoses: [PetActivity] = [.sitting, .waving, .lying, .rolling, .stretching, .begging, .wink, .tilt, .napping]

    var durationRange: ClosedRange<Double> {
        switch self {
        case .waving: 2.0...2.4
        case .rolling: 2.4...3.2
        case .lying, .napping: 5...9
        default: 3...6.5
        }
    }
}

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
    private var laneWidth: CGFloat { UIScreen.main.bounds.width - 44 - petSize - 16 }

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
                    walkFrame = (walkFrame + 1) % 3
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
