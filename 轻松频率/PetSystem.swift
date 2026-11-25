import Foundation
import SwiftUI

// MARK: - 养成系统（2D 陪伴升级版：猫不变 + 听歌送皮肤 + 成长解锁房间 + 零惩罚情绪价值）

enum PetStage: Int, Codable, CaseIterable, Identifiable {
    var id: Int { rawValue }
    case infant = 0
    case kitten = 1
    case teen = 2
    case adult = 3

    var title: String {
        ["奶猫", "幼猫", "青年猫", "成年猫"][rawValue]
    }

    var threshold: Int {
        [0, 200, 600, 1500][rawValue]
    }

    var next: PetStage? {
        PetStage(rawValue: rawValue + 1)
    }

    var unlockHeadline: String {
        switch self {
        case .infant: return "温暖绒毯小窝 · 初始鼠尾草耳机"
        case .kitten: return "推开木窗 · 四大动态声景与光影粒子"
        case .teen:   return "黑胶音乐角 · 暖光台灯与旋转唱机"
        case .adult:  return "星空呼吸串灯 · 共听记忆明信片"
        }
    }

    var unlockDetail: String {
        switch self {
        case .infant: return "近景陪伴阶段，橘子窝在阳光木地板上戴耳机陪你听歌。"
        case .kitten: return "窗外与室内光影随「雨夜木屋 / 清晨海边 / 林间书桌 / 深空静舱」实时变化。"
        case .teen:   return "房间右侧解锁复古黑胶音乐角，播放音乐时唱盘轻转、暖灯呼吸。"
        case .adult:  return "屋顶亮起柔和呼吸串灯，墙上钉起记录你们每次共听的声音明信片。"
        }
    }
}

// MARK: - 皮肤插槽与皮肤目录（原有 6 款 PNG 贴图 + 6 款代码绘制装扮）

enum CatSkinSlot: String, Codable, CaseIterable, Identifiable {
    case head = "头饰"
    case neck = "颈饰"
    case companion = "爪边摆件"

    var id: String { rawValue }
}

enum CatSkin: String, Codable, CaseIterable, Identifiable {
    case sageHeadphones = "sage_headphones"
    case forestScarf = "forest_scarf"
    case rainBucketHat = "rain_hat"
    case daisyClip = "daisy_clip"
    case cloudSleepCap = "cloud_sleep_cap"
    case retroRadio = "retro_radio"
    case cherryBeret = "cherry_beret"
    case skyBowtie = "sky_bowtie"
    case sunsetScarf = "sunset_scarf"
    case plushFish = "plush_fish"
    case nightLamp = "night_lamp"
    case meadowCrown = "meadow_crown"

    var id: String { rawValue }

    var usesBundleTexture: Bool {
        switch self {
        case .sageHeadphones, .forestScarf, .rainBucketHat, .daisyClip, .cloudSleepCap, .retroRadio:
            return true
        case .cherryBeret, .skyBowtie, .sunsetScarf, .plushFish, .nightLamp, .meadowCrown:
            return false
        }
    }

    var title: String {
        switch self {
        case .sageHeadphones: return "鼠尾草耳机"
        case .forestScarf:    return "森林针织围巾"
        case .rainBucketHat:  return "雨夜小黄帽"
        case .daisyClip:      return "清晨小雏菊"
        case .cloudSleepCap:  return "晚安云朵帽"
        case .retroRadio:     return "木质小音箱"
        case .cherryBeret:    return "暖陶贝雷帽"
        case .skyBowtie:      return "海盐小领结"
        case .sunsetScarf:    return "落日毛线巾"
        case .plushFish:      return "小鱼干玩偶"
        case .nightLamp:      return "暖光小夜灯"
        case .meadowCrown:    return "青草小花环"
        }
    }

