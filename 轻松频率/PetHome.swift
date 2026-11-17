import SwiftUI

// MARK: - 新版养成首页组件（参考：猫咪场景大图 + 底部信息卡）

/// 从 Bundle 加载图片资源（带内存缓存：避免逐帧动画时反复读盘造成卡顿）
private let artworkCache = NSCache<NSString, UIImage>()

func bundleArtwork(_ name: String) -> Image {
    if let cached = artworkCache.object(forKey: name as NSString) {
        return Image(uiImage: cached)
    }
    for ext in ["png", "jpg"] {
        if let url = Bundle.main.url(forResource: name, withExtension: ext),
           let ui = UIImage(contentsOfFile: url.path) {
            artworkCache.setObject(ui, forKey: name as NSString)
            return Image(uiImage: ui)
        }
    }
    return Image(systemName: "photo")
}

// MARK: 问候与自动心情

enum HomeGreeting {
    static var parts: (String, String) {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case 5..<11: return ("早上好", "今天也辛苦了")
        case 11..<14: return ("中午好", "记得松松肩膀")
        case 14..<18: return ("下午好", "今天也辛苦了")
        case 18..<23: return ("晚上好", "今天辛苦了")
        default: return ("夜深了", "把紧绷轻轻放下吧")
        }
    }

    /// 按时段自动选心情（不在首页让用户做选择）
    static var autoMood: Mood {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case 21..<24, 0..<6: return .sleep
        case 9..<18: return .focus
        default: return .relax
        }
    }
}

// MARK: 可互动猫咪


// MARK: 猫咪名牌（右上角：名字 · 阶段）

struct PetNamePlate: View {
    @EnvironmentObject private var store: PetStore

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "pawprint.fill")
                .font(.system(size: 12))
            Text("\(store.profile.name) · \(store.stage.title)")
                .font(.bodyFont(12, weight: .medium))
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
        }
        .foregroundStyle(Palette.text.opacity(0.85))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Palette.surface.opacity(0.85), in: Capsule())
        .overlay(Capsule().stroke(Palette.border, lineWidth: 1))
        .accessibilityLabel("\(store.profile.name)，\(store.stage.title)")
    }
}

// MARK: 心情徽章（猫旁边：根据心情/冷落状态）

struct PetMoodBadge: View {
    @EnvironmentObject private var store: PetStore

    private var text: String {
        switch store.neglectState {
        case .messy: return "需要照顾"
        case .lonely: return "有点想你"
        case .normal:
            return store.profile.mood >= 70 ? "心情不错" : "有点蔫蔫的"
        }
    }

    private var icon: String {
        switch store.neglectState {
        case .messy: return "exclamationmark.triangle"
        case .lonely: return "cloud.rain"
        case .normal: return store.profile.mood >= 70 ? "face.smiling" : "face.dashed"
        }
    }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 12))
            Text(text)
                .font(.bodyFont(12, weight: .medium))
        }
        .foregroundStyle(store.neglectState == .normal ? Palette.sage : .orange)
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(Palette.surface.opacity(0.9), in: Capsule())
        .overlay(Capsule().stroke(Palette.border, lineWidth: 1))
    }
}

// MARK: 首页底部信息卡

/// 抽屉摘要独立于滚动正文，始终位于导航上方。
struct HomeBottomCardHeader: View {
    @EnvironmentObject private var player: CalmPlayer
    let isExpanded: Bool
    let onToggle: () -> Void

    private var minutesToday: Int {
        let today = Calendar.current.startOfDay(for: Date())
        let seconds = player.listeningHistory
            .filter { $0.date >= today }
            .reduce(0.0) { $0 + $1.seconds }
        return Int(seconds / 60)
    }

    var body: some View {
        Button(action: onToggle) {
            VStack(spacing: 8) {
                Capsule()
                    .fill(Palette.text.opacity(0.2))
                    .frame(width: 40, height: 4)
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    Text("今天陪它听了")
                    Text("\(minutesToday)")
                        .font(.bodyFont(22, weight: .bold))
                        .foregroundStyle(Palette.sage)
                    Text("分钟")
                    Spacer(minLength: 8)
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.up")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.text.opacity(0.6))
                }
                .font(.bodyFont(16, weight: .medium))
                .foregroundStyle(Palette.text)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("今天陪它听了\(minutesToday)分钟")
        .accessibilityValue(isExpanded ? "已展开" : "已收起")
        .accessibilityHint(isExpanded ? "轻点收起音乐面板" : "轻点展开音乐面板")
    }
}

struct HomeBottomCard: View {
    @EnvironmentObject private var player: CalmPlayer
    @EnvironmentObject private var store: PetStore
    @Binding var notice: String

