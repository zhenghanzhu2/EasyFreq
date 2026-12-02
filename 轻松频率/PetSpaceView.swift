import SwiftUI

// MARK: - 宠物空间页：2D 换装预览 + 成长阶段房间解锁路线 + 温暖照顾 + 共听记忆

struct PetSpaceView: View {
    @EnvironmentObject private var store: PetStore
    @EnvironmentObject private var player: CalmPlayer
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// 作为首页名牌与“我的”摘要卡的独立详情页使用。
    var onClose: (() -> Void)? = nil
    @State private var activeSheet: PetSpaceSheet?

    private enum PetSpaceSheet: String, Identifiable {
        case wardrobe
        case roomExport

        var id: String { rawValue }
    }

    var body: some View {
        ResponsiveScrollView(showsIndicators: false) {
            LazyVStack(spacing: 14) {
                petCard
                if store.pendingGiftCount > 0 {
                    giftDropCard
                }
                wardrobeEntryCard
                growthRoadmapCard
                careCard
                if !store.memories.isEmpty {
                    memoriesCard
                }
                if !store.lastEvent.isEmpty {
                    eventRow
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            .padding(.bottom, 24)
        }
        .background(Palette.background)
        .navigationTitle("橘子空间")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    activeSheet = .roomExport
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("分享我们的房间")
                if let onClose {
                    Button("完成", action: onClose)
                }
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .wardrobe:
                CatWardrobeSheet()
                    .environmentObject(store)
                    .presentationDetents([.medium, .large])
            case .roomExport:
                RoomExportView()
                    .environmentObject(store)
                    .environmentObject(player)
                    .presentationDetents([.large])
            }
        }
    }

    // MARK: 宠物名片（统一使用 2D Mikan 橘白猫 + 已穿戴皮肤）

