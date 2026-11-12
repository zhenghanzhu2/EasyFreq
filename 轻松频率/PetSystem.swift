import Foundation
import SwiftUI

// MARK: - 养成系统（Day 1：数据地基 + 经济系统 + 冷落机制）
// 说明：数值均为可调常量，老板拍板后统一改这里。素材未到前全部用占位图标。

// MARK: 成长阶段

enum PetStage: Int, Codable, CaseIterable, Identifiable {
    var id: Int { rawValue }
    case infant = 0   // 奶猫
    case kitten = 1   // 幼猫
    case teen = 2     // 青年猫
    case adult = 3    // 成年猫

    var title: String {
        ["奶猫", "幼猫", "青年猫", "成年猫"][rawValue]
    }

    /// 成长值门槛（听歌 + 喂养累积）
    var threshold: Int {
        [0, 200, 600, 1500][rawValue]
    }

    var next: PetStage? {
        PetStage(rawValue: rawValue + 1)
    }
}

// MARK: 冷落状态

enum NeglectState: String, Codable {
    case normal  // 正常
    case lonely  // ≥1 天没来：情绪低落
    case messy   // ≥2 天没来：炸毛、猫砂盆脏

    var title: String {
        switch self {
        case .normal: return "状态不错"
        case .lonely: return "有点想你了"
        case .messy: return "很久没被照顾"
        }
    }
}

// MARK: 道具

enum PetItem: String, Codable, CaseIterable, Identifiable {
    case catFood = "猫粮"
    case snack = "小零食"
    case toy = "逗猫棒"
    case cleaning = "清洁用品"

    var id: String { rawValue }

    /// 占位图标（素材到位后换成道具图）
    var icon: String {
        switch self {
        case .catFood: return "cup.and.saucer.fill"
        case .snack: return "birthday.cake.fill"
        case .toy: return "wand.and.stars"
        case .cleaning: return "sparkles"
        }
    }
}

// MARK: 宠物档案

struct PetProfile: Codable {
    var name: String = "小猫"           // 等老板起名，先用通用称呼
    var growth: Int = 0                 // 成长值
    var mood: Double = 80               // 心情 0–100
    var satiety: Double = 80            // 饱食 0–100
    var cleanliness: Double = 90        // 清洁 0–100
    var adoptedAt: Date = Date()
}

// MARK: 养成仓库（单例，全 App 共享）

final class PetStore: ObservableObject {
    @Published private(set) var profile = PetProfile()
    @Published private(set) var fish: Int = 0                    // 鱼干（听歌产出）
    @Published private(set) var inventory: [PetItem: Int] = [:]
    @Published private(set) var neglectState: NeglectState = .normal
    @Published private(set) var lastOpenAt: Date = Date()
    /// 最近一次产出/互动的回执，用于界面提示
    @Published private(set) var lastEvent: String = ""

    // MARK: 可调数值（老板拍板后改这里）

    /// 听歌产出：每听 1 分钟 = 1 鱼干
    static let secondsPerFish: Double = 60
    /// 每日产出上限
    static let dailyCap = 50
    /// 听歌同时长成长值（每分钟）
    static let growthPerFish = 2
    /// 新手礼包
    static let starterInventory: [PetItem: Int] = [.catFood: 3, .snack: 2, .toy: 1, .cleaning: 1]

    private var earnedToday = 0
    private var earnDateKey: String = ""

    private let storageKey = "pet.system.v1"

    init() {
        restore()
        applyNeglectIfNeeded()
    }

    // MARK: 派生状态

    var stage: PetStage {
        var current = PetStage.infant
        for s in PetStage.allCases where profile.growth >= s.threshold {
            current = s
        }
        return current
    }

    var stageProgress: Double {
        guard let next = stage.next else { return 1 }
        let span = Double(next.threshold - stage.threshold)
        return min(1, max(0, Double(profile.growth - stage.threshold) / span))
    }

    /// 距下一阶段预计还需听的分钟数（按每分钟 growthPerFish 点估算）
    func minutesToNextStage() -> Int? {
        guard let next = stage.next else { return nil }
        let remaining = next.threshold - profile.growth
        return Int(ceil(Double(remaining) / Double(Self.growthPerFish)))
    }