    let sceneTrack: SoundTrack
    let onContinue: () -> Void
    let onGoScenes: () -> Void
    let onOpenPlayer: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 成长进度
            HStack(spacing: 8) {
                Text("成长进度")
                    .font(.bodyFont(12))
                    .foregroundStyle(Palette.text.opacity(0.6))
                Text("Lv.\(store.stage.rawValue + 1) \(store.stage.title)")
                    .font(.bodyFont(12, weight: .medium))
                    .foregroundStyle(Palette.text)
                Spacer()
            }
            .padding(.top, 16)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.text.opacity(0.12))
                    Capsule().fill(Palette.sage).frame(width: max(10, geo.size.width * store.stageProgress))
                }
            }
            .frame(height: 8)
            .padding(.top, 8)

            HStack(spacing: 4) {
                if let mins = store.minutesToNextStage() {
                    Text("距离成长为\(store.stage.next?.title ?? "")还需 \(mins) 分钟")
                        .font(.bodyFont(11))
                        .foregroundStyle(Palette.text.opacity(0.55))
                } else {
                    Text("已经是一只成熟的大猫了")
                        .font(.bodyFont(11))
                        .foregroundStyle(Palette.text.opacity(0.55))
                }
                Spacer()
                if let next = store.stage.next {
                    Text("Lv.\(next.rawValue + 1) \(next.title)")
                        .font(.bodyFont(11, weight: .medium))
                        .foregroundStyle(Palette.text.opacity(0.6))
                }
            }
            .padding(.top, 6)

            // 继续听一会儿
            Button(action: onContinue) {
                Label("继续听一会儿", systemImage: "play.fill")
                    .font(.bodyFont(15, weight: .medium))
                    .foregroundStyle(Palette.background)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(Palette.sage, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 18)

            // 标题与播放控制各自拥有点击区域，暂停/切歌不会打开全屏播放器。
            HStack(spacing: 12) {
                Button(action: onOpenPlayer) {
                    HStack(spacing: 12) {
                        bundleArtwork("art-\(player.currentTrack.artworkID)")
                            .resizable()
                            .scaledToFill()
                            .frame(width: 46, height: 46)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(player.currentTrack.title)
                                .font(.bodyFont(13, weight: .medium))
                                .foregroundStyle(Palette.text)
                                .lineLimit(1)
                            Text(player.currentTrack.subtitle)
                                .font(.bodyFont(11))
                                .foregroundStyle(Palette.text.opacity(0.55))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("打开播放界面，\(player.currentTrack.title)")
                Button { player.playPause() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(Palette.text)
                        .frame(width: 38, height: 44)
                        .background(Palette.surface.opacity(0.6), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(player.isPlaying ? "暂停" : "播放")
                Button { player.nextTrack() } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.text.opacity(player.canSkipTrack ? 0.8 : 0.25))
                        .frame(width: 38, height: 44)
                        .background(Palette.surface.opacity(0.6), in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!player.canSkipTrack)
                .accessibilityLabel("下一首")
            }
            .padding(12)
            .background(Palette.background.opacity(0.35), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.top, 16)

            // 次要与状态（紧凑排列）
            HStack(spacing: 14) {
                Button("换个声音场景") { onGoScenes() }
                    .font(.bodyFont(12))
                    .foregroundStyle(Palette.text.opacity(0.65))
                Spacer()
                Text(notice.isEmpty ? store.lastEvent : notice)
                    .font(.bodyFont(11))
                    .foregroundStyle(Palette.sage.opacity(0.9))
                    .lineLimit(1)
            }
            .padding(.top, 12)

            PetStatusBar()
                .padding(.top, 8)
                .onLongPressGesture(minimumDuration: 0.4) {
                    store.useItem(.catFood)
                }
        }
        .padding(.horizontal, 20)
    }
}
