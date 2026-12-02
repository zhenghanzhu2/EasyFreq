import Foundation
import SwiftUI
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
                includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
              ) else { return [] }

        var results: [AudioFile] = []
        for case let url as URL in enumerator {
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey])
            if values?.isDirectory == true {
                if url.lastPathComponent == QuietRainAsset.folder {
                    enumerator.skipDescendants()
                }
                continue
            }
            guard values?.isRegularFile == true,
                  !url.pathComponents.contains(QuietRainAsset.folder),
                  isAudioCandidate(url) else { continue }
            results.append(
                AudioFile(
                    url: url,
                    category: url.deletingLastPathComponent().lastPathComponent,
                    name: url.deletingPathExtension().lastPathComponent
                )
            )
        }
        return results
    }

    static func isAudioCandidate(_ url: URL) -> Bool {
        let pathExtension = url.pathExtension.lowercased()
        guard !pathExtension.isEmpty else { return false }
        // Fast path for bundled formats avoids dozens of UTType lookups during catalog discovery.
        if extraExtensions.contains(pathExtension) { return true }
        return UTType(filenameExtension: pathExtension)?.conforms(to: .audio) == true
    }
}

// MARK: - 调音台白噪音目录（15 种注册声景 + Audio/RoomAmbience 自动发现）

enum AmbientZone: String, CaseIterable, Identifiable, Codable {
    case outdoor = "窗外自然"
    case indoor = "屋内氛围"
    case companion = "橘子与底噪"

    var id: String { rawValue }
    var title: String { rawValue }
}

struct AmbientSound: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let zone: AmbientZone
    let tintKey: String
    let gainScale: Double
    let preferredFileNames: [String]
    let audioURL: URL?
    let isCustomDiscovered: Bool

    var tint: Color {
        switch tintKey {
        case "sage": return Self.adaptiveTint(light: Color(red: 0.66, green: 0.33, blue: 0.20), dark: Palette.sage)
        case "oliveLeaf": return Palette.oliveLeaf
        case "peach": return Self.adaptiveTint(light: Color(red: 0.72, green: 0.38, blue: 0.17), dark: Palette.peach)
        case "twilightPlum": return Palette.twilightPlum
        case "calmSage": return Palette.calmSage
        case "mistSlate": return Palette.mistSlate
        case "honeyWarm": return Self.adaptiveTint(light: Color(red: 0.62, green: 0.40, blue: 0.14), dark: Palette.honeyWarm)
        case "apricotLight": return Self.adaptiveTint(light: Color(red: 0.68, green: 0.42, blue: 0.21), dark: Palette.apricotLight)
        case "purple": return Palette.purple
        default: return Palette.calmSage
        }
    }

    private static func adaptiveTint(light: Color, dark: Color) -> Color {
        let day = UIColor(light)
        let night = UIColor(dark)
        return Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? night : day
        })
    }
}

enum AmbientSoundLibrary {
    static let purrID = "purr"
    static let folder = QuietRainAsset.folder
    static let extraFolderName = "16 更多白噪音"

    private struct Spec {
        let id: String
        let title: String
        let subtitle: String
        let icon: String
        let zone: AmbientZone
        let tintKey: String
        let gainScale: Double
        let folderName: String
        let preferredFileNames: [String]
    }