    var subtitle: String {
        switch self {
        case .sageHeadphones: return "初始赠送 · 听歌同频呼吸"
        case .forestScarf:    return "共听礼盒可开出 · 或 8 鱼干兑换"
        case .rainBucketHat:  return "共听礼盒可开出 · 或 15 鱼干兑换"
        case .daisyClip:      return "共听礼盒可开出 · 或 20 鱼干兑换"
        case .cloudSleepCap:  return "共听礼盒可开出 · 或 25 鱼干兑换"
        case .retroRadio:     return "共听礼盒可开出 · 或 30 鱼干兑换"
        case .cherryBeret:    return "手账暖陶色调 · 或 12 鱼干兑换"
        case .skyBowtie:      return "清爽小领结 · 或 10 鱼干兑换"
        case .sunsetScarf:    return "睡前暖系围巾 · 或 18 鱼干兑换"
        case .plushFish:      return "抱在爪边的软玩偶 · 或 16 鱼干兑换"
        case .nightLamp:      return "柔和微光小摆件 · 或 22 鱼干兑换"
        case .meadowCrown:    return "林间轻盈花环 · 或 14 鱼干兑换"
        }
    }

    var slot: CatSkinSlot {
        switch self {
        case .sageHeadphones, .rainBucketHat, .daisyClip, .cloudSleepCap, .cherryBeret, .meadowCrown:
            return .head
        case .forestScarf, .skyBowtie, .sunsetScarf:
            return .neck
        case .retroRadio, .plushFish, .nightLamp:
            return .companion
        }
    }

    var icon: String {
        switch self {
        case .sageHeadphones: return "headphones"
        case .forestScarf:    return "wind"
        case .rainBucketHat:  return "cloud.rain.fill"
        case .daisyClip:      return "camera.macro"
        case .cloudSleepCap:  return "moon.zzz.fill"
        case .retroRadio:     return "radio.fill"
        case .cherryBeret:    return "crown.fill"
        case .skyBowtie:      return "bowtie.fill"
        case .sunsetScarf:    return "scarf"
        case .plushFish:      return "fish.fill"
        case .nightLamp:      return "lamp.desk.fill"
        case .meadowCrown:    return "leaf.fill"
        }
    }

    var textureName: String {
        switch self {
        case .sageHeadphones: return "skin_sageHeadphones"
        case .forestScarf:    return "skin_forestScarf"
        case .rainBucketHat:  return "skin_rainBucketHat"
        case .daisyClip:      return "skin_daisyClip"
        case .cloudSleepCap:  return "skin_cloudSleepCap"
        case .retroRadio:     return "skin_retroRadio"
        default:              return ""
        }
    }

    /// 整只猫咪一体渲染贴图（无悬浮贴图割裂感）
    var wholeCatTextureName: String? {
        switch self {
        case .sageHeadphones: return "whole_sageHeadphones"
        case .rainBucketHat:  return "whole_rainBucketHat"
        case .cloudSleepCap:  return "whole_cloudSleepCap"
        case .daisyClip:      return "whole_daisyClip"
        case .forestScarf:    return "whole_forestScarf"
        default:              return nil
        }
    }

    /// 纪念穿搭来源故事（无等级/金币门槛文案）
    var storySubtitle: String {
        switch self {
        case .sageHeadphones: return "初见那晚送给你的同频耳机"
        case .rainBucketHat:  return "雨天第一次推窗听雨的纪念"
        case .cloudSleepCap:  return "陪你一起关灯入睡的纪念"
        case .daisyClip:      return "清晨海边醒来夹在耳边"
        case .forestScarf:    return "在林间书桌专注满一小时"
        case .retroRadio:     return "调出第一套专属房间配方"
        default:              return subtitle
        }
    }

    static let commemorativeCatalog: [CatSkin] = [
        .sageHeadphones, .rainBucketHat, .cloudSleepCap,
        .daisyClip, .forestScarf, .retroRadio
    ]

    var fishCost: Int {
        switch self {
        case .sageHeadphones: return 0
        case .skyBowtie:      return 10
        case .forestScarf:    return 8
        case .cherryBeret:    return 12
        case .meadowCrown:    return 14
        case .rainBucketHat:  return 15
        case .plushFish:      return 16
        case .sunsetScarf:    return 18
        case .daisyClip:      return 20
        case .nightLamp:      return 22
        case .cloudSleepCap:  return 25
        case .retroRadio:     return 30
        }
    }
}

// MARK: 共听记忆小票

