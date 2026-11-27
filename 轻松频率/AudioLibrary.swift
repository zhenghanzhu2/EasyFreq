import Foundation
import UniformTypeIdentifiers

enum QuietRainAsset {
    static let folder = "RoomAmbience"
    static let sourceName = "06 小雨 - 湖边"
    static let url = Bundle.main.url(forResource: "quiet-window-rain", withExtension: "wav",
                                     subdirectory: "Audio/\(folder)")
}

/// A bundled sound and its folder-based scene metadata.
/// The ID remains stable when the same recording changes its file extension.
struct SoundTrack: Identifiable, Hashable, Codable {
    var streamURL: URL? = nil
    let id: String
    let title: String
    let subtitle: String
    let resourceName: String
    let resourceExtension: String
    let icon: String
    let scene: String
    let category: String

    init(
        id: String,
        title: String,
        subtitle: String,
        resourceName: String,
        resourceExtension: String = "",
        icon: String,
        scene: String,
        category: String = "05 其他"
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.resourceName = resourceName
        self.resourceExtension = resourceExtension
        self.icon = icon
        self.scene = scene
        self.category = category
    }

    static let sleep = SoundTrack(
        id: "sleep", title: "睡眠1", subtitle: "睡前放松 · 慢慢卸下今天",
        resourceName: "sleep", resourceExtension: "m4a", icon: "moon.stars.fill",
        scene: "睡前放松", category: "01 睡眠"
    )
    static let sleep2 = SoundTrack(
        id: "sleep2", title: "睡眠2", subtitle: "睡前放松 · 慢慢卸下今天",
        resourceName: "睡眠2", icon: "moon.stars.fill",
        scene: "睡前放松", category: "01 睡眠"
    )
    static let focus = SoundTrack(
        id: "focus", title: "ADHD专注音乐", subtitle: "专注片刻 · D小调 · 120 BPM",
        resourceName: "focus", resourceExtension: "m4a", icon: "sparkle",
        scene: "专注片刻", category: "02 专注"
    )
    static let deepRelaxation = SoundTrack(
        id: "cat", title: "猫的光合作用", subtitle: "原创氛围 · 深度放松",
        resourceName: "cat", resourceExtension: "m4a", icon: "leaf.fill",
        scene: "深度放松", category: "03 深度放松"
    )
    static let rain = SoundTrack(
        id: "rain", title: "雨 - 森林", subtitle: "雨日安静 · 森林雨声",
        resourceName: "rain", resourceExtension: "m4a", icon: "cloud.rain.fill",
        scene: "雨日安静", category: "04 雨声"
    )

    private static let featured = [sleep, sleep2, focus, deepRelaxation, rain]
    private static let audioRoot = "Audio"
    private static let extraExtensions: Set<String> = [
        "3gp", "aac", "ac3", "aif", "aifc", "aiff", "alac", "amr", "ape",
        "au", "awb", "caf", "dff", "dsf", "dts", "eac3", "flac", "m4a",
        "m4b", "m4r", "mka", "mp2", "mp3", "mp4", "oga", "ogg", "opus",
        "snd", "spx", "tta", "wav", "wave", "webm", "wma", "wv"
    ]

    /// Audio is a folder reference: adding a file in Finder and rebuilding is enough.
    /// AVAudioPlayer, rather than an extension allow-list, decides whether its codec plays.
    private static let mainCatalog: (tracks: [SoundTrack], urlsByID: [String: URL]) = buildCatalog(in: .main)
    static let all: [SoundTrack] = mainCatalog.tracks
    private static let cachedURLsByID: [String: URL] = mainCatalog.urlsByID

    static func tracks(in bundle: Bundle) -> [SoundTrack] {
        if bundle == .main {
            return all
        }
        return buildCatalog(in: bundle).tracks
    }

