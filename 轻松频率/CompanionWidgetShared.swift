import ActivityKit
import AppIntents
import Foundation
import WidgetKit

struct CompanionActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var trackTitle: String
        var sceneName: String
        var remainingSeconds: Int
        var shortName: String?
        var sceneArtworkName: String?
        var wholeCatTextureName: String?
        var whisperLine: String?
        var isPlaying: Bool?
        var purrEnabled: Bool?
        var timerEndDate: Date?
    }
}

struct CompanionWidgetSnapshot: Codable, Equatable {
    var catName: String
    var stageTitle: String
    var collectedSkins: Int
    var totalSkins: Int
    var minutesToday: Int
    var sceneName: String
    var isPlaying: Bool
    var updatedAt: Date
    var sceneArtworkName: String
    var wholeCatTextureName: String?
    var hasCompanionRadio: Bool
    var whisperLine: String
    var isSleeping: Bool
    var purrEnabled: Bool?
    var timerEndDate: Date?
    var fadesOut: Bool?

    init(
        catName: String,
        stageTitle: String,
        collectedSkins: Int,
        totalSkins: Int,
        minutesToday: Int,
        sceneName: String,
        isPlaying: Bool,
        updatedAt: Date,
        sceneArtworkName: String = "scene_rain",
        wholeCatTextureName: String? = "whole_rainBucketHat",
        hasCompanionRadio: Bool = true,
        whisperLine: String = "外面在下雨，在窗边等你",
        isSleeping: Bool = false
    ) {
        self.catName = catName
        self.stageTitle = stageTitle
        self.collectedSkins = collectedSkins
        self.totalSkins = totalSkins
        self.minutesToday = minutesToday
        self.sceneName = sceneName
        self.isPlaying = isPlaying
        self.updatedAt = updatedAt
        self.sceneArtworkName = sceneArtworkName
        self.wholeCatTextureName = wholeCatTextureName
        self.hasCompanionRadio = hasCompanionRadio
        self.whisperLine = whisperLine
        self.isSleeping = isSleeping
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        catName = try c.decodeIfPresent(String.self, forKey: .catName) ?? "橘子"
        stageTitle = try c.decodeIfPresent(String.self, forKey: .stageTitle) ?? ""
        collectedSkins = try c.decodeIfPresent(Int.self, forKey: .collectedSkins) ?? 1
        totalSkins = try c.decodeIfPresent(Int.self, forKey: .totalSkins) ?? 6
        minutesToday = try c.decodeIfPresent(Int.self, forKey: .minutesToday) ?? 0
        sceneName = try c.decodeIfPresent(String.self, forKey: .sceneName) ?? "雨夜木屋"
        isPlaying = try c.decodeIfPresent(Bool.self, forKey: .isPlaying) ?? false
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? .distantPast
        sceneArtworkName = try c.decodeIfPresent(String.self, forKey: .sceneArtworkName) ?? "scene_rain"
        wholeCatTextureName = try c.decodeIfPresent(String.self, forKey: .wholeCatTextureName)
        hasCompanionRadio = try c.decodeIfPresent(Bool.self, forKey: .hasCompanionRadio) ?? false
        whisperLine = try c.decodeIfPresent(String.self, forKey: .whisperLine) ?? "外面在下雨，在窗边等你"
        purrEnabled = try c.decodeIfPresent(Bool.self, forKey: .purrEnabled)
        timerEndDate = try c.decodeIfPresent(Date.self, forKey: .timerEndDate)
        fadesOut = try c.decodeIfPresent(Bool.self, forKey: .fadesOut)
        isSleeping = try c.decodeIfPresent(Bool.self, forKey: .isSleeping) ?? false
    }

    static let fallback = CompanionWidgetSnapshot(
        catName: "橘子",
        stageTitle: "",
        collectedSkins: 1,
        totalSkins: 6,
        minutesToday: 0,
        sceneName: "雨夜木屋",
        isPlaying: false,
        updatedAt: .distantPast,
        sceneArtworkName: "scene_rain",
        wholeCatTextureName: "whole_rainBucketHat",
        hasCompanionRadio: true,
        whisperLine: "外面在下雨，在窗边等你",
        isSleeping: false
    )
}

enum CompanionWidgetSnapshotStore {
    static let appGroupID = "group.com.company.quietflowprototype.companion"
    private static let storageKey = "companion.widget.snapshot.v1"

    static func write(_ snapshot: CompanionWidgetSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults(suiteName: appGroupID)?.set(data, forKey: storageKey)
    }

    static func read() -> CompanionWidgetSnapshot {
        guard let data = UserDefaults(suiteName: appGroupID)?.data(forKey: storageKey),
              let snapshot = try? JSONDecoder().decode(CompanionWidgetSnapshot.self, from: data) else {
            return .fallback
        }
        return snapshot
    }
}

final class CompanionWidgetActionBridge: @unchecked Sendable {
    let togglePlayback: @MainActor @Sendable () async -> Void
    let togglePurr: @MainActor @Sendable (Bool) async -> Void

    init(
        togglePlayback: @escaping @MainActor @Sendable () async -> Void,
        togglePurr: @escaping @MainActor @Sendable (Bool) async -> Void
    ) {
        self.togglePlayback = togglePlayback
        self.togglePurr = togglePurr
    }
}

@MainActor
enum CompanionWidgetIntentRouter {
    static var onTogglePlayback: (@MainActor () async -> Void)?
    static var onTogglePurr: (@MainActor (Bool) async -> Void)?
}

struct ToggleCompanionPlaybackIntent: AudioPlaybackIntent, LiveActivityIntent {
    static var title: LocalizedStringResource = "播放或暂停声景"
    static var description = IntentDescription("从桌面小组件直接切换橘子的共听播放状态。")

    @Dependency private var actionBridge: CompanionWidgetActionBridge

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        await actionBridge.togglePlayback()
        return .result()
    }
}

struct ToggleCompanionPurrIntent: AudioPlaybackIntent, LiveActivityIntent {
    static var title: LocalizedStringResource = "切换呼噜共振"
    @Parameter(title: "开启时开始共听", default: false) var wakeIfIdle: Bool

    @Dependency private var actionBridge: CompanionWidgetActionBridge

    init() {}
    init(wakeIfIdle: Bool) { self.wakeIfIdle = wakeIfIdle }

    @MainActor
    func perform() async throws -> some IntentResult {
        await actionBridge.togglePurr(wakeIfIdle)
        return .result()
    }
}
