import SwiftUI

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
    }
    .frame(maxWidth: .infinity)
    .padding(24)
    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 22))
}

struct ScienceBlock: Codable, Hashable {
    enum Kind: String, Codable {
        case title
        case heading
        case subheading
        case paragraph
    }

    let kind: Kind
    let text: String
}

struct ScienceArticle: Codable, Identifiable, Hashable {
    let id: Int
    let title: String
    let subtitle: String
    let minutes: Int
    let summary: String
    let sourceURL: String
    let image: String
    let blocks: [ScienceBlock]

    var category: String {
        switch id {
        case 5, 6, 8: "睡眠"
        case 7: "专注"
        default: "声音原理"
        }
    }

    var relatedTrack: SoundTrack {
        switch id {
        case 5, 6: .sleep
        case 7: .focus
        case 8, 9, 10: .rain
        default: .deepRelaxation
        }
    }

    var searchText: String {
        ([title, subtitle, summary, category] + blocks.map(\.text)).joined(separator: " ")
    }
}

private struct ScienceCollection: Codable {
    let articles: [ScienceArticle]
}

enum ScienceLibrary {
    static let articles = Task.detached(priority: .userInitiated) { loadArticles() }

    private static func loadArticles() -> [ScienceArticle] {
        guard let url = Bundle.main.url(forResource: "science", withExtension: "json", subdirectory: "Science"),
              let data = try? Data(contentsOf: url),
              let collection = try? JSONDecoder().decode(ScienceCollection.self, from: data) else {
            return []
        }
        return collection.articles
    }
}

struct ScienceImage: View {
    let article: ScienceArticle

    var body: some View {
        DeferredArtwork(name: article.image, pixels: 640, folder: "Science") {
            ZStack {
                Palette.surfaceLight
                Image(systemName: "waveform")
                    .font(.system(size: 28))
                    .foregroundStyle(Palette.sky)
            }
        }
    }
}

struct ScienceLibraryView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var player: CalmPlayer
    var showsCloseButton = true
    let onPlay: (SoundTrack) -> Void

    @State private var query = ""
    @State private var category = "全部"
    @State private var selectedArticle: ScienceArticle?
    @State private var articles: [ScienceArticle] = []
    @State private var loaded = false
    private let categories = ["全部", "睡眠", "专注", "声音原理"]

    private var filteredArticles: [ScienceArticle] {
        articles.filter { article in
            (category == "全部" || article.category == category) &&
            (query.isEmpty || article.searchText.localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        NavigationStack {
            ResponsiveScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 9) {
                        Label("轻松频率 · 声音研究所", systemImage: "waveform")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.94))
                        Text("声音，如何带你\n进入状态？")
                            .font(.system(size: 29, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineSpacing(3)
                        Text("从节律、频率、睡眠和注意力，了解每一段声景背后的设计。")
                            .font(.system(size: 13, design: .rounded))
                            .foregroundStyle(.white.opacity(0.88))
                            .lineSpacing(3)
                        Text(loaded ? "\(articles.count) 篇文章 · 正文与配图可离线阅读" : "正文与配图可离线阅读")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.86))
                            .padding(.top, 3)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(22)
                    .background(
                        LinearGradient(colors: [Palette.blue, Palette.purple, Palette.sky], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 26)
                    )

                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
                        TextField("搜索声音、睡眠或专注", text: $query)
                            .font(.system(size: 15, design: .rounded))
                            .foregroundStyle(Palette.text)
                            .submitLabel(.search)
                        if !query.isEmpty {
                            Button("清空搜索") { query = "" }
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(Palette.sky)
                        }
                    }
                    .padding(15)
                    .background(Palette.surfaceLight, in: RoundedRectangle(cornerRadius: 17))

                    Picker("文章分类", selection: $category) {
                        ForEach(categories, id: \.self) { Text($0) }
                    }
                    .pickerStyle(.segmented)

                    if !loaded {
                        ProgressView("正在读取文章")
                    } else if articles.isEmpty {
                        emptyState(icon: "book.closed", title: "文章暂不可用", message: "请通过 Xcode 重新安装包含文章资源的应用。")
                    } else if filteredArticles.isEmpty {
                        emptyState(icon: "magnifyingglass", title: "没有找到相关文章", message: "试试其他关键词，或切换到「全部」。")
                    } else {
                        ForEach(filteredArticles) { article in
                            Button {
                                selectedArticle = article
                            } label: {
                                articleCard(article)
                            }
                            .buttonStyle(.pressFeedback)
                            .contentShape(RoundedRectangle(cornerRadius: 24))
                        }
                    }
                }
                .padding(20)
            }
            .background(Palette.background.ignoresSafeArea())
            .fullScreenCover(item: $selectedArticle) { article in
                NavigationStack {
                    ScienceArticleView(article: article, onPlay: onPlay) {
                        selectedArticle = nil
                    }
                }
            }
            .task {
                let result = await ScienceLibrary.articles.value
                guard !Task.isCancelled else { return }
                articles = result
                loaded = true
            }
            .navigationTitle("聆听科学")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if showsCloseButton {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("关闭") { dismiss() }
                    }
                }
            }
        }
    }

    private func articleCard(_ article: ScienceArticle) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ScienceImage(article: article)
                .frame(maxWidth: .infinity)
                .frame(height: 156)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 18))
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(article.category)
                        .foregroundStyle(Palette.sky)
                    Spacer()
                    Label("\(article.minutes) 分钟", systemImage: "book")
                        .foregroundStyle(Palette.muted)
                }
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                Text(article.title)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.text)
                    .lineSpacing(3)
                Text(article.summary)
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(Palette.muted)
                    .lineSpacing(3)
                    .lineLimit(2)
            }
            .padding(.horizontal, 3)
        }
        .padding(13)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 24))
        .accessibilityElement(children: .combine)
        .accessibilityHint("打开文章")
    }
}

