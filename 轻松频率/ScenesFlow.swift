import SwiftUI

// MARK: - 声景：挑一扇此刻想推开的窗（房间配方条 × 厚涂窗景明信片 × 本地专辑入口）

struct ScenesFlowView: View {
    @EnvironmentObject private var player: CalmPlayer
    @EnvironmentObject private var petStore: PetStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let onPlay: (SoundTrack, [SoundTrack]) -> Void
    var onOpenScene: ((BossScene) -> Void)? = nil
    var onOpenLibrary: ((LibraryPage) -> Void)? = nil

    @State private var searchQuery = ""
    @State private var filter: BossSceneFilter = .all
    @State private var activeCategory: ExploreCategory?
    @State private var showingLibrary = false
    @State private var showingMixer = false
    @State private var topSafeArea: CGFloat = 0

    private var categories: [ExploreCategory] {
        ExploreCategory.library(tracks: SoundTrack.all)
    }

    private var filteredScenes: [BossScene] {
        BossScene.allCases.filter { filter == .all || $0.tags.contains(filter) }
    }

    private var trimmedQuery: String {
        searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredTracks: [SoundTrack] {
        SoundTrack.all.filter { $0.searchText.localizedCaseInsensitiveContains(trimmedQuery) }
    }

    private var searching: Bool { !trimmedQuery.isEmpty }

    var body: some View {
        NavigationStack {
            ResponsiveScrollView(showsIndicators: false, tracksSolidBarCollapse: true) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("声景")
                            .font(.display(30, weight: .semibold))
                            .tracking(0.4)
                            .foregroundStyle(Palette.text)
                        #if targetEnvironment(simulator)
                        Spacer()
                        NavigationLink {
                            DemoMusicLibrary(onPlay: onPlay)
                        } label: {
                            Label("云端曲库", systemImage: "cloud")
                                .font(.bodyFont(14, weight: .medium))
                                .foregroundStyle(Palette.sage)
                                .frame(minHeight: 44)
                        }
                        #endif
                    }
                    .padding(.top, 12)

                    if !searching {
                        Text("挑一扇此刻想推开的窗")
                            .font(.bodyFont(13))
                            .foregroundStyle(Palette.muted)
                            .padding(.top, 4)
                    }

                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Palette.muted)
                        TextField("搜索声音或场景", text: $searchQuery)
                            .font(.bodyFont(14))
                            .foregroundStyle(Palette.text)
                            .submitLabel(.search)
                            .padding(.vertical, 9)
                        if !searchQuery.isEmpty {
                            Button {
                                searchQuery = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 14))
                                    .foregroundStyle(Palette.muted.opacity(0.65))
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.pressFeedback)
                            .accessibilityLabel("清空搜索")
                        }
                    }
                    .padding(.leading, 13)
                    .padding(.trailing, searchQuery.isEmpty ? 13 : 2)
                    .frame(minHeight: 44)
                    .background(Palette.surfaceLight, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Palette.border, lineWidth: 0.9))
                    .padding(.top, 12)

                    if searching {
                        let matches = filteredTracks
                        Text(matches.isEmpty ? "没有匹配的声音" : "搜索结果")
                            .font(.display(20, weight: .semibold))
                            .foregroundStyle(Palette.text)
                            .padding(.top, 14)

                        if matches.isEmpty {
                            placeholderState(icon: "magnifyingglass", title: "没有找到匹配的声音", message: "换一个关键词，或清空搜索查看全部板块。")
                                .padding(.top, 16)
                        } else {
                            LazyVStack(spacing: 12) {
                                ForEach(matches) { track in
                                    SceneTrackRow(track: track) {
                                        onPlay(track, matches)
                                    }
                                }
                            }
                            .padding(.top, 16)
                        }
                    } else {
                        // 1. 轻盈横滑意图筛选胶囊
                        ResponsiveScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 7) {
                                ForEach(BossSceneFilter.allCases) { item in
                                    let active = filter == item
                                    Button {
                                        HapticFeedback.light()
                                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { filter = item }
                                    } label: {
                                        Text(item.title)
                                            .font(.bodyFont(12, weight: active ? .semibold : .regular))
                                            .foregroundStyle(active ? Palette.paperButtonInk : Palette.text.opacity(0.84))
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 6.5)
                                            .background(active ? Palette.paperButtonFill : Palette.surface, in: Capsule())
                                            .overlay(Capsule().stroke(active ? Palette.paperButtonFill : Palette.border, lineWidth: 1))
                                            .frame(minHeight: 44)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.pressFeedback)
                                    .accessibilityAddTraits(active ? .isSelected : [])
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .padding(.top, 12)

                        // 2. 重新设计的轻量顶部「房间配方」着陆条（统一对齐宽度）
                        recipeLandingCard
                            .padding(.top, 10)

                        // 3. 厚涂手绘窗景明信片卡
                        LazyVStack(spacing: 14) {
                            ForEach(filteredScenes) { scene in
                                BossSceneCard(
                                    scene: scene,
                                    isCurrentWindow: player.activeScene == scene,
                                    milkSupporter: petStore.milkSupporter
                                ) {
                                    if let onOpenScene {
                                        onOpenScene(scene)
                                    } else if let first = scene.tracks.first {
                                        onPlay(first, scene.tracks)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                        .padding(.top, 14)

                        // 4. 专辑与本地音乐入口（完整保留原有入口）
                        Button {
                            showingLibrary = true
                        } label: {
                            HStack(spacing: 14) {
                                AlbumQuadArt()
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("按专辑整理")
                                        .font(.bodyFont(10.5))
                                        .tracking(1)
                                        .foregroundStyle(Palette.muted)
                                    Text("全部声音专辑")
                                        .font(.display(19))
                                        .foregroundStyle(Palette.text)
                                    Text("\(categories.count) 张专辑 · 共 \(SoundTrack.all.count) 首")
                                        .font(.bodyFont(11))
                                        .foregroundStyle(Palette.muted)
                                }
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Palette.muted.opacity(0.7))
                            }
                            .padding(14)
                            .paperCard(cornerRadius: 20, shadowRadius: 8)
                        }
                        .buttonStyle(.pressFeedback)
                        .accessibilityLabel("进入全部专辑")
                        .padding(.top, 20)

                        if let onOpenLibrary {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("本地声音与收藏")
                                    .font(.bodyFont(11.5))
                                    .tracking(0.8)
                                    .foregroundStyle(Palette.muted)

                                let entries: [(title: String, icon: String, page: LibraryPage)] = [
                                    ("最近播放", "clock.arrow.circlepath", .recent),
                                    ("收藏夹", "heart.fill", .favorites),
                                    ("完整记录", "list.bullet.rectangle", .history)
                                ]
                                Group {
                                    if dynamicTypeSize.isAccessibilitySize {
                                        VStack(spacing: 10) {
                                            ForEach(entries, id: \.title) { entry in
                                                Button {
                                                    onOpenLibrary(entry.page)
                                                } label: {
                                                    HStack(spacing: 12) {
                                                        Image(systemName: entry.icon)
                                                            .font(.system(size: 14.5, weight: .semibold))
                                                            .foregroundStyle(Palette.sage)
                                                            .frame(width: 32, height: 32)
                                                            .background(Palette.sage.opacity(0.11), in: Circle())
                                                        Text(entry.title)
                                                            .font(.bodyFont(13, weight: .medium))
                                                            .foregroundStyle(Palette.text.opacity(0.88))
                                                        Spacer(minLength: 0)
                                                        Image(systemName: "chevron.right")
                                                            .font(.system(size: 11, weight: .semibold))
                                                            .foregroundStyle(Palette.muted.opacity(0.7))
                                                    }
                                                    .padding(.horizontal, 14)
                                                    .padding(.vertical, 12)
                                                    .frame(maxWidth: .infinity, minHeight: 54)
                                                    .paperCard(cornerRadius: 16, shadowRadius: 6)
                                                }
                                                .buttonStyle(.pressFeedback)
                                            }
                                        }
                                    } else {
                                        HStack(spacing: 10) {
                                            ForEach(entries, id: \.title) { entry in
                                                Button {
                                                    onOpenLibrary(entry.page)
                                                } label: {
                                                    VStack(spacing: 7) {
                                                        Image(systemName: entry.icon)
                                                            .font(.system(size: 14.5, weight: .semibold))
                                                            .foregroundStyle(Palette.sage)
                                                            .frame(width: 32, height: 32)
                                                            .background(Palette.sage.opacity(0.11), in: Circle())
                                                        Text(entry.title)
                                                            .font(.bodyFont(11, weight: .medium))
                                                            .foregroundStyle(Palette.text.opacity(0.82))
                                                    }
                                                    .padding(.vertical, 12)
                                                    .frame(maxWidth: .infinity, minHeight: 74)
                                                    .paperCard(cornerRadius: 16, shadowRadius: 6)
                                                }
                                                .buttonStyle(.pressFeedback)
                                            }
                                        }
                                    }
                                }
                            }
                            .padding(.top, 18)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 28)
            }
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { topSafeArea = $0 }
            .background(Palette.background.ignoresSafeArea())
            .overlay(alignment: .top) {
                if topSafeArea > 0 {
                    LinearGradient(
                        colors: [Palette.background, Palette.background.opacity(0.92), Palette.background.opacity(0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: topSafeArea + 12)
                    .ignoresSafeArea(edges: .top)
                    .allowsHitTesting(false)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showingMixer) {
                RoomMixerSheet(catName: petStore.profile.name)
                    .environmentObject(player)
            }
            .navigationDestination(isPresented: $showingLibrary) {
                AlbumLibraryView(onBack: { showingLibrary = false }, onPlay: onPlay)
                    .navigationBarBackButtonHidden(true)
            }
            .navigationDestination(item: $activeCategory) { category in
                CollectionPageView(category: category, onBack: { activeCategory = nil }, onPlay: onPlay)
                    .navigationBarBackButtonHidden(true)
            }
        }
    }

    private var recipeLandingCard: some View {
        let recipeTitle = HStack(spacing: 8) {
            Circle()
                .fill(Palette.sage)
                .frame(width: 7, height: 7)
            Text("房间配方：\(player.activeRecipeName)")
                .font(.bodyFont(12.5, weight: .semibold))
                .foregroundStyle(Palette.text)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
        }
        let mixerButton = Button {
            HapticFeedback.light()
            showingMixer = true
        } label: {
            Text("调音台")
                .font(.bodyFont(11.5, weight: .semibold))
                .foregroundStyle(Palette.sage)
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(Palette.sage.opacity(0.12), in: Capsule())
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressFeedback)

        return VStack(alignment: .leading, spacing: 10) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    recipeTitle
                    mixerButton
                }
            } else {
                HStack(spacing: 8) {
                    recipeTitle
                    Spacer(minLength: 8)
                    mixerButton
                }
            }

            ResponsiveScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(player.recipes) { recipe in
                        let selected = player.activeRecipeID != nil
                            ? player.activeRecipeID == recipe.id
                            : player.activeRecipeName == recipe.name
                        Button {
                            HapticFeedback.light()
                            player.applyRecipe(recipe)
                        } label: {
                            Text(recipe.name)
                                .font(.bodyFont(11.5, weight: selected ? .semibold : .regular))
                                .foregroundStyle(selected ? Palette.paperButtonInk : Palette.text.opacity(0.84))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 5.5)
                                .background(selected ? Palette.paperButtonFill : Palette.surfaceLight, in: Capsule())
                                .overlay(Capsule().stroke(selected ? Palette.paperButtonFill : Palette.border, lineWidth: 0.9))
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.pressFeedback)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .paperCard(cornerRadius: 18, shadowRadius: 8)
    }
}

