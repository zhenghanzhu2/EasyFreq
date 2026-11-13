import Foundation
import CoreGraphics
import SwiftUI

// MARK: - 行为状态机：端坐 / 随机散步 / 召唤 / 拨弄玩具 / 睡觉 / 进食 / 如厕（CatCompanion 模块）
// 与 3D 契约对齐：状态即未来要映射到的动画片段（idle_sit / walk_normal / paw_play / idle_loaf）。

final class CatBehaviorManager: ObservableObject {
    enum State: String {
        case idle, walk, sleep, scratch, play, litter, eat
    }

    @Published private(set) var pos = CGPoint(x: 0.5, y: 0.72)
    @Published private(set) var facingRight = true
    @Published private(set) var state: State = .idle
    @Published private(set) var bubble: String?
    @Published private(set) var walkFrame = 0
    /// 待机表情变体（眨眼/转耳/得意/低落，罗小黑神态系统）
    @Published private(set) var face: CatFace = .normal

    enum CatFace: String { case normal, blink, ear, smug, sad }
    /// 兼容旧接口：PetRoomView 读取 action
    var action: State { state }

    private let store: PetStore
    private var blinkTimer: Timer?
    private var earTimer: Timer?
    private var idleWork: DispatchWorkItem?
    private var walkTimer: Timer?
    private var actionTimer: Timer?
    private var walkedDistance: CGFloat = 0   // 以当前猫宽为单位，累计屏幕实际位移
    private var viewport = CGSize(width: 402, height: 790)
    private var isActive = false
    private var lifecycle = 0

    /// 演示节奏 14–30s；正式可调 20–60
    var idleRange: ClosedRange<Double> = 14...30
    /// 调试：连续折返走
    var debugWalkLoop = false

    init(store: PetStore) { self.store = store }

    /// 与房间投影共用视口；宽、高不能当成同一种归一化距离。
    func updateViewport(size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let changed = viewport != size
        viewport = size
        if changed && isActive && state == .walk {
            interrupt(to: .idle)
            scheduleIdle()
        }
    }

    func start() {
        guard !isActive else { return }
        isActive = true
        lifecycle += 1
        pos = CatFloorGeometry.constrained(pos)
        state = .idle
        scheduleIdle()
        scheduleBlink()
        scheduleEar()
    }

    func stop() {
        isActive = false
        lifecycle += 1
        interrupt(to: .idle)
        blinkTimer?.invalidate()
        earTimer?.invalidate()
        face = .normal
    }

    deinit {
        blinkTimer?.invalidate()
        earTimer?.invalidate()
        walkTimer?.invalidate()
        actionTimer?.invalidate()
        idleWork?.cancel()
    }

