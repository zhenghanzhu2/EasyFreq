import SwiftUI

// MARK: - 新版养成首页组件（参考：猫咪场景大图 + 底部信息卡）

/// 从 Bundle 加载图片资源（与 AmbientVisuals 同一套路，file-ref 资源）
func bundleArtwork(_ name: String) -> Image {
    for ext in ["png", "jpg"] {
        if let url = Bundle.main.url(forResource: name, withExtension: ext),
           let ui = UIImage(contentsOfFile: url.path) {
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

/// 点猫头 = 摸摸头；点猫身 = 逗猫棒；长按 = 打呼噜
struct PetCatView: View {
    @EnvironmentObject private var store: PetStore

    private struct Heart: Identifiable {
        let id = UUID()
        var x: CGFloat
        var y: CGFloat
        var rise: CGFloat = 0
        var opacity: Double = 1
    }

    @State private var hearts: [Heart] = []
    @State private var wandPoint: CGPoint? = nil
    @State private var wandAngle: Double = -20
    @State private var purring = false
    @State private var jumpY: CGFloat = 0
    @State private var tilt: Double = 0
    @State private var breathe: CGFloat = 1
    @State private var lastPat = Date.distantPast
    @State private var lastWand = Date.distantPast

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // 猫（占位素材：KittenHero.png，设计稿到位后替换）
                bundleArtwork("KittenHero")
                    .resizable()
                    .scaledToFit()
                    .frame(width: min(geo.size.width * 0.72, 260))
                    .scaleEffect(breathe)
                    .scaleEffect(purring ? 1.03 : 1)
                    .offset(y: jumpY)
                    .rotationEffect(.degrees(tilt))
                    .shadow(color: .black.opacity(0.25), radius: 16, y: 10)

                // 摸摸头的爱心
                ForEach(hearts) { h in
                    Image(systemName: "heart.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(Palette.sage)
                        .opacity(h.opacity)
                        .offset(x: h.x, y: h.y - h.rise)
                }

                // 逗猫棒
                if let p = wandPoint {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 26))
                        .foregroundStyle(.orange)
                        .rotationEffect(.degrees(wandAngle))
                        .offset(x: p.x - geo.size.width / 2, y: p.y - geo.size.height / 2)
                        .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
                }

                // 呼噜气泡
                if purring {
                    VStack {
                        HStack(spacing: 4) {
                            Image(systemName: "zzz")
                            Text("呼噜呼噜…")
                                .font(.bodyFont(12, weight: .medium))
                        }
                        .foregroundStyle(Palette.text)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Palette.surface.opacity(0.92), in: Capsule())
                        .overlay(Capsule().stroke(Palette.border, lineWidth: 1))
                        Spacer()
                    }
                    .padding(.top, 6)
                    .transition(.opacity)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onEnded { v in
                        let press = Date().timeIntervalSince(v.time)
                        if press > 0.55 {
                            doPurr()
                        } else if v.location.y < geo.size.height * 0.48 {
                            doPat(in: geo.size)
                        } else {
                            doWand(at: v.location, in: geo.size)
                        }
                    }
            )
            .onAppear {
                withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) {
                    breathe = 1.02
                }
            }
        }
    }

    // MARK: 互动动作

    private func doPat(in size: CGSize) {
        guard Date().timeIntervalSince(lastPat) > 2 else { return }
        lastPat = Date()
        store.pat()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()

        // 歪头 + 冒爱心
        withAnimation(.easeInOut(duration: 0.25)) { tilt = -7 }
        withAnimation(.easeInOut(duration: 0.45).delay(0.3)) { tilt = 0 }
        for i in 0..<3 {
            let heart = Heart(
                x: CGFloat.random(in: -size.width * 0.2...size.width * 0.2),
                y: -size.height * 0.18 + CGFloat.random(in: -10...10)
            )
            hearts.append(heart)
            withAnimation(.easeOut(duration: 1.0).delay(Double(i) * 0.08)) {
                if let idx = hearts.firstIndex(where: { $0.id == heart.id }) {
                    hearts[idx].rise = 52
                    hearts[idx].opacity = 0
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                hearts.removeAll { $0.id == heart.id }
            }
        }
    }

    private func doWand(at point: CGPoint, in size: CGSize) {
        guard Date().timeIntervalSince(lastWand) > 5 else { return }
        lastWand = Date()
        store.playWithWand()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()

        // 逗猫棒出现在点击处并摇晃
        wandPoint = point
        withAnimation(.easeInOut(duration: 0.16).repeatCount(7, autoreverses: true)) {
            wandAngle = 25
        }
        // 猫跳两下
        withAnimation(.spring(response: 0.32, dampingFraction: 0.55)) { jumpY = -22 }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.55).delay(0.32)) { jumpY = 0 }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.55).delay(0.72)) { jumpY = -14 }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.55).delay(1.0)) { jumpY = 0 }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            wandPoint = nil
            wandAngle = -20
        }
    }

    private func doPurr() {
        guard !purring else { return }
        store.purr()
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        withAnimation(.easeInOut(duration: 0.4)) { purring = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) {
            withAnimation(.easeInOut(duration: 0.4)) { purring = false }
        }
    }
}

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

struct HomeBottomCard: View {
    @EnvironmentObject private var player: CalmPlayer
    @EnvironmentObject private var store: PetStore
    @Binding var notice: String

    let sceneTrack: SoundTrack
    let onContinue: () -> Void
    let onGoScenes: () -> Void
    let onOpenPlayer: () -> Void

    /// 今天已听分钟数
    private var minutesToday: Int {
        let today = Calendar.current.startOfDay(for: Date())
        let seconds = player.listeningHistory
            .filter { $0.date >= today }
            .reduce(0.0) { $0 + $1.seconds }
        return Int(seconds / 60)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 今日陪伴
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                Text("今天陪它听了")
                Text("\(minutesToday)")
                    .font(.bodyFont(22, weight: .bold))
                    .foregroundColor(Palette.sage)
                Text("分钟")
            }
            .font(.bodyFont(16, weight: .medium))
            .foregroundStyle(Palette.text)
            .padding(.top, 4)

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

            // 迷你播放行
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
                Spacer(minLength: 8)
                Button { player.playPause() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(Palette.text)
                        .frame(width: 38, height: 38)
                        .background(Palette.surface.opacity(0.6), in: Circle())
                }
                .buttonStyle(.plain)
                Button { player.nextTrack() } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.text.opacity(0.8))
                        .frame(width: 38, height: 38)
                        .background(Palette.surface.opacity(0.6), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(12)
            .background(Palette.background.opacity(0.35), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.top, 16)
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpenPlayer)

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
                // 底部导航悬浮在卡片上，留出它的位置
                .padding(.bottom, 78)
        }
        .padding(.horizontal, 20)
        .background(
            Palette.surface.opacity(0.92),
            in: UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26)
        )
    }
}
