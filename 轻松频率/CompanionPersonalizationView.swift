import SwiftUI

enum OrangeVoiceStyle: String, CaseIterable, Identifiable {
    case quiet
    case warm
    case playful

    var id: String { rawValue }

    var title: String {
        switch self {
        case .quiet: "安静陪伴"
        case .warm: "温柔鼓励"
        case .playful: "轻松活泼"
        }
    }

    var detail: String {
        switch self {
        case .quiet: "少说一点，只在需要回应时轻轻出现。"
        case .warm: "多一句安慰，但不说教，也不催促。"
        case .playful: "偶尔卖个萌，让共听多一点小表情。"
        }
    }

    var purrLines: [String] {
        switch self {
        case .quiet:
            ["我在这里，安静陪你。", "不用说什么，我们一起待一会儿。", "呼噜呼噜，今天辛苦啦。"]
        case .warm:
            ["已经做得很好啦，先靠一会儿吧。", "不用勉强打起精神，在这里怎么待着都可以。", "有你在旁边，连呼吸都松快起来啦 ♪"]
        case .playful:
            ["呼噜呼噜……再摸一下也可以哦 ♥", "今天的你也很可爱，喵。", "帽子戴好啦，一起去听下一首吧 ♪"]
        }
    }

    var welcomeBack: String {
        switch self {
        case .quiet: "你回来啦，我一直在这里。"
        case .warm: "你回来啦！我一直在窗边等你，今天也辛苦了。"
        case .playful: "你终于回来啦！橘子都想你啦，快来一起听歌。"
        }
    }
}

struct CompanionPersonalizationView: View {
    @EnvironmentObject private var petStore: PetStore

    var body: some View {
        SettingsDetailView(title: "橘子与里程碑") {
            SettingsSection(title: "橘子的语气") {
                ForEach(OrangeVoiceStyle.allCases) { style in
                    Button {
                        petStore.setVoiceStyle(style)
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(style.title)
                                    .font(.bodyFont(15, weight: .semibold))
                                    .foregroundStyle(Palette.text)
                                Text(style.detail)
                                    .font(.bodyFont(12))
                                    .foregroundStyle(Palette.muted)
                                    .lineSpacing(3)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 8)
                            if petStore.voiceStyle == style {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Palette.sage)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 13)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressFeedback)
                    .accessibilityAddTraits(petStore.voiceStyle == style ? .isSelected : [])
                }
            }

            SettingsSection(title: "共同里程碑") {
                ForEach(milestones) { milestone in
                    HStack(spacing: 12) {
                        Image(systemName: milestone.achieved ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 20))
                            .foregroundStyle(milestone.achieved ? Palette.sage : Palette.muted.opacity(0.55))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(milestone.title)
                                .font(.bodyFont(14, weight: .medium))
                                .foregroundStyle(Palette.text)
                            Text(milestone.detail)
                                .font(.bodyFont(11))
                                .foregroundStyle(Palette.muted)
                                .lineSpacing(3)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }

            SettingsNote(text: "里程碑没有截止日期，也没有连续打卡。你们走到这里，就已经很好。")
        }
    }

    private struct Milestone: Identifiable {
        let id: String
        let title: String
        let detail: String
        let achieved: Bool
    }

    private var milestones: [Milestone] {
        let visitedCount = petStore.visitedSceneNames.union(petStore.memories.map(\.sceneName)).count
        let totalMinutes = Int(petStore.totalListeningSeconds / 60)
        let hasFirstMemory = petStore.hasEverRecordedMemory || !petStore.memories.isEmpty
        let collectedSkins = petStore.unlockedSkins.count
        let totalSkins = CatSkin.allCases.count
        let scenesDetail = visitedCount >= 4
            ? "已留下 \(visitedCount)/\(BossScene.allCases.count) 个声景的回忆"
            : "当前 \(visitedCount)/4 个声景"

        return [
            Milestone(
                id: "first",
                title: "第一张共听小票",
                detail: hasFirstMemory ? "你们已经留下了第一段共同记忆。" : "从下一次共听开始。",
                achieved: hasFirstMemory
            ),
            Milestone(
                id: "hundred",
                title: "一起听了 100 分钟",
                detail: "当前 \(totalMinutes) 分钟 · 不设期限",
                achieved: totalMinutes >= 100
            ),
            Milestone(
                id: "skins",
                title: "收集 3 款皮肤",
                detail: "当前 \(collectedSkins)/\(totalSkins) 款",
                achieved: collectedSkins >= 3
            ),
            Milestone(
                id: "scenes",
                title: "四个声景都有共同回忆",
                detail: scenesDetail,
                achieved: visitedCount >= 4
            )
        ]
    }
}
