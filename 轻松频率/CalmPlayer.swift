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
        case .repeatAll: "列表循环"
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
    var next: PlaybackMode {
        switch self {
        case .repeatOne: .repeatAll
        case .repeatAll: .sequential
        case .sequential: .shuffle
        case .shuffle: .repeatOne
        }
    }
}

@MainActor
final class CalmPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var isPlaying = false
    @Published private var favoriteIDs: Set<String> = []
    @Published var elapsed: TimeInterval = 0
    @Published var selectedMinutes = 8
    @Published var volume: Double = 0.72
    @Published var playbackMode: PlaybackMode = .repeatOne
    @Published private(set) var currentTrack = SoundTrack.deepRelaxation
    @Published private(set) var playbackQueue: [SoundTrack] = SoundTrack.all.filter {
        $0.category == SoundTrack.deepRelaxation.category
    }
    @Published private(set) var playbackIssue: String?
    @Published private(set) var listeningHistory: [ListeningRecord] = []
    @Published private(set) var checkInRecords: [CheckInRecord] = []

    private var audio: AVAudioPlayer?
    private var ticker: Timer?
    private var stopAt: Date?
    private var remainingStopInterval: TimeInterval?
    private var activeRecordID: UUID?
    private var lastPlayStartedAt: Date?
    private var lastHistorySave = Date.distantPast

    /// 养成系统挂钩：播放 tick 时回调（听歌产出用，绕过 SwiftUI 事件依赖）
    var petEarningsHook: (() -> Void)?

    private let favoritesKey = "quietflow.favorites.v1"
    private let historyKey = "quietflow.listening-history.v1"
    private let checkInsKey = "quietflow.check-ins.v1"

    var canSkipTrack: Bool { playbackQueue.count > 1 }

    override init() {
        super.init()
        restoreLocalData()
        configureAudioSession()
        observeAudioInterruptions()
        setupRemoteCommands()
        loadAudio(for: currentTrack)
        updateNowPlaying()
    }

    /// 真机常见场景：锁屏/来电/Siri 后系统会挂起音频会话，直接 play() 会无声。
    /// 监听中断：开始时自动暂停并保留剩余时间，结束后恢复会话。
    private func observeAudioInterruptions() {
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self,
                  let info = notification.userInfo,
                  let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            switch type {
            case .began:
                if self.isPlaying {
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
            case .ended:
                try? AVAudioSession.sharedInstance().setActive(true)
            default:
                break
            }
        }
    }

    func selectTrack(_ track: SoundTrack, in queue: [SoundTrack]? = nil) {
        // Every entry point stays inside the selected track's category.
        let candidates = queue ?? SoundTrack.all
        var newQueue = candidates.filter { $0.category == track.category }
        if newQueue.isEmpty { newQueue = [track] }
        if !newQueue.contains(track) { newQueue.append(track) }
        playbackQueue = newQueue
        guard currentTrack.id != track.id else { return }

        let wasPlaying = isPlaying
        finishListeningSegment()
        audio?.stop()
        ticker?.invalidate()
        ticker = nil
        isPlaying = false
        elapsed = 0
        stopAt = nil
        remainingStopInterval = nil
        currentTrack = track
        loadAudio(for: track)
        updateNowPlaying()
        if wasPlaying, audio != nil { playPause() }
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
            // 随机切一首（避免重复当前这首）
            var candidates = playbackQueue.indices.filter { $0 != index }
            if let pick = candidates.randomElement() {
                selectTrack(playbackQueue[pick], in: playbackQueue)
            }
            return
        }
        let nextIndex = (index + offset + playbackQueue.count) % playbackQueue.count
        selectTrack(playbackQueue[nextIndex], in: playbackQueue)
    }

    func track(for id: String) -> SoundTrack {
        SoundTrack.all.first { $0.id == id } ?? .deepRelaxation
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
    }

    func setDuration(_ minutes: Int) {
        selectedMinutes = minutes
        remainingStopInterval = nil
        if isPlaying {
            stopAt = minutes > 0 ? Date().addingTimeInterval(TimeInterval(minutes * 60)) : nil
        }
    }

    func setPlaybackMode(_ mode: PlaybackMode) {
        playbackMode = mode
        audio?.numberOfLoops = mode == .repeatOne ? -1 : 0
    }

    func cyclePlaybackMode() {
        setPlaybackMode(playbackMode.next)
    }

    func playPause() {
        guard let audio else {
            if playbackIssue == nil { playbackIssue = "音频尚未准备好，请重新选择这首声音。" }
            return
        }
        if isPlaying {
            if let stopAt {
                remainingStopInterval = max(stopAt.timeIntervalSinceNow, 0)
            }
            audio.pause()
            ticker?.invalidate()
            ticker = nil
            stopAt = nil
            isPlaying = false
            finishListeningSegment()
        } else {
            if audio.currentTime >= audio.duration { audio.currentTime = 0 }
            audio.volume = Float(volume)
            // 真机：锁屏/中断后会话可能已失效，播放前重新激活，否则 play() 无声
            try? AVAudioSession.sharedInstance().setActive(true)
            guard audio.play() else {
                playbackIssue = "系统未能开始播放「\(currentTrack.title)」，请稍后重试。"
                return
            }
            if selectedMinutes > 0 {
                let seconds = remainingStopInterval ?? TimeInterval(selectedMinutes * 60)
                stopAt = Date().addingTimeInterval(seconds > 0 ? seconds : TimeInterval(selectedMinutes * 60))
            } else {
                stopAt = nil
            }
            remainingStopInterval = nil
            isPlaying = true
            beginListeningSegment()
            ticker?.invalidate()
            ticker = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            }
        }
        updateNowPlaying()
    }

    func setVolume(_ value: Double) {
        volume = value
        audio?.volume = Float(value)
    }

    func seek(to seconds: Double) {
        elapsed = seconds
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
        SoundTrack.all.filter { favoriteIDs.contains($0.id) }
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
    /// 距离自动停止的剩余秒数（只按真实时间倒计时，与歌曲进度/拖动进度条无关）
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

    /// 远程控制：锁屏、控制中心、灵动岛的播放/暂停/切歌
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

    /// 按板块选封面图（日夜模式通用，系统控件自动适配）
    private var nowPlayingArtwork: MPMediaItemArtwork? {
        let name: String
        switch currentTrack.category {
        case "01 睡眠": name = "art-sleep"
        case "02 专注": name = "art-focus"
        case "04 雨声": name = "art-rain"
        default: name = "art-cat"
        }
        guard let image = UIImage(named: name) else { return nil }
        return MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }

    /// 同步「正在播放」信息到系统（锁屏 / 灵动岛 / 控制中心）
    func updateNowPlaying() {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: currentTrack.title,
            MPMediaItemPropertyArtist: currentTrack.subtitle,
            MPMediaItemPropertyAlbumTitle: "轻松频率",
            MPNowPlayingInfoPropertyMediaType: NSNumber(value: MPNowPlayingInfoMediaType.audio.rawValue),
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPMediaItemPropertyPlaybackDuration: trackDuration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,        ]
        if let artwork = nowPlayingArtwork {
            info[MPMediaItemPropertyArtwork] = artwork
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func configureAudioSession() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.allowAirPlay, .allowBluetoothA2DP])
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    func dismissPlaybackIssue() {
        playbackIssue = nil
    }

    private func loadAudio(for track: SoundTrack) {
        audio = nil
        playbackIssue = nil
        guard let url = track.audioURL else {
            playbackIssue = "找不到「\(track.title)」的音频文件。请确认文件在 Audio／\(track.category) 文件夹中，并重新构建应用。"
            return
        }
        do {
            let candidate = try AVAudioPlayer(contentsOf: url)
            candidate.delegate = self
            candidate.numberOfLoops = playbackMode == .repeatOne ? -1 : 0
            candidate.volume = Float(volume)
            guard candidate.prepareToPlay() else {
                throw NSError(domain: "CalmPlayer", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "音频解码失败"
                ])
            }
            audio = candidate
        } catch {
            playbackIssue = "「\(track.title)」的编码无法由系统直接播放（\(url.pathExtension.uppercased())）。请转换为 M4A、MP3、WAV 或 FLAC；原始文件不会被改动。"
        }
    }

    private func tick() {
        if let stopAt, Date() >= stopAt {
            audio?.pause()
            audio?.currentTime = 0
            ticker?.invalidate()
            ticker = nil
            self.stopAt = nil
            remainingStopInterval = nil
            isPlaying = false
            elapsed = 0
            finishListeningSegment()
        } else if let audio {
            elapsed = audio.currentTime
            updateActiveListeningRecord()
            petEarningsHook?()
            updateNowPlaying()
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
    }

    private func updateActiveListeningRecord() {
        let now = Date()
        guard let startedAt = lastPlayStartedAt, let activeRecordID,
              let index = listeningHistory.firstIndex(where: { $0.id == activeRecordID }) else { return }
        listeningHistory[index].seconds += max(now.timeIntervalSince(startedAt), 0)
        lastPlayStartedAt = now
        if now.timeIntervalSince(lastHistorySave) >= 5 {
            saveHistory()
        }
    }

    private func finishListeningSegment() {
        updateActiveListeningRecord()
        activeRecordID = nil
        lastPlayStartedAt = nil
        saveHistory()
    }

    private func restoreLocalData() {
        if let savedFavorites = UserDefaults.standard.stringArray(forKey: favoritesKey) {
            favoriteIDs = Set(savedFavorites)
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let data = UserDefaults.standard.data(forKey: historyKey),
           let records = try? decoder.decode([ListeningRecord].self, from: data) {
            listeningHistory = records
        }
        if let data = UserDefaults.standard.data(forKey: checkInsKey),
           let records = try? decoder.decode([CheckInRecord].self, from: data) {
            checkInRecords = records
        }
    }

    private func saveHistory() {
        if listeningHistory.count > 200 {
            listeningHistory = Array(listeningHistory.prefix(200))
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(listeningHistory) {
            UserDefaults.standard.set(data, forKey: historyKey)
            lastHistorySave = Date()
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
            guard self.playbackMode != .repeatOne else { return }
            if self.playbackMode == .shuffle && self.canSkipTrack {
                self.nextTrack()
                return
            }
            let currentIndex = self.playbackQueue.firstIndex(of: self.currentTrack)
            let hasNext = currentIndex.map { $0 < self.playbackQueue.count - 1 } ?? false
            let shouldAdvance = self.canSkipTrack && currentIndex != nil &&
                (self.playbackMode == .repeatAll || hasNext)
            if shouldAdvance {
                self.nextTrack()
                return
            }
            self.ticker?.invalidate()
            self.ticker = nil
            self.stopAt = nil
            self.remainingStopInterval = nil
            self.isPlaying = false
            self.elapsed = player.duration
            self.finishListeningSegment()
        }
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
