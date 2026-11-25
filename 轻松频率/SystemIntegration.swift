import AppIntents
import ActivityKit
import WidgetKit
import SwiftUI

// MARK: - 快捷指令

enum SoundscapeShortcut: String, CaseIterable, AppEnum {
    case rain, sea, forest, space

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "声景"
    static var caseDisplayRepresentations: [SoundscapeShortcut: DisplayRepresentation] {
        [
            .rain: "雨夜木屋",
            .sea: "清晨海边",
            .forest: "林间书桌",
            .space: "深空静舱"
        ]
    }

    var scene: BossScene {
        switch self {
        case .rain: .rain
        case .sea: .sea
        case .forest: .forest
        case .space: .space
        }
    }
}

private struct IntentUnavailableError: LocalizedError {
    var errorDescription: String? { "暂时无法启动声音，请先打开轻松频率后重试。" }
}

@MainActor
enum IntentPlaybackController {
    static var player: CalmPlayer?

    static func register(_ player: CalmPlayer) {
        self.player = player
    }

    static func play(scene: SoundscapeShortcut, minutes: Int? = nil) throws {
        let player: CalmPlayer
        if let existing = self.player {
            player = existing
        } else {
            player = CalmPlayer()
            self.player = player
        }
        let bossScene = scene.scene
        guard let track = bossScene.tracks.first else {
            throw IntentUnavailableError()
        }
        player.selectTrack(track, in: bossScene.tracks, autoPlay: true)
        if let minutes {
            player.setDuration(minutes)
        }
    }

    static func pause() {
        guard let player, player.isPlaying else { return }
        player.playPause()
    }
}

struct PlaySoundscapeIntent: AppIntent {
    static var title: LocalizedStringResource = "播放指定声景"
    static var description: IntentDescription = "让橘子陪你播放一个轻松频率声景。"

    @Parameter(title: "声景")
    var scene: SoundscapeShortcut

    func perform() async throws -> some IntentResult {
        try await MainActor.run {
            try IntentPlaybackController.play(scene: scene)
        }
        return .result()
    }
}

struct StartCompanionIntent: AppIntent {
    static var title: LocalizedStringResource = "开始 15 分钟共听"
    static var description: IntentDescription = "选择声景，和橘子一起听 15 分钟。"

    @Parameter(title: "声景")
    var scene: SoundscapeShortcut

    func perform() async throws -> some IntentResult {
        try await MainActor.run {
            try IntentPlaybackController.play(scene: scene, minutes: 15)
        }
        return .result()
    }
}

struct PauseCompanionIntent: AppIntent {
    static var title: LocalizedStringResource = "暂停共听"

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            IntentPlaybackController.pause()
        }
        return .result()
    }
}

struct EasyFreqShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: PlaySoundscapeIntent(),
            phrases: ["用 \(.applicationName) 播放声景"],
            shortTitle: "播放声景",
            systemImageName: "play.fill"
        )
        AppShortcut(
            intent: StartCompanionIntent(),
            phrases: ["用 \(.applicationName) 开始共听"],
            shortTitle: "开始共听",
            systemImageName: "pawprint.fill"
        )
        AppShortcut(
            intent: PauseCompanionIntent(),
            phrases: ["用 \(.applicationName) 暂停播放"],
            shortTitle: "暂停共听",
            systemImageName: "pause.fill"
        )
    }
}

// MARK: - 实时活动

@MainActor
final class LiveActivityManager {
    static let shared = LiveActivityManager()
    private typealias SessionActivity = Activity<CompanionActivityAttributes>
    private typealias State = CompanionActivityAttributes.ContentState
    private var desired: State?
    private var revision = 0
    private(set) var updateTask: Task<Void, Never>?

    func synchronize(with player: CalmPlayer, petStore: PetStore) {
        let scene = player.activeScene
        let state = player.hasListeningSession ? State(
            trackTitle: player.currentTrack.title, sceneName: scene.name,
            remainingSeconds: player.isPlaying ? 0 : Int(ceil(player.stopCountdown ?? 0)),
            shortName: scene.shortName, sceneArtworkName: scene.artworkName,
            wholeCatTextureName: petStore.primaryWholeCatSkin?.wholeCatTextureName,
            whisperLine: player.isPlaying ? scene.whisper : "歇一会儿，窗边的位置给你留着",
            isPlaying: player.isPlaying, purrEnabled: player.purrLayerVolume > 0.01,
            timerEndDate: player.stopAt
        ) : nil

        if state == desired {
            guard updateTask == nil else { return }
            let hasActivity = !SessionActivity.activities.isEmpty
            guard hasActivity != (state != nil) else { return }
        }
        desired = state
        revision += 1
        guard updateTask == nil else { return }
        updateTask = Task {
            // An intent can arrive while ActivityKit is awaiting the previous update.
            // Reconcile again with the latest player state before releasing the writer.
            var applied: Int
            repeat {
                applied = revision
                await reconcile(desired)
            } while applied != revision
            updateTask = nil
        }
    }

