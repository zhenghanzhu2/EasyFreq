import AVFoundation
import MediaPlayer
import SwiftUI

/// Runs `AVAudioSession` configuration and activation off the main actor to avoid hang-risk stalls.
actor AudioSessionActivator {
    static let shared = AudioSessionActivator()

    private var hasConfigured = false
    private var isActive = false

    @discardableResult
    func ensureActive() -> Bool {
        let session = AVAudioSession.sharedInstance()
        if !hasConfigured {
            do {
                try session.setCategory(.playback, mode: .default)
                hasConfigured = true
            } catch {
                print("Failed to set audio session category: \(error.localizedDescription)")
            }
        }
        guard !isActive else { return true }
        do {
            try session.setActive(true)
            isActive = true
            return true
        } catch {
            return false
        }
    }

    func markInactive() {
        isActive = false
    }

    func reset() {
        hasConfigured = false
        isActive = false
    }
}

enum PlaybackMode: Int, CaseIterable, Identifiable {
    case repeatOne
    case repeatAll
    case sequential
    case shuffle

    var id: Int { rawValue }
    var title: String {
        switch self {
        case .repeatOne: "单曲循环"
        case .repeatAll: "专辑循环"
        case .sequential: "顺序播放"
        case .shuffle: "随机播放"
        }
    }
    var icon: String {
        switch self {
        case .repeatOne: "repeat.1"
        case .repeatAll: "repeat"
        case .sequential: "arrow.right"
        case .shuffle: "shuffle"
        }
    }
}

enum PlaybackSource: Equatable, Hashable {
    case album(String)
    case favorites
    case streamed(String)
}

@MainActor
final class PlaybackClock: ObservableObject {
    @Published var elapsed: TimeInterval = 0
}

struct AmbientSlotState: Codable, Equatable, Identifiable {
    var id: String { soundID }
    var soundID: String
    var volume: Double
}

struct RoomRecipe: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var sceneRawValue: String
    var main: Double
    var slots: [AmbientSlotState]
    var backgroundPurr: Double
    var isBuiltIn: Bool

    var scene: BossScene {
        BossScene(rawValue: sceneRawValue) ?? .rain
    }

    init(
        id: String,
        name: String,
        sceneRawValue: String,
        main: Double,
        slots: [AmbientSlotState],
        backgroundPurr: Double = 0,
        isBuiltIn: Bool = false
    ) {
        self.id = id
        self.name = name
        self.sceneRawValue = sceneRawValue
        self.main = main
        self.slots = slots
        self.backgroundPurr = backgroundPurr
        self.isBuiltIn = isBuiltIn
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, sceneRawValue, main, slots, backgroundPurr, isBuiltIn
        case rain, hearth, purr
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(String.self, forKey: .id)
        self.id = id
        self.name = try container.decode(String.self, forKey: .name)
        self.sceneRawValue = try container.decode(String.self, forKey: .sceneRawValue)
        self.main = try container.decode(Double.self, forKey: .main)
        if let decodedSlots = try container.decodeIfPresent([AmbientSlotState].self, forKey: .slots) {
            self.slots = decodedSlots
            self.backgroundPurr = try container.decodeIfPresent(Double.self, forKey: .backgroundPurr) ?? 0
            self.isBuiltIn = try container.decodeIfPresent(Bool.self, forKey: .isBuiltIn) ?? id.hasPrefix("recipe-")
        } else {
            let rain = try container.decodeIfPresent(Double.self, forKey: .rain) ?? 0
            let hearth = try container.decodeIfPresent(Double.self, forKey: .hearth) ?? 0
            let purr = try container.decodeIfPresent(Double.self, forKey: .purr) ?? 0
            self.slots = [
                AmbientSlotState(soundID: "rain", volume: rain),
                AmbientSlotState(soundID: "hearth", volume: hearth),
                AmbientSlotState(soundID: AmbientSoundLibrary.purrID, volume: purr)
            ]
            self.backgroundPurr = 0
            self.isBuiltIn = id.hasPrefix("recipe-")
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(sceneRawValue, forKey: .sceneRawValue)
        try container.encode(main, forKey: .main)
        try container.encode(slots, forKey: .slots)
        try container.encode(backgroundPurr, forKey: .backgroundPurr)
        try container.encode(isBuiltIn, forKey: .isBuiltIn)
    }

    static let defaults: [RoomRecipe] = [
        RoomRecipe(
            id: "recipe-rain",
            name: "雨夜写字",
            sceneRawValue: BossScene.rain.rawValue,
            main: 0.76,
            slots: [
                AmbientSlotState(soundID: "thunder", volume: 0.24),
                AmbientSlotState(soundID: "hearth", volume: 0.44),
                AmbientSlotState(soundID: "writing", volume: 0.34)
            ],
            isBuiltIn: true
        ),
        RoomRecipe(
            id: "recipe-sea",
            name: "清晨听浪",
            sceneRawValue: BossScene.sea.rawValue,
            main: 0.72,
            slots: [
                AmbientSlotState(soundID: "waves", volume: 0.48),
                AmbientSlotState(soundID: "wind", volume: 0.22),
                AmbientSlotState(soundID: "birds", volume: 0.30)
            ],
            isBuiltIn: true
        ),
        RoomRecipe(
            id: "recipe-forest",
            name: "林间专注",
            sceneRawValue: BossScene.forest.rawValue,
            main: 0.68,
            slots: [
                AmbientSlotState(soundID: "wind", volume: 0.28),
                AmbientSlotState(soundID: "birds", volume: 0.24),
                AmbientSlotState(soundID: "writing", volume: 0.38)
            ],
            isBuiltIn: true
        ),
        RoomRecipe(
            id: "recipe-snow",
            name: "睡前呼噜",
            sceneRawValue: BossScene.snow.rawValue,
            main: 0.58,
            slots: [
                AmbientSlotState(soundID: "hearth", volume: 0.46),
                AmbientSlotState(soundID: "snow_wind", volume: 0.26),
                AmbientSlotState(soundID: AmbientSoundLibrary.purrID, volume: 0.76)
            ],
            isBuiltIn: true
        )
    ]
}

