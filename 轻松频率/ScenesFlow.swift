import SwiftUI

// MARK: - 场景（探索）：老板版场景（免选择）+ 底部专辑板块（完整曲库）

struct ScenesFlowView: View {
    @EnvironmentObject private var player: CalmPlayer
    let onPlay: (SoundTrack, [SoundTrack]) -> Void

    @State private var searchQuery = ""
    @State private var filter: BossSceneFilter = .all
    @State private var activeCategory: ExploreCategory?
    @State private var showingLibrary = false

    private var categories: [ExploreCategory] {
        ExploreCategory.library(tracks: SoundTrack.all)
    }

    private var filteredScenes: [BossScene] {
        BossScene.allCases.filter { filter == .all || $0.tags.contains(filter) }
    }

    private var filteredTracks: [SoundTrack] {
        SoundTrack.all.filter { $0.searchText.localizedCaseInsensitiveContains(searchQuery) }
    }

    private var searching: Bool { !searchQuery.isEmpty }

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()
            if let category = activeCategory {
                CollectionPageView(category: category, onBack: {
                    withAnimation(.easeInOut(duration: 0.22)) { activeCategory = nil }
                }, onPlay: onPlay)
                .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        // 品牌栏
                        HStack {
                            BrandView()
                            Spacer()
                            Text("声音空间")
                                .font(.bodyFont(12))
                                .tracking(1)
                                .foregroundStyle(Palette.text.opacity(0.72))
                        }
                        .frame(minHeight: 48)
                        .padding(.top, 22)

                        // 页头文案（老板版）
                        VStack(alignment: .leading, spacing: 8) {
                            GreetingLabel(text: "不是选一首歌")
                            Text("选择一个地方，\n把自己放进去。")
                                .bossDisplayTitle()
                                .foregroundStyle(Palette.text)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 26)

                        // 搜索
                        HStack(spacing: 10) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(Palette.muted)
                            TextField("搜索声音", text: $searchQuery)
                                .font(.bodyFont(15))
                                .tint(Palette.sage)
                                .foregroundStyle(Palette.text)
                            if !searchQuery.isEmpty {
                                Button { searchQuery = "" } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(Palette.muted)
                                        .frame(width: 32, height: 32)
                                }
                                .accessibilityLabel("清空搜索")
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Palette.surface.opacity(0.28), in: RoundedRectangle(cornerRadius: 18))
                        .padding(.top, 20)

