import SwiftUI
import AVFoundation
import UIKit

/// 固定机位、真实毛发的局部透明影片；布局和猫的落地点由父视图决定。
/// 资源必须来自同一只猫的连续渲染，播放器不制造位移、缩放或假肢体动画。
struct PhotorealCatView: UIViewRepresentable {
    let isActive: Bool
    var animationName: String = "kitten_idle"
    var loops: Bool = true
    var onPlaybackEnd: () -> Void = {}
    var onPlaybackTime: ((Double) -> Void)? = nil
    var onCatTap: () -> Void = {}
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeUIView(context: Context) -> PhotorealCatPlayerView {
        let view = PhotorealCatPlayerView()
        view.configure(isActive: isActive, reduceMotion: reduceMotion, animationName: animationName, loops: loops, onPlaybackEnd: onPlaybackEnd, onPlaybackTime: onPlaybackTime, onCatTap: onCatTap)
        return view
    }

    func updateUIView(_ view: PhotorealCatPlayerView, context: Context) {
        view.configure(isActive: isActive, reduceMotion: reduceMotion, animationName: animationName, loops: loops, onPlaybackEnd: onPlaybackEnd, onPlaybackTime: onPlaybackTime, onCatTap: onCatTap)
    }

    static func dismantleUIView(_ view: PhotorealCatPlayerView, coordinator: ()) {
        view.tearDown()
    }
}