struct ListeningMemory: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var date: Date = Date()
    var sceneName: String
    var minutes: Int
    var wornSkinTitle: String
    var sourceRecordID: UUID? = nil
    var moodStamp: String? = nil
    var weatherSummary: String? = nil
    var note: String? = nil

    var effectiveStamp: String {
        if let moodStamp, !moodStamp.isEmpty { return moodStamp }
        switch BossScene.from(name: sceneName) {
        case .forest: return "专注"
        case .space, .snow: return "安眠"
        case .sea, .tram: return "放空"
        case .rain: return "松弛"
        }
    }

    var summaryLine: String {
        let weekday = DateFormatter()
        weekday.locale = Locale(identifier: "zh_CN")
        weekday.dateFormat = "EEE"
        let hour = Calendar.current.component(.hour, from: date)
        let daypart: String
        switch hour {
        case 5..<11: daypart = "早上"
        case 11..<14: daypart = "中午"
        case 14..<18: daypart = "下午"
        case 18..<23: daypart = "晚上"
        default: daypart = "夜里"
        }
        return "\(weekday.string(from: date))\(daypart) · 和橘子一起听了 \(max(1, minutes)) 分钟\(sceneName)"
    }
}

// MARK: 想念状态

enum NeglectState: String, Codable {
    case normal
    case lonely
    case messy

    var title: String {
        switch self {
        case .normal: return "安静陪你"
        case .lonely: return "在窗边想你"
        case .messy:  return "好久不见啦"
        }
    }
}

// MARK: 道具

enum PetItem: String, Codable, CaseIterable, Identifiable {
    case catFood = "猫粮"
    case snack = "小零食"
    case toy = "逗猫棒"
    case cleaning = "顺毛梳"

    var id: String { rawValue }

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
    var name: String = "橘子"
    var growth: Int = 0
    var mood: Double = 90
    var satiety: Double = 85
    var cleanliness: Double = 95
    var adoptedAt: Date = Date()
}

// MARK: 养成仓库

@MainActor
final class PetStore: ObservableObject {
    @Published private(set) var profile = PetProfile()
    @Published private(set) var fish: Int = 0
    @Published private(set) var inventory: [PetItem: Int] = [:]
    @Published private(set) var neglectState: NeglectState = .normal
    @Published private(set) var lastOpenAt: Date = Date()
    @Published private(set) var lastEvent: String = ""

    @Published private(set) var unlockedSkins: Set<CatSkin> = [.sageHeadphones]
    @Published private(set) var equippedSkins: [CatSkinSlot: CatSkin] = [.head: .sageHeadphones]
    @Published private(set) var pendingGiftCount: Int = 0
    @Published private(set) var totalListeningSeconds: Double = 0
    @Published private(set) var memories: [ListeningMemory] = []
    @Published private(set) var voiceStyle: OrangeVoiceStyle = .warm
    @Published var previewStageOverride: PetStage? = nil

    // 睡前热牛奶仪式与季风窗景陪伴礼遇（独立存储键，保留原存档兼容）
    @Published private(set) var milkSupporter: Bool = false
    @Published private(set) var milkServedTonight: Bool = false
    @Published private(set) var milkStage: Int = 0

    static let secondsPerFish: Double = 60
    static let secondsPerSkinDrop: Double = 900
    static let dailyCap = 60
    static let growthPerFish = 3
    static let starterInventory: [PetItem: Int] = [.catFood: 3, .snack: 3, .toy: 2, .cleaning: 2]

    private var earnedToday = 0
    private var earnDateKey: String = ""
    private var claimedDropMilestones = 0
    private let storageKey = "pet.system.v3.pngskins"
    private let milkSupporterKey = "pet.milk.supporter.v1"
    private let milkServedDayKey = "pet.milk.servedDay.v1"
    private let milkStageKey = "pet.milk.stage.v1"

    init() {
        restore()
        if let raw = UserDefaults.standard.string(forKey: "pet.voice.style"),
           let style = OrangeVoiceStyle(rawValue: raw) {
            voiceStyle = style
        }
        milkSupporter = UserDefaults.standard.bool(forKey: milkSupporterKey)
        milkStage = UserDefaults.standard.integer(forKey: milkStageKey)
        milkServedTonight = UserDefaults.standard.string(forKey: milkServedDayKey) == Self.todayKey
        applyNeglectIfNeeded()
    }

    func setVoiceStyle(_ style: OrangeVoiceStyle) {
        voiceStyle = style
        UserDefaults.standard.set(style.rawValue, forKey: "pet.voice.style")
        lastEvent = "橘子换成了「\(style.title)」的说话方式。"
        save()
    }