    private func reconcile(_ state: State?) async {
        let activities = SessionActivity.activities
        guard let state else {
            for activity in activities {
                await activity.end(activity.content, dismissalPolicy: .immediate)
            }
            return
        }
        let content = ActivityContent(state: state, staleDate: state.timerEndDate)
        if let activity = activities.first {
            await activity.update(content)
        } else if state.isPlaying == true && ActivityAuthorizationInfo().areActivitiesEnabled {
            do {
                _ = try SessionActivity.request(attributes: .init(), content: content)
            } catch {
                print("Live Activity request failed: \(error.localizedDescription)")
            }
        }
    }
}

// MARK: - 主屏幕小组件快照

@MainActor
enum CompanionWidgetPublisher {
    private static var lastSnapshot: CompanionWidgetSnapshot?

    static func publish(player: CalmPlayer, petStore: PetStore) {
        let today = Calendar.current.startOfDay(for: Date())
        let secondsToday = player.listeningHistory
            .filter { $0.date >= today }
            .reduce(0) { $0 + $1.seconds }
        let scene = player.activeScene
        let hour = Calendar.current.component(.hour, from: Date())
        let isSleeping = (hour >= 22 || hour < 6) && !player.isPlaying
        let whisperLine: String = {
            guard player.isPlaying else {
                return "休息中，点一下继续共听"
            }
            switch scene {
            case .rain: return "外面在下雨，在窗边等你"
            case .snow: return "窗外飘雪了，屋里暖呼呼的"
            default:    return "\(scene.name)中，陪你静一会"
            }
        }()

        var snapshot = CompanionWidgetSnapshot(
            catName: petStore.profile.name,
            stageTitle: "Lv.\(petStore.stage.rawValue + 1) \(petStore.stage.title)",
            collectedSkins: petStore.unlockedSkins.count,
            totalSkins: CatSkin.allCases.count,
            minutesToday: Int(secondsToday / 60),
            sceneName: scene.name,
            isPlaying: player.isPlaying,
            updatedAt: lastSnapshot?.updatedAt ?? .distantPast,
            sceneArtworkName: scene.artworkName,
            wholeCatTextureName: petStore.primaryWholeCatSkin?.wholeCatTextureName,
            hasCompanionRadio: petStore.equippedSkins[.companion] == .retroRadio,
            whisperLine: whisperLine,
            isSleeping: isSleeping
        )
        snapshot.purrEnabled = player.purrLayerVolume > 0.01
        snapshot.timerEndDate = player.stopAt
        snapshot.fadesOut = UserDefaults.standard.object(forKey: CalmPlayer.fadeOutDefaultsKey) as? Bool ?? true
        let previous = lastSnapshot
        guard snapshot != previous else { return }
        snapshot.updatedAt = Date()
        lastSnapshot = snapshot
        CompanionWidgetSnapshotStore.write(snapshot)
        // Listening minutes and growth are still persisted. Only rebuild a widget if
        // a value actually drawn by that widget changed.
        if previous?.catName != snapshot.catName || previous?.sceneArtworkName != snapshot.sceneArtworkName ||
            previous?.sceneName != snapshot.sceneName || previous?.isPlaying != snapshot.isPlaying ||
            previous?.wholeCatTextureName != snapshot.wholeCatTextureName ||
            previous?.hasCompanionRadio != snapshot.hasCompanionRadio ||
            previous?.whisperLine != snapshot.whisperLine || previous?.isSleeping != snapshot.isSleeping {
            WidgetCenter.shared.reloadTimelines(ofKind: "CompanionWidget")
        }
        if previous?.sceneName != snapshot.sceneName || previous?.purrEnabled != snapshot.purrEnabled ||
            previous?.timerEndDate != snapshot.timerEndDate || previous?.fadesOut != snapshot.fadesOut {
            WidgetCenter.shared.reloadTimelines(ofKind: "CompanionStandBy")
        }
    }
}
