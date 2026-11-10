import SwiftUI

enum Palette {
    static let background = adaptive(
        light: Color(red: 0.965, green: 0.953, blue: 0.918),
        dark: Color(red: 0.025, green: 0.035, blue: 0.105)
    )
    static let surface = adaptive(
        light: Color(red: 1.0, green: 0.990, blue: 0.965),
        dark: Color(red: 0.065, green: 0.075, blue: 0.17)
    )
    static let surfaceLight = adaptive(
        light: Color(red: 0.910, green: 0.910, blue: 0.945),
        dark: Color(red: 0.11, green: 0.12, blue: 0.23)
    )
    static let text = adaptive(
        light: Color(red: 0.095, green: 0.125, blue: 0.235),
        dark: Color(red: 0.95, green: 0.96, blue: 1.0)
    )
    static let muted = adaptive(
        light: Color(red: 0.36, green: 0.40, blue: 0.49),
        dark: Color(red: 0.61, green: 0.64, blue: 0.76)
    )
    static let blue = Color(red: 0.12, green: 0.43, blue: 0.95)
    static let sky = adaptive(
        light: Color(red: 0.0, green: 0.43, blue: 0.58),
        dark: Color(red: 0.10, green: 0.65, blue: 0.94)
    )
    static let yellow = Color(red: 1.0, green: 0.78, blue: 0.05)
    static let orange = Color(red: 1.0, green: 0.38, blue: 0.08)
    static let green = Color(red: 0.04, green: 0.43, blue: 0.22)
    static let pink = Color(red: 0.97, green: 0.55, blue: 0.72)
    static let purple = Color(red: 0.48, green: 0.37, blue: 0.84)
    static let sleepSurface = adaptive(
        light: pink,
        dark: Color(red: 0.49, green: 0.285, blue: 0.385)
    )
    static let relaxSurface = adaptive(
        light: orange,
        dark: Color(red: 0.51, green: 0.265, blue: 0.145)
    )