    var stage: PetStage {
        if let override = previewStageOverride {
            return override
        }
        var current = PetStage.infant
        for s in PetStage.allCases where profile.growth >= s.threshold {
            current = s
        }
        return current
    }

    var stageProgress: Double {
        guard let next = stage.next else { return 1 }
        let base = max(stage.threshold, min(profile.growth, next.threshold))
        let span = Double(max(1, next.threshold - stage.threshold))
        return min(1, max(0, Double(base - stage.threshold) / span))
    }

    func minutesToNextStage() -> Int? {
        guard let next = stage.next else { return nil }
        let remaining = max(0, next.threshold - profile.growth)
        return max(1, Int(ceil(Double(remaining) / Double(Self.growthPerFish))))
    }

    var remainingDailyFish: Int {
        max(0, Self.dailyCap - earnedToday)
    }

    var skinDropProgress: Double {
        if pendingGiftCount > 0 { return 1.0 }
        let remainder = totalListeningSeconds.truncatingRemainder(dividingBy: Self.secondsPerSkinDrop)
        return min(1.0, max(0.0, remainder / Self.secondsPerSkinDrop))
    }

    var minutesToNextSkinDrop: Int {
        if pendingGiftCount > 0 { return 0 }
        let remainder = totalListeningSeconds.truncatingRemainder(dividingBy: Self.secondsPerSkinDrop)
        let left = Self.secondsPerSkinDrop - remainder
        return max(1, Int(ceil(left / 60.0)))
    }

    var primaryWornSkinTitle: String {
        if let whole = primaryWholeCatSkin { return whole.title }
        if let head = equippedSkins[.head] { return head.title }
        if let neck = equippedSkins[.neck] { return neck.title }
        if let comp = equippedSkins[.companion] { return comp.title }
        return "原装毛绒"
    }

    var primaryWholeCatSkin: CatSkin? {
        if let head = equippedSkins[.head], head.wholeCatTextureName != nil {
            return head
        }
        if let neck = equippedSkins[.neck], neck.wholeCatTextureName != nil {
            return neck
        }
        return nil
    }

    var primaryWornOutfitTitle: String? {
        if let head = equippedSkins[.head] { return head.title }
        if let neck = equippedSkins[.neck] { return neck.title }
        return nil
    }

    var wornSummaryLine: String {
        switch (primaryWornOutfitTitle, equippedSkins[.companion]?.title) {
        case let (outfit?, companion?):
            return "\(profile.name)戴着\(outfit)，身旁是\(companion)"
        case let (outfit?, nil):
            return "\(profile.name)戴着\(outfit)"
        case let (nil, companion?):
            return "\(profile.name)身旁摆着\(companion)"
        case (nil, nil):
            return "\(profile.name)干干净净地蹲在窗边"
        }
    }

    func isEquipped(_ skin: CatSkin) -> Bool {
        equippedSkins[skin.slot] == skin
    }

    func toggleCommemorativeSkin(_ skin: CatSkin) {
        unlockedSkins.insert(skin)
        if equippedSkins[skin.slot] == skin {
            equippedSkins.removeValue(forKey: skin.slot)
            lastEvent = "\(profile.name)摘下了「\(skin.title)」。"
        } else {
            if skin.slot == .head || skin.slot == .neck {
                equippedSkins.removeValue(forKey: .head)
                equippedSkins.removeValue(forKey: .neck)
            }
            equippedSkins[skin.slot] = skin
            lastEvent = "\(profile.name)换上了「\(skin.title)」。"
        }
        save()
    }

    func recordSessionTicket(
        scene: BossScene,
        minutes: Int,
        moodStamp: String,
        weatherSummary: String?,
        note: String
    ) {
        let entry = ListeningMemory(
            date: Date(),
            sceneName: scene.name,
            minutes: max(1, minutes),
            wornSkinTitle: primaryWornOutfitTitle ?? "无配饰",
            sourceRecordID: nil,
            moodStamp: moodStamp,
            weatherSummary: weatherSummary,
            note: note
        )
        memories.insert(entry, at: 0)
        if memories.count > 24 {
            memories = Array(memories.prefix(24))
        }
        save()
    }