                        if searching {
                            // 搜索结果（保留功能）
                            Text(filteredTracks.isEmpty ? "没有匹配的声音" : "搜索结果")
                                .font(.display(20))
                                .foregroundStyle(Palette.text)
                                .padding(.top, 28)

                            if filteredTracks.isEmpty {
                                placeholderState(icon: "magnifyingglass", title: "没有找到匹配的声音", message: "换一个关键词，或清空搜索查看全部板块。")
                                    .padding(.top, 16)
                            } else {
                                VStack(spacing: 14) {
                                    ForEach(filteredTracks) { track in
                                        SceneTrackRow(track: track) {
                                            onPlay(track, filteredTracks)
                                        }
                                    }
                                }
                                .padding(.top, 18)
                            }
                        } else {
                            // 筛选（老板版：全部 / 情绪 / 睡眠 / 专注）
                            HStack(spacing: 8) {
                                ForEach(BossSceneFilter.allCases) { item in
                                    FilterChip(title: item.title, active: filter == item) {
                                        withAnimation(.easeOut(duration: 0.18)) { filter = item }
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 24)

                            // 老板版场景卡（点一下直接开始，不需要选歌）
                            VStack(spacing: 32) {
                                ForEach(filteredScenes) { scene in
                                    BossSceneCard(scene: scene) {
                                        if let first = scene.tracks.first {
                                            onPlay(first, scene.tracks)
                                        }
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 24)

                            // 专辑入口（一栏，点进去再分类）
                            VStack(alignment: .leading, spacing: 0) {
                                Button {
                                    withAnimation(.easeInOut(duration: 0.22)) { showingLibrary = true }
                                } label: {
                                    HStack(spacing: 14) {
                                        AlbumQuadArt()
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text("按板块整理")
                                                .font(.bodyFont(10))
                                                .tracking(1)
                                                .foregroundStyle(Palette.text.opacity(0.54))
                                            Text("专辑")
                                                .font(.display(20))
                                                .foregroundStyle(Palette.text)
                                            Text("\(categories.count) 个板块 · \(SoundTrack.all.count) 首")
                                                .font(.bodyFont(11))
                                                .foregroundStyle(Palette.text.opacity(0.52))
                                                .padding(.top, 2)
                                        }
                                        Spacer(minLength: 8)
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(Palette.text.opacity(0.5))
                                    }
                                    .padding(12)
                                    .background(Palette.surface.opacity(0.28), in: RoundedRectangle(cornerRadius: 20))
                                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(Palette.border, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("进入专辑板块")
                            }
                            .overlay(alignment: .top) {
                                Rectangle().fill(Palette.border).frame(height: 1)
                            }
                            .padding(.top, 34)
                        }
                    }
                    .padding(.horizontal, 22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 24)
                }
                .transition(.opacity)
            }

            if showingLibrary {
                AlbumLibraryView(onBack: {
                    withAnimation(.easeInOut(duration: 0.22)) { showingLibrary = false }
                }, onPlay: onPlay)
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
    }
}

// MARK: - 老板版场景卡

private struct BossSceneCard: View {
    @EnvironmentObject private var player: CalmPlayer
    let scene: BossScene
    let onEnter: () -> Void

    private var artTrack: SoundTrack { scene.tracks.first ?? SoundTrack.rain }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 艺术区
            Button(action: onEnter) {
                ZStack(alignment: .topLeading) {
                    BossSceneArt(
                        scene: scene,
                        active: player.isPlaying && player.currentTrack.category == scene.categoryID
                    )
                    .frame(maxWidth: .infinity, minHeight: 208, maxHeight: 208)
                    .clipShape(RoundedRectangle(cornerRadius: 24))

                    HStack(spacing: 5) {
                        Image(systemName: "clock")
                            .font(.system(size: 11))
                        Text(scene.duration)
                            .font(.bodyFont(11))
                    }
                    .foregroundStyle(Palette.text)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Palette.background.opacity(0.66), in: Capsule())
                    .overlay(Capsule().stroke(Palette.text.opacity(0.22), lineWidth: 1))
                    .padding(14)

                    HStack(spacing: 5) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 11))
                        Text("进入场景")
                            .font(.bodyFont(11))
                    }
                    .foregroundStyle(Palette.sage)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Palette.background.opacity(0.66), in: Capsule())
                    .overlay(Capsule().stroke(Palette.text.opacity(0.22), lineWidth: 1))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(14)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("进入\(scene.name)")

            // 文案区（老板版）
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(scene.english)
                        .font(.bodyFont(10))
                        .tracking(3)
                        .foregroundStyle(Palette.sage)
                    Text(scene.name)
                        .font(.display(24))
                        .tracking(1)
                        .foregroundStyle(Palette.text)
                }
                Spacer()
                Button {
                    player.toggleFavorite(artTrack)
                } label: {
                    Image(systemName: player.isFavorite(artTrack) ? "heart.fill" : "heart")
                        .font(.system(size: 19))
                        .foregroundStyle(player.isFavorite(artTrack) ? Palette.peach : Palette.text)
                        .frame(width: 44, height: 44)
                        .background(Palette.surface.opacity(0.24), in: Circle())
                        .overlay(Circle().stroke(Palette.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(player.isFavorite(artTrack) ? "取消收藏" : "收藏")
            }
            .padding(.top, 14)

            Text(scene.description)
                .font(.bodyFont(13))
                .lineSpacing(7)
                .foregroundStyle(Palette.text.opacity(0.78))
                .padding(.top, 8)

            Text(scene.layers)
                .font(.bodyFont(11))
                .tracking(1)
                .foregroundStyle(Palette.text.opacity(0.52))
                .padding(.top, 6)
                .padding(.bottom, 2)
        }
    }
}

