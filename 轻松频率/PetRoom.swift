import SwiftUI

// MARK: - 家庭场景 + 自主猫行为引擎（对标 QQ宠物 Machine + Idle 调度）
// 素材为占位图：锚点坐标按生成图布局标定，换正式场景图后只需微调 RoomAnchors。

/// 房间锚点（单位坐标，x/y ∈ 0...1，相对于全屏场景图）
enum RoomAnchors {
    /// 地面活动区中心
    static let floorMid = CGPoint(x: 0.50, y: 0.66)
    /// 猫爬架前
    static let catTree = CGPoint(x: 0.26, y: 0.52)
    /// 猫屋门口
    static let catHouse = CGPoint(x: 0.86, y: 0.54)
    /// 猫爪板前
    static let scratch = CGPoint(x: 0.30, y: 0.76)
    /// 玩具
    static let toy = CGPoint(x: 0.52, y: 0.74)
    /// 猫砂盆
    static let litter = CGPoint(x: 0.72, y: 0.46)
    /// 食盆
    static let bowl = CGPoint(x: 0.44, y: 0.60)
    /// 地面随机点的活动范围
    static let floorRect = CGRect(x: 0.24, y: 0.48, width: 0.52, height: 0.32)
}

/// 猫的动作（v1 占位素材全部用坐姿态，靠气泡+移动区分行为）
enum CatAction: String {
    case idle, walk, sleep, scratch, play, litter, eat
}

/// 行为引擎：空闲调度 + 需求权重决策 + 走位 + 动作执行
final class CatBrain: ObservableObject {
    @Published private(set) var pos = CGPoint(x: 0.5, y: 1.05) // 从屏幕外走进来
    @Published private(set) var facingRight = true
    @Published private(set) var action: CatAction = .idle
    @Published private(set) var bubble: String?
    /// 走步帧序号（0..3 四帧循环：迈A→收(尾L)→迈B→收(尾R)）
    @Published private(set) var walkFrame = 0
    /// 走路中眨眼（随机一拍闭眼帧）
    @Published private(set) var walkBlink = false
    /// 转身中（身体压缩换向，替代瞬间镜像）
    @Published private(set) var turning = false

    /// 转身令牌：打断时使未完成的转身回调失效
    private var turnToken = 0
    /// 待机表情变体（正常/眨眼/转耳/得意/低落）
    @Published private(set) var face: CatFace = .normal

    enum CatFace: String {
        case normal, blink, ear, smug, sad
    }

    private var blinkTimer: Timer?
    private var earTimer: Timer?

    private let store: PetStore
    private var idleWork: DispatchWorkItem?
    private var walkTimer: Timer?
    private var actionTimer: Timer?

    /// 演示用短间隔；正式版 20–60s（对标 QQ宠物）
    var idleRange: ClosedRange<Double> = 14...30

    init(store: PetStore) {
        self.store = store
    }

    func start() {
        walkTo(RoomAnchors.floorMid, then: .idle)
        scheduleBlink()
        scheduleEar()
    }

    // MARK: 眨眼与转耳（罗小黑式神态小动作）

    private func scheduleBlink() {
        blinkTimer?.invalidate()
        blinkTimer = Timer.scheduledTimer(withTimeInterval: .random(in: 2.4...5.5), repeats: false) { [weak self] _ in
            guard let self else { return }
            defer { self.scheduleBlink() }
            guard self.action == .idle, self.face == .normal, self.store.profile.mood >= 45 else { return }
            self.face = .blink
            if Double.random(in: 0...1) < 0.2 {
                // 20% 连眨两下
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
            guard self.action == .idle, self.face == .normal, self.store.profile.mood >= 45 else { return }
            self.face = .ear
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                if self.face == .ear { self.face = .normal }
            }
        }
    }

    // MARK: 空闲调度