@MainActor
final class CalmPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var isPlaying = false
    @Published private var favoriteIDs: Set<String> = []
    @Published var selectedMinutes = 8
    @Published var volume: Double = 0.72
    @Published private(set) var playbackMode: PlaybackMode = .repeatAll
    @Published private(set) var activeSource: PlaybackSource = .album(SoundTrack.deepRelaxation.category)
    @Published private(set) var currentTrack = SoundTrack.deepRelaxation
    @Published private(set) var activeScene: BossScene = SoundTrack.deepRelaxation.bossScene
    @Published private(set) var playbackQueue: [SoundTrack] = SoundTrack.all.filter {
        $0.category == SoundTrack.deepRelaxation.category
    }
    @Published private(set) var playbackIssue: String?
    @Published private(set) var listeningHistory: [ListeningRecord] = []
    @Published private(set) var checkInRecords: [CheckInRecord] = []

    let clock = PlaybackClock()
    var elapsed: TimeInterval { clock.elapsed }

    // 氛围叠音台：3 个可替换白噪音槽 + 独立后台呼噜状态（0...1）
    @Published private(set) var ambientSlots: [AmbientSlotState] = SoundTrack.deepRelaxation.bossScene.defaultAmbientSoundIDs.map {
        AmbientSlotState(soundID: $0, volume: 0)
    }
    @Published private(set) var backgroundPurrVolume: Double = 0
    /// 供底栏/灵动岛/小组件读取的呼噜有效音量（槽内优先，否则取后台呼噜）
    @Published private(set) var purrLayerVolume: Double = 0

    // 房间配方列表与当前生效配方
    @Published private(set) var recipes: [RoomRecipe] = RoomRecipe.defaults
    @Published private(set) var activeRecipeID: String? = nil
    @Published var activeRecipeName: String = "自定义"

    /// 全屏共听页单次会话内的助眠调光手动覆盖值（0...1，nil 表示使用昼夜默认初值）
    @Published var sessionBrightnessOverride: Double? = nil

    private var audio: (any MainTrackPlayback)?
    private var ambientPlayers: [String: AVAudioPlayer] = [:]
    private var ambientLoadTasks: [String: Task<Void, Never>] = [:]
    private var inLobby = false
    private var ticker: Timer?
    private(set) var hasListeningSession = false
    private(set) var stopAt: Date?
    private var remainingStopInterval: TimeInterval?
    private var fadeMultiplier: Double = 1.0
    private var activeRecordID: UUID?
    private var lastPlayStartedAt: Date?
    private var sessionSeconds: TimeInterval = 0
    var sessionListeningSeconds: TimeInterval {
        sessionSeconds + max(0, lastPlayStartedAt.map { -$0.timeIntervalSinceNow } ?? 0)
    }
    private var pendingSegmentSeconds: TimeInterval = 0
    private var lastPeriodicFlush = Date.distantPast
    private var artworkScene: BossScene?
    private var systemArtwork: MPMediaItemArtwork?
    private var artworkTask: Task<Void, Never>?
    private var loadTask: Task<Void, Never>?
    private var loadGeneration = 0
    @Published private var isLoadingTrack = false
    @Published private var pendingAutoPlay = false
    var isActivelyPlayingOrTransitioning: Bool { isPlaying || (isLoadingTrack && pendingAutoPlay) }
    private var isPreparingPlayback: Bool { isLoadingTrack && pendingAutoPlay }
    var playButtonIcon: String {
        if isPreparingPlayback { return "hourglass" }
        return isPlaying ? "pause.fill" : "play.fill"
    }
    var playButtonLabel: String {
        if isPreparingPlayback { return "正在加载，点按取消播放" }
        return isPlaying ? "暂停" : "播放"
    }
    private var preservedStopAtForLoad: Date?

    /// 养成系统与系统集成周期回调（每 15 秒及播放状态切换时触发，避免每 0.5 秒全量刷盘与重建）
    var petEarningsHook: (() -> Void)?
    var periodicSyncHook: (() -> Void)?

    private let favoritesKey = "quietflow.favorites.v1"
    private var streamedTracks: [String: SoundTrack] = [:]
    private let streamedTracksKey = "quietflow.streamed-tracks.v1"
    private let historyKey = "quietflow.listening-history.v1"
    private let checkInsKey = "quietflow.check-ins.v1"
    private let recipesKey = "quietflow.room-recipes.v1"
    private let playbackModeKey = "quietflow.playbackMode"
    private let manualPlaybackModeKey = "quietflow.playbackMode.manual"
    private var hasManualPlaybackMode = false
    static let fadeOutDefaultsKey = "quietflow.fadeOut"
    private var isAudioSessionWarm = false
    private var audioSessionActivationTask: Task<Void, Never>?
    private var audioSessionGeneration = 0
    private var resumeAfterInterruption = false

    static func defaultPlaybackMode(for source: PlaybackSource) -> PlaybackMode {
        if case .album("04 雨声") = source {
            return .repeatOne
        }
        return .repeatAll
    }

    func resolvedPlaybackMode(for source: PlaybackSource) -> PlaybackMode {
        hasManualPlaybackMode ? playbackMode : Self.defaultPlaybackMode(for: source)
    }

    static func primaryScene(forCategory categoryID: String) -> BossScene {
        switch categoryID {
        case "01 睡眠": return .space
        case "02 专注": return .forest
        case "04 雨声": return .rain
        default: return .sea
        }
    }

    var activeAlbumTitle: String {
        switch activeSource {
        case .favorites:
            return "我的收藏"
        case .album(let categoryID), .streamed(let categoryID):
            switch categoryID {
            case "01 睡眠": return "睡眠专辑"
            case "02 专注": return "专注专辑"
            case "03 深度放松": return "深度放松"
            case "04 雨声": return "雨声专辑"
            default: return "当前专辑"
            }
        }
    }

    var canSkipTrack: Bool { playbackQueue.count > 1 }
    var hasActiveAmbientLayers: Bool {
        ambientSlots.contains { $0.volume > 0.01 } || backgroundPurrVolume > 0.01
    }
    var isBackgroundPurrActive: Bool {
        !ambientSlots.contains { $0.soundID == AmbientSoundLibrary.purrID } && backgroundPurrVolume > 0.01
    }
    var isUsingSceneDefaultSlots: Bool {
        Set(ambientSlots.map(\.soundID)) == Set(activeScene.defaultAmbientSoundIDs)
    }

    private var isFadeOutEnabled: Bool {
        if UserDefaults.standard.object(forKey: Self.fadeOutDefaultsKey) == nil {
            return true
        }
        return UserDefaults.standard.bool(forKey: Self.fadeOutDefaultsKey)
    }

    override init() {
        super.init()
        restoreLocalData()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-debugSeedFavorites"), favoriteIDs.isEmpty {
            favoriteIDs = [
                SoundTrack.rain.id,
                SoundTrack.deepRelaxation.id,
                SoundTrack.focus.id,
                SoundTrack.sleep.id
            ]
        }
        #endif
        hasManualPlaybackMode = UserDefaults.standard.bool(forKey: manualPlaybackModeKey)
        if hasManualPlaybackMode,
           let savedMode = UserDefaults.standard.object(forKey: playbackModeKey) as? Int,
           let mode = PlaybackMode(rawValue: savedMode) {
            playbackMode = mode
        } else {
            playbackMode = Self.defaultPlaybackMode(for: activeSource)
        }
        activeRecipeID = recipes.first(where: { $0.name == activeRecipeName })?.id
        observeAudioInterruptions()
        setupRemoteCommands()
        // Defer audio session activation and initial track decode until after the first UI frame renders.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard let self, self.audio == nil, !self.isLoadingTrack else { return }
            self.loadAudioAsync(for: self.currentTrack, autoPlay: false, preservedStopAt: nil)
            self.updateNowPlaying()
        }
    }

    /// 监听系统音频中断与输出路由变化（来电、Siri、锁屏挂起、拔出耳机）
    private func observeAudioInterruptions() {
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let info = notification.userInfo,
                  let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            let optionsRaw = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch type {
                case .began:
                    self.isAudioSessionWarm = false
                    self.cancelPendingAudioSessionActivation()
                    Task { await AudioSessionActivator.shared.markInactive() }
                    let wasActive = self.isPlaying || (self.isLoadingTrack && self.pendingAutoPlay)
                    self.resumeAfterInterruption = wasActive
                    if wasActive {
                        self.pauseFromSystemEvent()
                    }
                case .ended:
                    let shouldResume = AVAudioSession.InterruptionOptions(rawValue: optionsRaw).contains(.shouldResume)
                    let canResume = self.resumeAfterInterruption
                    self.resumeAfterInterruption = false
                    if canResume && shouldResume && !self.isPlaying && !self.pendingAutoPlay {
                        self.play()
                    }
                default:
                    break
                }
            }
        }

        NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let info = notification.userInfo,
                  let raw = info[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: raw),
                  reason == .oldDeviceUnavailable else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.resumeAfterInterruption = false
                if self.isPlaying || (self.isLoadingTrack && self.pendingAutoPlay) {
                    self.pauseFromSystemEvent()
                }
            }
        }

        NotificationCenter.default.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isAudioSessionWarm = false
                self.cancelPendingAudioSessionActivation()
                Task { await AudioSessionActivator.shared.reset() }
            }
        }
    }

    private func cancelPendingAudioSessionActivation() {
        audioSessionGeneration += 1
        audioSessionActivationTask?.cancel()
        audioSessionActivationTask = nil
    }

    private func pauseFromSystemEvent() {
        cancelPendingAudioSessionActivation()
        if isLoadingTrack && pendingAutoPlay {
            pendingAutoPlay = false
        }
        if isPlaying {
            if let stopAt {
                remainingStopInterval = max(stopAt.timeIntervalSinceNow, 0)
            }
            audio?.pause()
            ticker?.invalidate()
            ticker = nil
            stopAt = nil
            isPlaying = false
            finishListeningSegment()
        }
        pauseAmbientLayers()
        updateNowPlaying()
        periodicSyncHook?()
    }

    func selectTrack(_ track: SoundTrack, in queue: [SoundTrack]? = nil, autoPlay: Bool? = nil,
                     scene: BossScene? = nil, source: PlaybackSource? = nil,
                     reconcilesAmbientSlots: Bool = true) {
        rememberSource(of: track)
        let resolvedSource = source ?? (track.streamURL != nil ? .streamed(track.category) : .album(track.category))
        var newQueue: [SoundTrack]
        switch resolvedSource {
        case .favorites:
            newQueue = queue ?? favoriteTracks
        case .streamed:
            newQueue = queue ?? [track]
        case .album(let categoryID):
            let candidates = queue ?? SoundTrack.all
            newQueue = candidates.filter { $0.category == categoryID }
            if newQueue.isEmpty {
                newQueue = SoundTrack.all.filter { $0.category == categoryID }
            }
        }
        if newQueue.isEmpty { newQueue = [track] }
        if !newQueue.contains(track) { newQueue.append(track) }

        let previousScene = activeScene
        let resolvedScene: BossScene = {
            if let scene { return scene }
            if track.category == activeScene.categoryID { return activeScene }
            return Self.primaryScene(forCategory: track.category)
        }()

        playbackQueue = newQueue
        activeSource = resolvedSource
        if !hasManualPlaybackMode {
            let smartMode = Self.defaultPlaybackMode(for: resolvedSource)
            playbackMode = smartMode
            (audio as? AVAudioPlayer)?.numberOfLoops = smartMode == .repeatOne ? -1 : 0
        }

        if currentTrack.id == track.id && currentTrack.streamURL == track.streamURL {
            if resolvedScene != previousScene {
                if isPlaying {
                    finishListeningSegment()
                }
                activeScene = resolvedScene
                if isPlaying {
                    beginListeningSegment()
                }
                if reconcilesAmbientSlots {
                    reconcileAmbientSlotsForScene(resolvedScene)
                }
                updateNowPlaying()
            }
            if autoPlay == true {
                if isLoadingTrack {
                    pendingAutoPlay = true
                } else if !isPlaying {
                    playPause()
                }
            }
            return
        }

        // 切歌只换音轨，完整保留全局定时倒计时与叠音台状态
        resumeAfterInterruption = false
        let shouldAutoPlay = autoPlay ?? (isPlaying || pendingAutoPlay)
        let preservedStopAt = stopAt
        let preservedRemaining: TimeInterval? = stopAt.map { $0.timeIntervalSinceNow } ?? remainingStopInterval

        finishListeningSegment()
        audio?.stop()
        audio = nil
        ticker?.invalidate()
        ticker = nil
        isPlaying = false
        clock.elapsed = 0
        stopAt = nil
        remainingStopInterval = preservedRemaining
        if let preservedStopAt {
            fadeMultiplier = fadeMultiplier(forRemaining: preservedStopAt.timeIntervalSinceNow)
        } else if let preservedRemaining, preservedRemaining > 0 {
            fadeMultiplier = fadeMultiplier(forRemaining: preservedRemaining)
        } else {
            fadeMultiplier = 1.0
        }
        currentTrack = track
        activeScene = resolvedScene
        if reconcilesAmbientSlots && resolvedScene != previousScene {
            reconcileAmbientSlotsForScene(resolvedScene)
        }
        if !shouldAutoPlay {
            pauseAmbientLayers()
        }
        updateNowPlaying()
        loadAudioAsync(for: track, autoPlay: shouldAutoPlay, preservedStopAt: preservedStopAt)
    }

    func selectScene(_ scene: BossScene, autoPlay: Bool? = true, reconcilesAmbientSlots: Bool = true) {
        activeRecipeID = nil
        activeRecipeName = "自定义"
        let sceneTracks = scene.tracks
        let targetTrack = sceneTracks.first ?? SoundTrack.all.first(where: { $0.category == scene.categoryID }) ?? currentTrack
        selectTrack(targetTrack, in: sceneTracks.isEmpty ? nil : sceneTracks, autoPlay: autoPlay,
                    scene: scene, source: .album(scene.categoryID), reconcilesAmbientSlots: reconcilesAmbientSlots)
        periodicSyncHook?()
    }

    func playFavorites(startingAt track: SoundTrack, autoPlay: Bool = true) {
        selectTrack(track, in: favoriteTracks, autoPlay: autoPlay, source: .favorites)
    }

    func nextTrack() {
        skipTrack(by: 1)
    }

    func previousTrack() {
        skipTrack(by: -1)
    }

    private func skipTrack(by offset: Int) {
        guard playbackQueue.count > 1,
              let index = playbackQueue.firstIndex(of: currentTrack) else { return }
        if playbackMode == .shuffle {
            let candidates = playbackQueue.indices.filter { $0 != index }
            if let pick = candidates.randomElement() {
                selectTrack(playbackQueue[pick], in: playbackQueue, source: activeSource)
            }
            return
        }
        let nextIndex = (index + offset + playbackQueue.count) % playbackQueue.count
        selectTrack(playbackQueue[nextIndex], in: playbackQueue, source: activeSource)
    }

    // Recent plays and favorites can refer to a recording available only from the demo server.
    private func rememberSource(of track: SoundTrack) {
        if track.streamURL != nil {
            guard streamedTracks[track.id] != track else { return }
            streamedTracks[track.id] = track
        } else {
            guard streamedTracks.removeValue(forKey: track.id) != nil else { return }
        }
        if let data = try? JSONEncoder().encode(streamedTracks) {
            UserDefaults.standard.set(data, forKey: streamedTracksKey)
        }
    }

    private static let localTracksByID = Dictionary(SoundTrack.all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

    func track(for id: String) -> SoundTrack {
        Self.localTracksByID[id] ?? streamedTracks[id] ?? .deepRelaxation
    }

    func isFavorite(_ track: SoundTrack) -> Bool {
        favoriteIDs.contains(track.id)
    }

    func toggleFavorite() {
        toggleFavorite(currentTrack)
    }

    func toggleFavorite(_ track: SoundTrack) {
        if favoriteIDs.contains(track.id) {
            favoriteIDs.remove(track.id)
        } else {
            favoriteIDs.insert(track.id)
        }
        UserDefaults.standard.set(Array(favoriteIDs).sorted(), forKey: favoritesKey)
        if activeSource == .favorites {
            let updated = favoriteTracks
            if updated.isEmpty {
                if currentTrack.streamURL != nil {
                    activeSource = .streamed(currentTrack.category)
                    playbackQueue = [currentTrack]
                } else {
                    activeSource = .album(currentTrack.category)
                    let local = SoundTrack.all.filter { $0.category == currentTrack.category }
                    if local.isEmpty {
                        playbackQueue = [currentTrack]
                    } else {
                        playbackQueue = local.contains(currentTrack) ? local : ([currentTrack] + local)
                    }
                }
                if !hasManualPlaybackMode {
                    playbackMode = Self.defaultPlaybackMode(for: activeSource)
                    (audio as? AVAudioPlayer)?.numberOfLoops = playbackMode == .repeatOne ? -1 : 0
                }
            } else {
                playbackQueue = updated.contains(currentTrack) ? updated : ([currentTrack] + updated)
            }
        }
    }

    func setDuration(_ minutes: Int) {
        selectedMinutes = minutes
        remainingStopInterval = nil
        preservedStopAtForLoad = nil
        fadeMultiplier = 1.0
        applyVolumes()
        if isPlaying {
            stopAt = minutes > 0 ? Date().addingTimeInterval(TimeInterval(minutes * 60)) : nil
        } else {
            stopAt = nil
        }
        periodicSyncHook?()
    }

    /// 结束本次聆听：停止主音频与叠音台并重置定时倒计时。
    /// 定时器自动到期等场景可保留调光与累计时长，供唤醒后撕票使用。
    func endSession(clearBrightnessAndDuration: Bool = true) {
        cancelPendingAudioSessionActivation()
        resumeAfterInterruption = false
        hasListeningSession = false
        if clearBrightnessAndDuration {
            sessionBrightnessOverride = nil
        }
        pendingAutoPlay = false
        preservedStopAtForLoad = nil
        audio?.pause()
        audio?.currentTime = 0
        pauseAmbientLayers()
        ticker?.invalidate()
        ticker = nil
        stopAt = nil
        remainingStopInterval = nil
        fadeMultiplier = 1.0
        applyVolumes()
        isPlaying = false
        clock.elapsed = 0
        finishListeningSegment()
        if clearBrightnessAndDuration {
            sessionSeconds = 0
        }
        updateNowPlaying()
        periodicSyncHook?()
    }

    func setPlaybackMode(_ mode: PlaybackMode) {
        hasManualPlaybackMode = true
        playbackMode = mode
        UserDefaults.standard.set(true, forKey: manualPlaybackModeKey)
        UserDefaults.standard.set(mode.rawValue, forKey: playbackModeKey)
        (audio as? AVAudioPlayer)?.numberOfLoops = mode == .repeatOne ? -1 : 0
    }

    func play() {
        resumeAfterInterruption = false
        guard !isPlaying else { return }
        if audio == nil && isLoadingTrack {
            pendingAutoPlay = true
            return
        }
        guard let audio else {
            loadAudioAsync(for: currentTrack, autoPlay: true, preservedStopAt: nil)
            return
        }
        startLoadedAudio(preservedStopAt: nil)
        _ = audio
    }

    func playPause() {
        resumeAfterInterruption = false
        if audio == nil && isLoadingTrack {
            pendingAutoPlay.toggle()
            if !pendingAutoPlay {
                cancelPendingAudioSessionActivation()
                pauseAmbientLayers()
            }
            return
        }
        guard let audio else {
            loadAudioAsync(for: currentTrack, autoPlay: true, preservedStopAt: nil)
            return
        }
        if isPlaying {
            cancelPendingAudioSessionActivation()
            if let stopAt {
                remainingStopInterval = max(stopAt.timeIntervalSinceNow, 0)
            }
            audio.pause()
            pauseAmbientLayers()
            ticker?.invalidate()
            ticker = nil
            stopAt = nil
            isPlaying = false
            finishListeningSegment()
            updateNowPlaying()
            periodicSyncHook?()
        } else {
            startLoadedAudio(preservedStopAt: nil)
        }
    }

    private func fadeMultiplier(forRemaining remaining: TimeInterval) -> Double {
        guard isFadeOutEnabled, remaining <= 30.0 else { return 1.0 }
        let linear = max(0, min(1, remaining / 30.0))
        return pow(linear, 1.45)
    }

    private func startLoadedAudio(preservedStopAt: Date?) {
        guard let audio else { return }
        guard isAudioSessionWarm else {
            cancelPendingAudioSessionActivation()
            let gen = audioSessionGeneration
            audioSessionActivationTask = Task { @MainActor [weak self] in
                let active = await AudioSessionActivator.shared.ensureActive()
                guard let self, self.audioSessionGeneration == gen, !Task.isCancelled else { return }
                self.audioSessionActivationTask = nil
                guard active else {
                    self.playbackIssue = "系统未能开启「\(self.currentTrack.title)」的音频会话，请稍后重试。"
                    return
                }
                self.isAudioSessionWarm = true
                guard !self.isPlaying, self.audio != nil else { return }
                self.startLoadedAudio(preservedStopAt: preservedStopAt)
            }
            return
        }
        if selectedMinutes > 0 {
            if let preservedStopAt {
                let remaining = preservedStopAt.timeIntervalSinceNow
                if remaining <= 0 {
                    endSession(clearBrightnessAndDuration: false)
                    return
                }
                stopAt = preservedStopAt
                fadeMultiplier = fadeMultiplier(forRemaining: remaining)
            } else if let remaining = remainingStopInterval, remaining > 0 {
                stopAt = Date().addingTimeInterval(remaining)
                fadeMultiplier = fadeMultiplier(forRemaining: remaining)
            } else {
                stopAt = Date().addingTimeInterval(TimeInterval(selectedMinutes * 60))
                fadeMultiplier = 1.0
            }
        } else {
            stopAt = nil
            fadeMultiplier = 1.0
        }

        if audio.duration > 0 && audio.currentTime >= max(0, audio.duration - 0.15) {
            audio.currentTime = 0
        }
        applyVolumes()
        guard audio.play() else {
            isPlaying = false
            stopAt = nil
            pendingAutoPlay = false
            pauseAmbientLayers()
            updateNowPlaying()
            periodicSyncHook?()
            playbackIssue = "系统未能开始播放「\(currentTrack.title)」，请稍后重试。"
            return
        }
        remainingStopInterval = nil
        if !hasListeningSession { sessionSeconds = 0 }
        hasListeningSession = true
        isPlaying = true
        syncAmbientLayers()
        if let stream = audio as? StreamPlayback {
            if stream.isAdvancing { beginListeningSegment() }
        } else {
            beginListeningSegment()
        }
        lastPeriodicFlush = Date()
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        updateNowPlaying()
        periodicSyncHook?()
    }

    func setVolume(_ value: Double) {
        volume = min(max(value, 0), 1)
        applyVolumes()
    }

    // MARK: - 氛围叠音台（3 个可替换白噪音槽 + 独立后台呼噜 + 房间配方）

    var isPurrAudible: Bool {
        isPlaying && !inLobby && purrLayerVolume > 0.01
    }

    func setLobbyPlayback(_ active: Bool) {
        guard active != inLobby else { return }
        inLobby = active
        syncAmbientLayers()
        periodicSyncHook?()
    }

    func togglePurrFromWidget(wakeIfIdle: Bool) {
        if isPurrAudible {
            setBackgroundPurrVolume(0)
            periodicSyncHook?()
        } else {
            if inLobby {
                inLobby = false
            }
            if purrLayerVolume <= 0.01 {
                setBackgroundPurrVolume(0.48)
            } else {
                syncAmbientLayers()
            }
            if wakeIfIdle && !isPlaying && !pendingAutoPlay {
                playPause()
            }
            periodicSyncHook?()
        }
    }

    func setAmbientSlotVolume(at index: Int, volume value: Double) {
        guard ambientSlots.indices.contains(index) else { return }
        ambientSlots[index].volume = min(max(value, 0), 1)
        refreshPurrLayerVolume()
        syncAmbientLayers()
    }

    func replaceAmbientSlot(at index: Int, with soundID: String) {
        guard ambientSlots.indices.contains(index), AmbientSoundLibrary.contains(soundID) else { return }
        if ambientSlots[index].soundID == soundID { return }

        if let existingIndex = ambientSlots.firstIndex(where: { $0.soundID == soundID }) {
            ambientSlots.swapAt(index, existingIndex)
        } else {
            let oldVolume = ambientSlots[index].volume
            let targetVolume: Double
            if soundID == AmbientSoundLibrary.purrID && backgroundPurrVolume > 0.01 {
                targetVolume = backgroundPurrVolume
                backgroundPurrVolume = 0
            } else {
                targetVolume = oldVolume > 0.01 ? oldVolume : 0.35
            }
            ambientSlots[index] = AmbientSlotState(soundID: soundID, volume: targetVolume)
        }

        if activeRecipeName != "自定义" || activeRecipeID != nil {
            activeRecipeID = nil
            activeRecipeName = "自定义"
        }
        refreshPurrLayerVolume()
        syncAmbientLayers()
    }

    func applySelectedAmbientSoundIDs(_ ids: [String]) {
        let wasUserExplicitSelection = Set(ids)
        let removedIDs = Set(ambientSlots.map(\.soundID)).subtracting(wasUserExplicitSelection)

        var uniqueIDs: [String] = []
        for id in ids where AmbientSoundLibrary.contains(id) && !uniqueIDs.contains(id) {
            uniqueIDs.append(id)
            if uniqueIDs.count == 3 { break }
        }

        let orderedCandidates = activeScene.defaultAmbientSoundIDs
            + activeScene.recommendedAmbientSoundIDs
            + AmbientSoundLibrary.all.map(\.id)
        for fallback in orderedCandidates where !uniqueIDs.contains(fallback) && !removedIDs.contains(fallback) && uniqueIDs.count < 3 {
            uniqueIDs.append(fallback)
        }
        for fallback in orderedCandidates where !uniqueIDs.contains(fallback) && uniqueIDs.count < 3 {
            uniqueIDs.append(fallback)
        }

        let previousVolumes = Dictionary(ambientSlots.map { ($0.soundID, $0.volume) }, uniquingKeysWith: { first, _ in first })
        ambientSlots = uniqueIDs.map { id in
            if wasUserExplicitSelection.contains(id) {
                if let kept = previousVolumes[id] {
                    return AmbientSlotState(soundID: id, volume: kept)
                }
                if id == AmbientSoundLibrary.purrID && backgroundPurrVolume > 0.01 {
                    let vol = backgroundPurrVolume
                    backgroundPurrVolume = 0
                    return AmbientSlotState(soundID: id, volume: vol)
                }
                return AmbientSlotState(soundID: id, volume: 0.35)
            }

            if id == AmbientSoundLibrary.purrID && previousVolumes[id] == nil && backgroundPurrVolume > 0.01 {
                let vol = backgroundPurrVolume
                backgroundPurrVolume = 0
                return AmbientSlotState(soundID: id, volume: vol)
            }
            return AmbientSlotState(soundID: id, volume: 0)
        }

        if activeRecipeName != "自定义" || activeRecipeID != nil {
            activeRecipeID = nil
            activeRecipeName = "自定义"
        }
        reconcileBackgroundPurrInvariant()
        refreshPurrLayerVolume()
        syncAmbientLayers()
    }

    func resetAmbientSlotsToSceneDefaults() {
        let previousVolumes = Dictionary(ambientSlots.map { ($0.soundID, $0.volume) }, uniquingKeysWith: { first, _ in first })
        let defaults = activeScene.defaultAmbientSoundIDs
        ambientSlots = defaults.map { id in
            if let kept = previousVolumes[id] {
                return AmbientSlotState(soundID: id, volume: kept)
            }
            if id == AmbientSoundLibrary.purrID && backgroundPurrVolume > 0.01 {
                let vol = backgroundPurrVolume
                backgroundPurrVolume = 0
                return AmbientSlotState(soundID: id, volume: vol)
            }
            return AmbientSlotState(soundID: id, volume: 0)
        }
        if activeRecipeName != "自定义" || activeRecipeID != nil {
            activeRecipeID = nil
            activeRecipeName = "自定义"
        }
        reconcileBackgroundPurrInvariant()
        refreshPurrLayerVolume()
        syncAmbientLayers()
    }

    private func reconcileAmbientSlotsForScene(_ newScene: BossScene) {
        let activeSlots = ambientSlots.filter { $0.volume > 0.01 }
        let activeIDs = Set(activeSlots.map(\.soundID))
        var candidates = newScene.defaultAmbientSoundIDs.filter { !activeIDs.contains($0) }
        for fallback in AmbientSoundLibrary.all.map(\.id) where !activeIDs.contains(fallback) && !candidates.contains(fallback) {
            candidates.append(fallback)
        }

        var nextSlots = ambientSlots
        for idx in nextSlots.indices where nextSlots[idx].volume <= 0.01 {
            guard !candidates.isEmpty else { break }
            let replacementID = candidates.removeFirst()
            let replacementVolume: Double
            if replacementID == AmbientSoundLibrary.purrID && backgroundPurrVolume > 0.01 {
                replacementVolume = backgroundPurrVolume
                backgroundPurrVolume = 0
            } else {
                replacementVolume = 0
            }
            nextSlots[idx] = AmbientSlotState(soundID: replacementID, volume: replacementVolume)
        }
        ambientSlots = normalizeSlots(nextSlots, fallbackScene: newScene)
        reconcileBackgroundPurrInvariant()
        refreshPurrLayerVolume()
        syncAmbientLayers()
    }

    private func reconcileBackgroundPurrInvariant() {
        guard let purrIndex = ambientSlots.firstIndex(where: { $0.soundID == AmbientSoundLibrary.purrID }) else {
            return
        }
        if backgroundPurrVolume > 0.01 && ambientSlots[purrIndex].volume <= 0.01 {
            ambientSlots[purrIndex].volume = backgroundPurrVolume
        }
        backgroundPurrVolume = 0
    }

    func setBackgroundPurrVolume(_ value: Double) {
        let clamped = min(max(value, 0), 1)
        if let purrIndex = ambientSlots.firstIndex(where: { $0.soundID == AmbientSoundLibrary.purrID }) {
            ambientSlots[purrIndex].volume = clamped
            backgroundPurrVolume = 0
        } else {
            backgroundPurrVolume = clamped
        }
        if activeRecipeName != "自定义" || activeRecipeID != nil {
            activeRecipeID = nil
            activeRecipeName = "自定义"
        }
        refreshPurrLayerVolume()
        syncAmbientLayers()
    }

    func togglePurrLayer() {
        if let purrIndex = ambientSlots.firstIndex(where: { $0.soundID == AmbientSoundLibrary.purrID }) {
            let next = ambientSlots[purrIndex].volume > 0.01 ? 0 : 0.48
            setAmbientSlotVolume(at: purrIndex, volume: next)
        } else {
            setBackgroundPurrVolume(backgroundPurrVolume > 0.01 ? 0 : 0.48)
        }
        if activeRecipeName != "自定义" || activeRecipeID != nil {
            activeRecipeID = nil
            activeRecipeName = "自定义"
        }
        periodicSyncHook?()
    }

    func applyRecipe(_ recipe: RoomRecipe) {
        activeRecipeID = recipe.id
        activeRecipeName = recipe.name
        setVolume(recipe.main)
        let normalized = normalizeSlots(recipe.slots, fallbackScene: recipe.scene)
        ambientSlots = normalized
        if normalized.contains(where: { $0.soundID == AmbientSoundLibrary.purrID }) {
            backgroundPurrVolume = 0
        } else {
            backgroundPurrVolume = min(max(recipe.backgroundPurr, 0), 1)
        }
        refreshPurrLayerVolume()
        syncAmbientLayers()

        if recipe.scene != activeScene {
            selectScene(recipe.scene, autoPlay: true, reconcilesAmbientSlots: false)
            activeRecipeID = recipe.id
            activeRecipeName = recipe.name
        } else {
            play()
        }
    }

    func saveCurrentRecipe(name: String? = nil) {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let recipeName = trimmed.isEmpty ? "我的配方 \(recipes.count + 1)" : trimmed
        let entry = RoomRecipe(
            id: UUID().uuidString,
            name: recipeName,
            sceneRawValue: activeScene.rawValue,
            main: volume,
            slots: ambientSlots,
            backgroundPurr: isBackgroundPurrActive ? backgroundPurrVolume : 0,
            isBuiltIn: false
        )
        recipes.append(entry)
        activeRecipeID = entry.id
        activeRecipeName = recipeName
        saveRecipes()
    }

    func renameRecipe(id: String, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = recipes.firstIndex(where: { $0.id == id && !$0.isBuiltIn }) else { return }
        recipes[index].name = trimmed
        if activeRecipeID == id {
            activeRecipeName = trimmed
        }
        saveRecipes()
    }

    func deleteRecipe(id: String) {
        guard let index = recipes.firstIndex(where: { $0.id == id && !$0.isBuiltIn }) else { return }
        recipes.remove(at: index)
        if activeRecipeID == id {
            activeRecipeID = nil
            activeRecipeName = "自定义"
        }
        saveRecipes()
    }

    private func refreshPurrLayerVolume() {
        if let purrSlot = ambientSlots.first(where: { $0.soundID == AmbientSoundLibrary.purrID }) {
            purrLayerVolume = purrSlot.volume
        } else {
            purrLayerVolume = backgroundPurrVolume
        }
    }

    private func normalizeSlots(_ rawSlots: [AmbientSlotState], fallbackScene: BossScene) -> [AmbientSlotState] {
        var seen: Set<String> = []
        var result: [AmbientSlotState] = []
        for slot in rawSlots where AmbientSoundLibrary.contains(slot.soundID) && !seen.contains(slot.soundID) {
            seen.insert(slot.soundID)
            result.append(AmbientSlotState(soundID: slot.soundID, volume: min(max(slot.volume, 0), 1)))
            if result.count == 3 { break }
        }
        for id in fallbackScene.defaultAmbientSoundIDs where !seen.contains(id) && result.count < 3 {
            seen.insert(id)
            result.append(AmbientSlotState(soundID: id, volume: 0))
        }
        for id in AmbientSoundLibrary.all.map(\.id) where !seen.contains(id) && result.count < 3 {
            seen.insert(id)
            result.append(AmbientSlotState(soundID: id, volume: 0))
        }
        return result
    }

    private func effectiveAmbientVolumes() -> [String: Double] {
        var map: [String: Double] = [:]
        for slot in ambientSlots {
            map[slot.soundID] = slot.volume
        }
        if map[AmbientSoundLibrary.purrID] == nil && backgroundPurrVolume > 0.01 {
            map[AmbientSoundLibrary.purrID] = backgroundPurrVolume
        }
        return map
    }

    private func applyVolumes() {
        let fade = Float(fadeMultiplier)
        audio?.volume = Float(volume) * fade
        let levels = effectiveAmbientVolumes()
        for (soundID, player) in ambientPlayers {
            let level = levels[soundID] ?? 0
            let gain = AmbientSoundLibrary.sound(for: soundID).gainScale
            player.volume = Float(level * gain) * fade
        }
    }

    private func syncAmbientLayers() {
        guard !inLobby else {
            pauseAmbientLayers()
            return
        }
        let levels = effectiveAmbientVolumes()
        var needsWarmSession = false
        for (soundID, level) in levels where level > 0.01 {
            prepareAmbientAudioIfNeeded(for: soundID)
            if isPlaying, let ambientPlayer = ambientPlayers[soundID], !ambientPlayer.isPlaying {
                if isAudioSessionWarm {
                    ambientPlayer.play()
                } else {
                    needsWarmSession = true
                }
            }
        }
        for (soundID, ambientPlayer) in ambientPlayers {
            if (levels[soundID] ?? 0) <= 0.01 && ambientPlayer.isPlaying {
                ambientPlayer.pause()
            }
        }
        applyVolumes()
        pruneIdleAmbientPlayers(keeping: Set(levels.keys))
        if needsWarmSession, audioSessionActivationTask == nil {
            let gen = audioSessionGeneration
            audioSessionActivationTask = Task { @MainActor [weak self] in
                let active = await AudioSessionActivator.shared.ensureActive()
                guard let self, self.audioSessionGeneration == gen, !Task.isCancelled else { return }
                self.audioSessionActivationTask = nil
                guard active else { return }
                self.isAudioSessionWarm = true
                if self.isPlaying && !self.inLobby {
                    self.syncAmbientLayers()
                }
            }
        }
    }

    private func pruneIdleAmbientPlayers(keeping activeIDs: Set<String>) {
        guard ambientPlayers.count > 4 else { return }
        for (soundID, ambientPlayer) in ambientPlayers where !activeIDs.contains(soundID) && !ambientPlayer.isPlaying {
            ambientPlayer.stop()
            ambientPlayers.removeValue(forKey: soundID)
        }
    }

    private func pauseAmbientLayers() {
        for ambientPlayer in ambientPlayers.values where ambientPlayer.isPlaying {
            ambientPlayer.pause()
        }
    }

    private func prepareAmbientAudioIfNeeded(for soundID: String) {
        guard ambientPlayers[soundID] == nil, ambientLoadTasks[soundID] == nil else { return }
        let sound = AmbientSoundLibrary.sound(for: soundID)
        let url = sound.audioURL
        let shouldWarm = isPlaying && !inLobby && !isAudioSessionWarm

        ambientLoadTasks[soundID] = Task.detached(priority: .utility) { [weak self] in
            var built: AVAudioPlayer?
            if let url, let player = try? AVAudioPlayer(contentsOf: url) {
                player.numberOfLoops = -1
                player.prepareToPlay()
                built = player
            } else if let data = AmbientSoundSynthesizer.makeFallbackWAV(for: soundID),
                      let player = try? AVAudioPlayer(data: data) {
                player.numberOfLoops = -1
                player.prepareToPlay()
                built = player
            }
            let readyPlayer = built
            let warmed = (readyPlayer != nil && shouldWarm) ? await AudioSessionActivator.shared.ensureActive() : false
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.ambientLoadTasks.removeValue(forKey: soundID)
                if warmed { self.isAudioSessionWarm = true }
                guard let readyPlayer else { return }
                let currentLevel = self.effectiveAmbientVolumes()[soundID] ?? 0
                let isInCurrentSlots = self.ambientSlots.contains { $0.soundID == soundID }
                guard currentLevel > 0.01 || isInCurrentSlots else {
                    readyPlayer.stop()
                    return
                }
                self.ambientPlayers[soundID] = readyPlayer
                self.applyVolumes()
                if !self.inLobby && self.isPlaying && currentLevel > 0.01 && !readyPlayer.isPlaying {
                    if self.isAudioSessionWarm {
                        readyPlayer.play()
                    } else {
                        self.syncAmbientLayers()
                    }
                }
            }
        }
    }

    func seek(to seconds: Double) {
        let clamped: Double
        if let audio, audio.duration > 0 {
            clamped = min(max(seconds, 0), audio.duration)
            audio.currentTime = clamped
        } else {
            clamped = max(seconds, 0)
        }
        clock.elapsed = clamped
        updateNowPlaying()
    }

    func saveCheckIn(kind: CheckInKind, answers: [Int]) -> CheckInRecord {
        let record = CheckInRecord(kind: kind, answers: answers)
        checkInRecords.insert(record, at: 0)
        saveCheckIns()
        return record
    }

    var favoriteTracks: [SoundTrack] {
        let bundled = SoundTrack.all.filter { favoriteIDs.contains($0.id) }
        let bundledIDs = Set(bundled.map(\.id))
        let remoteOnly = streamedTracks.values.filter { favoriteIDs.contains($0.id) && !bundledIDs.contains($0.id) }
        return bundled + remoteOnly.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    func clearFavorites() {
        favoriteIDs.removeAll()
        UserDefaults.standard.removeObject(forKey: favoritesKey)
        if activeSource == .favorites {
            activeSource = .album(currentTrack.category)
            let categoryTracks = SoundTrack.all.filter { $0.category == currentTrack.category }
            playbackQueue = categoryTracks.isEmpty ? [currentTrack] : categoryTracks
            if !hasManualPlaybackMode {
                playbackMode = Self.defaultPlaybackMode(for: activeSource)
                (audio as? AVAudioPlayer)?.numberOfLoops = playbackMode == .repeatOne ? -1 : 0
            }
        }
    }

    func clearListeningData() {
        finishListeningSegment()
        sessionSeconds = 0
        listeningHistory.removeAll()
        checkInRecords.removeAll()
        saveHistory()
        saveCheckIns()
        petEarningsHook?()
        if isPlaying && (audio as? StreamPlayback)?.isAdvancing != false { beginListeningSegment() }
    }

    var recentTracks: [SoundTrack] {
        var seen: Set<String> = []
        return listeningHistory.compactMap { record in
            guard !seen.contains(record.trackID) else { return nil }
            seen.insert(record.trackID)
            return track(for: record.trackID)
        }
    }

    var totalListenedSeconds: TimeInterval {
        listeningHistory.reduce(0) { $0 + $1.seconds }
    }

    var averageListenedSeconds: TimeInterval {
        guard !listeningHistory.isEmpty else { return 0 }
        return totalListenedSeconds / Double(listeningHistory.count)
    }

    var listeningStreak: Int {
        let calendar = Calendar.current
        let days = Set(listeningHistory.map { calendar.startOfDay(for: $0.date) })
        var cursor = calendar.startOfDay(for: Date())
        if !days.contains(cursor) {
            guard let rawYesterday = calendar.date(byAdding: .day, value: -1, to: cursor) else {
                return 0
            }
            let yesterday = calendar.startOfDay(for: rawYesterday)
            guard days.contains(yesterday) else { return 0 }
            cursor = yesterday
        }
        var count = 0
        while days.contains(cursor) {
            count += 1
            guard let rawPrevious = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = calendar.startOfDay(for: rawPrevious)
        }
        return count
    }

    var elapsedLabel: String { Self.timeLabel(elapsed) }
    var trackDuration: TimeInterval { audio?.duration ?? 0 }
    var trackDurationLabel: String { Self.timeLabel(trackDuration.rounded()) }

    /// 距离自动停止的剩余秒数（只按真实时间倒计时，与切歌/歌曲进度/拖动进度条无关）
    var stopCountdown: TimeInterval? {
        if let stopAt { return max(0, stopAt.timeIntervalSinceNow) }
        if selectedMinutes > 0 { return remainingStopInterval ?? TimeInterval(selectedMinutes * 60) }
        return nil
    }

    static func timeLabel(_ value: TimeInterval) -> String {
        let seconds = max(Int(value), 0)
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    // MARK: - 锁屏 / 灵动岛「正在播放」

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.play()
            }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.audio == nil && self.isLoadingTrack && self.pendingAutoPlay {
                    self.pendingAutoPlay = false
                    self.pauseAmbientLayers()
                    self.updateNowPlaying()
                    self.periodicSyncHook?()
                } else if self.isPlaying {
                    self.playPause()
                }
            }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.nextTrack() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previousTrack() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor in self?.seek(to: event.positionTime) }
            return .success
        }
    }

    private func loadSystemArtwork(for scene: BossScene) {
        guard artworkScene != scene else { return }
        artworkScene = scene
        systemArtwork = nil
        artworkTask?.cancel()
        artworkTask = Task { [weak self] in
            guard let decoded = await ArtworkDecoder.shared.load(scene.artworkName, pixels: 640, folder: nil),
                  let pixels = decoded.cgImage, !Task.isCancelled,
                  let self, self.activeScene == scene else { return }
            let side = min(pixels.width, pixels.height)
            let square = CGRect(x: (pixels.width - side) / 2, y: (pixels.height - side) / 2,
                                width: side, height: side)
            guard let crop = pixels.cropping(to: square) else { return }
            let image = UIImage(cgImage: crop)
            systemArtwork = Self.makeSystemArtwork(image)
            updateNowPlaying()
        }
    }

    nonisolated private static func makeSystemArtwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { size in
            guard size.width > 0, size.height > 0, size != image.size else { return image }
            return image.preparingThumbnail(of: size) ?? image
        }
    }

    func updateNowPlaying() {
        loadSystemArtwork(for: activeScene)
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: currentTrack.title,
            MPMediaItemPropertyArtist: "轻松频率 · \(activeScene.name)",
            MPMediaItemPropertyAlbumTitle: "轻松频率",
            MPNowPlayingInfoPropertyMediaType: NSNumber(value: MPNowPlayingInfoMediaType.audio.rawValue),
            MPNowPlayingInfoPropertyPlaybackRate: (isPlaying && ((audio as? StreamPlayback)?.isAdvancing ?? true)) ? 1.0 : 0.0,
            MPMediaItemPropertyPlaybackDuration: trackDuration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
        ]
        if let systemArtwork {
            info[MPMediaItemPropertyArtwork] = systemArtwork
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    func dismissPlaybackIssue() {
        playbackIssue = nil
    }

    func waitForTrackLoad() async {
        await loadTask?.value
        await audioSessionActivationTask?.value
    }

    func waitForPendingPlaybackLoads() async {
        await loadTask?.value
        let tasks = Array(ambientLoadTasks.values)
        for task in tasks {
            await task.value
        }
        await audioSessionActivationTask?.value
    }

    private func loadAudioAsync(for track: SoundTrack, autoPlay: Bool, preservedStopAt: Date?) {
        loadTask?.cancel()
        cancelPendingAudioSessionActivation()
        loadGeneration += 1
        let gen = loadGeneration
        isLoadingTrack = true
        pendingAutoPlay = autoPlay
        preservedStopAtForLoad = preservedStopAt
        audio = nil
        playbackIssue = nil

        if let url = track.streamURL {
            loadTask = Task { [weak self] in
                do {
                    let asset = AVURLAsset(url: url)
                    let (playable, duration) = try await asset.load(.isPlayable, .duration)
                    guard playable, duration.seconds.isFinite, duration.seconds > 0 else {
                        throw URLError(.cannotDecodeContentData)
                    }
                    let shouldWarm = self?.pendingAutoPlay == true || autoPlay
                    let warmed = shouldWarm ? await AudioSessionActivator.shared.ensureActive() : false
                    guard let self, gen == loadGeneration else { return }
                    if warmed { self.isAudioSessionWarm = true }
                    let stream = StreamPlayback(asset: asset, duration: duration.seconds) {
                        Task { @MainActor [weak self] in
                            guard let self, gen == loadGeneration, isPlaying else { return }
                            didReachEnd()
                        }
                    } failed: {
                        Task { @MainActor [weak self] in self?.streamFailed(generation: gen) }
                    } transportChanged: {
                        Task { @MainActor [weak self] in
                            guard let self, gen == loadGeneration, isPlaying, let stream = audio as? StreamPlayback else { return }
                            if stream.isAdvancing && lastPlayStartedAt == nil {
                                if activeRecordID == nil { beginListeningSegment() }
                                else { lastPlayStartedAt = Date() }
                            } else if !stream.isAdvancing && lastPlayStartedAt != nil {
                                updateActiveListeningRecord(forcePublish: true)
                                lastPlayStartedAt = nil
                            }
                            updateNowPlaying()
                        }
                    }
                    finishLoading(stream)
                } catch {
                    self?.streamFailed(generation: gen)
                }
            }
            return
        }

        guard let url = track.audioURL else {
            isLoadingTrack = false
            pendingAutoPlay = false
            preservedStopAtForLoad = nil
            pauseAmbientLayers()
            updateNowPlaying()
            periodicSyncHook?()
            playbackIssue = "找不到「\(track.title)」的音频文件。请确认文件在 Audio／\(track.category) 文件夹中，并重新构建应用。"
            return
        }

        let targetLoops = playbackMode == .repeatOne ? -1 : 0
        let targetVolume = Float(volume * fadeMultiplier)

        loadTask = Task.detached(priority: .userInitiated) { [weak self] in
            do {
                let candidate = try AVAudioPlayer(contentsOf: url)
                candidate.numberOfLoops = targetLoops
                candidate.volume = targetVolume
                guard candidate.prepareToPlay() else {
                    throw NSError(domain: "CalmPlayer", code: 1, userInfo: [
                        NSLocalizedDescriptionKey: "音频解码失败"
                    ])
                }
                let warmed = autoPlay ? await AudioSessionActivator.shared.ensureActive() : false
                await MainActor.run { [weak self] in
                    guard let self, gen == self.loadGeneration else { return }
                    if warmed { self.isAudioSessionWarm = true }
                    candidate.delegate = self
                    candidate.numberOfLoops = self.playbackMode == .repeatOne ? -1 : 0
                    self.finishLoading(candidate)
                }
            } catch {
                await MainActor.run { [weak self] in
                    guard let self, gen == self.loadGeneration else { return }
                    self.isLoadingTrack = false
                    self.pendingAutoPlay = false
                    self.preservedStopAtForLoad = nil
                    self.pauseAmbientLayers()
                    self.updateNowPlaying()
                    self.periodicSyncHook?()
                    self.playbackIssue = "「\(track.title)」的编码无法由系统直接播放（\(url.pathExtension.uppercased())）。请转换为 M4A、MP3、WAV 或 FLAC；原始文件不会被改动。"
                }
            }
        }
    }

    private func finishLoading(_ candidate: any MainTrackPlayback) {
        audio = candidate
        candidate.volume = Float(volume * fadeMultiplier)
        isLoadingTrack = false
        updateNowPlaying()
        let preserved = preservedStopAtForLoad
        preservedStopAtForLoad = nil
        if pendingAutoPlay {
            pendingAutoPlay = false
            startLoadedAudio(preservedStopAt: preserved)
        }
    }

    private func streamFailed(generation: Int) {
        guard generation == loadGeneration else { return }
        loadGeneration += 1
        if isPlaying { endSession(clearBrightnessAndDuration: false) }
        pauseAmbientLayers()
        audio = nil
        isLoadingTrack = false
        pendingAutoPlay = false
        preservedStopAtForLoad = nil
        playbackIssue = "无法播放「\(currentTrack.title)」。请确认本机曲库服务正在运行，再点播放重试。"
    }

    private func tick() {
        if let stopAt {
            let remaining = stopAt.timeIntervalSinceNow
            if remaining <= 0 {
                endSession(clearBrightnessAndDuration: false)
                return
            }
            // 倒计时最后 30 秒平滑淡出（主曲目 + 雨声 + 呼噜声同步渐弱）
            let targetFade = fadeMultiplier(forRemaining: remaining)
            if targetFade < 1.0 || fadeMultiplier < 1.0 {
                fadeMultiplier = targetFade
                applyVolumes()
            }
        }

        if let audio {
            let previousElapsed = clock.elapsed
            clock.elapsed = audio.currentTime
            if audio.currentTime + 1.0 < previousElapsed {
                updateNowPlaying()
            }
            updateActiveListeningRecord(forcePublish: false)
        }
    }

    private func beginListeningSegment() {
        let now = Date()
        if activeRecordID == nil {
            let record = ListeningRecord(trackID: currentTrack.id, date: now, sceneName: activeScene.name)
            activeRecordID = record.id
            listeningHistory.insert(record, at: 0)
        }
        lastPlayStartedAt = now
        pendingSegmentSeconds = 0
    }

    private func updateActiveListeningRecord(forcePublish: Bool = false) {
        let now = Date()
        guard let startedAt = lastPlayStartedAt, activeRecordID != nil else { return }
        let seconds = max(now.timeIntervalSince(startedAt), 0)
        pendingSegmentSeconds += seconds
        sessionSeconds += seconds
        lastPlayStartedAt = now
        guard forcePublish || now.timeIntervalSince(lastPeriodicFlush) >= 15 else { return }

        if let activeRecordID,
           let index = listeningHistory.firstIndex(where: { $0.id == activeRecordID }),
           pendingSegmentSeconds > 0 {
            listeningHistory[index].seconds += pendingSegmentSeconds
        }
        pendingSegmentSeconds = 0
        lastPeriodicFlush = now
        saveHistory()
        petEarningsHook?()
        periodicSyncHook?()
    }

    private func finishListeningSegment() {
        updateActiveListeningRecord(forcePublish: true)
        activeRecordID = nil
        lastPlayStartedAt = nil
    }

    func flushProgressForBackground() {
        updateActiveListeningRecord(forcePublish: true)
    }

    private func restoreLocalData() {
        if let savedFavorites = UserDefaults.standard.stringArray(forKey: favoritesKey) {
            favoriteIDs = Set(savedFavorites)
        }
        let decoder = JSONDecoder()
        if let data = UserDefaults.standard.data(forKey: streamedTracksKey),
           let saved = try? decoder.decode([String: SoundTrack].self, from: data) { streamedTracks = saved }
        decoder.dateDecodingStrategy = .iso8601
        if let data = UserDefaults.standard.data(forKey: historyKey),
           let records = try? decoder.decode([ListeningRecord].self, from: data) {
            listeningHistory = records
        }
        if let data = UserDefaults.standard.data(forKey: checkInsKey),
           let records = try? decoder.decode([CheckInRecord].self, from: data) {
            checkInRecords = records
        }
        if let data = UserDefaults.standard.data(forKey: recipesKey),
           let saved = try? decoder.decode([RoomRecipe].self, from: data),
           !saved.isEmpty {
            let userRecipes = saved.filter { !$0.isBuiltIn }
            recipes = RoomRecipe.defaults + userRecipes
        }
    }

    private func saveRecipes() {
        if let data = try? JSONEncoder().encode(recipes) {
            UserDefaults.standard.set(data, forKey: recipesKey)
        }
    }

    private func saveHistory() {
        if listeningHistory.count > 200 {
            listeningHistory = Array(listeningHistory.prefix(200))
        }
        let jsonEncoder = JSONEncoder()
        jsonEncoder.dateEncodingStrategy = .iso8601
        if let data = try? jsonEncoder.encode(listeningHistory) {
            UserDefaults.standard.set(data, forKey: historyKey)
        }
    }

    private func saveCheckIns() {
        if checkInRecords.count > 100 {
            checkInRecords = Array(checkInRecords.prefix(100))
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(checkInRecords) {
            UserDefaults.standard.set(data, forKey: checkInsKey)
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            guard self.audio === player else { return }
            self.didReachEnd()
        }
    }

    private func didReachEnd() {
        guard isPlaying, let audio else { return }
        if let stopAt, stopAt <= .now {
            tick()
            return
        }
        if playbackMode == .repeatOne || (playbackMode == .repeatAll && playbackQueue.count == 1) {
            audio.currentTime = 0
            clock.elapsed = 0
            audio.play()
            updateNowPlaying()
            return
        }
        if playbackMode == .shuffle && canSkipTrack {
            nextTrack()
            return
        }
        let currentIndex = playbackQueue.firstIndex(of: currentTrack)
        let hasNext = currentIndex.map { $0 < playbackQueue.count - 1 } ?? false
        let shouldAdvance = canSkipTrack && currentIndex != nil &&
            (playbackMode == .repeatAll || hasNext)
        if shouldAdvance {
            nextTrack()
            return
        }
        pauseAmbientLayers()
        ticker?.invalidate()
        ticker = nil
        stopAt = nil
        remainingStopInterval = nil
        fadeMultiplier = 1.0
        applyVolumes()
        isPlaying = false
        hasListeningSession = false
        clock.elapsed = audio.duration
        finishListeningSegment()
        updateNowPlaying()
        periodicSyncHook?()
    }
}

// MARK: - 无缝循环环境声合成器（猫咪暖低频呼噜声 + 柔和雨声兜底）

@MainActor
enum RoomSound {
    case needle, tuner, chime

    private static var player: AVAudioPlayer?

    static func play(_ sound: RoomSound) {
        let data = AmbientSoundSynthesizer.makeRoomSound(sound)
        guard let effect = try? AVAudioPlayer(data: data) else { return }
        player = effect
        effect.play()
    }
}

private enum AmbientSoundSynthesizer {
    static func makeRoomSound(_ sound: RoomSound) -> Data {
        let sampleRate = 22_050
        let duration: Double = switch sound {
        case .needle: 0.038
        case .tuner: 0.14
        case .chime: 0.52
        }
        let peak: Double = sound == .tuner ? 0.06 : 0.10
        var seed: UInt32 = 0x541CAFE
        var filtered = 0.0
        let samples = (0..<Int(duration * Double(sampleRate))).map { i -> Double in
            let t = Double(i) / Double(sampleRate)
            let fade = min(1, t * 560, (duration - t) * 75)
            seed = 1_664_525 &* seed &+ 1_013_904_223
            let noise = Double(seed >> 8) / 8_388_608 - 1
            filtered += 0.32 * (noise - filtered)
            switch sound {
            case .needle:
                return fade * exp(-t * 125) * (filtered * 0.6 + sin(2 * .pi * 1_120 * t) * 0.24)
            case .tuner:
                return fade * exp(-t * 15) * (filtered + noise * 0.19)
            case .chime:
                let fundamental = sin(2 * .pi * 1_165 * t)
                let harmonic = 0.31 * sin(2 * .pi * 2_923 * t) * exp(-t * 6)
                return fade * exp(-t * 7.7) * (fundamental + harmonic)
            }
        }
        return encodePCM16WAV(samples: samples, sampleRate: sampleRate, targetPeak: peak)
    }

    /// 生成 4.8 秒无缝循环的猫咪呼噜声 PCM WAV（两个完整呼吸周期，26Hz 基频 + 手机扬声器友好暖谐波）
    static func makeCatPurrWAV() -> Data? {
        let sampleRate = 22050
        let duration = 4.8
        let frameCount = Int(Double(sampleRate) * duration)
        let breathFreq = 2.0 / duration     // 2 个完整呼吸周期，首尾无缝闭合
        let purrFreq = 125.0 / duration     // ≈ 26.04 Hz，完整 125 个声带振动周期

        var samples = [Double](repeating: 0, count: frameCount)
        var rng: UInt64 = 0x5EED_CAFE_1234_5678
        var lp1 = 0.0
        var lp2 = 0.0

        func nextWhite() -> Double {
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            return (Double(rng >> 33) / Double(UInt32.max)) * 2.0 - 1.0
        }

        for i in 0..<frameCount {
            let t = Double(i) / Double(sampleRate)
            let breathPhase = 2.0 * .pi * breathFreq * t
            let inhale = 0.5 + 0.5 * sin(breathPhase)
            // 吸气饱满柔和、呼气略微下沉放松
            let breathEnv = 0.38 + 0.62 * pow(inhale, 0.85)

            // 声带脉冲包络（26Hz 颤动）
            let p = 2.0 * .pi * purrFreq * t
            let pulse = 0.5 + 0.5 * sin(p)

            // 暖低频主体 + 78/104/130Hz 谐波（确保 iPhone 外放也有温厚质感）
            let harmonic =
                0.28 * sin(p) +
                0.34 * sin(2.0 * p + 0.25) +
                0.26 * sin(3.0 * p + 0.65) +
                0.18 * sin(4.0 * p + 1.05) +
                0.09 * sin(5.0 * p + 1.40)

            // 喉腔绒毛气声（双极点低通滤波，受 26Hz 脉冲调制）
            let w = nextWhite()
            lp1 += 0.045 * (w - lp1)
            lp2 += 0.045 * (lp1 - lp2)
            let throatTexture = lp2 * (0.35 + 0.65 * pow(pulse, 1.8)) * 2.2

            samples[i] = (harmonic * 0.62 + throatTexture * 0.38) * breathEnv
        }

        // 末尾 40ms 交叉淡化并裁剪尾部消除接缝
        crossfadeLoop(&samples, fadeFrames: min(sampleRate / 25, frameCount / 10))
        return encodePCM16WAV(samples: samples, sampleRate: sampleRate, targetPeak: 0.46)
    }

    /// 柔和壁炉暖灯底噪（温暖低频火炉气息 + 偶尔木柴轻微哔啵）
    static func makeWarmHearthWAV() -> Data? {
        let sampleRate = 22050
        let duration = 5.4
        let frameCount = Int(Double(sampleRate) * duration)
        var samples = [Double](repeating: 0, count: frameCount)
        var rng: UInt64 = 0xC02E_1234_ABCD_7711
        var lp1 = 0.0
        var lp2 = 0.0
        var crackle = 0.0

        func nextWhite() -> Double {
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            return (Double(rng >> 33) / Double(UInt32.max)) * 2.0 - 1.0
        }

        for i in 0..<frameCount {
            let w = nextWhite()
            lp1 += 0.035 * (w - lp1)
            lp2 += 0.025 * (lp1 - lp2)
            if (rng & 0x1FFF) == 7 {
                crackle = (nextWhite() > 0 ? 1.0 : -1.0) * 0.28
            } else {
                crackle *= 0.94
            }
            samples[i] = lp2 * 1.45 + crackle * 0.22
        }

        crossfadeLoop(&samples, fadeFrames: sampleRate / 4)
        return encodePCM16WAV(samples: samples, sampleRate: sampleRate, targetPeak: 0.32)
    }

    /// 针对未放入实录文件的注册白噪音提供柔和无缝循环兜底音；放入 Audio/RoomAmbience 实录文件后会自动优先使用实录
    static func makeFallbackWAV(for soundID: String) -> Data? {
        switch soundID {
        case AmbientSoundLibrary.purrID:
            return makeCatPurrWAV()
        case "hearth":
            return makeWarmHearthWAV()
        case "pink_noise":
            return makeFilteredNoiseWAV(seed: 0x1010_2020_3030_4040, alpha1: 0.22, alpha2: 0.14, swayHz: 0.0, peak: 0.22)
        case "brown_noise":
            return makeFilteredNoiseWAV(seed: 0x2020_3030_4040_5050, alpha1: 0.055, alpha2: 0.032, swayHz: 0.0, peak: 0.28)
        case "wind", "snow_wind":
            return makeFilteredNoiseWAV(seed: 0x3141_5926_5358_9793, alpha1: 0.09, alpha2: 0.055, swayHz: 0.20, peak: 0.26)
        case "thunder":
            return makeFilteredNoiseWAV(seed: 0x4242_7777_8888_9999, alpha1: 0.032, alpha2: 0.020, swayHz: 0.18, peak: 0.34)
        case "waves":
            return makeFilteredNoiseWAV(seed: 0x5555_AAAA_1111_2222, alpha1: 0.11, alpha2: 0.065, swayHz: 0.16, peak: 0.28)
        case "stream":
            return makeFilteredNoiseWAV(seed: 0x6666_BBBB_3333_4444, alpha1: 0.26, alpha2: 0.18, swayHz: 0.42, peak: 0.24)
        case "rain":
            return makeFilteredNoiseWAV(seed: 0x7777_CCCC_5555_6666, alpha1: 0.24, alpha2: 0.16, swayHz: 0.08, peak: 0.24)
        case "tram":
            return makeTramFallbackWAV()
        case "windchime":
            return makeWindchimeFallbackWAV()
        case "birds":
            return makeBirdsFallbackWAV()
        case "crickets":
            return makeCricketsFallbackWAV()
        case "writing":
            return makeWritingFallbackWAV()
        default:
            return makeFilteredNoiseWAV(seed: 0x8888_DDDD_7777_8888, alpha1: 0.16, alpha2: 0.10, swayHz: 0.12, peak: 0.22)
        }
    }

    private static func makeFilteredNoiseWAV(seed: UInt64, alpha1: Double, alpha2: Double, swayHz: Double, peak: Double) -> Data? {
        let sampleRate = 22050
        let duration = 5.0
        let frameCount = Int(Double(sampleRate) * duration)
        let fade = min(sampleRate / 4, frameCount / 4)
        let loopDuration = Double(max(1, frameCount - fade)) / Double(sampleRate)
        let effectiveSwayHz = swayHz > 0 ? max(1.0, (swayHz * loopDuration).rounded()) / loopDuration : 0
        var samples = [Double](repeating: 0, count: frameCount)
        var rng = seed
        var lp1 = 0.0
        var lp2 = 0.0

        for i in 0..<frameCount {
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            let w = (Double(rng >> 33) / Double(UInt32.max)) * 2.0 - 1.0
            lp1 += alpha1 * (w - lp1)
            lp2 += alpha2 * (lp1 - lp2)
            let env: Double
            if effectiveSwayHz > 0 {
                let t = Double(i) / Double(sampleRate)
                env = 0.62 + 0.38 * sin(2.0 * .pi * effectiveSwayHz * t)
            } else {
                env = 1.0
            }
            samples[i] = lp2 * env
        }

        crossfadeLoop(&samples, fadeFrames: fade)
        return encodePCM16WAV(samples: samples, sampleRate: sampleRate, targetPeak: peak)
    }

    private static func makeTramFallbackWAV() -> Data? {
        let sampleRate = 22050
        let duration = 4.8
        let frameCount = Int(Double(sampleRate) * duration)
        var samples = [Double](repeating: 0, count: frameCount)
        var rng: UInt64 = 0x7A30_1122_3344_5566
        var lp1 = 0.0
        var lp2 = 0.0

        for i in 0..<frameCount {
            let t = Double(i) / Double(sampleRate)
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            let w = (Double(rng >> 33) / Double(UInt32.max)) * 2.0 - 1.0
            lp1 += 0.05 * (w - lp1)
            lp2 += 0.03 * (lp1 - lp2)

            let cycle = t.truncatingRemainder(dividingBy: 1.6)
            let clack1 = exp(-pow((cycle - 0.18) * 32.0, 2))
            let clack2 = exp(-pow((cycle - 0.34) * 32.0, 2)) * 0.72
            let pulse = (clack1 + clack2) * lp1 * 0.45
            samples[i] = lp2 * 1.15 + pulse
        }

        crossfadeLoop(&samples, fadeFrames: sampleRate / 4)
        return encodePCM16WAV(samples: samples, sampleRate: sampleRate, targetPeak: 0.28)
    }

    private static func makeWindchimeFallbackWAV() -> Data? {
        let sampleRate = 22050
        let duration = 6.0
        let frameCount = Int(Double(sampleRate) * duration)
        var samples = [Double](repeating: 0, count: frameCount)
        var rng: UInt64 = 0x9182_7364_5544_3322
        var lp = 0.0
        let notes: [(start: Double, freq: Double)] = [(0.6, 523.25), (1.9, 659.25), (3.4, 783.99), (4.8, 587.33)]

        for i in 0..<frameCount {
            let t = Double(i) / Double(sampleRate)
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            let w = (Double(rng >> 33) / Double(UInt32.max)) * 2.0 - 1.0
            lp += 0.07 * (w - lp)

            var tone = 0.0
            for note in notes where t >= note.start {
                let dt = t - note.start
                tone += sin(2.0 * .pi * note.freq * dt) * exp(-dt * 2.4) * 0.18
            }
            samples[i] = lp * 0.55 + tone
        }

        crossfadeLoop(&samples, fadeFrames: sampleRate / 4)
        return encodePCM16WAV(samples: samples, sampleRate: sampleRate, targetPeak: 0.26)
    }

    private static func makeBirdsFallbackWAV() -> Data? {
        let sampleRate = 22050
        let duration = 6.0
        let frameCount = Int(Double(sampleRate) * duration)
        var samples = [Double](repeating: 0, count: frameCount)
        var rng: UInt64 = 0xB17D_5000_1234_ABCD
        var lp = 0.0
        let chirps: [(start: Double, f0: Double, f1: Double)] = [
            (0.7, 2150, 2680), (0.92, 2400, 2850), (2.6, 1980, 2420), (4.3, 2250, 2740), (4.54, 2460, 2100)
        ]

        for i in 0..<frameCount {
            let t = Double(i) / Double(sampleRate)
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            let w = (Double(rng >> 33) / Double(UInt32.max)) * 2.0 - 1.0
            lp += 0.09 * (w - lp)

            var chirp = 0.0
            for item in chirps {
                let dt = t - item.start
                if dt >= 0 && dt < 0.14 {
                    let u = dt / 0.14
                    let env = sin(.pi * u)
                    let freq = item.f0 + (item.f1 - item.f0) * u
                    chirp += sin(2.0 * .pi * freq * dt) * env * 0.14
                }
            }
            samples[i] = lp * 0.5 + chirp
        }

        crossfadeLoop(&samples, fadeFrames: sampleRate / 4)
        return encodePCM16WAV(samples: samples, sampleRate: sampleRate, targetPeak: 0.24)
    }

    private static func makeCricketsFallbackWAV() -> Data? {
        let sampleRate = 22050
        let duration = 5.0
        let frameCount = Int(Double(sampleRate) * duration)
        var samples = [Double](repeating: 0, count: frameCount)
        var rng: UInt64 = 0xC71C_8899_0011_2233
        var lp = 0.0

        for i in 0..<frameCount {
            let t = Double(i) / Double(sampleRate)
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            let w = (Double(rng >> 33) / Double(UInt32.max)) * 2.0 - 1.0
            lp += 0.045 * (w - lp)

            let cycle = t.truncatingRemainder(dividingBy: 1.25)
            let burst = cycle < 0.24 ? pow(0.5 + 0.5 * sin(2.0 * .pi * 16.0 * cycle), 2.0) : 0.0
            let pulse = sin(2.0 * .pi * 3400.0 * t) * burst * 0.07
            samples[i] = lp * 0.85 + pulse
        }

        crossfadeLoop(&samples, fadeFrames: sampleRate / 4)
        return encodePCM16WAV(samples: samples, sampleRate: sampleRate, targetPeak: 0.22)
    }

    private static func makeWritingFallbackWAV() -> Data? {
        let sampleRate = 22050
        let duration = 5.0
        let frameCount = Int(Double(sampleRate) * duration)
        var samples = [Double](repeating: 0, count: frameCount)
        var rng: UInt64 = 0x7772_6974_696E_6701
        var lp = 0.0

        for i in 0..<frameCount {
            let t = Double(i) / Double(sampleRate)
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            let w = (Double(rng >> 33) / Double(UInt32.max)) * 2.0 - 1.0
            lp += 0.14 * (w - lp)

            let strokeCycle = t.truncatingRemainder(dividingBy: 0.9)
            let stroke = strokeCycle < 0.28 ? sin(.pi * (strokeCycle / 0.28)) : 0.15
            samples[i] = lp * (0.35 + 0.65 * stroke)
        }

        crossfadeLoop(&samples, fadeFrames: sampleRate / 4)
        return encodePCM16WAV(samples: samples, sampleRate: sampleRate, targetPeak: 0.22)
    }

    private static func crossfadeLoop(_ samples: inout [Double], fadeFrames: Int) {
        let count = samples.count
        let clamped = min(fadeFrames, count / 4)
        guard clamped > 0 else { return }
        for i in 0..<clamped {
            let mix = Double(i) / Double(clamped)
            let tailIndex = count - clamped + i
            samples[i] = samples[i] * mix + samples[tailIndex] * (1.0 - mix)
        }
        samples.removeLast(clamped)
    }

    private static func encodePCM16WAV(samples: [Double], sampleRate: Int, targetPeak: Double) -> Data {
        let maxAbs = max(samples.map { abs($0) }.max() ?? 1.0, 0.0001)
        let scale = targetPeak / maxAbs
        let dataSize = UInt32(samples.count * 2)

        var data = Data(capacity: 44 + Int(dataSize))
        func appendLE<T: FixedWidthInteger>(_ value: T) {
            var v = value.littleEndian
            withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
        }

        data.append(contentsOf: "RIFF".utf8)
        appendLE(UInt32(36 + dataSize))
        data.append(contentsOf: "WAVE".utf8)
        data.append(contentsOf: "fmt ".utf8)
        appendLE(UInt32(16))
        appendLE(UInt16(1))                    // PCM
        appendLE(UInt16(1))                    // Mono
        appendLE(UInt32(sampleRate))
        appendLE(UInt32(sampleRate * 2))       // ByteRate
        appendLE(UInt16(2))                    // BlockAlign
        appendLE(UInt16(16))                   // BitsPerSample
        data.append(contentsOf: "data".utf8)
        appendLE(dataSize)

        for s in samples {
            let clamped = max(-1.0, min(1.0, s * scale))
            appendLE(Int16(clamped * Double(Int16.max)))
        }
        return data
    }
}

struct DailyRecommendation {
    let track: SoundTrack
    let reason: String
}

extension CalmPlayer {
    var dailyRecommendation: DailyRecommendation {
        dailyRecommendation(for: Date())
    }

    func dailyRecommendation(for date: Date) -> DailyRecommendation {
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: date)
        let preferredCategory: String
        switch hour {
        case 5..<11, 14..<18: preferredCategory = "02 专注"
        case 11..<14, 18..<22: preferredCategory = "03 深度放松"
        default: preferredCategory = "01 睡眠"
        }

        let timeCandidates = SoundTrack.all.filter { $0.category == preferredCategory }
        let candidates = timeCandidates.isEmpty ? SoundTrack.all : timeCandidates
        guard !candidates.isEmpty else {
            return DailyRecommendation(track: currentTrack, reason: "按当前时段为你挑选")
        }

        let recentRecords = listeningHistory.filter { record in
            let days = calendar.dateComponents([.day], from: record.date, to: date).day ?? -1
            return (0...30).contains(days)
        }
        let playCounts = recentRecords.reduce(into: [String: Int]()) { result, record in
            result[record.trackID, default: 0] += 1
        }
        let lastHeard = recentRecords.reduce(into: [String: Date]()) { result, record in
            result[record.trackID] = max(result[record.trackID] ?? .distantPast, record.date)
        }
        let heardToday = Set(recentRecords.filter {
            calendar.isDate($0.date, inSameDayAs: date)
        }.map(\.trackID))
        let freshCandidates = candidates.filter { !heardToday.contains($0.id) }
        let eligibleCandidates = freshCandidates.isEmpty ? candidates : freshCandidates

        func score(for track: SoundTrack) -> Int {
            var value = min(playCounts[track.id] ?? 0, 12) * 24
            if favoriteIDs.contains(track.id) { value += 500 }
            if playCounts[track.id] == nil { value += 80 }
            if let lastDate = lastHeard[track.id],
               let days = calendar.dateComponents([.day], from: lastDate, to: date).day,
               days < 4 {
                value -= max(4 - days, 0) * 30
            }
            return value + dailyTiebreak(trackID: track.id, on: date, calendar: calendar)
        }

        let selected = eligibleCandidates.sorted { lhs, rhs in
            let leftScore = score(for: lhs)
            let rightScore = score(for: rhs)
            return leftScore == rightScore ? lhs.id < rhs.id : leftScore > rightScore
        }.first ?? currentTrack

        let reason: String
        if favoriteIDs.contains(selected.id) {
            reason = "根据你的收藏与当前时段"
        } else if !recentRecords.isEmpty || !favoriteIDs.isEmpty {
            reason = "根据近期聆听与当前时段"
        } else {
            reason = "按当前时段每日换新"
        }
        return DailyRecommendation(track: selected, reason: reason)
    }

    private func dailyTiebreak(trackID: String, on date: Date, calendar: Calendar) -> Int {
        let day = calendar.dateComponents([.year, .month, .day], from: date)
        let key = "\(day.year ?? 0)-\(day.month ?? 0)-\(day.day ?? 0):\(trackID)"
        var hash: UInt64 = 14695981039346656037
        for byte in key.utf8 {
            hash = (hash ^ UInt64(byte)) &* 1099511628211
        }
        return Int(hash % 23)
    }
}