@MainActor
final class PhotorealCatPlayerView: UIView {
    private let videoLayer = AVPlayerLayer()
    private let posterView = UIImageView()
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var loadTask: Task<Void, Never>?
    private var observations: [NSKeyValueObservation] = []
    private var notifications: [NSObjectProtocol] = []
    private var movieObservations: [NSKeyValueObservation] = []
    private var movieEndObserver: NSObjectProtocol?
    private var timeObserver: Any?
    private var movieGeneration = UUID()
    private var awaitingLoopRestart = false
    private var animationName = "kitten_idle"
    private var loops = true
    private var onPlaybackEnd: () -> Void = {}
    private var onPlaybackTime: ((Double) -> Void)?
    private var requestedActive = false
    private var reduceMotion = false
    private var applicationActive = UIApplication.shared.applicationState == .active
    private var failed = false
    private var disposed = false
    private var lastPlaybackState: String?
    private var onCatTap: () -> Void = {}

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        layer.isOpaque = false
        videoLayer.isOpaque = false
        videoLayer.backgroundColor = UIColor.clear.cgColor
        videoLayer.videoGravity = .resizeAspect
        layer.addSublayer(videoLayer)
        posterView.contentMode = .scaleAspectFit
        posterView.backgroundColor = .clear
        posterView.isUserInteractionEnabled = false
        if let url = Self.resource(named: "kitten_poster", extension: "png") {
            posterView.image = UIImage(contentsOfFile: url.path)
        }
        addSubview(posterView)
        accessibilityLabel = "小猫"
        accessibilityHint = "轻点两下抚摸小猫"
        accessibilityTraits = .button
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))

        let center = NotificationCenter.default
        for name in [UIApplication.didBecomeActiveNotification, UIApplication.willResignActiveNotification,
                     Notification.Name.NSProcessInfoPowerStateDidChange] {
            notifications.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let name = note.name
                Task { @MainActor [weak self] in
                    guard let self, !self.disposed else { return }
                    if name == UIApplication.didBecomeActiveNotification { self.applicationActive = true }
                    if name == UIApplication.willResignActiveNotification { self.applicationActive = false }
                    self.applyPlaybackPolicy()
                }
            })
        }
        observations.append(videoLayer.observe(\.isReadyForDisplay, options: [.new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in self?.applyPlaybackPolicy() }
        })
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static func resource(named name: String, extension ext: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Photoreal")
            ?? Bundle.main.url(forResource: name, withExtension: ext)
    }

    func configure(isActive: Bool, reduceMotion: Bool, animationName: String, loops: Bool,
                   onPlaybackEnd: @escaping () -> Void, onPlaybackTime: ((Double) -> Void)?,
                   onCatTap: @escaping () -> Void) {
        if self.animationName != animationName || self.loops != loops {
            resetMovie()
            self.animationName = animationName
            self.loops = loops
            failed = false
            if let url = Self.resource(named: animationName + "_poster", extension: "png") {
                posterView.image = UIImage(contentsOfFile: url.path)
            }
        }
        self.onPlaybackEnd = onPlaybackEnd
        self.onPlaybackTime = onPlaybackTime
        requestedActive = isActive
        self.reduceMotion = reduceMotion
        self.onCatTap = onCatTap
        applyPlaybackPolicy()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Core Animation 的默认插值不应让猫在 SwiftUI 布局变化时滑动。
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        videoLayer.frame = bounds
        posterView.frame = bounds
        CATransaction.commit()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        applyPlaybackPolicy()
    }

    private func loadMovieIfNeeded() {
        guard player == nil, loadTask == nil, !failed, !disposed else { return }
        guard let url = Self.resource(named: animationName, extension: "mov") else {
            failed = true
            log("poster_only reason=missing_movie")
            return
        }
        let generation = movieGeneration
        let shouldLoop = loops
        loadTask = Task { [weak self] in
            do {
                let asset = AVURLAsset(url: url)
                let (playable, duration) = try await asset.load(.isPlayable, .duration)
                let tracks = try await asset.loadTracks(withMediaType: .video)
                guard playable, duration.isNumeric, duration.seconds > 0, let track = tracks.first else {
                    throw PhotorealCatError.invalidMovie
                }
                let characteristics = try await track.load(.mediaCharacteristics)
                guard characteristics.contains(.containsAlphaChannel) else { throw PhotorealCatError.missingAlpha }
                guard let self, !Task.isCancelled, !self.disposed, self.movieGeneration == generation else { return }
                let queue = AVQueuePlayer()
                queue.isMuted = true
                queue.allowsExternalPlayback = false
                queue.audiovisualBackgroundPlaybackPolicy = .pauses
                let item = AVPlayerItem(asset: asset)
                self.player = queue
                if shouldLoop {
                    self.looper = AVPlayerLooper(player: queue, templateItem: item)
                } else {
                    queue.actionAtItemEnd = .pause
                    queue.insert(item, after: nil)
                }
                self.videoLayer.player = queue
                self.movieObservations.append(queue.observe(\.status, options: [.new]) { [weak self] queue, _ in
                    let didFail = queue.status == .failed
                    Task { @MainActor [weak self] in
                        guard let self, didFail, !self.disposed, self.movieGeneration == generation else { return }
                        self.failed = true
                        self.log("poster_only reason=player_failed")
                        self.applyPlaybackPolicy()
                    }
                })
                if let looper = self.looper { self.movieObservations.append(looper.observe(\.status, options: [.initial, .new]) { [weak self] looper, _ in
                    let didFail = looper.status == .failed
                    Task { @MainActor [weak self] in
                        guard let self, didFail, !self.disposed, self.movieGeneration == generation else { return }
                        self.failed = true
                        self.log("poster_only reason=loop_failed")
                        self.applyPlaybackPolicy()
                    }
                })
                }
                self.movieEndObserver = NotificationCenter.default.addObserver(
                    forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main
                ) { [weak self] note in
                    guard let ended = note.object as? AVPlayerItem,
                          (ended.asset as? AVURLAsset)?.url == url else { return }
                    Task { @MainActor [weak self] in
                        guard let self, !self.disposed, self.movieGeneration == generation else { return }
                        self.awaitingLoopRestart = shouldLoop
                        self.onPlaybackEnd()
                    }
                }
                if self.onPlaybackTime != nil { self.timeObserver = queue.addPeriodicTimeObserver(
                    forInterval: CMTime(value: 1, timescale: 24), queue: .main
                ) { [weak self] time in
                    Task { @MainActor [weak self] in
                        guard let self, !self.disposed, self.movieGeneration == generation else { return }
                        // A late tick from the previous loop must not reapply
                        // its full displacement after the parent advances the loop.
                        guard let current = self.player?.currentTime().seconds,
                              abs(current - time.seconds) < 0.20 else { return }
                        if self.awaitingLoopRestart {
                            guard time.seconds < duration.seconds - 0.10 else { return }
                            self.awaitingLoopRestart = false
                        }
                        self.onPlaybackTime?(max(0, time.seconds))
                    }
                }
                }
                self.loadTask = nil
                self.log("loaded clip=\(self.animationName) alpha=yes seconds=\(duration.seconds)")
                self.applyPlaybackPolicy()
            } catch {
                guard let self, !Task.isCancelled, !self.disposed, self.movieGeneration == generation else { return }
                self.loadTask = nil
                self.failed = true
                self.log("poster_only reason=\(error)")
                self.applyPlaybackPolicy()
            }
        }
    }

    private func applyPlaybackPolicy() {
        guard !disposed else { return }
        let staticOnly = reduceMotion || ProcessInfo.processInfo.isLowPowerModeEnabled
        let visible = requestedActive && applicationActive && window != nil
        let shouldPlay = visible && !staticOnly && !failed
        if shouldPlay { loadMovieIfNeeded() }
        if shouldPlay && !failed {
            if player?.rate == 0 { player?.play() }
        } else if player?.rate != 0 {
            player?.pause()
        }
        // 暂停/恢复不 seek、不重建 player，因此被遮挡或进后台后继续原来的时刻。
        // Static mode freezes the visible pose; it must not jump from a seated
        // or lying pose back to the standing poster.
        let showVideo = !failed && videoLayer.isReadyForDisplay
        videoLayer.isHidden = !showVideo
        posterView.isHidden = showVideo
        isUserInteractionEnabled = visible
        isAccessibilityElement = visible && (posterView.image != nil || showVideo)
        let state = failed ? "poster" : (staticOnly ? "static" : (shouldPlay ? (player == nil ? "loading" : "playing") : "paused"))
        if state != lastPlaybackState {
            log("state=\(state) active=\(requestedActive) attached=\(window != nil)")
            lastPlaybackState = state
        }
    }

    @objc private func tapped() { _ = petCat() }

    override func accessibilityActivate() -> Bool { petCat() }

    private func petCat() -> Bool {
        guard requestedActive, applicationActive, window != nil, !disposed else { return false }
        onCatTap()
        return true
    }

    func tearDown() {
        guard !disposed else { return }
        disposed = true
        resetMovie()
        observations.removeAll()
        for token in notifications { NotificationCenter.default.removeObserver(token) }
        notifications.removeAll()
    }

    private func resetMovie() {
        movieGeneration = UUID()
        awaitingLoopRestart = false
        loadTask?.cancel()
        loadTask = nil
        player?.pause()
        if let timeObserver, let player { player.removeTimeObserver(timeObserver) }
        timeObserver = nil
        if let movieEndObserver { NotificationCenter.default.removeObserver(movieEndObserver) }
        movieEndObserver = nil
        movieObservations.removeAll()
        looper?.disableLooping()
        videoLayer.player = nil
        player?.removeAllItems()
        looper = nil
        player = nil
    }

    private func log(_ text: String) {
        #if DEBUG
        print("[PhotorealCat] \(text)")
        #endif
    }
}

private enum PhotorealCatError: Error { case invalidMovie, missingAlpha }