    private func scheduleIdle() {
        idleWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.decide() }
        idleWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + .random(in: idleRange), execute: w)
    }

    /// 需求权重决策：饿了吃、该上厕所上厕所、心情好玩、其余随机逛。
    /// 方向延续：优先选择当前朝向一侧的目标，避免频繁掉头（真实动物的行为习惯）。
    private func decide() {
        guard action == .idle else { scheduleIdle(); return }
        let p = store.profile
        let r = Double.random(in: 0..<1)

        // 25% 概率原地待着（坐着观察/发呆），减少无谓走动
        if r < 0.25 {
            scheduleIdle()
            return
        }

        var candidates: [(CGPoint, CatAction)] = []
        if p.satiety < 35 {
            candidates.append((RoomAnchors.bowl, .eat))
        } else {
            if p.cleanliness > 55 && r < 0.38 { candidates.append((RoomAnchors.litter, .litter)) }
            if p.mood > 70 && r < 0.70 { candidates.append((RoomAnchors.toy, .play)) }
            if r < 0.50 { candidates.append((RoomAnchors.scratch, .scratch)) }
            if r < 0.62 { candidates.append((RoomAnchors.catHouse, .sleep)) }
            if r < 0.80 { candidates.append((RoomAnchors.catTree, .idle)) }
            candidates.append((randomFloorPoint(), .idle))
        }

        // 与当前朝向一致的目标优先（容差 0.08，正前方/后方的点不受限）
        let ahead = candidates.filter { facingRight ? $0.0.x >= pos.x - 0.08 : $0.0.x <= pos.x + 0.08 }
        let pool = (!ahead.isEmpty && Double.random(in: 0...1) < 0.75) ? ahead : candidates
        let pick = pool.randomElement() ?? (RoomAnchors.floorMid, .idle)
        walkTo(pick.0, then: pick.1)
    }

    private func randomFloorPoint() -> CGPoint {
        let r = RoomAnchors.floorRect
        return CGPoint(
            x: CGFloat.random(in: r.minX...r.maxX),
            y: CGFloat.random(in: r.minY...r.maxY)
        )
    }

    // MARK: 触摸响应

    /// 点猫：停下蹭你；点地面：走过来找你
    func userTapped(at point: CGPoint, onCat: Bool) {
        if onCat {
            interrupt()
            action = .idle
            facingRight = !facingRight // 面向你
            store.pat()
            showBubble("♥", for: 1.4)
            scheduleIdle()
        } else {
            // 只允许点地面范围，防止猫走进家具深处
            let r = RoomAnchors.floorRect.insetBy(dx: -0.08, dy: -0.06)
            let target = CGPoint(
                x: min(max(point.x, r.minX), r.maxX),
                y: min(max(point.y, r.minY), r.maxY)
            )
            walkTo(target, then: .idle)
        }
    }

    // MARK: 移动与动作

    private func interrupt() {
        turnToken += 1
        turning = false
        walkTimer?.invalidate()
        actionTimer?.invalidate()
        bubble = nil
    }

    private func walkTo(_ target: CGPoint, then next: CatAction) {
        interrupt()
        let newFacing = target.x > pos.x
        if newFacing != facingRight {
            // 需要掉头：先原地转身（squash 压缩→换向→展开），再走
            turning = true
            let token = turnToken
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) {
                guard token == self.turnToken else { return }
                self.facingRight = newFacing
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                guard token == self.turnToken else { return }
                self.turning = false
                self.beginWalk(to: target, then: next)
            }
            return
        }
        beginWalk(to: target, then: next)
    }

    private func beginWalk(to target: CGPoint, then next: CatAction) {
        action = .walk
        // 步伐：0.05s 一步，速度约 0.09 单位/秒（演示节奏稍快）
        let dist = max(hypot(target.x - pos.x, target.y - pos.y), 0.001)
        let steps = max(10, Int(dist / 0.09 / 0.05))
        let from = pos
        var i = 0
        walkTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            i += 1
            if i % 4 == 0 {
                self.walkFrame = (self.walkFrame + 1) % 4 // 步态周期：每 0.2s 推进一帧
                // 走路中随机眨眼（罗小黑 f_022 式闭眼帧，约每 7 步一次）
                if self.walkFrame == 1 && Double.random(in: 0...1) < 0.14 && !self.walkBlink {
                    self.walkBlink = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { self.walkBlink = false }
                }
            }
            var p = min(1, CGFloat(i) / CGFloat(steps))
            p = p < 0.5 ? 2 * p * p : 1 - pow(-2 * p + 2, 2) / 2 // easeInOut
            self.pos = CGPoint(
                x: from.x + (target.x - from.x) * p,
                y: from.y + (target.y - from.y) * p
            )
            if i >= steps {
                t.invalidate()
                self.startAction(next)
            }
        }
    }

    private func startAction(_ a: CatAction) {
        action = a
        switch a {
        case .sleep:
            showBubble("Zzz…", for: .random(in: 18...30))
        case .play:
            store.playAlone()
            showBubble("♪", for: .random(in: 10...16))
        case .scratch:
            showBubble(nil, for: .random(in: 8...14))
        case .litter:
            store.useLitter()
            showBubble("……", for: 5)
        case .eat:
            if store.useItem(.catFood) {
                showBubble("好吃!", for: 4)
            } else {
                showBubble("饿了…", for: 4)
            }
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
            if self.action != .walk {
                self.action = .idle
                self.scheduleIdle()
            }
        }
    }
}