// MARK: - 专辑入口四格小图（老板画风）

private struct AlbumQuadArt: View {
    private let scenes: [BossScene] = [.rain, .sea, .forest, .space]

    var body: some View {
        VStack(spacing: 2) {
            HStack(spacing: 2) { cell(scenes[0]); cell(scenes[1]) }
            HStack(spacing: 2) { cell(scenes[2]); cell(scenes[3]) }
        }
        .frame(width: 58, height: 58)
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(Palette.text.opacity(0.14), lineWidth: 0.8)
        )
    }

    private func cell(_ scene: BossScene) -> some View {
        BossSceneArt(scene: scene, active: false)
            .frame(width: 28, height: 28)
    }
}

// MARK: - 专辑库（二级页：一栏进，里面再分类）

struct AlbumLibraryView: View {
    @EnvironmentObject private var player: CalmPlayer
    let onBack: () -> Void
    let onPlay: (SoundTrack, [SoundTrack]) -> Void

    @State private var activeCategory: ExploreCategory?

    private var categories: [ExploreCategory] {
        ExploreCategory.library(tracks: SoundTrack.all)
    }

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()
            if let category = activeCategory {
                CollectionPageView(category: category, onBack: {
                    withAnimation(.easeInOut(duration: 0.22)) { activeCategory = nil }
                }, onPlay: onPlay)
                .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        PageHeaderBar(title: "场景", onBack: onBack)
                            .padding(.top, 22)

                        VStack(alignment: .leading, spacing: 8) {
                            GreetingLabel(text: "按板块整理")
                            Text("专辑")
                                .font(.display(34))
                                .tracking(1)
                                .foregroundStyle(Palette.text)
                            Text("板块里的声音都还在，\n只是换了一种方式整理。")
                                .font(.bodyFont(13))
                                .lineSpacing(6)
                                .foregroundStyle(Palette.text.opacity(0.72))
                        }
                        .padding(.top, 22)

                        VStack(spacing: 14) {
                            ForEach(categories) { category in
                                AlbumRow(category: category) {
                                    withAnimation(.easeInOut(duration: 0.22)) { activeCategory = category }
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                        .padding(.top, 24)
                        .padding(.bottom, 24)
                    }
                    .padding(.horizontal, 22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .transition(.opacity)
            }
        }
    }
}

// MARK: - 专辑行（老板画风：场景插画小卡 + 信息）

private struct AlbumRow: View {
    @EnvironmentObject private var player: CalmPlayer
    let category: ExploreCategory
    let onOpen: () -> Void

    private var artTrack: SoundTrack { category.artworkTrack ?? SoundTrack.rain }

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 14) {
                BossSceneArt(
                    scene: category.bossScene,
                    active: player.isPlaying && player.currentTrack.category == category.id
                )
                .frame(width: 92, height: 68)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Palette.text.opacity(0.14), lineWidth: 0.8)
                )

                VStack(alignment: .leading, spacing: 3) {
                    Text(category.englishName)
                        .font(.bodyFont(10))
                        .tracking(2)
                        .foregroundStyle(Palette.sage)
                    Text(category.title)
                        .font(.display(18))
                        .foregroundStyle(Palette.text)
                    Text("\(category.trackCount) 首 · \(category.subtitle)")
                        .font(.bodyFont(11))
                        .foregroundStyle(Palette.text.opacity(0.52))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    player.toggleFavorite(artTrack)
                } label: {
                    Image(systemName: player.isFavorite(artTrack) ? "heart.fill" : "heart")
                        .font(.system(size: 15))
                        .foregroundStyle(player.isFavorite(artTrack) ? Palette.peach : Palette.text.opacity(0.7))
                        .frame(width: 36, height: 36)
                        .background(Palette.surface.opacity(0.24), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(player.isFavorite(artTrack) ? "取消收藏" : "收藏")

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.text.opacity(0.5))
            }
            .padding(12)
            .background(Palette.surface.opacity(0.28), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("进入\(category.title)")
    }
}