    /// 今天还能赚多少鱼干
    var remainingDailyFish: Int {
        max(0, Self.dailyCap - earnedToday)
    }

    // MARK: 存档

    private func restore() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let saved = try? JSONDecoder().decode(SavedState.self, from: data) else {
            // 首次养猫：发新手礼包
            inventory = Self.starterInventory
            save()
            return
        }
        profile = saved.profile
        fish = saved.fish
        inventory = saved.inventory
        neglectState = saved.neglectState
        lastOpenAt = saved.lastOpenAt
        earnedToday = saved.earnedToday
        earnDateKey = saved.earnDateKey
        // 跨天重置当日产出计数
        if earnDateKey != Self.todayKey {
            earnedToday = 0
            earnDateKey = Self.todayKey
        }
    }

    private func save() {
        let state = SavedState(
            profile: profile, fish: fish, inventory: inventory,
            neglectState: neglectState, lastOpenAt: lastOpenAt,
            earnedToday: earnedToday, earnDateKey: earnDateKey
        )
        if let data = try? JSONEncoder().encode(state) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    private struct SavedState: Codable {
        var profile: PetProfile
        var fish: Int
        var inventory: [PetItem: Int]
        var neglectState: NeglectState
        var lastOpenAt: Date
        var earnedToday: Int
        var earnDateKey: String
    }

    private static var todayKey: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    // MARK: 冷落机制
    // 规则（默认温和版）：只掉心情/饱食/清洁，不掉成长值
    // ≥24h 没来 → lonely；-≥48h → messy（炸毛）

    func applyNeglectIfNeeded() {
        let hours = Date().timeIntervalSince(lastOpenAt) / 3600
        var changed = false

        if hours >= 48 {
            profile.mood = max(10, profile.mood - 35)
            profile.satiety = max(5, profile.satiety - 30)
            profile.cleanliness = max(0, profile.cleanliness - 45)
            if neglectState != .messy {
                neglectState = .messy
                lastEvent = "好几天没来了，\(profile.name)有点炸毛，猫砂盆也该清理了……"
            }
            changed = true
        } else if hours >= 24 {
            profile.mood = max(15, profile.mood - 20)
            profile.satiety = max(10, profile.satiety - 20)
            if neglectState == .normal {
                neglectState = .lonely
                lastEvent = "昨天没来看\(profile.name)，它有点想你。"
            }
            changed = true
        }

        lastOpenAt = Date()
        if changed { save() }
    }

    // MARK: 听歌产出
    // 由界面把播放历史喂进来，差额发放（幂等，可反复调用）

    func syncListeningEarnings(history: [ListeningRecord]) {
        let today = Calendar.current.startOfDay(for: Date())
        let secondsToday = history
            .filter { $0.date >= today }
            .reduce(0.0) { $0 + $1.seconds }
        let totalEarned = min(Self.dailyCap, Int(secondsToday / Self.secondsPerFish))
        guard totalEarned > earnedToday else { return }

        let delta = totalEarned - earnedToday
        earnedToday = totalEarned
        earnDateKey = Self.todayKey
        fish += delta
        profile.growth += delta * Self.growthPerFish
        profile.mood = min(100, profile.mood + Double(delta) * 0.5)
        lastEvent = "听歌攒了 \(delta) 个鱼干，\(profile.name)很开心。"
        save()
    }

    // MARK: 亲密互动（点猫触发）

    /// 摸摸头：心情小涨
    func pat() {
        profile.mood = min(100, profile.mood + 2)
        lastEvent = "摸了摸\(profile.name)的头，它舒服地眯起眼睛。"
        save()
    }

    /// 逗猫棒：心情大涨，小耗体力
    func playWithWand() {
        profile.mood = min(100, profile.mood + 10)
        profile.satiety = max(0, profile.satiety - 2)
        profile.growth += 1
        lastEvent = "\(profile.name)扑向逗猫棒，跳来跳去玩得好开心。"
        save()
    }

    /// 自己玩（家庭场景自主行为）：心情小涨
    func playAlone() {
        profile.mood = min(100, profile.mood + 8)
        profile.satiety = max(0, profile.satiety - 1)
        lastEvent = "\(profile.name)自己追着玩具玩了一会儿。"
        save()
    }

    /// 上厕所（家庭场景自主行为）：清洁度下降
    func useLitter() {
        profile.cleanliness = max(0, profile.cleanliness - 25)
        lastEvent = "\(profile.name)去猫砂盆解决了，记得保持猫砂盆干净。"
        save()
    }

    /// 打呼噜（长按）：心情微涨
    func purr() {
        profile.mood = min(100, profile.mood + 3)
        lastEvent = "\(profile.name)发出呼噜呼噜的声音，在你手边蹭了蹭。"
        save()
    }

    // MARK: 互动

    /// 喂食/互动，返回是否成功（道具不足则失败）
    @discardableResult
    func useItem(_ item: PetItem) -> Bool {
        guard inventory[item, default: 0] > 0 else {
            lastEvent = "背包里没有\(item.rawValue)了，多听歌可以获得鱼干去换。"
            return false
        }
        inventory[item, default: 0] -= 1

        switch item {
        case .catFood:
            profile.satiety = min(100, profile.satiety + 25)
            profile.mood = min(100, profile.mood + 5)
            lastEvent = "\(profile.name)吃掉了猫粮，满足地舔了舔嘴。"
        case .snack:
            profile.mood = min(100, profile.mood + 12)
            profile.satiety = min(100, profile.satiety + 8)
            lastEvent = "小零食让\(profile.name)眼睛都亮了。"
        case .toy:
            profile.mood = min(100, profile.mood + 15)
            lastEvent = "\(profile.name)追着逗猫棒扑来扑去。"
        case .cleaning:
            profile.cleanliness = min(100, profile.cleanliness + 40)
            if neglectState == .messy { neglectState = .lonely }
            lastEvent = "清理完毕，\(profile.name)又变得干干净净。"
        }

        // 喂养也长身体
        profile.growth += 5
        // 吃饱喝足心情好，慢慢摆脱冷落状态
        if neglectState == .lonely, profile.mood >= 60 {
            neglectState = .normal
        }
        save()
        return true
    }

    // MARK: 调试入口（开发期用，正式版隐藏）
    #if DEBUG
    func debugReset() {
        profile = PetProfile()
        fish = 0
        inventory = Self.starterInventory
        neglectState = .normal
        lastOpenAt = Date()
        earnedToday = 0
        earnDateKey = Self.todayKey
        lastEvent = "已重置养成数据。"
        save()
    }
    #endif
}