// MARK: - 窗景明信片声景卡

private struct BossSceneCard: View {
    @EnvironmentObject private var player: CalmPlayer
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let scene: BossScene
    let isCurrentWindow: Bool
    let milkSupporter: Bool
    let onEnter: () -> Void

    private var isCurrentPlaying: Bool {
        player.isPlaying && isCurrentWindow
    }

    var body: some View {
        let artShape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let sceneDetails = VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(scene.name)
                    .font(.display(19.5, weight: .semibold))
                    .foregroundStyle(Palette.text)
                if isCurrentWindow {
                    Text("正在窗外")
                        .font(.bodyFont(10.5, weight: .semibold))
                        .foregroundStyle(Palette.sage)
                }
            }

            Text(scene.description)
                .font(.bodyFont(12))
                .lineSpacing(4)
                .foregroundStyle(Palette.muted)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        let enterButton = Button(action: onEnter) {
            Text("推开窗")
                .font(.bodyFont(11.5, weight: .semibold))
                .foregroundStyle(isCurrentWindow ? Palette.paperButtonInk : Palette.text)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(isCurrentWindow ? Palette.paperButtonFill : Palette.surfaceLight, in: Capsule())
                .overlay(Capsule().stroke(isCurrentWindow ? Palette.paperButtonFill : Palette.border, lineWidth: 0.9))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressFeedback)
        .accessibilityLabel("推开\(scene.name)")
        .accessibilityHidden(true)