    private static func adaptive(light: Color, dark: Color) -> Color {
        Color(uiColor: UIColor { traits in
            UIColor(traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

private enum LibraryPage: Identifiable {
    case recent
    case favorites
    case history

    var id: Int {
        switch self {
        case .recent: 0
        case .favorites: 1
        case .history: 2
        }
    }

    var title: String {
        switch self {
        case .recent: "最近播放"
        case .favorites: "收藏夹"
        case .history: "完整活动记录"
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var player: CalmPlayer
    @Environment(\.colorScheme) private var inheritedColorScheme
    @AppStorage("quietflow.appearance") private var appTheme: AppTheme = .dark
    @State private var showingPlayer = false
    @State private var selectedTab = 0
    @State private var searchQuery = ""
    @State private var activeExploreCategory: ExploreCategory?
    @State private var activeCollection: SoundCollection?
    @State private var activeLibraryPage: LibraryPage?
    @State private var showingSettings = false
    @State private var showingScience = false
    @State private var showingCheckIn = false
    @State private var checkInSkipped = false

    private var activeColorScheme: ColorScheme {
        appTheme.colorScheme ?? inheritedColorScheme
    }

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()
            if showingPlayer {
                PlayerView(onClose: {
                    withAnimation(.spring(response: 0.42)) { showingPlayer = false }
                })
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                ZStack(alignment: .bottom) {
                    Group {
                        switch selectedTab {
                        case 1: explorePage
                        case 2: profilePage
                        default: listeningPage
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        Color.clear.frame(height: 148)
                    }
                    VStack(spacing: 0) {
                        miniPlayer
                        tabBar
                    }
                    .offset(y: 16)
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
            ScienceLibraryView(onPlay: playAlongsideArticle)
                .environmentObject(player)
                .preferredColorScheme(activeColorScheme)
        }
        .fullScreenCover(isPresented: $showingCheckIn) {
            CheckInContainerView()
                .environmentObject(player)
                .preferredColorScheme(activeColorScheme)
        }
    }

    private var listeningPage: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                homeHeader
                HStack(spacing: 12) {
                    homeShortcut(icon: "clock.arrow.circlepath", title: "最近") {
                        activeLibraryPage = .recent
                    }
                    homeShortcut(icon: "heart.fill", title: "收藏夹") {
                        activeLibraryPage = .favorites
                    }
                }
                sectionTitle("常用功能")
                featuredCard
                Button {
                    player.selectTrack(.sleep)
                    showingPlayer = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "wind")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Palette.sky)
                        Text("深呼吸，慢慢卸下今天")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                        Spacer()
                        Image(systemName: "play.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.muted)
                    }
                    .foregroundStyle(Palette.text)
                    .padding(18)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(.plain)
                originalCard
                sectionTitle("此刻适合")
                HStack(spacing: 14) {
                    smallSceneCard(track: .sleep, color: Palette.sleepSurface)
                    smallSceneCard(track: .focus, color: Palette.blue)
                }
                HStack(spacing: 14) {
                    smallSceneCard(track: .deepRelaxation, color: Palette.relaxSurface)
                    smallSceneCard(track: .rain, color: Palette.purple)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .background(Palette.background)
    }

    private var homeHeader: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: [Palette.blue, Palette.sky], startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(.white.opacity(0.72)).frame(width: 96).offset(x: 285, y: -48)
            Circle().fill(.white.opacity(0.42)).frame(width: 150).offset(x: 245, y: -20)
            VStack(alignment: .leading, spacing: 6) {
                Text(weekdayGreeting)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.82))
                Text("今天，也给自己\n一点安静时间。")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineSpacing(2)
            }
            .padding(22)
        }
        .frame(height: 174)
        .clipShape(RoundedRectangle(cornerRadius: 32))
        .padding(.top, 12)
    }

    private var weekdayGreeting: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 EEEE"
        return formatter.string(from: Date())
    }

    private func homeShortcut(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                Text(title)
            }
            .font(.system(size: 15, weight: .semibold, design: .rounded))
            .foregroundStyle(Palette.text)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(Palette.surfaceLight, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var featuredCard: some View {
        let recommendation = player.dailyRecommendation
        return Button {
            player.selectTrack(recommendation.track)
            showingPlayer = true
        } label: {
            ZStack(alignment: .bottomTrailing) {
                LinearGradient(colors: [Palette.yellow, Color(red: 1.0, green: 0.62, blue: 0.04)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(Palette.orange).frame(width: 150).offset(x: 38, y: 48)
                Circle().fill(.white.opacity(0.2)).frame(width: 70).offset(x: -6, y: -80)
                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("今日推荐", systemImage: "sparkles")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .fixedSize()
                        Text(recommendation.reason)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(Color(red: 0.12, green: 0.10, blue: 0.12).opacity(0.68))
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(recommendation.track.title)
                        .font(.system(size: 25, weight: .bold, design: .rounded))
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                    Text(recommendation.track.subtitle)
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Label("开始聆听", systemImage: "play.fill")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .padding(.top, 2)
                }
                .foregroundStyle(Color(red: 0.12, green: 0.10, blue: 0.12))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(22)
            }
            .frame(maxWidth: .infinity, minHeight: 205)
            .clipShape(RoundedRectangle(cornerRadius: 26))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("今日推荐，\(recommendation.track.title)。\(recommendation.reason)")
    }

    private var originalCard: some View {
        Button {
            player.selectTrack(.rain)
            showingPlayer = true
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 8) {
                    Text("轻松频率 · 原创声景")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.yellow)
                    Text("让音乐陪你回到平静")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                    Text("森林雨声，为日常留一处呼吸。")
                        .font(.system(size: 13, design: .rounded))
                        .foregroundStyle(.white.opacity(0.72))
                }
                Spacer(minLength: 8)
                SoundGlyph(track: .rain, tint: .white.opacity(0.88))
                    .frame(width: 58, height: 58)
            }
            .foregroundStyle(.white)
            .padding(20)
            .background(Palette.green, in: RoundedRectangle(cornerRadius: 24))
        }
        .buttonStyle(.plain)
    }

    private func smallSceneCard(track: SoundTrack, color: Color) -> some View {
        Button {
            player.selectTrack(track)
            showingPlayer = true
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                SoundGlyph(track: track, tint: .white.opacity(0.92))
                    .frame(width: 42, height: 42)
                Spacer()
                Text(track.scene)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                Text(track.subtitle.components(separatedBy: " · ").last ?? track.subtitle)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(.white.opacity(0.86))
                    .lineLimit(1)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 146)
            .padding(16)
            .background(
                LinearGradient(colors: [color.opacity(0.94), color], startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 24)
            )
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(.white.opacity(0.10), lineWidth: 1))
            .shadow(color: color.opacity(0.16), radius: 10, y: 5)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var explorePage: some View {
        if let activeCollection {
            collectionTracksPage(activeCollection)
        } else if let activeExploreCategory {
            categoryDetailPage(activeExploreCategory)
        } else {
            exploreHomePage
        }
    }

    private var exploreHomePage: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                pageHeading("探索", subtitle: "按此刻的需要，找到适合你的声音。")
                exploreSearchField
                if searchQuery.isEmpty {
                    scienceCard
                    sectionTitle("声音板块")
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible())], spacing: 14) {
                        ForEach(exploreCategories) { category in
                            exploreCategoryCard(category)
                        }
                    }
                    sectionTitle("精选")
                    originalCard
                } else {
                    sectionTitle(filteredTracks.isEmpty ? "没有匹配的声音" : "搜索结果")
                    if filteredTracks.isEmpty {
                        emptyState(icon: "magnifyingglass", title: "没有找到匹配的声音", message: "换一个关键词，或清空搜索查看全部板块。")
                    } else {
                        VStack(spacing: 14) {
                            ForEach(filteredTracks) { track in
                                trackCard(track: track, queue: filteredTracks)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 22)
            .padding(.bottom, 24)
        }
        .background(Palette.background)
    }

    private var exploreSearchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
            TextField("搜索歌曲或板块", text: $searchQuery)
                .font(.system(size: 15, design: .rounded))
                .tint(Palette.sky)
                .foregroundStyle(Palette.text)
            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.muted)
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel("清空搜索")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Palette.surfaceLight, in: RoundedRectangle(cornerRadius: 18))
    }

    private var scienceCard: some View {
        Button {
            showingScience = true
        } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 9) {
                    Label("聆听科学", systemImage: "waveform")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.sky)
                    Text("声音，如何带你\n进入状态？")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .lineSpacing(3)
                    Text("10 篇科普 · 支持离线阅读")
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 8)
                Image(systemName: "book.pages.fill")
                    .font(.system(size: 45))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 86, height: 100)
                    .background(LinearGradient(colors: [Palette.blue, Palette.purple], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 23))
            }
            .foregroundStyle(Palette.text)
            .padding(20)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 26))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("聆听科学，10 篇文章，支持离线阅读")
    }

    private var exploreCategories: [ExploreCategory] {
        ExploreCategory.library(tracks: SoundTrack.all)
    }

    private var filteredTracks: [SoundTrack] {
        SoundTrack.all.filter { $0.searchText.localizedCaseInsensitiveContains(searchQuery) }
    }

    private func exploreCategoryCard(_ category: ExploreCategory) -> some View {
        Button {
            searchQuery = ""
            withAnimation(.easeInOut(duration: 0.22)) {
                activeExploreCategory = category
            }
        } label: {
            let tint = category.artworkTrack.map(trackColor) ?? Palette.sky
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Image(systemName: category.icon)
                        .font(.system(size: 23, weight: .medium))
                        .foregroundStyle(tint)
                        .frame(width: 48, height: 48)
                        .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 16))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 0)
                Text(category.title)
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                Text(category.subtitle)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text("\(category.trackCount) 首声音")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(tint)
            }
            .foregroundStyle(Palette.text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 174)
            .padding(16)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(tint.opacity(0.10), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(category.title)，\(category.trackCount) 首声音")
    }

    private func categoryDetailPage(_ category: ExploreCategory) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                exploreNavigationBar(title: "探索") {
                    activeExploreCategory = nil
                }
                pageHeading(category.title, subtitle: category.subtitle)
                if let track = category.artworkTrack {
                    HStack(spacing: 18) {
                        VStack(alignment: .leading, spacing: 9) {
                            Text("轻松频率 · 声音合集")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(trackColor(track))
                            Text("为这一刻，\n选一段刚好的声音。")
                                .font(.system(size: 21, weight: .bold, design: .rounded))
                                .lineSpacing(3)
                            Text("\(category.collections.count) 个子板块 · \(category.trackCount) 首声音")
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(Palette.muted)
                        }
                        Spacer(minLength: 4)
                        TrackArtwork(track: track, size: 96)
                    }
                    .foregroundStyle(Palette.text)
                    .padding(20)
                    .background(trackColor(track).opacity(0.11), in: RoundedRectangle(cornerRadius: 26))
                }
                sectionTitle("选择子板块")
                VStack(spacing: 14) {
                    ForEach(category.collections) { collection in
                        collectionCard(collection, in: category)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 24)
        }
        .background(Palette.background)
    }

    private func collectionCard(_ collection: SoundCollection, in category: ExploreCategory) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.22)) {
                activeCollection = collection
            }
        } label: {
            HStack(spacing: 15) {
                if let track = collection.tracks.first {
                    TrackArtwork(track: track, size: 76)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(collection.title)
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                    Text(collection.subtitle)
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.muted)
                        .lineLimit(2)
                    Text("\(collection.tracks.count) 首声音")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(collection.tracks.first.map(trackColor) ?? Palette.sky)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.muted)
            }
            .foregroundStyle(Palette.text)
            .padding(16)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 23))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("打开\(category.title)的\(collection.title)，\(collection.tracks.count) 首声音")
    }

    private func collectionTracksPage(_ collection: SoundCollection) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                exploreNavigationBar(title: activeExploreCategory?.title ?? "探索") {
                    activeCollection = nil
                }
                pageHeading(collection.title, subtitle: collection.subtitle)
                HStack {
                    Label("\(collection.tracks.count) 首声音", systemImage: "music.note.list")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.muted)
                    Spacer()
                    if let firstTrack = collection.tracks.first {
                        Button {
                            player.selectTrack(firstTrack, in: collection.tracks)
                            showingPlayer = true
                        } label: {
                            Label("播放合集", systemImage: "play.fill")
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 11)
                                .background(Palette.blue, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                VStack(spacing: 14) {
                    ForEach(collection.tracks) { track in
                        trackCard(track: track, queue: collection.tracks)
                    }
                }
                Text(collection.tracks.count > 1 ? "进入播放页后，可按本合集的顺序切换上一首或下一首。" : "这个合集目前只有一首声音，新增音频后会自动加入这里。")
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(Palette.muted)
                    .lineSpacing(3)
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 24)
        }
        .background(Palette.background)
    }

    private func exploreNavigationBar(title: String, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.22), action)
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .semibold))
                Text(title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(Palette.text)
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("返回\(title)")
    }

    private func trackCard(track: SoundTrack, queue: [SoundTrack]) -> some View {
        Button {
            player.selectTrack(track, in: queue)
            showingPlayer = true
        } label: {
            HStack(spacing: 14) {
                TrackArtwork(track: track, size: 66)
                VStack(alignment: .leading, spacing: 6) {
                    Text(track.title)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                    Text(track.subtitle)
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.muted)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(trackColor(track))
            }
            .foregroundStyle(Palette.text)
            .padding(15)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("播放\(track.title)")
    }

    private var profilePage: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                profileHeader
                sectionTitle("统计数据")
                HStack(spacing: 0) {
                    statistic(value: minutesLabel(player.averageListenedSeconds), label: "平均每次 · 分钟", icon: "hourglass", color: Palette.orange)
                    statistic(value: minutesLabel(player.totalListenedSeconds), label: "总聆听 · 分钟", icon: "chart.pie.fill", color: Palette.blue)
                    statistic(value: "\(player.listeningHistory.count)", label: "聆听次数", icon: "checkmark.seal.fill", color: Palette.green)
                }
                .padding(.vertical, 18)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 22))
                sectionTitle("连续记录")
                HStack(spacing: 16) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 30))
                        .foregroundStyle(Palette.yellow)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(player.listeningStreak > 0 ? "已连续聆听 \(player.listeningStreak) 天" : "从第一段声音开始")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                        Text("每天只需几分钟，就能创造自己的安静记录。")
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(Palette.muted)
                    }
                    Spacer()
                }
                .foregroundStyle(Palette.text)
                if !checkInSkipped {
                    sectionTitle("我的进度")
                    checkInCard
                }
                sectionTitle("活动历史")
                if player.listeningHistory.isEmpty && player.checkInRecords.isEmpty {
                    emptyState(icon: "clock", title: "还没有活动记录", message: "播放一段声音或完成一次签到后，会在这里看到记录。")
                } else {
                    VStack(spacing: 12) {
                        ForEach(Array(player.listeningHistory.prefix(2))) { record in
                            historyRow(record: record)
                        }
                        ForEach(Array(player.checkInRecords.prefix(1))) { record in
                            checkInHistoryRow(record: record)
                        }
                    }
                    Button {
                        activeLibraryPage = .history
                    } label: {
                        Text("查看完整历史记录")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.text)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Palette.surfaceLight, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                }
                Text("版本 0.2 · 数据仅保存在本机")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .background(Palette.background)
    }

    private var profileHeader: some View {
        ZStack {
            LinearGradient(colors: [Palette.orange, Palette.yellow], startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(.white.opacity(0.14)).frame(width: 170).offset(x: 130, y: -50)
            HStack(spacing: 15) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(.white.opacity(0.9))
                VStack(alignment: .leading, spacing: 6) {
                    Text("访客")
                        .font(.system(size: 25, weight: .bold, design: .rounded))
                    Text("本地体验 · 无需登录")
                        .font(.system(size: 13, design: .rounded))
                        .foregroundStyle(.white.opacity(0.8))
                }
                Spacer()
                Button {
                    showingSettings = true
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.black.opacity(0.16), in: Circle())
                }
                .accessibilityLabel("设置")
            }
            .padding(20)
        }
        .frame(height: 146)
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .padding(.top, 12)
    }

    private func statistic(value: String, label: String, icon: String, color: Color) -> some View {
        VStack(spacing: 7) {
            Image(systemName: icon).foregroundStyle(color)
            Text(value)
                .font(.system(size: 21, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.text)
            Text(label)
                .font(.system(size: 10, design: .rounded))
                .foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private func minutesLabel(_ seconds: TimeInterval) -> String {
        guard seconds > 0 else { return "0" }
        return String(format: "%.1f", seconds / 60)
    }

    private var checkInCard: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Image(systemName: "face.smiling.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(Palette.orange)
                Spacer()
                Image(systemName: "sparkles")
                    .foregroundStyle(.white.opacity(0.55))
            }
            Text("追踪情况")
                .font(.system(size: 23, weight: .bold, design: .rounded))
            Text("用简单的自查记录压力与紧绷感，看看自己的状态如何随时间变化。")
                .font(.system(size: 14, design: .rounded))
                .lineSpacing(3)
            HStack(spacing: 12) {
                Button {
                    showingCheckIn = true
                } label: {
                    Text("开始签到")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Palette.blue, in: Capsule())
                }
                Button {
                    withAnimation { checkInSkipped = true }
                } label: {
                    Text("暂时跳过")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(red: 0.12, green: 0.10, blue: 0.12))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(.white, in: Capsule())
                }
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(Color(red: 0.12, green: 0.10, blue: 0.12))
        .padding(20)
        .background(Palette.yellow, in: RoundedRectangle(cornerRadius: 24))
    }

    private func historyRow(record: ListeningRecord) -> some View {
        let track = player.track(for: record.trackID)
        return HStack(spacing: 12) {
            TrackArtwork(track: track, size: 52)
            VStack(alignment: .leading, spacing: 5) {
                Text(track.title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                Text("\(record.date.formatted(date: .abbreviated, time: .shortened)) · \(minutesLabel(record.seconds)) 分钟")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(Palette.muted)
            }
            Spacer()
        }
        .foregroundStyle(Palette.text)
        .padding(13)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18))
    }

    private func checkInHistoryRow(record: CheckInRecord) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "checklist")
                .font(.system(size: 22))
                .foregroundStyle(record.kind == .anxiety ? Palette.orange : Palette.pink)
                .frame(width: 52, height: 52)
                .background(Palette.surfaceLight, in: RoundedRectangle(cornerRadius: 15))
            VStack(alignment: .leading, spacing: 5) {
                Text(record.kind.title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                Text("\(record.date.formatted(date: .abbreviated, time: .shortened)) · \(record.score)/\(record.maximumScore) 分")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(Palette.muted)
            }
            Spacer()
        }
        .foregroundStyle(Palette.text)
        .padding(13)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18))
    }

    private func pageHeading(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.system(size: 30, weight: .bold, design: .rounded))
            Text(subtitle).font(.system(size: 13, design: .rounded)).foregroundStyle(Palette.muted)
        }
        .foregroundStyle(Palette.text)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 21, weight: .bold, design: .rounded))
            .foregroundStyle(Palette.text)
            .padding(.top, 2)
    }

    private var miniPlayer: some View {
        HStack(spacing: 8) {
            Button {
                showingPlayer = true
            } label: {
                HStack(spacing: 11) {
                    TrackArtwork(track: player.currentTrack, size: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(player.currentTrack.title)
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                        Text(player.isPlaying ? "正在播放 · 轻轻陪伴" : player.currentTrack.scene)
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("打开播放器，\(player.currentTrack.title)")
            Button {
                player.playPause()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 38, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(player.isPlaying ? "暂停" : "播放")
            Button(action: player.nextTrack) {
                Image(systemName: "forward.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(player.canSkipTrack ? Palette.text : Palette.muted.opacity(0.35))
                    .frame(width: 38, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!player.canSkipTrack)
            .accessibilityLabel("下一首")
        }
        .foregroundStyle(Palette.text)
        .padding(.horizontal, 12)
        .frame(height: 58)
        .background(glassBackground(cornerRadius: 28))
        .padding(.horizontal, 16)
        .padding(.bottom, 5)
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            tab(icon: "house.fill", title: "今天", index: 0)
            tab(icon: "square.grid.2x2.fill", title: "探索", index: 1)
            tab(icon: "person.fill", title: "我的", index: 2)
        }
        .padding(6)
        .frame(height: 64)
        .background(glassBackground(cornerRadius: 32))
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
    }

    private func tab(icon: String, title: String, index: Int) -> some View {
        Button {
            selectedTab = index
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold))
                Text(title).font(.system(size: 10, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(selectedTab == index ? Palette.text : Palette.muted.opacity(0.85))
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background {
                if selectedTab == index {
                    Capsule()
                        .fill(activeColorScheme == .dark ? Color.white.opacity(0.12) : Color.white.opacity(0.58))
                        .overlay(Capsule().stroke(.white.opacity(activeColorScheme == .dark ? 0.12 : 0.72), lineWidth: 0.7))
                        .shadow(color: .black.opacity(activeColorScheme == .dark ? 0.10 : 0.04), radius: 5, y: 2)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func glassBackground(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let highlight = activeColorScheme == .dark ? 0.30 : 0.92
        return ZStack {
            shape.fill(.regularMaterial)
            shape.fill(
                LinearGradient(
                    colors: activeColorScheme == .dark
                        ? [.white.opacity(0.12), .white.opacity(0.035), .black.opacity(0.10)]
                        : [.white.opacity(0.88), .white.opacity(0.70), .white.opacity(0.82)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            shape.stroke(
                LinearGradient(
                    colors: [.white.opacity(highlight), .white.opacity(0.16), Palette.muted.opacity(0.24)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 0.8
            )
            shape.stroke(.white.opacity(activeColorScheme == .dark ? 0.07 : 0.52), lineWidth: 0.6)
                .padding(1.2)
        }
        .shadow(color: .black.opacity(activeColorScheme == .dark ? 0.28 : 0.10), radius: 20, y: 9)
        .shadow(color: .white.opacity(activeColorScheme == .dark ? 0 : 0.60), radius: 1, y: -0.5)
    }

    private func playAlongsideArticle(_ track: SoundTrack) {
        player.selectTrack(track)
        if !player.isPlaying {
            player.playPause()
        }
    }
}

private struct TrackArtwork: View {
    let track: SoundTrack
    let size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28)
                .fill(LinearGradient(colors: [trackColor(track).opacity(0.22), Palette.surfaceLight.opacity(0.88)], startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: size * 0.28)
                .stroke(trackColor(track).opacity(0.24), lineWidth: 0.8)
            SoundGlyph(track: track, tint: trackColor(track))
                .padding(size * 0.10)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private func trackColor(_ track: SoundTrack) -> Color {
    switch track.category {
    case "01 睡眠": Palette.pink
    case "02 专注": Palette.blue
    case "04 雨声": Palette.sky
    default: Palette.orange
    }
}

private struct PlayerView: View {
    @EnvironmentObject private var player: CalmPlayer
    @Environment(\.colorScheme) private var colorScheme
    @State private var showingQueue = false
    let onClose: () -> Void

    private var tint: Color { trackColor(player.currentTrack) }
    private var accentForeground: Color {
        colorScheme == .light && ["01 睡眠", "03 深度放松"].contains(player.currentTrack.category)
            ? Color(red: 0.12, green: 0.10, blue: 0.12)
            : .white
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                ZStack {
                    VStack(spacing: 3) {
                        Text("轻松频率")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                        Text(player.isPlaying ? "让声音陪你呼吸" : "在此刻停留")
                            .font(.system(size: 10, design: .rounded))
                            .foregroundStyle(Palette.muted)
                    }
                    HStack {
                        Button(action: onClose) {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 16, weight: .semibold))
                                .frame(width: 42, height: 42)
                                .background(.ultraThinMaterial, in: Circle())
                                .overlay(Circle().stroke(.white.opacity(0.18), lineWidth: 0.7))
                        }
                        .accessibilityLabel("关闭播放器")
                        Spacer()
                        HStack(spacing: 8) {
                            Button {
                                player.toggleFavorite()
                            } label: {
                                Image(systemName: player.isFavorite(player.currentTrack) ? "heart.fill" : "heart")
                                    .font(.system(size: 17))
                                    .foregroundStyle(player.isFavorite(player.currentTrack) ? tint : Palette.text)
                                    .frame(width: 42, height: 42)
                                    .background(.ultraThinMaterial, in: Circle())
                                    .overlay(Circle().stroke(.white.opacity(0.18), lineWidth: 0.7))
                            }
                            .accessibilityLabel(player.isFavorite(player.currentTrack) ? "取消收藏" : "收藏")
                            ShareLink(
                                item: URL(string: "https://easyfreq.cn/explore")!,
                                subject: Text("轻松频率 · \(player.currentTrack.title)"),
                                message: Text("我正在轻松频率聆听「\(player.currentTrack.title)」，一起留一点安静时间。")
                            ) {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 16, weight: .medium))
                                    .frame(width: 42, height: 42)
                                    .background(.ultraThinMaterial, in: Circle())
                                    .overlay(Circle().stroke(.white.opacity(0.18), lineWidth: 0.7))
                            }
                            .accessibilityLabel("分享当前声音")
                        }
                    }
                }
                .foregroundStyle(Palette.text)
                .padding(.horizontal, 20)
                .padding(.top, 10)

                AmbientSceneView(track: player.currentTrack, isPlaying: player.isPlaying, tint: tint)
                    .frame(height: 302)
                    .padding(.top, 4)

                Text(player.currentTrack.title)
                    .font(.system(size: 27, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.text)
                    .multilineTextAlignment(.center)
                Text(player.currentTrack.subtitle)
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(Palette.muted)
                    .padding(.top, 6)

                VStack(spacing: 1) {
                    QuietSlider(
                        value: Binding(get: { min(player.elapsed, player.trackDuration) }, set: { player.seek(to: $0) }),
                        range: 0...max(player.trackDuration, 1),
                        tint: tint,
                        label: "播放进度",
                        valueText: "\(player.elapsedLabel)，共 \(player.trackDurationLabel)",
                        step: 5
                    )
                    HStack {
                        Text(player.elapsedLabel)
                        Spacer()
                        Text(player.trackDurationLabel)
                    }
                    .font(.system(size: 10, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(Palette.muted)
                }
                .padding(.horizontal, 32)
                .padding(.top, 20)

                HStack(spacing: 0) {
                    playerAccessoryButton(
                        icon: player.playbackMode.icon,
                        label: "播放模式：\(player.playbackMode.title)，点击切换",
                        active: player.playbackMode != .sequential,
                        action: player.cyclePlaybackMode
                    )
                    Spacer(minLength: 0)
                    Button(action: player.previousTrack) {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 21, weight: .medium))
                            .frame(width: 46, height: 46)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(player.canSkipTrack ? Palette.text : Palette.muted.opacity(0.35))
                    .disabled(!player.canSkipTrack)
                    .accessibilityLabel("上一首")
                    Spacer(minLength: 0)
                    Button {
                        player.playPause()
                    } label: {
                        ZStack {
                            Circle()
                                .stroke(tint.opacity(0.17), lineWidth: 1)
                                .frame(width: 90, height: 90)
                            Circle()
                                .fill(tint)
                                .frame(width: 74, height: 74)
                                .shadow(color: tint.opacity(0.25), radius: 15, y: 7)
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 23, weight: .semibold))
                                .foregroundStyle(accentForeground)
                                .offset(x: player.isPlaying ? 0 : 2)
                        }
                        .frame(width: 92, height: 92)
                        .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(player.isPlaying ? "暂停" : "播放")
                    Spacer(minLength: 0)
                    Button(action: player.nextTrack) {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 21, weight: .medium))
                            .frame(width: 46, height: 46)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(player.canSkipTrack ? Palette.text : Palette.muted.opacity(0.35))
                    .disabled(!player.canSkipTrack)
                    .accessibilityLabel("下一首")
                    Spacer(minLength: 0)
                    playerAccessoryButton(
                        icon: "list.bullet",
                        label: "当前合集，\(player.playbackQueue.count) 首声音",
                        active: false,
                        action: { showingQueue = true }
                    )
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)

                Text("\(player.playbackMode.title) · \(player.isPlaying ? "声场正在缓慢呼吸" : "暂停了，也很好")")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(Palette.muted)
                    .padding(.top, 2)
                    .padding(.bottom, 21)

                VStack(alignment: .leading, spacing: 15) {
                    HStack {
                        Label("陪伴一会儿", systemImage: "moon.stars")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                        Spacer()
                        Text(player.selectedMinutes == 0 ? "持续播放" : "\(player.selectedMinutes) 分钟后停止")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(Palette.muted)
                    }
                    HStack(spacing: 6) {
                        ForEach([0, 8, 15, 30, 45], id: \.self) { minutes in
                            Button {
                                player.setDuration(minutes)
                            } label: {
                                Text(minutes == 0 ? "关闭" : "\(minutes) 分钟")
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .foregroundStyle(player.selectedMinutes == minutes ? accentForeground : Palette.muted)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(player.selectedMinutes == minutes ? tint : Palette.surfaceLight.opacity(0.68), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(minutes == 0 ? "关闭定时停止" : "\(minutes) 分钟后停止")
                        }
                    }
                    Rectangle()
                        .fill(Palette.muted.opacity(0.14))
                        .frame(height: 1)
                    HStack(spacing: 12) {
                        Image(systemName: "speaker.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.muted)
                        QuietSlider(
                            value: Binding(get: { player.volume }, set: { player.setVolume($0) }),
                            range: 0...1,
                            tint: tint,
                            label: "音量",
                            valueText: "\(Int(player.volume * 100))%",
                            step: 0.05
                        )
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.muted)
                    }
                }
                .foregroundStyle(Palette.text)
                .padding(17)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(.white.opacity(0.18), lineWidth: 0.7))
                .shadow(color: .black.opacity(0.07), radius: 16, y: 6)
                .padding(.horizontal, 20)
                .padding(.bottom, 22)
            }
        }
        .background(playerBackground)
        .sheet(isPresented: $showingQueue) {
            PlaybackQueueView()
                .environmentObject(player)
                .preferredColorScheme(colorScheme)
                .presentationDetents([.medium, .large])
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

    private func playerAccessoryButton(icon: String, label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(active ? tint : Palette.muted)
                .frame(width: 46, height: 46)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().stroke(active ? tint.opacity(0.24) : .white.opacity(0.16), lineWidth: 0.7))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var playerBackground: some View {
        ZStack {
            Palette.background
            LinearGradient(
                colors: [tint.opacity(colorScheme == .dark ? 0.16 : 0.13), tint.opacity(0.035), .clear],
                startPoint: .top,
                endPoint: .center
            )
            Circle()
                .fill(tint.opacity(colorScheme == .dark ? 0.09 : 0.10))
                .frame(width: 320, height: 320)
                .blur(radius: 65)
                .offset(x: -135, y: -310)
        }
        .ignoresSafeArea()
    }
}

private struct PlaybackQueueView: View {
    @EnvironmentObject private var player: CalmPlayer
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 13) {
                    HStack {
                        Text("按当前合集顺序播放")
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(Palette.muted)
                        Spacer()
                        Label(player.playbackMode.title, systemImage: player.playbackMode.icon)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(Palette.muted)
                    }
                    .padding(.bottom, 3)
                    ForEach(Array(player.playbackQueue.enumerated()), id: \.element.id) { index, track in
                        let isCurrent = track.id == player.currentTrack.id
                        Button {
                            player.selectTrack(track, in: player.playbackQueue)
                            dismiss()
                        } label: {
                            HStack(spacing: 13) {
                                TrackArtwork(track: track, size: 54)
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(track.title)
                                        .font(.system(size: 16, weight: .bold, design: .rounded))
                                    Text(track.subtitle)
                                        .font(.system(size: 11, design: .rounded))
                                        .foregroundStyle(Palette.muted)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 4)
                                if isCurrent {
                                    Image(systemName: "waveform")
                                        .font(.system(size: 17, weight: .semibold))
                                        .foregroundStyle(trackColor(track))
                                } else {
                                    Text("\(index + 1)")
                                        .font(.system(size: 12, weight: .medium, design: .rounded).monospacedDigit())
                                        .foregroundStyle(Palette.muted)
                                }
                            }
                            .foregroundStyle(Palette.text)
                            .padding(13)
                            .background(isCurrent ? trackColor(track).opacity(0.12) : Palette.surface, in: RoundedRectangle(cornerRadius: 19))
                            .overlay(RoundedRectangle(cornerRadius: 19).stroke(isCurrent ? trackColor(track).opacity(0.22) : .clear, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(track.title)\(isCurrent ? "，当前曲目" : "")")
                    }
                }
                .padding(20)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("当前合集 · \(player.playbackQueue.count) 首")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

/// A slim, accessible slider without the visually heavy system thumb.
private struct QuietSlider: View {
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
                    .fill(Palette.muted.opacity(0.16))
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

private struct LibraryListView: View {
    @EnvironmentObject private var player: CalmPlayer
    @Environment(\.dismiss) private var dismiss
    let page: LibraryPage
    let onSelect: (SoundTrack) -> Void

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    if page == .history {
                        historyContent
                    } else {
                        trackContent
                    }
                }
                .padding(20)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle(page.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private var trackContent: some View {
        let tracks = page == .recent ? player.recentTracks : SoundTrack.all.filter { player.isFavorite($0) }
        if tracks.isEmpty {
            emptyState(
                icon: page == .recent ? "clock" : "heart",
                title: page == .recent ? "还没有最近播放" : "还没有收藏",
                message: page == .recent ? "播放过的声音会出现在这里。" : "在播放页点一下爱心，把喜欢的声音留在这里。"
            )
        } else {
            ForEach(tracks) { track in
                Button {
                    onSelect(track)
                } label: {
                    HStack(spacing: 14) {
                        TrackArtwork(track: track, size: 62)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(track.scene).font(.system(size: 17, weight: .bold, design: .rounded))
                            Text(track.title).font(.system(size: 12, design: .rounded)).foregroundStyle(Palette.muted)
                        }
                        Spacer()
                        Image(systemName: "play.circle.fill").font(.system(size: 27)).foregroundStyle(trackColor(track))
                    }
                    .foregroundStyle(Palette.text)
                    .padding(14)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var historyContent: some View {
        if player.listeningHistory.isEmpty && player.checkInRecords.isEmpty {
            emptyState(icon: "clock", title: "还没有活动记录", message: "你的聆听和签到记录会保存在这里。")
        } else {
            if !player.listeningHistory.isEmpty {
                Text("聆听")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ForEach(player.listeningHistory) { record in
                    let track = player.track(for: record.trackID)
                    HStack(spacing: 12) {
                        TrackArtwork(track: track, size: 50)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(track.title).font(.system(size: 15, weight: .semibold, design: .rounded))
                            Text("\(record.date.formatted(date: .abbreviated, time: .shortened)) · \(String(format: "%.1f", record.seconds / 60)) 分钟")
                                .font(.system(size: 11, design: .rounded))
                                .foregroundStyle(Palette.muted)
                        }
                        Spacer()
                    }
                    .foregroundStyle(Palette.text)
                    .padding(12)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 17))
                }
            }
            if !player.checkInRecords.isEmpty {
                Text("签到")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 10)
                ForEach(player.checkInRecords) { record in
                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(record.kind.title).font(.system(size: 16, weight: .bold, design: .rounded))
                            Text(record.date.formatted(date: .abbreviated, time: .shortened))
                                .font(.system(size: 11, design: .rounded))
                                .foregroundStyle(Palette.muted)
                            Text(record.summary)
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(Palette.muted)
                                .padding(.top, 3)
                        }
                        Spacer()
                        Text("\(record.score)")
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(Palette.text)
                    .padding(16)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18))
                }
            }
        }
    }
}

private struct SettingsView: View {
    @EnvironmentObject private var player: CalmPlayer
    @Environment(\.dismiss) private var dismiss
    @AppStorage("quietflow.appearance") private var appTheme: AppTheme = .dark

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("播放设置").font(.system(size: 20, weight: .bold, design: .rounded))
                        HStack {
                            Image(systemName: "speaker.wave.2.fill")
                            Slider(value: Binding(get: { player.volume }, set: { player.setVolume($0) }), in: 0...1)
                                .tint(Palette.sky)
                        }
                        Picker("播放模式", selection: Binding(get: { player.playbackMode }, set: { player.setPlaybackMode($0) })) {
                            ForEach(PlaybackMode.allCases) { mode in
                                Label(mode.title, systemImage: mode.icon).tag(mode)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(Palette.blue)
                    }
                    .foregroundStyle(Palette.text)
                    .padding(18)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))

                    VStack(alignment: .leading, spacing: 14) {
                        Text("界面主题").font(.system(size: 20, weight: .bold, design: .rounded))
                        HStack(spacing: 10) {
                            ForEach(AppTheme.allCases) { theme in
                                Button {
                                    appTheme = theme
                                } label: {
                                    VStack(spacing: 9) {
                                        ThemePreview(theme: theme, isSelected: appTheme == theme)
                                        HStack(spacing: 4) {
                                            Image(systemName: theme.icon)
                                            Text(theme.title)
                                        }
                                        .font(.system(size: 11, weight: appTheme == theme ? .bold : .medium, design: .rounded))
                                        .foregroundStyle(appTheme == theme ? Palette.sky : Palette.muted)
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(theme.title)
                                .accessibilityAddTraits(appTheme == theme ? .isSelected : [])
                            }
                        }
                    }
                    .foregroundStyle(Palette.text)
                    .padding(18)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))

                    SettingsSection(title: "更多设置") {
                        NavigationLink { LocalExperienceView() } label: {
                            SettingsRow(icon: "iphone.gen3", title: "使用方式", subtitle: "本地体验 · 无需登录或订阅", showsChevron: true)
                        }
                        .buttonStyle(.plain)
                        Divider().padding(.leading, 63)
                        NavigationLink { ReminderSettingsView() } label: {
                            SettingsRow(icon: "bell", title: "聆听提醒", subtitle: "设置每日安静时刻", color: Palette.orange, showsChevron: true)
                        }
                        .buttonStyle(.plain)
                        Divider().padding(.leading, 63)
                        NavigationLink { OfflineContentView() } label: {
                            SettingsRow(icon: "arrow.down.circle", title: "离线内容", subtitle: "声景与文章 · 已随应用安装", color: Palette.green, showsChevron: true)
                        }
                        .buttonStyle(.plain)
                        Divider().padding(.leading, 63)
                        NavigationLink { AccessibilitySettingsView() } label: {
                            SettingsRow(icon: "accessibility", title: "辅助功能", subtitle: "文字大小、动态与触感反馈", color: Palette.purple, showsChevron: true)
                        }
                        .buttonStyle(.plain)
                        Divider().padding(.leading, 63)
                        NavigationLink { SupportView() } label: {
                            SettingsRow(icon: "questionmark.circle", title: "支持", subtitle: "使用帮助与联系方式", showsChevron: true)
                        }
                        .buttonStyle(.plain)
                        Divider().padding(.leading, 63)
                        NavigationLink { MyDataView() } label: {
                            SettingsRow(icon: "internaldrive", title: "我的数据", subtitle: "导出或删除本地记录", color: Palette.pink, showsChevron: true)
                        }
                        .buttonStyle(.plain)
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("关于 轻松频率").font(.system(size: 20, weight: .bold, design: .rounded))
                        Text("以原创音乐为核心的本地放松播放器。收藏、聆听与签到数据仅保存在这台设备上，无需账号。文章正文和配图已随应用收录；主动打开官网或联系支持时需要网络。")
                            .font(.system(size: 14, design: .rounded))
                            .foregroundStyle(Palette.muted)
                            .lineSpacing(4)
                        Text("自查结果只用于记录当下感受，不构成医学诊断。")
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(Palette.muted)
                    }
                    .foregroundStyle(Palette.text)
                    .padding(18)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))

                    Text("轻松频率 0.3 · iPhone 本地体验")
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .padding(20)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

private struct ThemePreview: View {
    let theme: AppTheme
    let isSelected: Bool

    private let lightBackground = Color(red: 0.985, green: 0.982, blue: 0.965)
    private let darkBackground = Color(red: 0.035, green: 0.038, blue: 0.055)
    private let lightInk = Color(red: 0.08, green: 0.085, blue: 0.11)
    private let darkInk = Color(red: 0.94, green: 0.95, blue: 0.98)

    var body: some View {
        ZStack {
            if theme == .system {
                HStack(spacing: 0) {
                    lightBackground
                    darkBackground
                }
            } else {
                theme == .light ? lightBackground : darkBackground
            }

            VStack(spacing: 6) {
                previewTitle
                RoundedRectangle(cornerRadius: 4)
                    .fill(LinearGradient(colors: cardColors, startPoint: .leading, endPoint: .trailing))
                    .frame(width: 52, height: 14)
                HStack(spacing: 3) {
                    ForEach(0..<4, id: \.self) { _ in
                        Capsule()
                            .fill(LinearGradient(colors: cardColors, startPoint: .leading, endPoint: .trailing))
                            .frame(width: 8, height: 2)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 72)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(isSelected ? Palette.sky : Palette.surfaceLight, lineWidth: isSelected ? 2 : 1)
        )
        .animation(.easeOut(duration: 0.18), value: isSelected)
    }

    @ViewBuilder
    private var previewTitle: some View {
        if theme == .system {
            Text("轻")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(LinearGradient(colors: [lightInk, darkInk], startPoint: .leading, endPoint: .trailing))
        } else {
            Text("轻")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(theme == .light ? lightInk : darkInk)
        }
    }

    private var cardColors: [Color] {
        let lightCard = Color(red: 0.86, green: 0.86, blue: 0.87)
        let darkCard = Color(red: 0.16, green: 0.17, blue: 0.20)
        return switch theme {
        case .light: [lightCard, lightCard]
        case .system: [lightCard, darkCard]
        case .dark: [darkCard, darkCard]
        }
    }
}

private struct CheckInContainerView: View {
    @EnvironmentObject private var player: CalmPlayer
    @Environment(\.dismiss) private var dismiss
    @State private var kind: CheckInKind?
    @State private var step = 0
    @State private var answers: [Int] = []
    @State private var completedRecord: CheckInRecord?
    @State private var isAnswering = false

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.background.ignoresSafeArea()
                if let completedRecord {
                    resultView(record: completedRecord)
                } else if let kind {
                    questionView(kind: kind)
                } else {
                    chooserView
                }
            }
            .navigationTitle(completedRecord == nil ? "状态签到" : "签到完成")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
        .presentationBackground(Palette.background)
    }

    private var chooserView: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                Text("你希望完成哪一次自查？")
                    .font(.system(size: 25, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.text)
                Text("选择最贴近此刻需要的一项，答案只保存在本机。")
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(Palette.muted)
                ForEach(CheckInKind.allCases) { item in
                    Button {
                        kind = item
                        step = 0
                        answers = []
                    } label: {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Image(systemName: item == .anxiety ? "wind" : "figure.mind.and.body")
                                    .font(.system(size: 32))
                                Spacer()
                                Text("\(item.questions.count) 个问题")
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                            }
                            Text(item.title)
                                .font(.system(size: 24, weight: .bold, design: .rounded))
                            Text(item.subtitle)
                                .font(.system(size: 14, design: .rounded))
                                .lineSpacing(3)
                            Text("开始自查")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .padding(.horizontal, 18)
                                .padding(.vertical, 10)
                                .background(.white.opacity(0.88), in: Capsule())
                        }
                        .foregroundStyle(Color(red: 0.12, green: 0.10, blue: 0.14))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                        .background(item == .anxiety ? Palette.orange : Palette.pink, in: RoundedRectangle(cornerRadius: 24))
                    }
                    .buttonStyle(.plain)
                }
                Text("这是一项日常状态记录，不是医学量表或诊断。")
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(Palette.muted)
            }
            .padding(20)
        }
    }

    private func questionView(kind: CheckInKind) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 10) {
                Text("\(kind.title) · 第 \(step + 1)/\(kind.questions.count) 题")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.sky)
                ProgressView(value: Double(step), total: Double(kind.questions.count))
                    .tint(Palette.sky)
            }
            Text("最近两周，这句话与你的感受有多相符？")
                .font(.system(size: 13, design: .rounded))
                .foregroundStyle(Palette.muted)
            Text(kind.questions[step])
                .font(.system(size: 27, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.text)
                .lineSpacing(5)
                .padding(.bottom, 8)
            VStack(spacing: 12) {
                ForEach(Array(CheckInOptions.titles.enumerated()), id: \.offset) { index, title in
                    Button {
                        answer(index)
                    } label: {
                        HStack {
                            Text(title)
                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12))
                        }
                        .foregroundStyle(Palette.text)
                        .padding(18)
                        .background(Palette.surfaceLight, in: RoundedRectangle(cornerRadius: 17))
                    }
                    .buttonStyle(.plain)
                    .disabled(isAnswering)
                }
            }
            Spacer()
            if step > 0 {
                Button("上一题") {
                    answers.removeLast()
                    step -= 1
                }
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.muted)
                .disabled(isAnswering)
            }
        }
        .padding(20)
    }

    private func answer(_ value: Int) {
        guard let kind, !isAnswering else { return }
        isAnswering = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            answers.append(value)
            if answers.count == kind.questions.count {
                completedRecord = player.saveCheckIn(kind: kind, answers: answers)
            } else {
                step += 1
            }
            isAnswering = false
        }
    }

    private func resultView(record: CheckInRecord) -> some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 66))
                .foregroundStyle(Palette.green)
            Text("这一次感受，已被认真记录")
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.text)
                .multilineTextAlignment(.center)
            Text("\(record.score) / \(record.maximumScore)")
                .font(.system(size: 48, weight: .bold, design: .rounded))
                .foregroundStyle(record.kind == .anxiety ? Palette.orange : Palette.pink)
            Text(record.summary)
                .font(.system(size: 16, design: .rounded))
                .foregroundStyle(Palette.text)
                .multilineTextAlignment(.center)
                .lineSpacing(5)
                .padding(.horizontal, 10)
            Text("分数只用于和自己的身体感受做对照，不用于诊断。如果不适持续或影响生活，请考虑寻求专业支持。")
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
            Spacer()
            Button("完成") { dismiss() }
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(Palette.blue, in: Capsule())
        }
        .padding(24)
    }
}

private func emptyState(icon: String, title: String, message: String) -> some View {
    VStack(spacing: 13) {
        Image(systemName: icon)
            .font(.system(size: 31))
            .foregroundStyle(Palette.sky)
        Text(title)
            .font(.system(size: 18, weight: .bold, design: .rounded))
            .foregroundStyle(Palette.text)
        Text(message)
            .font(.system(size: 13, design: .rounded))
            .foregroundStyle(Palette.muted)
            .multilineTextAlignment(.center)
            .lineSpacing(3)
    }
    .frame(maxWidth: .infinity)
    .padding(.horizontal, 24)
    .padding(.vertical, 38)
    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 22))
}