    func serveWarmMilkRitual() {
        milkStage = (milkStage + 1) % 3
        milkServedTonight = true
        UserDefaults.standard.set(milkStage, forKey: milkStageKey)
        UserDefaults.standard.set(Self.todayKey, forKey: milkServedDayKey)
        profile.mood = min(100, profile.mood + 5)
        lastEvent = "给\(profile.name)吹了吹热牛奶，今晚多留一盏暖窗。"
        save()
    }

    func unlockWarmMilkSupporter() {
        milkSupporter = true
        milkServedTonight = true
        milkStage = 1
        UserDefaults.standard.set(true, forKey: milkSupporterKey)
        UserDefaults.standard.set(Self.todayKey, forKey: milkServedDayKey)
        UserDefaults.standard.set(1, forKey: milkStageKey)
        lastEvent = "炉上的热牛奶已经常留好，冬日雪屋与深夜电车也为你敞开了。"
        save()
    }

    func toggleEquip(_ skin: CatSkin) {
        guard unlockedSkins.contains(skin) else { return }
        if equippedSkins[skin.slot] == skin {
            equippedSkins.removeValue(forKey: skin.slot)
            lastEvent = "\(profile.name)摘下了「\(skin.title)」，甩了甩毛茸茸的耳朵。"
        } else {
            equippedSkins[skin.slot] = skin
            lastEvent = "\(profile.name)换上了「\(skin.title)」，开心地眯起眼睛！"
        }
        save()
    }

    @discardableResult
    func unlockWithFish(_ skin: CatSkin) -> Bool {
        if unlockedSkins.contains(skin) {
            toggleEquip(skin)
            return true
        }
        guard fish >= skin.fishCost else {
            lastEvent = "还差 \(skin.fishCost - fish) 个小鱼干就能兑换「\(skin.title)」啦，继续听会儿歌吧。"
            return false
        }
        fish -= skin.fishCost
        unlockedSkins.insert(skin)
        equippedSkins[skin.slot] = skin
        profile.mood = min(100, profile.mood + 6)
        lastEvent = "兑换成功！\(profile.name)立刻戴上了「\(skin.title)」。"
        save()
        return true
    }

    @discardableResult
    func claimSkinDrop() -> CatSkin? {
        guard pendingGiftCount > 0 else { return nil }
        pendingGiftCount -= 1

        if let nextLocked = CatSkin.allCases.first(where: { !unlockedSkins.contains($0) }) {
            unlockedSkins.insert(nextLocked)
            equippedSkins[nextLocked.slot] = nextLocked
            profile.mood = min(100, profile.mood + 8)
            profile.growth += 25
            lastEvent = "拆开共听礼盒！获得新皮肤「\(nextLocked.title)」，\(profile.name)当场试穿给你看。"
            save()
            return nextLocked
        } else {
            fish += 10
            inventory[.snack, default: 0] += 1
            profile.growth += 30
            lastEvent = "全套皮肤已集齐！礼盒开出了 10 个小鱼干和 1 份小零食。"
            save()
            return nil
        }
    }

    #if DEBUG
    func simulateGiftDropForDemo() {
        pendingGiftCount += 1
        lastEvent = "叮！听歌陪伴攒满一圈，掉落了 1 个新皮肤礼盒！"
        save()
    }
    #endif