    private var petCard: some View {
        let fishBadge = HStack(spacing: 4) {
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
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(store.fish) 个小鱼干")

        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 14) {
                        MikanWholeCatSprite(
                            poseName: "KittenHero",
                            equipped: store.equippedSkins,
                            spriteSize: 74,
                            isPlaying: false,
                            compactThumbnail: true
                        )
                        .background(Palette.surface.opacity(0.5), in: Circle())
                        .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(store.profile.name)
                                .font(.bodyFont(18, weight: .semibold))
                                .foregroundStyle(Palette.text)
                            Text("Lv.\(store.stage.rawValue + 1) \(store.stage.title) · \(store.primaryWornSkinTitle)")
                                .font(.bodyFont(12, weight: .medium))
                                .foregroundStyle(Palette.sage)
                        }
                        Spacer(minLength: 0)
                    }
                    fishBadge
                }
            } else {
                HStack(spacing: 14) {
                    MikanWholeCatSprite(
                        poseName: "KittenHero",
                        equipped: store.equippedSkins,
                        spriteSize: 74,
                        isPlaying: false,
                        compactThumbnail: true
                    )
                    .background(Palette.surface.opacity(0.5), in: Circle())
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(store.profile.name)
                            .font(.bodyFont(18, weight: .semibold))
                            .foregroundStyle(Palette.text)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Lv.\(store.stage.rawValue + 1) \(store.stage.title)")
                                .font(.bodyFont(12, weight: .medium))
                                .foregroundStyle(Palette.sage)
                            Text(store.primaryWornSkinTitle)
                                .font(.bodyFont(12))
                                .foregroundStyle(Palette.text.opacity(0.65))
                        }
                    }
                    Spacer()
                    fishBadge
                }
            }
        }
        .padding(16)
        .background(cardBG, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    // MARK: 共听礼盒掉落卡

    private var giftDropCard: some View {
        Button {
            HapticFeedback.light()
            _ = store.claimSkinDrop()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "gift.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(Palette.paperButtonInk)
                    .frame(width: 40, height: 40)
                    .background(Palette.paperButtonFill, in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text("有 \(store.pendingGiftCount) 个共听礼盒待拆开")
                        .font(.bodyFont(14, weight: .semibold))
                        .foregroundStyle(Palette.text)
                    Text("陪橘子听歌掉落的惊喜 · 轻点拆开")
                        .font(.bodyFont(11.5))
                        .foregroundStyle(Palette.sage)
                }
                .multilineTextAlignment(.leading)

                Spacer()
                Image(systemName: "sparkles")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.sage)
            }
            .padding(16)
            .background(cardBG, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Palette.sage.opacity(0.45), lineWidth: 1.2)
            )
        }
        .buttonStyle(.pressFeedback)
    }

    // MARK: 听歌送皮肤衣橱卡

    private var wardrobeEntryCard: some View {
        Button {
            activeSheet = .wardrobe
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "tshirt.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(Palette.background)
                    .frame(width: 40, height: 40)
                    .background(Palette.sage, in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text("小猫衣橱（听歌掉落 & 鱼干兑换）")
                        .font(.bodyFont(14, weight: .semibold))
                        .foregroundStyle(Palette.text)
                    Text("已解锁 \(store.unlockedSkins.count)/\(CatSkin.allCases.count) 款穿搭 · 自由混搭")
                        .font(.bodyFont(11.5))
                        .foregroundStyle(Palette.text.opacity(0.62))
                }
                .multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.text.opacity(0.45))
            }
            .padding(16)
            .background(cardBG, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.pressFeedback)
    }

    // MARK: 成长阶段与首页解锁路线卡

    private var growthRoadmapCard: some View {
        let title = Text("成长与房间解锁")
            .font(.bodyFont(13.5, weight: .semibold))
            .foregroundStyle(Palette.text)
        let progress = Group {
            if let mins = store.minutesToNextStage() {
                Text("再共听 \(mins) 分钟升至\(store.stage.next?.title ?? "")")
                    .font(.bodyFont(11))
                    .foregroundStyle(Palette.sage)
            } else {
                Text("全屋场景已全部解锁")
                    .font(.bodyFont(11))
                    .foregroundStyle(Palette.sage)
            }
        }

        return VStack(alignment: .leading, spacing: 12) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    title
                    progress
                }
            } else {
                HStack {
                    title
                    Spacer()
                    progress
                }
            }

            ForEach(PetStage.allCases) { st in
                let unlocked = st.rawValue <= store.stage.rawValue
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: unlocked ? "checkmark.circle.fill" : "lock.circle")
                        .font(.system(size: 16))
                        .foregroundStyle(unlocked ? Palette.sage : Palette.muted)
                        .padding(.top, 1)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Lv.\(st.rawValue + 1) \(st.title) · \(st.unlockHeadline)")
                            .font(.bodyFont(12.5, weight: st == store.stage ? .semibold : .medium))
                            .foregroundStyle(unlocked ? Palette.text : Palette.muted)
                        Text(st.unlockDetail)
                            .font(.bodyFont(11))
                            .foregroundStyle(Palette.muted)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 3)
            }
        }
        .padding(16)
        .background(cardBG, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    // MARK: 温暖日常互动

    private var careCard: some View {
        let columns = dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.flexible()), GridItem(.flexible())]
        return VStack(alignment: .leading, spacing: 12) {
            Text("日常亲密互动")
                .font(.bodyFont(13.5, weight: .semibold))
                .foregroundStyle(Palette.text)
            LazyVGrid(columns: columns, spacing: 10) {
                careButton(item: .catFood, actionName: "喂猫粮")
                careButton(item: .snack, actionName: "投喂小零食")
                careButton(item: .toy, actionName: "逗猫棒陪玩")
                careButton(item: .cleaning, actionName: "温柔顺毛")
            }
        }
        .padding(16)
        .background(cardBG, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func careButton(item: PetItem, actionName: String) -> some View {
        let count = store.inventory[item, default: 0]
        let available = count > 0
        let canBuyWithFish = !available && store.fish >= PetStore.careItemFishCost
        let interactive = available || canBuyWithFish
        return Button {
            HapticFeedback.light()
            if available {
                store.useItem(item)
            } else {
                store.buyAndUseItemWithFish(item)
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: item.icon)
                    .font(.system(size: 16))
                    .foregroundStyle(interactive ? Palette.sage : Palette.muted)
                    .frame(width: 30, height: 30)
                    .background(Palette.surface.opacity(interactive ? 0.5 : 0.35), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(actionName)
                        .font(.bodyFont(12.5, weight: .medium))
                        .foregroundStyle(interactive ? Palette.text : Palette.muted)
                    if available {
                        Text(item.rawValue + " ×\(count)")
                            .font(.bodyFont(10))
                            .foregroundStyle(Palette.text.opacity(0.55))
                            .lineLimit(1)
                    } else if canBuyWithFish {
                        Text("\(PetStore.careItemFishCost) 鱼干补充")
                            .font(.bodyFont(10, weight: .medium))
                            .foregroundStyle(Palette.sage)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    } else {
                        Text("听歌或 \(PetStore.careItemFishCost) 鱼干")
                            .font(.bodyFont(10))
                            .foregroundStyle(Palette.muted.opacity(0.82))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxHeight: .infinity)
            .background(Palette.background.opacity(0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(canBuyWithFish ? Palette.sage.opacity(0.45) : Palette.border, lineWidth: 1))
        }
        .buttonStyle(.pressFeedback)
        .disabled(!interactive)
    }

    // MARK: 共听记忆小票卡

    private var memoriesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("共听记忆小票")
                .font(.bodyFont(13.5, weight: .semibold))
                .foregroundStyle(Palette.text)
            ForEach(store.memories.prefix(3)) { mem in
                HStack(spacing: 8) {
                    Image(systemName: "ticket.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.peach)
                        .accessibilityHidden(true)
                    Text(mem.summaryLine)
                        .font(.bodyFont(11.5))
                        .foregroundStyle(Palette.text.opacity(0.78))
                    Spacer()
                }
                .padding(.vertical, 3)
            }
        }
        .padding(16)
        .background(cardBG, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var eventRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "pawprint.fill")
                .font(.system(size: 12))
                .foregroundStyle(Palette.sage)
            Text(store.lastEvent)
                .font(.bodyFont(12))
                .foregroundStyle(Palette.text.opacity(0.75))
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Palette.sage.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }


    private var cardBG: some ShapeStyle {
        Palette.surface.opacity(0.55)
    }
}