    private static func buildCatalog(in bundle: Bundle) -> (tracks: [SoundTrack], urlsByID: [String: URL]) {
        let files = candidateFiles(in: bundle)
        guard !files.isEmpty else { return (featured, [:]) }

        var urlsByID: [String: URL] = [:]
        var claimedKeys: Set<String> = []
        var result = featured.map { track in
            let choices = files.filter { $0.category == track.category && $0.name == track.resourceName }
            let match = choices.first { $0.url.pathExtension.lowercased() == track.resourceExtension }
                ?? choices.first
            guard let match else { return track }
            claimedKeys.insert(match.key)
            let resolved = track.withExtension(match.url.pathExtension.lowercased())
            urlsByID[resolved.id] = match.url
            return resolved
        }

        let additions = files
            .filter { !claimedKeys.contains($0.key) && $0.name != "soft-tides" }
            .sorted { lhs, rhs in
                lhs.category == rhs.category
                    ? lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
                    : lhs.category.localizedStandardCompare(rhs.category) == .orderedAscending
            }
            .map { file in
                let track = discoveredTrack(from: file)
                urlsByID[track.id] = file.url
                return track
            }
        result.append(contentsOf: additions)
        return (result, urlsByID)
    }

    static func streamed(category: String, resourceName: String, url: URL) -> SoundTrack {
        var track = featured.first { $0.category == category && $0.resourceName == resourceName }
            ?? discoveredTrack(from: AudioFile(url: url, category: category, name: resourceName))
        track.streamURL = url
        return track
    }

    var audioURL: URL? {
        if let cached = Self.cachedURLsByID[id],
           resourceExtension.isEmpty || cached.pathExtension.lowercased() == resourceExtension.lowercased() {
            return cached
        }
        guard let folder = Bundle.main.resourceURL?
            .appendingPathComponent(Self.audioRoot, isDirectory: true)
            .appendingPathComponent(category, isDirectory: true),
            let files = try? FileManager.default.contentsOfDirectory(
                at: folder,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            ) else { return nil }

        let preferredExtension = resourceExtension.lowercased()
        let matches = files.filter {
            $0.deletingPathExtension().lastPathComponent == resourceName && Self.isAudioCandidate($0)
        }
        if let preferred = matches.first(where: { $0.pathExtension.lowercased() == preferredExtension }) {
            return preferred
        }
        let sortedMatches = matches.sorted { $0.lastPathComponent < $1.lastPathComponent }
        return sortedMatches.first
    }

    var artworkID: String {
        switch category {
        case "01 睡眠": "sleep"
        case "02 专注": "focus"
        case "04 雨声": "rain"
        default: "cat"
        }
    }

    var searchText: String {
        [title, subtitle, scene, resourceName].joined(separator: " ")
    }

    private func withExtension(_ newExtension: String) -> SoundTrack {
        SoundTrack(
            id: id, title: title, subtitle: subtitle, resourceName: resourceName,
            resourceExtension: newExtension, icon: icon, scene: scene, category: category
        )
    }

    private static func discoveredTrack(from file: AudioFile) -> SoundTrack {
        let title = file.name.replacingOccurrences(of: "_", with: " ")
        return SoundTrack(
            id: "audio/\(file.category)/\(file.name)",
            title: title,
            subtitle: subtitle(for: file.category),
            resourceName: file.name,
            resourceExtension: file.url.pathExtension.lowercased(),
            icon: icon(for: file.category),
            scene: scene(for: file.category),
            category: file.category
        )
    }

    private static func subtitle(for category: String) -> String {
        switch category {
        case "01 睡眠": "睡前放松 · 慢慢卸下今天"
        case "02 专注": "专注片刻 · 留一点安静给自己"
        case "03 深度放松": "原创氛围 · 深度放松"
        case "04 雨声": "雨日安静 · 自然白噪音"
        default: "轻松频率 · 本地声景"
        }
    }

    private static func scene(for category: String) -> String {
        switch category {
        case "01 睡眠": "睡前放松"
        case "02 专注": "专注片刻"
        case "03 深度放松": "深度放松"
        case "04 雨声": "雨日安静"
        default: "轻松频率"
        }
    }

    private static func icon(for category: String) -> String {
        switch category {
        case "01 睡眠": "moon.stars.fill"
        case "02 专注": "sparkle"
        case "03 深度放松": "leaf.fill"
        case "04 雨声": "cloud.rain.fill"
        default: "waveform"
        }
    }