        return VStack(alignment: .leading, spacing: 0) {
            Button(action: onEnter) {
                BossSceneArt(
                    scene: scene,
                    active: isCurrentPlaying,
                    painterly: true,
                    defersArtwork: true
                )
                .frame(maxWidth: .infinity)
                .frame(height: 132)
                .clipShape(artShape)
                .contentShape(artShape)
                .overlay(artShape.stroke(Color.white.opacity(0.18), lineWidth: 0.8))
                .overlay(alignment: .top) {
                    HStack(spacing: 8) {
                        Text(scene.duration)
                            .font(.bodyFont(10.5, weight: .semibold))
                            .foregroundStyle(Color(red: 1.0, green: 0.992, blue: 0.984))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color(red: 0.11, green: 0.08, blue: 0.06).opacity(0.56), in: Capsule())

                        Spacer(minLength: 8)

                        if scene.isSeasonal {
                            let _ = milkSupporter
                            Text("季风限定")
                                .font(.bodyFont(10.5, weight: .semibold))
                                .foregroundStyle(Color(red: 0.216, green: 0.169, blue: 0.129))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Color(red: 0.910, green: 0.651, blue: 0.392).opacity(0.92), in: Capsule())
                        }
                    }
                    .padding(9)
                }
            }
            .buttonStyle(.pressFeedback)
            .accessibilityLabel("进入\(scene.name)")
            .accessibilityAddTraits(isCurrentWindow ? .isSelected : [])

            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 10) {
                        sceneDetails
                        enterButton
                    }
                } else {
                    HStack(alignment: .center, spacing: 10) {
                        sceneDetails
                        enterButton
                    }
                }
            }
            .padding(.horizontal, 4)
            .padding(.top, 10)
            .padding(.bottom, 2)
        }
        .padding(12)
        .paperCard(cornerRadius: 18, shadowRadius: 8)
    }
}