    private func restore() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let saved = try? JSONDecoder().decode(SavedState.self, from: data) else {
            inventory = Self.starterInventory
            unlockedSkins = [.sageHeadphones]
            equippedSkins = [.head: .sageHeadphones]
            pendingGiftCount = 0
            memories = []
            save()
            return
        }
        profile = saved.profile
        if profile.name == "小猫" { profile.name = "橘子" }
        fish = saved.fish
        inventory = saved.inventory
        neglectState = saved.neglectState
        lastOpenAt = saved.lastOpenAt
        earnedToday = saved.earnedToday
        earnDateKey = saved.earnDateKey
        unlockedSkins = saved.unlockedSkins.isEmpty ? [.sageHeadphones] : saved.unlockedSkins
        equippedSkins = saved.equippedSkins
        pendingGiftCount = saved.pendingGiftCount
        totalListeningSeconds = saved.totalListeningSeconds
        claimedDropMilestones = Int(saved.totalListeningSeconds / Self.secondsPerSkinDrop)
        memories = saved.memories
        if earnDateKey != Self.todayKey {
            earnedToday = 0
            earnDateKey = Self.todayKey
        }
    }

    private func save() {
        let state = SavedState(
            profile: profile,
            fish: fish,
            inventory: inventory,
            neglectState: neglectState,
            lastOpenAt: lastOpenAt,
            earnedToday: earnedToday,
            earnDateKey: earnDateKey,
            unlockedSkins: unlockedSkins,
            equippedSkins: equippedSkins,
            pendingGiftCount: pendingGiftCount,
            totalListeningSeconds: totalListeningSeconds,
            claimedDropMilestones: claimedDropMilestones,
            memories: memories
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
        var unlockedSkins: Set<CatSkin>
        var equippedSkins: [CatSkinSlot: CatSkin]
        var pendingGiftCount: Int
        var totalListeningSeconds: Double
        var claimedDropMilestones: Int
        var memories: [ListeningMemory]
    }

    private static var todayKey: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    func applyNeglectIfNeeded() {
        let hours = Date().timeIntervalSince(lastOpenAt) / 3600
        var changed = false

        if hours >= 48 {
            neglectState = .messy
            profile.mood = max(80, profile.mood)
            profile.cleanliness = max(90, profile.cleanliness)
            lastEvent = voiceStyle.welcomeBack
            changed = true
        } else if hours >= 24 {
            neglectState = .lonely
            profile.mood = max(84, profile.mood)
            lastEvent = "昨天没见，\(profile.name)把最暖的阳光垫子给你留着呢。"
            changed = true
        } else if neglectState != .normal {
            neglectState = .normal
            changed = true
        }

        lastOpenAt = Date()
        if changed { save() }
    }

    func syncListeningEarnings(history: [ListeningRecord], currentSceneName: String = "此刻声景") {
        var didChange = false
        var didDropGift = false
        let allSeconds = history.reduce(0.0) { $0 + $1.seconds }
        if allSeconds > totalListeningSeconds + 0.5 {
            totalListeningSeconds = allSeconds
            didChange = true
            let milestones = Int(allSeconds / Self.secondsPerSkinDrop)
            if milestones > claimedDropMilestones {
                let newBoxes = milestones - claimedDropMilestones
                claimedDropMilestones = milestones
                pendingGiftCount += newBoxes
                didDropGift = true
                lastEvent = "陪\(profile.name)听歌满 \(milestones * 15) 分钟，掉落了新皮肤礼盒！"
            }
        }

        if syncListeningMemories(history: history, fallbackSceneName: currentSceneName) {
            didChange = true
        }

        let today = Calendar.current.startOfDay(for: Date())
        let secondsToday = history
            .filter { $0.date >= today }
            .reduce(0.0) { $0 + $1.seconds }
        let totalEarned = min(Self.dailyCap, Int(secondsToday / Self.secondsPerFish))
        guard totalEarned > earnedToday else {
            if didChange { save() }
            return
        }

        let delta = totalEarned - earnedToday
        earnedToday = totalEarned
        earnDateKey = Self.todayKey
        fish += delta
        profile.growth += delta * Self.growthPerFish
        profile.mood = min(100, profile.mood + Double(delta) * 0.6)
        neglectState = .normal

        if !didDropGift {
            lastEvent = "共听攒下 \(delta) 个小鱼干，\(profile.name)眯着眼听得很入迷。"
        }
        save()
    }

    private func syncListeningMemories(history: [ListeningRecord], fallbackSceneName: String) -> Bool {
        var changed = false
        for record in history where record.seconds >= 60 {
            let sceneName: String
            if let track = SoundTrack.all.first(where: { $0.id == record.trackID }),
               let scene = BossScene.allCases.first(where: { $0.categoryID == track.category }) {
                sceneName = scene.name
            } else {
                sceneName = fallbackSceneName
            }

            let targetMinutes = max(1, Int(record.seconds / 60))
            if let index = memories.firstIndex(where: { $0.sourceRecordID == record.id }) {
                if memories[index].minutes != targetMinutes || memories[index].sceneName != sceneName {
                    memories[index].minutes = targetMinutes
                    memories[index].sceneName = sceneName
                    changed = true
                }
            } else {
                memories.insert(
                    ListeningMemory(
                        date: record.date,
                        sceneName: sceneName,
                        minutes: targetMinutes,
                        wornSkinTitle: primaryWornSkinTitle,
                        sourceRecordID: record.id
                    ),
                    at: 0
                )
                changed = true
            }
        }
        if changed {
            memories.sort { $0.date > $1.date }
            if memories.count > 12 { memories = Array(memories.prefix(12)) }
        }
        return changed
    }

    func pat() {
        profile.mood = min(100, profile.mood + 3)
        neglectState = .normal
        lastEvent = "轻轻摸了摸\(profile.name)，它发出呼噜呼噜的声音蹭你的指尖。"
        save()
    }

    func playWithWand() {
        profile.mood = min(100, profile.mood + 10)
        profile.growth += 2
        neglectState = .normal
        lastEvent = "\(profile.name)扑向毛线球，开心地打了个滚。"
        save()
    }

    func playAlone() {
        profile.mood = min(100, profile.mood + 5)
        lastEvent = "\(profile.name)自己拨弄着地上的毛线球玩了一会儿。"
        save()
    }

    func useLitter() {
        lastEvent = "\(profile.name)伸了个懒腰，又乖乖坐回阳光下。"
        save()
    }

    func purr() {
        profile.mood = min(100, profile.mood + 4)
        neglectState = .normal
        lastEvent = "\(profile.name)贴在屏幕边打呼噜，陪你一起慢慢放松。"
        save()
    }

    @discardableResult
    func useItem(_ item: PetItem) -> Bool {
        guard inventory[item, default: 0] > 0 else {
            lastEvent = "还没有\(item.rawValue)啦，陪它听会儿歌就会掉落。"
            return false
        }
        inventory[item, default: 0] -= 1

        switch item {
        case .catFood:
            profile.satiety = min(100, profile.satiety + 25)
            profile.mood = min(100, profile.mood + 6)
            lastEvent = "\(profile.name)大口吃掉猫粮，满足地舔了舔白胡须。"
        case .snack:
            profile.mood = min(100, profile.mood + 12)
            profile.satiety = min(100, profile.satiety + 8)
            lastEvent = "小零食让\(profile.name)琥珀色的大眼睛都亮了起来！"
        case .toy:
            profile.mood = min(100, profile.mood + 15)
            lastEvent = "\(profile.name)追着逗猫棒跳来跳去，尾巴高高翘起。"
        case .cleaning:
            profile.cleanliness = min(100, profile.cleanliness + 30)
            profile.mood = min(100, profile.mood + 8)
            lastEvent = "顺完毛后，\(profile.name)蓬松得像一团刚晒过太阳的云朵。"
        }

        profile.growth += 8
        neglectState = .normal
        save()
        return true
    }

    #if DEBUG
    func debugReset() {
        profile = PetProfile()
        fish = 0
        inventory = Self.starterInventory
        neglectState = .normal
        lastOpenAt = Date()
        earnedToday = 0
        earnDateKey = Self.todayKey
        unlockedSkins = [.sageHeadphones]
        equippedSkins = [.head: .sageHeadphones]
        pendingGiftCount = 0
        totalListeningSeconds = 0
        claimedDropMilestones = 0
        memories = []
        previewStageOverride = nil
        lastEvent = "已重置养成与皮肤数据。"
        save()
    }
    #endif
}

// MARK: - 首页宠物状态条

struct PetStatusBar: View {
    @EnvironmentObject private var store: PetStore

    var body: some View {
        HStack(spacing: 12) {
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

            bar(label: "饱", value: store.profile.satiety, icon: "fork.knife")
            bar(label: "心", value: store.profile.mood, icon: "heart.fill")
            bar(label: "衣", value: Double(store.unlockedSkins.count) / Double(CatSkin.allCases.count) * 100, icon: "tshirt.fill")

            Spacer(minLength: 2)

            Text("Lv.\(store.stage.rawValue + 1) \(store.stage.title)")
                .font(.bodyFont(11, weight: .medium))
                .foregroundStyle(Palette.sage)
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
                .foregroundStyle(Palette.text.opacity(0.6))
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.text.opacity(0.12))
                    Capsule().fill(Palette.sage).frame(width: geo.size.width * min(1, max(0.08, value / 100)))
                }
            }
            .frame(width: 34, height: 5)
        }
        .accessibilityLabel("\(label) \(Int(value))")
    }
}
