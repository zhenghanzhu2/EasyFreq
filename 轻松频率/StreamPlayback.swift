import AVFoundation

/// The main track can be bundled or streamed. Ambient layers keep their own AVAudioPlayers.
protocol MainTrackPlayback: AnyObject {
    var duration: TimeInterval { get }
    var currentTime: TimeInterval { get set }
    var volume: Float { get set }
    @discardableResult func play() -> Bool
    func pause()
    func stop()
}

extension AVAudioPlayer: MainTrackPlayback {}

final class StreamPlayback: MainTrackPlayback {
    let duration: TimeInterval
    private let player: AVPlayer
    private var events: [NSObjectProtocol] = []
    private var statusObservation: NSKeyValueObservation?
    private var transportObservation: NSKeyValueObservation?

    init(asset: AVURLAsset, duration: TimeInterval,
         ended: @escaping @Sendable () -> Void, failed: @escaping @Sendable () -> Void,
         transportChanged: @escaping @Sendable () -> Void) {
        self.duration = duration
        let item = AVPlayerItem(asset: asset)
        player = AVPlayer(playerItem: item)
        let center = NotificationCenter.default
        events.append(center.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { _ in ended() })
        events.append(center.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main) { _ in failed() })
        statusObservation = item.observe(\.status, options: [.initial, .new]) { item, _ in
            if item.status == .failed { failed() }
        }
        transportObservation = player.observe(\.timeControlStatus, options: [.new]) { _, _ in transportChanged() }
    }

    deinit {
        events.forEach(NotificationCenter.default.removeObserver)
    }

    var isAdvancing: Bool { player.timeControlStatus == .playing }
    var currentTime: TimeInterval {
        get { player.currentTime().seconds.isFinite ? player.currentTime().seconds : 0 }
        set {
            player.seek(
                to: CMTime(seconds: newValue, preferredTimescale: 600),
                toleranceBefore: .zero,
                toleranceAfter: .zero
            )
        }
    }
    var volume: Float {
        get { player.volume }
        set { player.volume = newValue }
    }
    func play() -> Bool {
        guard player.currentItem?.status != .failed else { return false }
        player.play()
        return true
    }
    func pause() { player.pause() }
    func stop() { player.pause() }
}