    private static let specs: [Spec] = [
        // 窗外自然
        Spec(id: "rain", title: "细雨", subtitle: "窗台轻滴", icon: "cloud.rain",
             zone: .outdoor, tintKey: "oliveLeaf", gainScale: 0.85,
             folderName: "01 细雨", preferredFileNames: ["rain", "quiet-window-rain", "细雨", "雨声"]),
        Spec(id: "thunder", title: "远雷", subtitle: "云层低滚", icon: "cloud.bolt",
             zone: .outdoor, tintKey: "mistSlate", gainScale: 0.85,
             folderName: "02 远雷", preferredFileNames: ["thunder", "远雷", "雷声"]),
        Spec(id: "waves", title: "海浪", subtitle: "温柔潮汐", icon: "water.waves",
             zone: .outdoor, tintKey: "calmSage", gainScale: 0.42,
             folderName: "03 海浪", preferredFileNames: ["waves", "soft-tides", "海浪"]),
        Spec(id: "wind", title: "林风", subtitle: "松林晚风", icon: "wind",
             zone: .outdoor, tintKey: "oliveLeaf", gainScale: 0.65,
             folderName: "04 林风", preferredFileNames: ["wind", "林风", "风声"]),
        Spec(id: "birds", title: "鸟鸣", subtitle: "林间晨鸟", icon: "bird",
             zone: .outdoor, tintKey: "honeyWarm", gainScale: 0.68,
             folderName: "05 鸟鸣", preferredFileNames: ["birds", "鸟鸣", "鸟叫"]),
        Spec(id: "stream", title: "溪流", subtitle: "山涧流水", icon: "drop",
             zone: .outdoor, tintKey: "calmSage", gainScale: 0.65,
             folderName: "06 溪流", preferredFileNames: ["stream", "溪流", "流水"]),
        Spec(id: "crickets", title: "虫鸣", subtitle: "夏夜草虫", icon: "moon.stars",
             zone: .outdoor, tintKey: "twilightPlum", gainScale: 0.24,
             folderName: "07 虫鸣", preferredFileNames: ["crickets", "虫鸣", "夏夜虫鸣"]),
        Spec(id: "snow_wind", title: "风雪", subtitle: "窗外落雪", icon: "snowflake",
             zone: .outdoor, tintKey: "mistSlate", gainScale: 0.30,
             folderName: "08 风雪", preferredFileNames: ["snow_wind", "snow-wind", "风雪"]),

        // 屋内氛围
        Spec(id: "hearth", title: "炉火", subtitle: "木柴微响", icon: "flame",
             zone: .indoor, tintKey: "peach", gainScale: 0.72,
             folderName: "09 炉火", preferredFileNames: ["hearth", "fire", "炉火", "壁炉"]),
        Spec(id: "writing", title: "写字", subtitle: "笔尖翻页", icon: "pencil.line",
             zone: .indoor, tintKey: "honeyWarm", gainScale: 0.90,
             folderName: "10 写字", preferredFileNames: ["writing", "写字", "翻书"]),
        Spec(id: "tram", title: "铁轨", subtitle: "末班车厢", icon: "tram",
             zone: .indoor, tintKey: "mistSlate", gainScale: 0.38,
             folderName: "11 铁轨", preferredFileNames: ["tram", "铁轨", "深夜铁轨"]),
        Spec(id: "windchime", title: "风铃", subtitle: "檐下清响", icon: "bell",
             zone: .indoor, tintKey: "apricotLight", gainScale: 0.68,
             folderName: "12 风铃", preferredFileNames: ["windchime", "风铃"]),

        // 橘子与底噪
        Spec(id: purrID, title: "呼噜", subtitle: "猫猫呼噜", icon: "pawprint",
             zone: .companion, tintKey: "twilightPlum", gainScale: 0.85,
             folderName: "13 呼噜", preferredFileNames: ["purr", "呼噜"]),
        Spec(id: "pink_noise", title: "粉红噪", subtitle: "柔和遮噪", icon: "waveform",
             zone: .companion, tintKey: "sage", gainScale: 0.30,
             folderName: "14 粉红噪", preferredFileNames: ["pink_noise", "pink-noise", "粉红噪声", "粉红噪"]),
        Spec(id: "brown_noise", title: "布朗噪", subtitle: "深空低鸣", icon: "waveform.circle",
             zone: .companion, tintKey: "purple", gainScale: 0.36,
             folderName: "15 布朗噪", preferredFileNames: ["brown_noise", "brown-noise", "布朗噪声", "布朗噪"])
    ]

    private static let catalog: (all: [AmbientSound], byID: [String: AmbientSound]) = buildCatalog(in: .main)

    static var all: [AmbientSound] { catalog.all }
    static var customSounds: [AmbientSound] { catalog.all.filter(\.isCustomDiscovered) }

    static func sound(for id: String) -> AmbientSound {
        catalog.byID[id] ?? catalog.byID["rain"] ?? catalog.all[0]
    }

    static func contains(_ id: String) -> Bool {
        catalog.byID[id] != nil
    }

    static func sounds(in zone: AmbientZone, includeCustom: Bool = false) -> [AmbientSound] {
        catalog.all.filter { $0.zone == zone && (includeCustom || !$0.isCustomDiscovered) }
    }