// MARK: - 房间视图

/// 全屏家庭场景 + 自由活动的猫
struct PetRoomView: View {
    @ObservedObject private var store: PetStore
    @StateObject private var brain: CatBrain

    init(store: PetStore) {
        _store = ObservedObject(wrappedValue: store)
        _brain = StateObject(wrappedValue: CatBrain(store: store))
    }

    /// 猫的显示尺寸（走位时 smaller 更像在空间内活动）
    private let catSize: CGFloat = 150

    /// 动作 → 占位姿势图（正式素材到位后同名替换）
    /// 走路四帧步态循环（对角迈步→收腿摆尾），对标罗小黑步态
    private let walkFrames = ["KittenWalk", "KittenPass", "KittenWalk2", "KittenPass2"]

    /// 待机表情：眨眼/转耳 优先，其次按心情映射（得意/低落）
    private var idleImage: String {
        switch brain.face {
        case .blink: return "KittenHeroBlink"
        case .ear: return "KittenHeroEar"
        case .smug: return "KittenHeroSmug"
        case .sad: return "KittenHeroSad"
        default:
            if store.profile.mood >= 85 { return "KittenHeroSmug" }
            if store.profile.mood < 45 { return "KittenHeroSad" }
            return "KittenHero"
        }
    }

    private var catImage: String {
        switch brain.action {
        case .sleep: return "KittenSleep"
        case .play: return "KittenPlay"
        case .scratch: return "KittenScratch"
        case .eat: return "KittenEat"
        case .walk:
            if brain.walkBlink { return "KittenWalkBlink" }
            return walkFrames[brain.walkFrame % walkFrames.count]
        default: return idleImage
        }
    }

    /// 各姿势的落地因子（趴睡/低头吃饭贴地更低）
    private var floorFactor: CGFloat {
        switch brain.action {
        case .sleep: return 0.16
        case .play, .eat: return 0.24
        case .scratch, .walk: return 0.30
        default: return 0.32
        }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                // 行为气泡
                if let bubble = brain.bubble {
                    Text(bubble)
                        .font(.bodyFont(13, weight: .medium))
                        .foregroundStyle(Palette.text)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.white.opacity(0.95), in: Capsule())
                        .overlay(Capsule().stroke(Palette.border, lineWidth: 1))
                        .position(
                            x: brain.pos.x * geo.size.width,
                            y: brain.pos.y * geo.size.height - catSize * 0.62
                        )
                        .transition(.opacity)
                }

                // 猫（占位素材：坐姿；移动时上下小弹跳模拟步伐）
                bundleArtwork(catImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: catSize)
                    .id(catImage) // 换姿势时干净切换
                    .scaleEffect(x: brain.turning ? 0.12 : (brain.facingRight ? 1 : -1), y: brain.turning ? 1.04 : 1)
                    .animation(.easeInOut(duration: 0.12), value: brain.turning)
                    .rotationEffect(.degrees(brain.action == .walk ? (brain.walkFrame % 2 == 0 ? 2.0 : -2.0) : 0))
                    .offset(y: brain.action == .walk && brain.walkFrame % 2 == 1 ? -2.5 : 0)
                    .animation(.easeInOut(duration: 0.18), value: brain.walkFrame)
                    .shadow(color: .black.opacity(0.22), radius: 10, y: 5)
                    .position(
                        x: brain.pos.x * geo.size.width,
                        y: brain.pos.y * geo.size.height - catSize * floorFactor
                    )
                    .onTapGesture {
                        brain.userTapped(at: brain.pos, onCat: true)
                    }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .onTapGesture { loc in
                brain.userTapped(at: CGPoint(x: loc.x / geo.size.width, y: loc.y / geo.size.height), onCat: false)
            }
            .onAppear {
                if brain.pos.y > 1 {
                    brain.start()
                }
            }
        }
    }
}
