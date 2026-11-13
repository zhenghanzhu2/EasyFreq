import Foundation
import CoreGraphics
import SwiftUI

// MARK: - 行为状态机：端坐 / 随机散步 / 召唤 / 拨弄玩具 / 睡觉 / 进食 / 如厕（CatCompanion 模块）
// 与 3D 契约对齐：状态即未来要映射到的动画片段（idle_sit / walk_normal / paw_play / idle_loaf）。

final class CatBehaviorManager: ObservableObject {
    enum State: String {
        case idle, walk, sleep, scratch, play, litter, eat
    }

    @Published private(set) var pos = CGPoint(x: 0.5, y: 1.05)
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
    private var walkedDistance: CGFloat = 0   // 防滑步：累计位移驱动帧

    /// 演示节奏 14–30s；正式可调 20–60
    var idleRange: ClosedRange<Double> = 14...30
    /// 调试：连续折返走
    var debugWalkLoop = false

    init(store: PetStore) { self.store = store }

    func start() {
        walkTo(RoomAnchors.floorMid, then: .idle)
        scheduleBlink()
        scheduleEar()
    }

    private func scheduleBlink() {
        blinkTimer?.invalidate()
        blinkTimer = Timer.scheduledTimer(withTimeInterval: .random(in: 2.4...5.5), repeats: false) { [weak self] _ in
            guard let self else { return }
            defer { self.scheduleBlink() }
            guard self.state == .idle, self.face == .normal, self.store.profile.mood >= 45 else { return }
            self.face = .blink
            if Double.random(in: 0...1) < 0.2 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                    self.face = .normal
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                        self.face = .blink
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { self.face = .normal }
                    }
                }
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.13) { self.face = .normal }
            }
        }
    }

    private func scheduleEar() {
        earTimer?.invalidate()
        earTimer = Timer.scheduledTimer(withTimeInterval: .random(in: 5...11), repeats: false) { [weak self] _ in
            guard let self else { return }
            defer { self.scheduleEar() }
            guard self.state == .idle, self.face == .normal, self.store.profile.mood >= 45 else { return }
            self.face = .ear
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                if self.face == .ear { self.face = .normal }
            }
        }
    }

    // MARK: 触摸响应

    func userTapped(at point: CGPoint, onCat: Bool) {
        if onCat {
            interrupt(to: .idle)
            facingRight = !facingRight
            store.pat()
            showBubble("♥", for: 1.4)
            scheduleIdle()
        } else {
            walkTo(RoomNavigation.clamp(point, from: pos), then: .idle)
        }
    }

    // MARK: 状态机

    private func scheduleIdle() {
        idleWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.decide() }
        idleWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + .random(in: idleRange), execute: w)
    }

    private func decide() {
        guard state == .idle else { scheduleIdle(); return }
        if debugWalkLoop {
            walkTo(pos.x < 0.5 ? CGPoint(x: 0.78, y: 0.66) : CGPoint(x: 0.25, y: 0.66), then: .idle)
            return
        }
        let p = store.profile
        let r = Double.random(in: 0...1)
        if r < 0.25 { scheduleIdle(); return }  // 原地发呆

        var candidates: [(CGPoint, State)] = []
        if p.satiety < 35 {
            candidates.append((RoomAnchors.bowl, .eat))
        } else {
            if p.cleanliness > 55 && r < 0.38 { candidates.append((RoomAnchors.litter, .litter)) }
            if p.mood > 70 && r < 0.70 { candidates.append((RoomNavigation.toys.randomElement()!, .play)) }
            if r < 0.50 { candidates.append((RoomAnchors.scratch, .scratch)) }
            if r < 0.62 { candidates.append((RoomAnchors.catHouse, .sleep)) }
            if r < 0.80 { candidates.append((RoomAnchors.catTree, .idle)) }
            candidates.append((RoomAnchors.floorMid, .idle))
        }
        let ahead = candidates.filter { facingRight ? $0.0.x >= pos.x - 0.08 : $0.0.x <= pos.x + 0.08 }
        let pool = (!ahead.isEmpty && Double.random(in: 0...1) < 0.75) ? ahead : candidates
        let pick = pool.randomElement() ?? (RoomAnchors.floorMid, .idle)
        walkTo(RoomNavigation.clamp(pick.0, from: pos), then: pick.1)
    }

    // MARK: 移动（60Hz + 位移驱动帧）

    private func interrupt(to s: State) {
        walkTimer?.invalidate(); actionTimer?.invalidate(); bubble = nil
        state = s
    }

    private func walkTo(_ target: CGPoint, then next: State) {
        interrupt(to: .walk)
        facingRight = target.x > pos.x
        walkTimer?.invalidate()
        // 起步先站定半拍（避免坐姿直接滑步）
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            guard let self, self.state == .walk else { return }
            self.beginSteps(to: target, then: next)
        }
    }

    private func beginSteps(to target: CGPoint, then next: State) {
        let tick = 1.0 / 60.0
        let dist = max(hypot(target.x - pos.x, target.y - pos.y), 0.001)
        let steps = max(24, Int(dist / 0.09 / tick))
        let from = pos
        var i = 0
        walkTimer = Timer.scheduledTimer(withTimeInterval: tick, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            i += 1
            var p = min(1, CGFloat(i) / CGFloat(steps))
            p = p < 0.5 ? 2 * p * p : 1 - pow(-2 * p + 2, 2) / 2
            let nx = from.x + (target.x - from.x) * p
            let ny = from.y + (target.y - from.y) * p
            self.walkedDistance += hypot(nx - self.pos.x, ny - self.pos.y)
            self.pos = CGPoint(x: nx, y: ny)
            // 防滑步：帧号由累计位移决定（步频永远跟随实际速度）
            self.walkFrame = CatLocomotionEngine.frameIndex(distance: self.walkedDistance)
            if i >= steps {
                t.invalidate()
                self.enter(next)
            }
        }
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
        guard text != nil, duration > 0 else { return }
        actionTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.bubble = nil
            if self.state != .walk { self.state = .idle; self.scheduleIdle() }
        }
    }
}
