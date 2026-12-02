import SwiftUI
import UIKit

private func emptyState(icon: String, title: String, message: String) -> some View {
    VStack(spacing: 13) {
        Image(systemName: icon)
            .font(.system(size: 31))
            .foregroundStyle(Palette.sky)
        Text(title)
            .font(.bodyFont(18, weight: .bold))
            .foregroundStyle(Palette.text)
        Text(message)
            .font(.bodyFont(13))
            .foregroundStyle(Palette.muted)
            .multilineTextAlignment(.center)
    }
    .frame(maxWidth: .infinity)
    .padding(24)
    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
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
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var player: CalmPlayer
    var showsCloseButton = true
    let onPlay: (SoundTrack) -> Void

    @State private var query = ""
    @State private var category = "全部"
    @State private var selectedArticle: ScienceArticle?
    @State private var articles: [ScienceArticle] = []
    @State private var loaded = false
    private let categories = ["全部", "睡眠", "专注", "声音原理"]

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredArticles: [ScienceArticle] {
        articles.filter { article in
            (category == "全部" || article.category == category) &&
            (trimmedQuery.isEmpty || article.searchText.localizedCaseInsensitiveContains(trimmedQuery))
        }
    }

    var body: some View {
        NavigationStack {
            ResponsiveScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 9) {
                        Label("轻松频率 · 声音研究所", systemImage: "waveform")
                            .font(.bodyFont(13, weight: .bold))
                            .foregroundStyle(.white.opacity(0.94))
                        Text("声音，如何带你\n进入状态？")
                            .font(.display(29, weight: .bold))
                            .foregroundStyle(.white)
                            .lineSpacing(3)
                        Text("从节律、频率、睡眠和注意力，了解每一段声景背后的设计。")
                            .font(.bodyFont(13))
                            .foregroundStyle(.white.opacity(0.88))
                            .lineSpacing(3)
                        Text(loaded ? "\(articles.count) 篇文章 · 正文与配图可离线阅读" : "正文与配图可离线阅读")
                            .font(.bodyFont(11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.86))
                            .padding(.top, 3)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(22)
                    .background(
                        LinearGradient(
                            colors: colorScheme == .dark
                                ? [
                                    Color(red: 0.36, green: 0.19, blue: 0.14),
                                    Color(red: 0.26, green: 0.16, blue: 0.13),
                                    Color(red: 0.44, green: 0.23, blue: 0.16)
                                ]
                                : [
                                    Color(red: 0.56, green: 0.27, blue: 0.17),
                                    Color(red: 0.43, green: 0.24, blue: 0.18),
                                    Color(red: 0.62, green: 0.31, blue: 0.19)
                                ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        in: RoundedRectangle(cornerRadius: 26, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .stroke(Palette.border, lineWidth: 0.8)
                    )

                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
                        TextField("搜索声音、睡眠或专注", text: $query)
                            .font(.bodyFont(15))
                            .foregroundStyle(Palette.text)
                            .submitLabel(.search)
                        if !query.isEmpty {
                            Button {
                                query = ""
                            } label: {
                                Text("清空搜索")
                                    .font(.bodyFont(12, weight: .medium))
                                    .foregroundStyle(Palette.sky)
                                    .frame(minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                        }
                    }
                    .padding(.horizontal, 15)
                    .padding(.vertical, 6)
                    .frame(minHeight: 50)
                    .background(Palette.surfaceLight, in: RoundedRectangle(cornerRadius: 17, style: .continuous))

                    Picker("文章分类", selection: $category) {
                        ForEach(categories, id: \.self) { Text($0) }
                    }
                    .pickerStyle(.segmented)

                    if !loaded {
                        ProgressView("正在读取文章")
                    } else if articles.isEmpty {
                        emptyState(icon: "book.closed", title: "文章暂不可用", message: "当前未能读取离线文章，请重启应用后再试。")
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
                            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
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
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(article.category)
                        .foregroundStyle(Palette.sky)
                    Spacer()
                    Label("\(article.minutes) 分钟", systemImage: "book")
                        .foregroundStyle(Palette.muted)
                }
                .font(.bodyFont(11, weight: .semibold))
                Text(article.title)
                    .font(.display(20, weight: .bold))
                    .foregroundStyle(Palette.text)
                    .multilineTextAlignment(.leading)
                    .lineSpacing(3)
                Text(article.summary)
                    .font(.bodyFont(13))
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.leading)
                    .lineSpacing(3)
                    .lineLimit(2)
            }
            .padding(.horizontal, 3)
        }
        .padding(13)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityHint("打开文章")
    }
}

private struct ScienceArticleView: View {
    @EnvironmentObject private var player: CalmPlayer
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage("quietflow.articleTextSize") private var textSize = 18.0
    let article: ScienceArticle
    let onPlay: (SoundTrack) -> Void
    let onClose: () -> Void

    private var scaledTextSize: CGFloat {
        UIFontMetrics(forTextStyle: .body).scaledValue(
            for: CGFloat(textSize),
            compatibleWith: UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(dynamicTypeSize))
        )
    }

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
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                HStack(spacing: 12) {
                    Label(article.category, systemImage: "waveform")
                    Label("\(article.minutes) 分钟阅读", systemImage: "book")
                    Spacer()
                    Label("可离线", systemImage: "checkmark.circle.fill")
                }
                .font(.bodyFont(11, weight: .semibold))
                .foregroundStyle(Palette.sky)
                Text(article.title)
                    .font(.display(29, weight: .bold))
                    .foregroundStyle(Palette.text)
                    .lineSpacing(4)
                Text(article.subtitle)
                    .font(.bodyFont(15, weight: .medium))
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
                        .font(.bodyFont(14, weight: .bold))
                        .foregroundStyle(Palette.paperButtonInk)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Palette.paperButtonFill, in: Capsule())
                }
                .buttonStyle(.pressFeedback)
                ForEach(Array(article.blocks.enumerated()), id: \.offset) { _, block in
                    switch block.kind {
                    case .title:
                        EmptyView()
                    case .heading:
                        Text(block.text)
                            .font(.system(size: scaledTextSize + 5, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.text)
                            .lineSpacing(4)
                            .padding(.top, 12)
                    case .subheading:
                        Text(block.text)
                            .font(.system(size: scaledTextSize + 1, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.sky)
                            .lineSpacing(4)
                            .padding(.top, 6)
                    case .paragraph:
                        Text(block.text)
                            .font(.system(size: scaledTextSize, design: .rounded))
                            .foregroundStyle(Palette.text)
                            .lineSpacing(scaledTextSize * 0.48)
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    Label("内容来自轻松频率官网", systemImage: "link")
                        .font(.bodyFont(13, weight: .semibold))
                        .foregroundStyle(Palette.text)
                    Text("正文与配图已随应用收录，可离线阅读。科普内容用于了解声音设计，不替代专业医疗建议。")
                        .font(.bodyFont(12))
                        .foregroundStyle(Palette.muted)
                        .lineSpacing(3)
                    if let url = URL(string: article.sourceURL) {
                        Link("在官网查看原文", destination: url)
                            .font(.bodyFont(14, weight: .semibold))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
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
                    Button {
                        textSize = max(16, textSize - 1)
                    } label: {
                        Label("减小字号", systemImage: "textformat.size.smaller")
                    }
                    .disabled(textSize <= 16)

                    Button {
                        textSize = min(24, textSize + 1)
                    } label: {
                        Label("增大字号", systemImage: "textformat.size.larger")
                    }
                    .disabled(textSize >= 24)

                    Divider()

                    ForEach([(16.0, "较小"), (18.0, "标准"), (21.0, "较大"), (24.0, "特大")], id: \.0) { preset, label in
                        Button {
                            textSize = preset
                        } label: {
                            if Int(textSize.rounded()) == Int(preset) {
                                Label("\(label)（\(Int(preset)) 点）", systemImage: "checkmark")
                            } else {
                                Text("\(label)（\(Int(preset)) 点）")
                            }
                        }
                    }
                } label: {
                    Image(systemName: "textformat.size")
                }
                .accessibilityLabel("调整正文字号，当前 \(Int(textSize.rounded())) 点")
            }
        }
    }
}