private struct ScienceArticleView: View {
    @EnvironmentObject private var player: CalmPlayer
    @AppStorage("quietflow.articleTextSize") private var textSize = 18.0
    let article: ScienceArticle
    let onPlay: (SoundTrack) -> Void
    let onClose: () -> Void

    private var isRelatedTrackPlaying: Bool {
        player.isPlaying && player.currentTrack.id == article.relatedTrack.id
    }

    var body: some View {
        GeometryReader { geometry in
            ResponsiveScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                GeometryReader { imageGeometry in
                    ScienceImage(article: article)
                        .frame(width: imageGeometry.size.width, height: 210)
                        .clipped()
                }
                .frame(height: 210)
                .clipShape(RoundedRectangle(cornerRadius: 24))
                HStack(spacing: 12) {
                    Label(article.category, systemImage: "waveform")
                    Label("\(article.minutes) 分钟阅读", systemImage: "book")
                    Spacer()
                    Label("可离线", systemImage: "checkmark.circle.fill")
                }
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.sky)
                Text(article.title)
                    .font(.system(size: 29, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.text)
                    .lineSpacing(4)
                Text(article.subtitle)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.muted)
                    .lineSpacing(4)
                Button {
                    if isRelatedTrackPlaying {
                        player.playPause()
                    } else {
                        onPlay(article.relatedTrack)
                    }
                } label: {
                    Label(isRelatedTrackPlaying ? "暂停陪伴声景" : "边听边读 · \(article.relatedTrack.scene)", systemImage: isRelatedTrackPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Palette.blue, in: Capsule())
                }
                .buttonStyle(.pressFeedback)
                ForEach(Array(article.blocks.enumerated()), id: \.offset) { _, block in
                    switch block.kind {
                    case .title:
                        EmptyView()
                    case .heading:
                        Text(block.text)
                            .font(.system(size: textSize + 5, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.text)
                            .lineSpacing(4)
                            .padding(.top, 12)
                    case .subheading:
                        Text(block.text)
                            .font(.system(size: textSize + 1, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.sky)
                            .lineSpacing(4)
                            .padding(.top, 6)
                    case .paragraph:
                        Text(block.text)
                            .font(.system(size: textSize, design: .rounded))
                            .foregroundStyle(Palette.text)
                            .lineSpacing(textSize * 0.48)
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    Label("内容来自轻松频率官网", systemImage: "link")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.text)
                    Text("正文与配图已随应用收录，可离线阅读。科普内容用于了解声音设计，不替代专业医疗建议。")
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.muted)
                        .lineSpacing(3)
                    if let url = URL(string: article.sourceURL) {
                        Link("在官网查看原文", destination: url)
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
            }
                .frame(width: max(geometry.size.width - 40, 0), alignment: .leading)
                .padding(20)
                .textSelection(.enabled)
            }
        }
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("聆听科学")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("返回文章列表", action: onClose)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("正文字号", selection: $textSize) {
                        Text("较小").tag(16.0)
                        Text("标准").tag(18.0)
                        Text("较大").tag(21.0)
                        Text("特大").tag(24.0)
                    }
                } label: {
                    Image(systemName: "textformat.size")
                }
                .accessibilityLabel("调整正文字号")
            }
        }
    }
}