    private static func buildCatalog(in bundle: Bundle) -> (all: [AmbientSound], byID: [String: AmbientSound]) {
        let rootFolderURL = bundle.resourceURL?
            .appendingPathComponent("Audio", isDirectory: true)
            .appendingPathComponent(folder, isDirectory: true)
        let rootFiles = rootFolderURL.map { audioFiles(in: $0) } ?? []
        let childDirs = rootFolderURL.map { subdirectories(in: $0) } ?? []

        var claimedRootKeys: Set<String> = []
        var claimedDirs: Set<String> = [extraFolderName]

        var result: [AmbientSound] = specs.map { spec in
            claimedDirs.insert(spec.folderName)
            var matchedURL: URL?

            // 1. 优先读取对应子文件夹内拖入的任意音频文件（无需修改文件名）
            if let folderURL = rootFolderURL?.appendingPathComponent(spec.folderName, isDirectory: true),
               let firstInFolder = audioFiles(in: folderURL).first {
                matchedURL = firstInFolder.url
            }

            // 2. 匹配根目录遗留/平铺的兼容文件名并标记为已认领（避免 quiet-window-rain.wav 被误当成自定义白噪音）
            for name in spec.preferredFileNames {
                let lowered = name.lowercased()
                if let hit = rootFiles.first(where: { $0.stemLowercased == lowered }) {
                    claimedRootKeys.insert(hit.stemLowercased)
                    if matchedURL == nil {
                        matchedURL = hit.url
                    }
                    break
                }
            }

            // 3. 兼容已有兜底资源路径
            if matchedURL == nil {
                matchedURL = fallbackBundledURL(for: spec.id, in: bundle)
            }

            return AmbientSound(
                id: spec.id,
                title: spec.title,
                subtitle: spec.subtitle,
                icon: spec.icon,
                zone: spec.zone,
                tintKey: spec.tintKey,
                gainScale: spec.gainScale,
                preferredFileNames: spec.preferredFileNames,
                audioURL: matchedURL,
                isCustomDiscovered: false
            )
        }

        var customEntries: [AmbientSound] = []

        // A. 16 更多白噪音 目录下的全部音频文件
        if let extraURL = rootFolderURL?.appendingPathComponent(extraFolderName, isDirectory: true) {
            for file in audioFiles(in: extraURL) {
                let title = file.stem.replacingOccurrences(of: "_", with: " ")
                customEntries.append(
                    AmbientSound(
                        id: "custom/\(file.stem)",
                        title: title,
                        subtitle: "自定义白噪音",
                        icon: "waveform",
                        zone: .outdoor,
                        tintKey: "calmSage",
                        gainScale: 0.40,
                        preferredFileNames: [file.stem],
                        audioURL: file.url,
                        isCustomDiscovered: true
                    )
                )
            }
        }

        // B. 根目录平铺且未被 15 个内置项认领的音频文件
        for file in rootFiles where !claimedRootKeys.contains(file.stemLowercased) {
            let title = file.stem.replacingOccurrences(of: "_", with: " ")
            customEntries.append(
                AmbientSound(
                    id: "custom/\(file.stem)",
                    title: title,
                    subtitle: "自定义白噪音",
                    icon: "waveform",
                    zone: .outdoor,
                    tintKey: "calmSage",
                    gainScale: 0.40,
                    preferredFileNames: [file.stem],
                    audioURL: file.url,
                    isCustomDiscovered: true
                )
            )
        }

        // C. 用户自行在 RoomAmbience 下新建的子文件夹（如「17 雨打芭蕉」）
        for dir in childDirs where !claimedDirs.contains(dir.lastPathComponent) {
            guard let firstFile = audioFiles(in: dir).first else { continue }
            let rawName = dir.lastPathComponent.replacingOccurrences(of: "_", with: " ")
            let stripped = rawName.replacingOccurrences(
                of: #"^\d+[\s._-]*"#,
                with: "",
                options: .regularExpression
            )
            let title = stripped.isEmpty ? rawName : stripped
            customEntries.append(
                AmbientSound(
                    id: "custom/folder/\(dir.lastPathComponent)",
                    title: title,
                    subtitle: "自定义白噪音",
                    icon: "waveform",
                    zone: .outdoor,
                    tintKey: "calmSage",
                    gainScale: 0.40,
                    preferredFileNames: [firstFile.stem],
                    audioURL: firstFile.url,
                    isCustomDiscovered: true
                )
            )
        }

        var seenCustomIDs: Set<String> = []
        let uniqueCustom = customEntries
            .filter { seenCustomIDs.insert($0.id).inserted }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }

        result.append(contentsOf: uniqueCustom)
        let byID = Dictionary(result.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return (result, byID)
    }

    private struct RoomFile {
        let url: URL
        let stem: String
        var stemLowercased: String { stem.lowercased() }
    }

    private static func audioFiles(in folderURL: URL) -> [RoomFile] {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: folderURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        return files
            .filter {
                (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true &&
                    SoundTrack.isAudioCandidate($0)
            }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            .map { RoomFile(url: $0, stem: $0.deletingPathExtension().lastPathComponent) }
    }

    private static func subdirectories(in folderURL: URL) -> [URL] {
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: folderURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        return items
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    private static func fallbackBundledURL(for soundID: String, in bundle: Bundle) -> URL? {
        switch soundID {
        case "waves":
            return bundle.url(forResource: "soft-tides", withExtension: "wav", subdirectory: "Audio/05 其他")
        case purrID:
            return ["m4a", "mp3", "wav"].compactMap {
                bundle.url(forResource: "purr", withExtension: $0)
            }.first
        default:
            return nil
        }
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