// MARK: - 专辑入口四格小图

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
                .stroke(Palette.text.opacity(0.10), lineWidth: 0.8)
        )
    }

    @ViewBuilder
    private func cell(_ scene: BossScene) -> some View {
        DeferredArtwork(name: scene.artworkName, pixels: 320) {
            BossSceneArt(scene: scene, active: false, painterly: true)
        }
        .frame(width: 28, height: 28)
        .clipped()
        .contentShape(Rectangle())
    }
}

// MARK: - 专辑库（二级页）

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
                ResponsiveScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        PageHeaderBar(title: "全部专辑", onBack: onBack)
                            .padding(.top, 16)

                        VStack(alignment: .leading, spacing: 6) {
                            Text("按专辑整理")
                                .font(.bodyFont(11.5, weight: .medium))
                                .tracking(1.2)
                                .foregroundStyle(Palette.sage)
                            Text("专辑")
                                .font(.display(26, weight: .semibold))
                                .foregroundStyle(Palette.text)
                            Text("每张专辑按心情与声景整理，随心选一首循环。")
                                .font(.bodyFont(13))
                                .lineSpacing(5)
                                .foregroundStyle(Palette.muted)
                                .padding(.top, 2)
                        }
                        .padding(.top, 18)

                        LazyVStack(spacing: 12) {
                            ForEach(categories) { category in
                                AlbumRow(category: category) {
                                    withAnimation(.easeInOut(duration: 0.22)) { activeCategory = category }
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                        .padding(.top, 20)
                        .padding(.bottom, 32)
                    }
                    .padding(.horizontal, 22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .transition(.opacity)
            }
        }
    }
}

// MARK: - 专辑行

private struct AlbumRow: View {
    @EnvironmentObject private var player: CalmPlayer
    let category: ExploreCategory
    let onOpen: () -> Void

