#if targetEnvironment(simulator)
import SwiftUI

/// The simulator reaches the Mac's loopback interface. Audio bytes are requested by AVPlayer.
struct DemoMusicLibrary: View {
    let onPlay: (SoundTrack, [SoundTrack]) -> Void
    @State private var tracks: [SoundTrack] = []
    @State private var message: String?
    @State private var loading = true
    @State private var search = ""
    @Environment(\.dismiss) private var dismiss

    private struct Entry: Decodable {
        let name: String
        let category: String
        let route: String
    }

    private var matches: [SoundTrack] {
        search.isEmpty ? tracks : tracks.filter { $0.searchText.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        let results = matches
        List {
            if loading {
                ProgressView("正在读取曲库")
            } else if let message {
                Text(message)
                Button("重新连接") { Task { await refresh() } }
                    .background { ScrollTouchConfiguration().frame(width: 0, height: 0) }
            } else {
                ForEach(results) { track in
                    Button {
                        dismiss()
                        onPlay(track, results)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(track.title).foregroundStyle(Palette.text)
                                Text(track.category).font(.caption).foregroundStyle(Palette.muted)
                            }
                            Spacer()
                            Image(systemName: "play.circle").foregroundStyle(Palette.peach)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressFeedback)
                    .background {
                        if track.id == results.first?.id {
                            ScrollTouchConfiguration().frame(width: 0, height: 0)
                        }
                    }
                }
                if results.isEmpty { Text(tracks.isEmpty ? "曲库里还没有歌曲" : "没有匹配的歌曲") }
            }
        }
        .navigationTitle("云端曲库")
        .toolbar(.visible, for: .navigationBar)
        .searchable(text: $search, prompt: "搜索歌曲")
        .refreshable { await refresh() }
        .task { await refresh() }
    }

    private func refresh() async {
        loading = true
        defer { loading = false }
        do {
            let base = URL(string: "http://127.0.0.1:18765")!
            var request = URLRequest(url: base.appending(path: "catalog"))
            request.timeoutInterval = 5
            request.cachePolicy = .reloadIgnoringLocalCacheData
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let rows = try JSONDecoder().decode([Entry].self, from: data)
            tracks = try rows.map { row in
                guard row.route.hasPrefix("/audio/"), !row.route.dropFirst(7).contains("/"),
                      !row.name.isEmpty, !row.category.isEmpty else { throw URLError(.cannotParseResponse) }
                return SoundTrack.streamed(category: row.category, resourceName: row.name,
                                           url: base.appending(path: row.route))
            }
            message = nil
        } catch {
            if !Task.isCancelled {
                message = "未能连接本机曲库。请在 Mac 的工程目录双击「启动本地曲库」后重试。"
            }
        }
    }
}
#endif
