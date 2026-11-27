import AVFoundation
import MediaPlayer
import SwiftUI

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

struct RoomRecipe: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var sceneRawValue: String
    var main: Double
    var rain: Double
    var hearth: Double
    var purr: Double

    var scene: BossScene {
        BossScene(rawValue: sceneRawValue) ?? .rain
    }

    static let defaults: [RoomRecipe] = [
        RoomRecipe(id: "recipe-rain", name: "雨夜写字", sceneRawValue: BossScene.rain.rawValue, main: 0.76, rain: 0.54, hearth: 0.42, purr: 0.36),
        RoomRecipe(id: "recipe-sea", name: "清晨放空", sceneRawValue: BossScene.sea.rawValue, main: 0.72, rain: 0.00, hearth: 0.14, purr: 0.25),
        RoomRecipe(id: "recipe-snow", name: "睡前呼噜", sceneRawValue: BossScene.snow.rawValue, main: 0.58, rain: 0.30, hearth: 0.50, purr: 0.78)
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

    // 氛围叠音台音量（0 表示关闭，0...1）
    @Published var rainLayerVolume: Double = 0
    @Published var hearthLayerVolume: Double = 0
    @Published var purrLayerVolume: Double = 0

    // 房间配方列表与当前生效配方名称
    @Published private(set) var recipes: [RoomRecipe] = RoomRecipe.defaults
    @Published var activeRecipeName: String = "自定义"

    /// 全屏共听页单次会话内的助眠调光手动覆盖值（0...1，nil 表示使用昼夜默认初值）
    @Published var sessionBrightnessOverride: Double? = nil

    private var audio: (any MainTrackPlayback)?
    private var rainAudio: AVAudioPlayer?
    private var hearthAudio: AVAudioPlayer?
    private var purrAudio: AVAudioPlayer?
    private var inLobby = true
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
    private var isPreparingRain = false
    private var isPreparingHearth = false
    private var isPreparingPurr = false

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
    private var hasConfiguredAudioSession = false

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
        rainLayerVolume > 0.01 || hearthLayerVolume > 0.01 || purrLayerVolume > 0.01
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

    /// 监听系统音频中断（来电、Siri、锁屏挂起）
    private func observeAudioInterruptions() {
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let info = notification.userInfo,
                  let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch type {
                case .began:
                    if self.isPlaying {
                        if let stopAt {
                            remainingStopInterval = max(stopAt.timeIntervalSinceNow, 0)
                        }
                        audio?.pause()
                        pauseAmbientLayers()
                        ticker?.invalidate()
                        ticker = nil
                        stopAt = nil
                        isPlaying = false
                        finishListeningSegment()
                    }
                case .ended:
                    if self.hasConfiguredAudioSession {
                        try? AVAudioSession.sharedInstance().setActive(true)
                    }
                default:
                    break
                }
            }
        }
    }

    func selectTrack(_ track: SoundTrack, in queue: [SoundTrack]? = nil, autoPlay: Bool? = nil,
                     scene: BossScene? = nil, source: PlaybackSource? = nil) {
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
            if resolvedScene != activeScene {
                activeScene = resolvedScene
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
        let shouldAutoPlay = autoPlay ?? (isPlaying || pendingAutoPlay)
        let preservedStopAt = stopAt
        let preservedRemaining = stopAt.map { max($0.timeIntervalSinceNow, 0) } ?? remainingStopInterval

        finishListeningSegment()
        audio?.stop()
        audio = nil
        ticker?.invalidate()
        ticker = nil
        isPlaying = false
        clock.elapsed = 0
        stopAt = nil
        remainingStopInterval = preservedRemaining
        currentTrack = track
        activeScene = resolvedScene
        if !shouldAutoPlay {
            pauseAmbientLayers()
        }
        updateNowPlaying()
        loadAudioAsync(for: track, autoPlay: shouldAutoPlay, preservedStopAt: preservedStopAt)
    }

    func selectScene(_ scene: BossScene, autoPlay: Bool? = true) {
        activeRecipeName = "自定义"
        let sceneTracks = scene.tracks
        let targetTrack = sceneTracks.first ?? SoundTrack.all.first(where: { $0.category == scene.categoryID }) ?? currentTrack
        selectTrack(targetTrack, in: sceneTracks.isEmpty ? nil : sceneTracks, autoPlay: autoPlay,
                    scene: scene, source: .album(scene.categoryID))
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
        streamedTracks[id] ?? Self.localTracksByID[id] ?? .deepRelaxation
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
                activeSource = .album(currentTrack.category)
                playbackQueue = SoundTrack.all.filter { $0.category == currentTrack.category }
                if !hasManualPlaybackMode {
                    playbackMode = Self.defaultPlaybackMode(for: activeSource)
                }
            } else {
                playbackQueue = updated.contains(currentTrack) ? updated : ([currentTrack] + updated)
            }
        }
    }

    func setDuration(_ minutes: Int) {
        selectedMinutes = minutes
        remainingStopInterval = nil
        fadeMultiplier = 1.0
        applyVolumes()
        if isPlaying {
            stopAt = minutes > 0 ? Date().addingTimeInterval(TimeInterval(minutes * 60)) : nil
        } else {
            stopAt = nil
        }
        periodicSyncHook?()
    }

    /// 主动结束本次聆听：停止主音频与叠音台并重置定时倒计时
    func endSession() {
        hasListeningSession = false
        sessionBrightnessOverride = nil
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

    func playPause() {
        if audio == nil && isLoadingTrack {
            pendingAutoPlay.toggle()
            if !pendingAutoPlay {
                pauseAmbientLayers()
            }
            return
        }
        guard let audio else {
            loadAudioAsync(for: currentTrack, autoPlay: true, preservedStopAt: nil)
            return
        }
        if isPlaying {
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
        } else {
            startLoadedAudio(preservedStopAt: nil)
        }
    }

    private func startLoadedAudio(preservedStopAt: Date?) {
        guard let audio else { return }
        if audio.currentTime >= audio.duration { audio.currentTime = 0 }
        fadeMultiplier = 1.0
        activateAudioSessionIfNeeded()
        applyVolumes()
        guard audio.play() else {
            playbackIssue = "系统未能开始播放「\(currentTrack.title)」，请稍后重试。"
            return
        }
        if selectedMinutes > 0 {
            if let preservedStopAt, preservedStopAt.timeIntervalSinceNow > 0 {
                stopAt = preservedStopAt
            } else {
                let seconds = remainingStopInterval ?? TimeInterval(selectedMinutes * 60)
                stopAt = Date().addingTimeInterval(seconds > 0 ? seconds : TimeInterval(selectedMinutes * 60))
            }
        } else {
            stopAt = nil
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

    // MARK: - 氛围叠音台（窗外细雨 + 壁炉暖灯 + 橘子呼噜声 + 房间配方）

    func setLobbyPlayback(_ active: Bool) {
        guard active != inLobby else { return }
        inLobby = active
        syncAmbientLayers()
    }

    func setRainLayerVolume(_ value: Double) {
        rainLayerVolume = min(max(value, 0), 1)
        syncAmbientLayers()
    }

    func setHearthLayerVolume(_ value: Double) {
        hearthLayerVolume = min(max(value, 0), 1)
        syncAmbientLayers()
    }

    func setPurrLayerVolume(_ value: Double) {
        purrLayerVolume = min(max(value, 0), 1)
        syncAmbientLayers()
    }

    func toggleRainLayer() {
        setRainLayerVolume(rainLayerVolume > 0.01 ? 0 : 0.38)
    }

    func togglePurrLayer() {
        setPurrLayerVolume(purrLayerVolume > 0.01 ? 0 : 0.48)
    }

    func applyRecipe(_ recipe: RoomRecipe) {
        activeRecipeName = recipe.name
        setVolume(recipe.main)
        setRainLayerVolume(recipe.rain)
        setHearthLayerVolume(recipe.hearth)
        setPurrLayerVolume(recipe.purr)
        if recipe.scene != activeScene {
            selectScene(recipe.scene, autoPlay: true)
            activeRecipeName = recipe.name
        } else if !isPlaying {
            playPause()
        }
    }

    func saveCurrentRecipe(name: String? = nil) {
        let index = recipes.count + 1
        let recipeName = name ?? "我的窗景配方 \(index)"
        let entry = RoomRecipe(
            id: UUID().uuidString,
            name: recipeName,
            sceneRawValue: activeScene.rawValue,
            main: volume,
            rain: rainLayerVolume,
            hearth: hearthLayerVolume,
            purr: purrLayerVolume
        )
        recipes.append(entry)
        activeRecipeName = recipeName
        saveRecipes()
    }

    private func applyVolumes() {
        let fade = Float(fadeMultiplier)
        audio?.volume = Float(volume) * fade
        rainAudio?.volume = Float(rainLayerVolume * 0.24) * fade
        hearthAudio?.volume = Float(hearthLayerVolume * 0.55) * fade
        purrAudio?.volume = Float(purrLayerVolume * 0.85) * fade
    }

    private func syncAmbientLayers() {
        guard !inLobby else {
            pauseAmbientLayers()
            return
        }
        // 1. 窗外细雨轨
        if rainLayerVolume > 0.01 {
            prepareRainAudioIfNeeded()
            applyVolumes()
            if isPlaying, let rain = rainAudio, !rain.isPlaying {
                activateAudioSessionIfNeeded()
                rain.play()
            }
        } else {
            rainAudio?.pause()
        }

        // 2. 壁炉暖灯底噪轨
        if hearthLayerVolume > 0.01 {
            prepareHearthAudioIfNeeded()
            applyVolumes()
            if isPlaying, let hearth = hearthAudio, !hearth.isPlaying {
                activateAudioSessionIfNeeded()
                hearth.play()
            }
        } else {
            hearthAudio?.pause()
        }

        // 3. 橘子呼噜轨
        if purrLayerVolume > 0.01 {
            preparePurrAudioIfNeeded()
            applyVolumes()
            if isPlaying, let purr = purrAudio, !purr.isPlaying {
                activateAudioSessionIfNeeded()
                purr.play()
            }
        } else {
            purrAudio?.pause()
        }
    }

    private func pauseAmbientLayers() {
        rainAudio?.pause()
        hearthAudio?.pause()
        purrAudio?.pause()
    }

    private func prepareHearthAudioIfNeeded() {
        guard hearthAudio == nil, !isPreparingHearth else { return }
        isPreparingHearth = true
        Task.detached(priority: .utility) { [weak self] in
            var built: AVAudioPlayer?
            if let data = AmbientSoundSynthesizer.makeWarmHearthWAV(),
               let player = try? AVAudioPlayer(data: data) {
                player.numberOfLoops = -1
                player.prepareToPlay()
                built = player
            }
            let readyPlayer = built
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isPreparingHearth = false
                guard let readyPlayer else { return }
                self.hearthAudio = readyPlayer
                self.applyVolumes()
                if !self.inLobby && self.isPlaying && self.hearthLayerVolume > 0.01 && !readyPlayer.isPlaying {
                    self.activateAudioSessionIfNeeded()
                    readyPlayer.play()
                }
            }
        }
    }

    private func prepareRainAudioIfNeeded() {
        guard rainAudio == nil, !isPreparingRain else { return }
        isPreparingRain = true
        let url = QuietRainAsset.url

        Task.detached(priority: .utility) { [weak self] in
            var built: AVAudioPlayer?
            if let url, let player = try? AVAudioPlayer(contentsOf: url) {
                player.numberOfLoops = -1
                player.prepareToPlay()
                built = player
            }
            let readyPlayer = built
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isPreparingRain = false
                guard let readyPlayer else { return }
                self.rainAudio = readyPlayer
                self.applyVolumes()
                if !self.inLobby && self.isPlaying && self.rainLayerVolume > 0.01 && !readyPlayer.isPlaying {
                    self.activateAudioSessionIfNeeded()
                    readyPlayer.play()
                }
            }
        }
    }

    private func preparePurrAudioIfNeeded() {
        guard purrAudio == nil, !isPreparingPurr else { return }
        isPreparingPurr = true
        let purrURL = ["m4a", "mp3", "wav"].compactMap {
            Bundle.main.url(forResource: "purr", withExtension: $0)
        }.first

        Task.detached(priority: .utility) { [weak self] in
            var built: AVAudioPlayer?
            if let purrURL, let player = try? AVAudioPlayer(contentsOf: purrURL) {
                player.numberOfLoops = -1
                player.prepareToPlay()
                built = player
            } else if let data = AmbientSoundSynthesizer.makeCatPurrWAV(),
                      let player = try? AVAudioPlayer(data: data) {
                player.numberOfLoops = -1
                player.prepareToPlay()
                built = player
            }
            let readyPlayer = built
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isPreparingPurr = false
                guard let readyPlayer else { return }
                self.purrAudio = readyPlayer
                self.applyVolumes()
                if !self.inLobby && self.isPlaying && self.purrLayerVolume > 0.01 && !readyPlayer.isPlaying {
                    self.activateAudioSessionIfNeeded()
                    readyPlayer.play()
                }
            }
        }
    }

    func seek(to seconds: Double) {
        clock.elapsed = seconds
        if let audio, audio.duration > 0 {
            audio.currentTime = min(max(seconds, 0), audio.duration)
        }
        updateNowPlaying()
    }

    func saveCheckIn(kind: CheckInKind, answers: [Int]) -> CheckInRecord {
        let record = CheckInRecord(kind: kind, answers: answers)
        checkInRecords.insert(record, at: 0)
        saveCheckIns()
        return record
    }

    var favoriteTracks: [SoundTrack] {
        let bundled = SoundTrack.all.filter { favoriteIDs.contains($0.id) }.map { streamedTracks[$0.id] ?? $0 }
        let bundledIDs = Set(bundled.map(\.id))
        let remoteOnly = streamedTracks.values.filter { favoriteIDs.contains($0.id) && !bundledIDs.contains($0.id) }
        return bundled + remoteOnly.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    func clearFavorites() {
        favoriteIDs.removeAll()
        UserDefaults.standard.removeObject(forKey: favoritesKey)
    }

    func clearListeningData() {
        finishListeningSegment()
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
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: cursor), days.contains(yesterday) else {
                return 0
            }
            cursor = yesterday
        }
        var count = 0
        while days.contains(cursor) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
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
                guard let self, !self.isPlaying else { return }
                self.playPause()
            }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isPlaying else { return }
                self.playPause()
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
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPMediaItemPropertyPlaybackDuration: trackDuration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
        ]
        if let systemArtwork {
            info[MPMediaItemPropertyArtwork] = systemArtwork
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func activateAudioSessionIfNeeded() {
        let session = AVAudioSession.sharedInstance()
        if !hasConfiguredAudioSession {
            hasConfiguredAudioSession = true
            try? session.setCategory(.playback, mode: .default, options: [.allowAirPlay, .allowBluetoothA2DP])
        }
        try? session.setActive(true)
    }

    func dismissPlaybackIssue() {
        playbackIssue = nil
    }

    func waitForTrackLoad() async {
        await loadTask?.value
    }

    private func loadAudioAsync(for track: SoundTrack, autoPlay: Bool, preservedStopAt: Date?) {
        loadTask?.cancel()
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
                    guard let self, gen == loadGeneration else { return }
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
                await MainActor.run { [weak self] in
                    guard let self, gen == self.loadGeneration else { return }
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
        if isPlaying { endSession() }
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
                endSession()
                return
            }
            // 倒计时最后 30 秒平滑淡出（主曲目 + 雨声 + 呼噜声同步渐弱）
            if isFadeOutEnabled && remaining <= 30.0 {
                let linear = max(0, min(1, remaining / 30.0))
                fadeMultiplier = pow(linear, 1.45)
                applyVolumes()
            } else if fadeMultiplier < 1.0 {
                fadeMultiplier = 1.0
                applyVolumes()
            }
        }

        if let audio {
            clock.elapsed = audio.currentTime
            updateActiveListeningRecord(forcePublish: false)
        }
    }

    private func beginListeningSegment() {
        let now = Date()
        if activeRecordID == nil {
            let record = ListeningRecord(trackID: currentTrack.id, date: now)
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
            recipes = saved
            activeRecipeName = saved[0].name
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
            audio.play()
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

        // 末尾 40ms 交叉淡化消除噪声滤波微小接缝
        let fadeFrames = min(sampleRate / 25, frameCount / 10)
        for i in 0..<fadeFrames {
            let mix = Double(i) / Double(fadeFrames)
            let tailIndex = frameCount - fadeFrames + i
            samples[i] = samples[i] * mix + samples[tailIndex] * (1.0 - mix)
        }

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

        let fadeFrames = sampleRate / 4
        for i in 0..<fadeFrames {
            let mix = Double(i) / Double(fadeFrames)
            let tailIndex = frameCount - fadeFrames + i
            samples[i] = samples[i] * mix + samples[tailIndex] * (1.0 - mix)
        }

        return encodePCM16WAV(samples: samples, sampleRate: sampleRate, targetPeak: 0.32)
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