    private var artTrack: SoundTrack { category.artworkTrack ?? SoundTrack.rain }

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    BossSceneArt(
                        scene: category.bossScene,
                        active: player.isPlaying && player.currentTrack.category == category.id,
                        painterly: true, maxPixelSize: 320, defersArtwork: true
                    )
                    .frame(width: 82, height: 66)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                    VStack(alignment: .leading, spacing: 4) {
                        Text(category.title)
                            .font(.display(19, weight: .semibold))
                            .foregroundStyle(Palette.text)
                        Text("\(category.trackCount) 首 · \(category.subtitle)")
                            .font(.bodyFont(12))
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.muted.opacity(0.55))
                }
                .padding(.leading, 12)
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressFeedback)
            .accessibilityLabel("进入\(category.title)")

            Button {
                player.toggleFavorite(artTrack)
            } label: {
                let isFav = player.isFavorite(artTrack)
                Image(systemName: isFav ? "heart.fill" : "heart")
                    .font(.system(size: 14))
                    .foregroundStyle(isFav ? Palette.peach : Palette.text.opacity(0.62))
                    .frame(width: 34, height: 34)
                    .background(Palette.surfaceLight, in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressFeedback)
            .accessibilityLabel(player.isFavorite(artTrack) ? "取消收藏代表曲「\(artTrack.title)」" : "收藏代表曲「\(artTrack.title)」")
            .padding(.trailing, 8)
        }
        .paperCard(cornerRadius: 20, shadowRadius: 8)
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
        ResponsiveScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                PageHeaderBar(title: "专辑", onBack: onBack)
                    .padding(.top, 16)

                VStack(alignment: .leading, spacing: 6) {
                    Text(category.collections.first?.subtitle ?? "轻松频率")
                        .font(.bodyFont(11.5, weight: .medium))
                        .tracking(1.2)
                        .foregroundStyle(Palette.sage)
                    Text(category.title)
                        .font(.display(26, weight: .semibold))
                        .foregroundStyle(Palette.text)
                    Text(category.subtitle)
                        .font(.bodyFont(13))
                        .lineSpacing(5)
                        .foregroundStyle(Palette.muted)
                        .padding(.top, 2)
                }
                .padding(.top, 18)

                if let first = tracks.first {
                    PrimaryPillButton(title: "播放专辑（\(tracks.count) 首）", systemImage: "play.fill") {
                        onPlay(first, tracks)
                    }
                    .padding(.top, 20)
                }

                LazyVStack(spacing: 10) {
                    ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
                        Button {
                            onPlay(track, tracks)
                        } label: {
                            HStack(spacing: 13) {
                                TrackArtwork(track: track, size: 56)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(track.title)
                                        .font(.display(17, weight: .medium))
                                        .foregroundStyle(Palette.text)
                                    Text(track.subtitle)
                                        .font(.bodyFont(12))
                                        .foregroundStyle(Palette.muted)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                if player.currentTrack.id == track.id && player.isPlaying {
                                    Image(systemName: "waveform")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(Palette.sage)
                                } else {
                                    Text(String(format: "%02d", index + 1))
                                        .font(.bodyFont(11.5))
                                        .foregroundStyle(Palette.muted.opacity(0.75))
                                }
                            }
                            .padding(12)
                            .paperCard(cornerRadius: 18, shadowRadius: 6)
                        }
                        .buttonStyle(.pressFeedback)
                        .accessibilityLabel("播放\(track.title)")
                    }
                }
                .padding(.top, 20)

                Text(tracks.count > 1 ? "播放时按本板块顺序循环，可随时切换上一首或下一首。" : "播放时会自动单曲循环这一首声音，随时可切换其他声景。")
                    .font(.bodyFont(12))
                    .lineSpacing(5)
                    .foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 16)
                    .padding(.bottom, 32)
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
                TrackArtwork(track: track, size: 60)
                VStack(alignment: .leading, spacing: 5) {
                    Text(track.title)
                        .font(.display(17))
                        .foregroundStyle(Palette.text)
                    Text(track.subtitle)
                        .font(.bodyFont(12))
                        .foregroundStyle(Palette.muted)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(Palette.sage)
            }
            .padding(13)
            .paperCard(cornerRadius: 20, shadowRadius: 8)
        }
        .buttonStyle(.pressFeedback)
        .accessibilityLabel("播放\(track.title)")
    }
}