extension ExploreCategory {
    var bossScene: BossScene {
        switch id {
        case "01 睡眠": .space
        case "02 专注": .forest
        case "04 雨声": .rain
        default: .sea
        }
    }

    var englishName: String {
        switch id {
        case "01 睡眠": "SLEEP"
        case "02 专注": "FOCUS"
        case "03 深度放松": "RELAX"
        case "04 雨声": "NATURE"
        default: "MORE"
        }
    }
}


// MARK: - 板块曲库页

struct CollectionPageView: View {
    @EnvironmentObject private var player: CalmPlayer
    let category: ExploreCategory
    let onBack: () -> Void
    let onPlay: (SoundTrack, [SoundTrack]) -> Void

    private var tracks: [SoundTrack] {
        category.collections.first?.tracks ?? []
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                PageHeaderBar(title: "场景", onBack: onBack)
                    .padding(.top, 22)

                VStack(alignment: .leading, spacing: 8) {
                    GreetingLabel(text: category.collections.first?.subtitle ?? "轻松频率")
                    Text(category.title)
                        .font(.display(34))
                        .tracking(1)
                        .foregroundStyle(Palette.text)
                    Text(category.subtitle)
                        .font(.bodyFont(13))
                        .lineSpacing(6)
                        .foregroundStyle(Palette.text.opacity(0.72))
                }
                .padding(.top, 22)

                // 播放整个板块
                if let first = tracks.first {
                    PrimaryPillButton(title: "播放板块（\(tracks.count) 首）", systemImage: "play.fill") {
                        onPlay(first, tracks)
                    }
                    .padding(.top, 24)
                }

                // 曲目列表
                VStack(spacing: 2) {
                    ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
                        Button {
                            onPlay(track, tracks)
                        } label: {
                            HStack(spacing: 14) {
                                TrackArtwork(track: track, size: 66)
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(track.title)
                                        .font(.display(18))
                                        .foregroundStyle(Palette.text)
                                    Text(track.subtitle)
                                        .font(.bodyFont(12))
                                        .foregroundStyle(Palette.text.opacity(0.6))
                                        .lineLimit(2)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                if player.currentTrack.id == track.id && player.isPlaying {
                                    Image(systemName: "waveform")
                                        .font(.system(size: 17, weight: .semibold))
                                        .foregroundStyle(Palette.sage)
                                } else {
                                    Text(String(format: "%02d", index + 1))
                                        .font(.bodyFont(11))
                                        .foregroundStyle(Palette.text.opacity(0.45))
                                }
                            }
                            .padding(.vertical, 15)
                            .overlay(alignment: .bottom) {
                                if index < tracks.count - 1 {
                                    Rectangle().fill(Palette.border).frame(height: 1)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("播放\(track.title)")
                    }
                }
                .padding(.top, 22)
                .overlay(alignment: .top) {
                    Rectangle().fill(Palette.border).frame(height: 1)
                }

                Text(tracks.count > 1 ? "播放时按本板块顺序循环，可随时切换上一首或下一首。" : "这个板块目前只有一首声音，往文件夹里添加音频后会自动出现在这里。")
                    .font(.bodyFont(12))
                    .lineSpacing(5)
                    .foregroundStyle(Palette.text.opacity(0.52))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 18)
                    .padding(.bottom, 24)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 22)
        }
        .background(Palette.background)
    }
}

// MARK: - 搜索结果行

private struct SceneTrackRow: View {
    let track: SoundTrack
    let onPlay: () -> Void

    var body: some View {
        Button(action: onPlay) {
            HStack(spacing: 14) {
                TrackArtwork(track: track, size: 66)
                VStack(alignment: .leading, spacing: 6) {
                    Text(track.title)
                        .font(.display(18))
                        .foregroundStyle(Palette.text)
                    Text(track.subtitle)
                        .font(.bodyFont(12))
                        .foregroundStyle(Palette.text.opacity(0.6))
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(Palette.sage)
            }
            .padding(15)
            .background(Palette.surface.opacity(0.35), in: RoundedRectangle(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("播放\(track.title)")
    }
}
