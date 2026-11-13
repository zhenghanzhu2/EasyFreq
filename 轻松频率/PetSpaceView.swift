import SwiftUI

// MARK: - 宠物空间页：状态总览 + 喂食背包 + 成长详情

struct PetSpaceView: View {
    @EnvironmentObject private var store: PetStore
    let onOpenScenes: () -> Void

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                petCard
                statusCard
                growthCard
                careCard
                if !store.lastEvent.isEmpty {
                    eventRow
                }
                scenesEntry
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            .padding(.bottom, 24)
        }
        .background(Palette.background)
    }

    // 与首页使用同一模型的静帧，头像无需再运行一套动画。
    private static let catPortrait: Image = {
        if let url = Bundle.main.url(forResource: "kitten_poster", withExtension: "png", subdirectory: "Photoreal"),
           let photo = UIImage(contentsOfFile: url.path) {
            return Image(uiImage: photo)
        }
        return bundleArtwork("KittenHero")
    }()

    // MARK: 宠物卡

    private var petCard: some View {
        HStack(spacing: 14) {
            Self.catPortrait
                .resizable()
                .scaledToFit()
                .frame(width: 72, height: 72)
                .background(Palette.surface.opacity(0.5), in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(store.profile.name)
                    .font(.bodyFont(18, weight: .semibold))
                    .foregroundStyle(Palette.text)
                HStack(spacing: 6) {
                    Text("Lv.\(store.stage.rawValue + 1) \(store.stage.title)")
                        .font(.bodyFont(12, weight: .medium))
                        .foregroundStyle(Palette.sage)
                    Text(moodText)
                        .font(.bodyFont(12))
                        .foregroundStyle(Palette.text.opacity(0.6))
                }
            }
            Spacer()
            HStack(spacing: 4) {
                Image(systemName: "fish.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.sage)
                Text("\(store.fish)")
                    .font(.bodyFont(14, weight: .semibold))
                    .foregroundStyle(Palette.text)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Palette.surface.opacity(0.5), in: Capsule())
            .overlay(Capsule().stroke(Palette.border, lineWidth: 1))
            .accessibilityLabel("鱼干 \(store.fish) 个")
        }
        .padding(16)
        .background(cardBG, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var moodText: String {
        switch store.neglectState {
        case .messy: return "需要照顾"
        case .lonely: return "有点想你"
        case .normal: return store.profile.mood >= 70 ? "心情不错" : "有点蔫蔫的"
        }
    }

    // MARK: 状态卡

    private var statusCard: some View {
        VStack(spacing: 12) {
            statusRow(icon: "fork.knife", label: "饱食", value: store.profile.satiety, color: Palette.sage)
            statusRow(icon: "heart.fill", label: "心情", value: store.profile.mood, color: Palette.peach)
            statusRow(icon: "sparkles", label: "清洁", value: store.profile.cleanliness, color: Palette.green)
        }
        .padding(16)
        .background(cardBG, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func statusRow(icon: String, label: String, value: Double, color: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundStyle(color)
                .frame(width: 20)
            Text(label)
                .font(.bodyFont(12))
                .foregroundStyle(Palette.text.opacity(0.65))
                .frame(width: 30, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.text.opacity(0.1))
                    Capsule().fill(color).frame(width: max(8, geo.size.width * value / 100))
                }
            }
            .frame(height: 8)
            Text("\(Int(value))")
                .font(.bodyFont(11, weight: .medium))
                .foregroundStyle(Palette.text.opacity(0.6))
                .frame(width: 26, alignment: .trailing)
        }
    }

    // MARK: 成长卡

    private var growthCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("成长进度")
                    .font(.bodyFont(13, weight: .medium))
                    .foregroundStyle(Palette.text)
                Spacer()
                if let mins = store.minutesToNextStage() {
                    Text("距离\(store.stage.next?.title ?? "")还需 \(mins) 分钟")
                        .font(.bodyFont(11))
                        .foregroundStyle(Palette.text.opacity(0.55))
                } else {
                    Text("已完全长大")
                        .font(.bodyFont(11))
                        .foregroundStyle(Palette.sage)
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.text.opacity(0.1))
                    Capsule().fill(Palette.sage).frame(width: max(8, geo.size.width * store.stageProgress))
                }
            }
            .frame(height: 10)

            // 阶段时间线
            HStack(spacing: 0) {
                ForEach(PetStage.allCases) { stage in
                    VStack(spacing: 6) {
                        ZStack {
                            Circle()
                                .fill(nodeColor(stage))
                                .frame(width: 22, height: 22)
                            if stage.rawValue < store.stage.rawValue {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(Palette.background)
                            } else if stage == store.stage {
                                Text("\(stage.rawValue + 1)")
                                    .font(.bodyFont(11, weight: .bold))
                                    .foregroundStyle(Palette.background)
                            } else {
                                Text("\(stage.rawValue + 1)")
                                    .font(.bodyFont(11))
                                    .foregroundStyle(Palette.text.opacity(0.5))
                            }
                        }
                        Text(stage.title)
                            .font(.bodyFont(10, weight: stage == store.stage ? .medium : .regular))
                            .foregroundStyle(stage.rawValue <= store.stage.rawValue ? Palette.text : Palette.text.opacity(0.45))
                        Text("\(stage.threshold)")
                            .font(.bodyFont(9))
                            .foregroundStyle(Palette.text.opacity(0.4))
                    }
                    .frame(maxWidth: .infinity)
                    if stage != PetStage.allCases.last {
                        Rectangle()
                            .fill(Palette.border)
                            .frame(width: 12, height: 1)
                            .padding(.bottom, 26)
                    }
                }
            }
        }
        .padding(16)
        .background(cardBG, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func nodeColor(_ stage: PetStage) -> Color {
        if stage.rawValue < store.stage.rawValue { return Palette.sage }
        if stage == store.stage { return Palette.sage }
        return Palette.text.opacity(0.18)
    }

    // MARK: 喂食/照顾

    private var careCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("照顾它")
                .font(.bodyFont(13, weight: .medium))
                .foregroundStyle(Palette.text)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                careButton(item: .catFood, actionName: "喂食")
                careButton(item: .snack, actionName: "喂零食")
                careButton(item: .toy, actionName: "陪玩")
                careButton(item: .cleaning, actionName: "清洁")
            }
        }
        .padding(16)
        .background(cardBG, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func careButton(item: PetItem, actionName: String) -> some View {
        let count = store.inventory[item, default: 0]
        return Button {
            store.useItem(item)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: item.icon)
                    .font(.system(size: 17))
                    .foregroundStyle(count > 0 ? Palette.sage : Palette.text.opacity(0.3))
                    .frame(width: 30, height: 30)
                    .background(Palette.surface.opacity(0.5), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(actionName)
                        .font(.bodyFont(13, weight: .medium))
                        .foregroundStyle(count > 0 ? Palette.text : Palette.text.opacity(0.4))
                    Text(item.rawValue + " ×\(count)")
                        .font(.bodyFont(10))
                        .foregroundStyle(Palette.text.opacity(count > 0 ? 0.55 : 0.3))
                }
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Palette.background.opacity(0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(count == 0)
        .opacity(count == 0 ? 0.6 : 1)
    }

    // MARK: 回执与入口

    private var eventRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "pawprint.fill")
                .font(.system(size: 12))
                .foregroundStyle(Palette.sage)
            Text(store.lastEvent)
                .font(.bodyFont(12))
                .foregroundStyle(Palette.text.opacity(0.7))
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Palette.sage.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var scenesEntry: some View {
        Button(action: onOpenScenes) {
            HStack(spacing: 10) {
                Image(systemName: "music.note.house.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(Palette.sage)
                Text("陪它听的声音")
                    .font(.bodyFont(13, weight: .medium))
                    .foregroundStyle(Palette.text)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.text.opacity(0.4))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(cardBG, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("陪它听的声音，选择场景音乐")
    }

    private var cardBG: some ShapeStyle {
        Palette.surface.opacity(0.55)
    }
}