// MARK: - 首页宠物状态条（占位 UI，Day 1 先看数值）

struct PetStatusBar: View {
    @EnvironmentObject private var store: PetStore

    var body: some View {
        HStack(spacing: 12) {
            // 鱼干
            HStack(spacing: 4) {
                Image(systemName: "fish.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.sage)
                Text("\(store.fish)")
                    .font(.bodyFont(12, weight: .medium))
                    .foregroundStyle(Palette.text)
            }
            .accessibilityLabel("鱼干 \(store.fish) 个")

            Divider().frame(height: 14).overlay(Palette.border)

            // 状态条
            bar(label: "饱", value: store.profile.satiety, icon: "fork.knife")
            bar(label: "心", value: store.profile.mood, icon: "heart.fill")
            bar(label: "净", value: store.profile.cleanliness, icon: "sparkles")

            Spacer(minLength: 2)

            Text(store.stage.title)
                .font(.bodyFont(11, weight: .medium))
                .foregroundStyle(Palette.text.opacity(0.6))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Palette.surface.opacity(0.35), in: Capsule())
        .overlay(Capsule().stroke(Palette.border, lineWidth: 1))
    }

    private func bar(label: String, value: Double, icon: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10))
                .foregroundStyle(value < 30 ? Color.orange : Palette.text.opacity(0.55))
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.text.opacity(0.12))
                    Capsule().fill(barColor(value)).frame(width: geo.size.width * value / 100)
                }
            }
            .frame(width: 34, height: 5)
        }
        .accessibilityLabel("\(label) \(Int(value))")
    }

    private func barColor(_ value: Double) -> Color {
        if value < 30 { return .orange }
        return Palette.sage
    }
}