    private func scheduleBlink() {
        blinkTimer?.invalidate()
        guard isActive else { return }
        blinkTimer = Timer.scheduledTimer(withTimeInterval: .random(in: 2.4...5.5), repeats: false) { [weak self] _ in
            guard let self, self.isActive else { return }
            defer { self.scheduleBlink() }
            guard self.state == .idle, self.face == .normal, self.store.profile.mood >= 45 else { return }
            self.face = .blink
            let lifecycle = self.lifecycle
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.13) { [weak self] in
                guard let self, self.isActive, self.lifecycle == lifecycle, self.face == .blink else { return }
                self.face = .normal
            }
        }
    }

    private func scheduleEar() {
        earTimer?.invalidate()
        guard isActive else { return }
        earTimer = Timer.scheduledTimer(withTimeInterval: .random(in: 5...11), repeats: false) { [weak self] _ in
            guard let self, self.isActive else { return }
            defer { self.scheduleEar() }
            guard self.state == .idle, self.face == .normal, self.store.profile.mood >= 45 else { return }
            self.face = .ear
            let lifecycle = self.lifecycle
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                guard let self, self.isActive, self.lifecycle == lifecycle, self.face == .ear else { return }
                self.face = .normal
            }
        }
    }

    // MARK: 触摸响应

    func userTapped(at point: CGPoint, onCat: Bool) {
        guard isActive else { return }
        if onCat {
            interrupt(to: .idle)
            facingRight = !facingRight
            store.pat()
            showBubble("♥", for: 1.4)
            scheduleIdle()
        } else {
            walkTo(point, then: .idle)
        }
    }

    // MARK: 状态机

    private func scheduleIdle() {
        idleWork?.cancel()
        guard isActive else { return }
        let w = DispatchWorkItem { [weak self] in self?.decide() }
        idleWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + .random(in: idleRange), execute: w)
    }

    private func decide() {
        guard isActive, state == .idle else { return }
        if debugWalkLoop {
            walkTo(CGPoint(x: pos.x < 0.5 ? 0.70 : 0.30, y: pos.y), then: .idle)
            return
        }
        let r = Double.random(in: 0...1)
        if store.profile.satiety < 35 && r < 0.25 {
            showBubble("有点饿了", for: 3)
            return
        }
        if r < 0.25 { scheduleIdle(); return }
        if r < 0.35 { enter(.sleep); return }

        // 当前素材只有左右侧视步态，在可见地板内短距离踱步。
        // 不再把家具目标推到地板后仍执行“吃饭/如厕”，制造穿模和假交互。
        let play = store.profile.mood > 70 && r < 0.55
        let target = play
            ? (RoomNavigation.toys.randomElement() ?? RoomAnchors.toy)
            : CGPoint(x: .random(in: 0.28...0.72), y: pos.y + .random(in: -0.035...0.035))
        walkTo(target, then: play ? .play : .idle)
    }

    // MARK: 移动（实际时间 + 屏幕位移驱动步态）

    private func interrupt(to s: State) {
        idleWork?.cancel()
        walkTimer?.invalidate()
        actionTimer?.invalidate()
        bubble = nil
        face = .normal
        state = s
    }

    private func walkTo(_ requested: CGPoint, then next: State) {
        guard isActive else { return }
        var target = CatFloorGeometry.constrained(requested)
        // 没有朝前/朝后步态，限制屏幕上的纵向斜率，避免侧身猫上下滑行。
        let lateral = abs(target.x - pos.x) * viewport.width
        let maxDepth = lateral * 0.28 / viewport.height
        target.y = min(pos.y + maxDepth, max(pos.y - maxDepth, target.y))
        target = CatFloorGeometry.constrained(target)
        let distance = hypot((target.x - pos.x) * viewport.width,
                             (target.y - pos.y) * viewport.height)
        interrupt(to: .idle)
        guard distance > 3 else { enter(next); return }
        facingRight = target.x > pos.x
        state = .walk
        beginSteps(to: target, then: next)
    }

    private func beginSteps(to target: CGPoint, then next: State) {
        let from = pos
        let dx = (target.x - from.x) * viewport.width
        let dy = (target.y - from.y) * viewport.height
        let distance = hypot(dx, dy)
        guard distance > 0 else { enter(next); return }
        var travelled: CGFloat = 0
        var speed: CGFloat = 0
        var lastTime = ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] t in
            guard let self, self.isActive, self.state == .walk else { t.invalidate(); return }
            let now = ProcessInfo.processInfo.systemUptime
            let dt = CGFloat(min(0.05, max(0, now - lastTime)))
            lastTime = now
            let width = CatFloorGeometry.catWidth(at: self.pos, in: self.viewport)
            let cruiseSpeed = width * 0.44
            let acceleration = cruiseSpeed / 0.24
            let remaining = distance - travelled
            // 仅起步/停步短暂缓速，中段保持匀速，不在整条路径上反复滑行。
            let brakingSpeed = sqrt(max(0, 2 * acceleration * remaining))
            speed = min(cruiseSpeed, min(speed + acceleration * dt, brakingSpeed))
            let step = min(remaining, speed * dt)
            travelled += step
            let progress = min(1, travelled / distance)
            self.pos = CGPoint(x: from.x + (target.x - from.x) * progress,
                               y: from.y + (target.y - from.y) * progress)
            self.walkedDistance += step / max(1, width)
            // 10 张素材为一循环；每循环约走过猫显示宽度的 44%。
            self.walkFrame = Int(self.walkedDistance / 0.44 * 10) % 10
            if distance - travelled < 0.4 {
                self.pos = target
                t.invalidate()
                self.enter(next)
            }
        }
        walkTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func enter(_ s: State) {
        state = s
        switch s {
        case .sleep: showBubble("Zzz…", for: .random(in: 18...30))
        case .play:
            store.playAlone()
            showBubble("♪", for: .random(in: 10...16))
        case .scratch: showBubble(nil, for: .random(in: 8...14))
        case .litter:
            store.useLitter()
            showBubble("……", for: 5)
        case .eat:
            showBubble(store.useItem(.catFood) ? "好吃!" : "饿了…", for: 4)
        default:
            scheduleIdle()
        }
    }

    private func showBubble(_ text: String?, for duration: TimeInterval) {
        bubble = text
        actionTimer?.invalidate()
        guard duration > 0, isActive else { return }
        actionTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.bubble = nil
            if self.state != .walk { self.state = .idle; self.scheduleIdle() }
        }
    }
}