    private struct AudioFile {
        let url: URL
        let category: String
        let name: String

        var key: String { "\(category)/\(name)" }
    }

    private static func candidateFiles(in bundle: Bundle) -> [AudioFile] {
        guard let root = bundle.resourceURL?.appendingPathComponent(audioRoot, isDirectory: true),
              let enumerator = FileManager.default.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
              ) else { return [] }

        return enumerator.compactMap { item in
            guard let url = item as? URL,
                  (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
                  url.deletingLastPathComponent().lastPathComponent != QuietRainAsset.folder,
                  isAudioCandidate(url) else { return nil }
            return AudioFile(
                url: url,
                category: url.deletingLastPathComponent().lastPathComponent,
                name: url.deletingPathExtension().lastPathComponent
            )
        }
    }

    private static func isAudioCandidate(_ url: URL) -> Bool {
        let pathExtension = url.pathExtension.lowercased()
        guard !pathExtension.isEmpty else { return false }
        // Fast path for bundled formats avoids dozens of UTType lookups during catalog discovery.
        if extraExtensions.contains(pathExtension) { return true }
        return UTType(filenameExtension: pathExtension)?.conforms(to: .audio) == true
    }
}

/// The visible hierarchy is built from the same folder catalog as playback.
/// Empty folders never create an empty destination in Explore.
struct SoundCollection: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let tracks: [SoundTrack]
}

struct ExploreCategory: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let collections: [SoundCollection]

    var trackCount: Int { collections.reduce(0) { $0 + $1.tracks.count } }
    var artworkTrack: SoundTrack? { collections.first?.tracks.first }

    var albumTabTitle: String {
        switch id {
        case "01 睡眠": return "睡眠"
        case "02 专注": return "专注"
        case "03 深度放松": return "深度放松"
        case "04 雨声": return "雨声"
        default: return title
        }
    }

    var albumSheetTitle: String {
        switch id {
        case "01 睡眠": return "睡眠专辑"
        case "02 专注": return "专注专辑"
        case "03 深度放松": return "深度放松"
        case "04 雨声": return "雨声专辑"
        default: return title
        }
    }

    static func albumTracks(for categoryID: String) -> [SoundTrack] {
        if categoryID == BossScene.rain.categoryID {
            return BossScene.rain.tracks
        }
        return SoundTrack.all.filter { $0.category == categoryID }
    }

    static func library(tracks: [SoundTrack]) -> [ExploreCategory] {
        let definitions = [
            (id: "01 睡眠", title: "睡眠", subtitle: "慢慢卸下今天，安心入睡", icon: "moon.stars.fill", collection: "睡前放松", detail: "给入睡留一段温柔的缓冲"),
            (id: "02 专注", title: "专注", subtitle: "把注意力轻轻带回当下", icon: "sparkles", collection: "专注音乐", detail: "为工作与学习保留一段安静"),
            (id: "03 深度放松", title: "放松", subtitle: "放慢节奏，松开紧绷", icon: "leaf.fill", collection: "深度放松", detail: "用氛围音乐舒展身心"),
            (id: "04 雨声", title: "自然声音", subtitle: "听见自然，回到平静", icon: "cloud.rain.fill", collection: "雨声", detail: "森林与雨日的自然白噪音"),
            (id: "05 其他", title: "更多声音", subtitle: "发现更多轻松声景", icon: "waveform", collection: "其他声景", detail: "你添加的更多声音")
        ]
        return definitions.compactMap { definition in
            let matchingTracks = tracks.filter { $0.category == definition.id }
            guard !matchingTracks.isEmpty else { return nil }
            return ExploreCategory(
                id: definition.id,
                title: definition.title,
                subtitle: definition.subtitle,
                icon: definition.icon,
                collections: [SoundCollection(
                    id: definition.id,
                    title: definition.collection,
                    subtitle: definition.detail,
                    tracks: matchingTracks
                )]
            )
        }
    }
}
