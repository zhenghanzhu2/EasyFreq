import SwiftUI

// MARK: - 会话（播放界面）：对齐老板版，功能全保留

struct SessionView: View {
    @EnvironmentObject private var player: CalmPlayer
    @Environment(\.colorScheme) private var colorScheme
    @Binding var homeNotice: String
    let onClose: () -> Void

    @State private var showingQueue = false
    @State private var showingFeedback = false

    private var tint: Color { trackColor(player.currentTrack) }

    private var englishName: String {
        switch player.currentTrack.category {
        case "01 睡眠": "SLEEP"
        case "02 专注": "FOCUS"
        case "03 深度放松": "RELAX"
        case "04 雨声": "NATURE"
        default: "EASYFREQ"
        }
    }

    /// 显示时间：设了定时显示倒计时，否则显示已播
    private var displayTime: String {
        if player.selectedMinutes > 0 {
            let remaining = max(0, Double(player.selectedMinutes * 60) - player.elapsed)
            return CalmPlayer.timeLabel(remaining)
        }
        return player.elapsedLabel
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                // 头部
                HStack {
                    IconCircleButton(icon: "chevron.down", action: onClose)
                        .accessibilityLabel("收起播放界面")
                    Spacer()
                    Text(player.currentTrack.scene)
                        .font(.bodyFont(14, weight: .medium))
                        .tracking(1)
                        .foregroundStyle(Palette.text)
                    Spacer()
                    HStack(spacing: 8) {
                        Button {
                            player.toggleFavorite()
                        } label: {
                            Image(systemName: player.isFavorite(player.currentTrack) ? "heart.fill" : "heart")
                                .font(.system(size: 17))
                                .foregroundStyle(player.isFavorite(player.currentTrack) ? Palette.peach : Palette.text)
                                .frame(width: 44, height: 44)
                                .background(Palette.surface.opacity(0.24), in: Circle())
                                .overlay(Circle().stroke(Palette.border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(player.isFavorite(player.currentTrack) ? "取消收藏" : "收藏")
                        ShareLink(
                            item: URL(string: "https://easyfreq.cn/explore")!,
                            subject: Text("轻松频率 · \(player.currentTrack.title)"),
                            message: Text("我正在轻松频率聆听「\(player.currentTrack.title)」，一起留一点安静时间。")
                        ) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(Palette.text)
                                .frame(width: 44, height: 44)
                                .background(Palette.surface.opacity(0.24), in: Circle())
                                .overlay(Circle().stroke(Palette.border, lineWidth: 1))
                        }
                        .accessibilityLabel("分享当前声音")
                    }
                }
                .frame(minHeight: 48)
                .padding(.top, 22)

                // 标题区
                VStack(alignment: .leading, spacing: 7) {
                    Text(englishName)
                        .font(.bodyFont(10))
                        .tracking(3)
                        .foregroundStyle(Palette.sage)
                    Text(player.currentTrack.title)
                        .font(.display(34))
                        .tracking(1)
                        .foregroundStyle(Palette.text)
                    Text(player.currentTrack.subtitle)
                        .font(.bodyFont(12))
                        .foregroundStyle(Palette.text.opacity(0.66))
                }
                .padding(.top, 22)

                // 视觉区
                ZStack {
                    AmbientSceneView(track: player.currentTrack, isPlaying: player.isPlaying, tint: tint)
                        .frame(height: 316)
                        .clipped()
                    LinearGradient(
                        colors: [Palette.background.opacity(0.08), Palette.background.opacity(0.74)],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                    VStack(spacing: 4) {
                        Text(player.isPlaying ? "小频正在陪你" : "准备好了就开始")
                            .font(.bodyFont(11))
                            .tracking(2)
                            .foregroundStyle(Palette.sage)
                        Text(displayTime)
                            .font(.display(48))
                            .tracking(1)
                            .monospacedDigit()
                            .foregroundStyle(Palette.text)
                        Text(player.selectedMinutes > 0 ? "声音会在 \(player.selectedMinutes) 分钟后轻轻退场" : "按照自己的节奏就好")
                            .font(.bodyFont(11))
                            .foregroundStyle(Palette.text.opacity(0.72))
                    }
                    .padding(.top, 42)
                    .frame(maxHeight: .infinity, alignment: .top)

                    // 控制按钮
                    HStack(spacing: 34) {
                        Button(action: player.previousTrack) {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(player.canSkipTrack ? Palette.text : Palette.text.opacity(0.25))
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .disabled(!player.canSkipTrack)

                        Button {
                            player.playPause()
                        } label: {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 24, weight: .semibold))
                                .foregroundStyle(Palette.background)
                                .frame(width: 68, height: 68)
                                .background(Palette.sage, in: Circle())
                                .shadow(color: Palette.sage.opacity(0.22), radius: 20)
                                .offset(x: player.isPlaying ? 0 : 2)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(player.isPlaying ? "暂停" : "播放")

                        Button(action: player.nextTrack) {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(player.canSkipTrack ? Palette.text : Palette.text.opacity(0.25))
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .disabled(!player.canSkipTrack)
                    }
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 34)

                    // 进度（可拖）
                    SeekBar(
                        value: Binding(get: { min(player.elapsed, player.trackDuration) }, set: { player.seek(to: $0) }),
                        range: 0...max(player.trackDuration, 1)
                    )
                    .frame(height: 24)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 4)
                    .padding(.horizontal, 18)
                }
                .clipShape(RoundedRectangle(cornerRadius: 28))
                .padding(.top, 18)

                // 快捷口令
                VStack(alignment: .leading, spacing: 8) {
                    Text("直接告诉小频")
                        .font(.bodyFont(11))
                        .foregroundStyle(Palette.text.opacity(0.58))
                    HStack(spacing: 8) {
                        QuickChip(title: "整体更安静") {
                            player.setVolume(max(0.05, player.volume - 0.15))
                        }
                        QuickChip(title: "整体更响一点") {
                            player.setVolume(min(1, player.volume + 0.15))
                        }
                    }
                }
                .padding(.top, 22)

                // 声场调整（展开/收起）
                SoundSettingsCard(onOpenQueue: { showingQueue = true })
                    .padding(.top, 18)

                // 陪伴时长
                VStack(spacing: 0) {
                    HStack {
                        Label("陪伴时长", systemImage: "timer")
                            .font(.bodyFont(11))
                            .foregroundStyle(Palette.text.opacity(0.66))
                            .labelStyle(.titleAndIcon)
                        Spacer()
                        HStack(spacing: 5) {
                            ForEach([0, 8, 15, 30, 45], id: \.self) { minutes in
                                Button {
                                    player.setDuration(minutes)
                                } label: {
                                    Text(minutes == 0 ? "持续" : "\(minutes) 分钟")
                                        .font(.bodyFont(10))
                                        .foregroundStyle(player.selectedMinutes == minutes ? Palette.sage : Palette.text.opacity(0.58))
                                        .frame(minHeight: 44)
                                        .padding(.horizontal, 9)
                                        .background(player.selectedMinutes == minutes ? Palette.sage.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(minutes == 0 ? "持续播放" : "\(minutes) 分钟后停止")
                            }
                        }
                    }
                }
                .padding(.top, 16)

                // 结束
                Button {
                    showingFeedback = true
                } label: {
                    Text("结束这次陪伴")
                        .font(.bodyFont(13))
                        .foregroundStyle(Palette.text.opacity(0.76))
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 48)
                        .overlay(Capsule().stroke(Palette.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .padding(.top, 18)

                Text("声景用于放松与陪伴，不替代医疗建议")
                    .font(.bodyFont(10))
                    .lineSpacing(6)
                    .foregroundStyle(Palette.text.opacity(0.5))
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 12)
                    .padding(.bottom, 40)
            }
            .padding(.horizontal, 22)
        }
        .background(Palette.background.ignoresSafeArea())
        .sheet(isPresented: $showingQueue) {
            PlaybackQueueView()
                .environmentObject(player)
                .preferredColorScheme(colorScheme)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .alert(
            "这首声音暂时无法播放",
            isPresented: Binding(
                get: { player.playbackIssue != nil },
                set: { if !$0 { player.dismissPlaybackIssue() } }
            )
        ) {
            Button("知道了", role: .cancel) { player.dismissPlaybackIssue() }
        } message: {
            Text(player.playbackIssue ?? "请检查音频文件后重试。")
        }
        .overlay {
            if showingFeedback {
                ModalSheet(title: "这段时间，感觉怎么样？", onClose: { showingFeedback = false }) {
                    Text("不需要准确描述，选一个最接近的就好。")
                        .font(.bodyFont(13))
                        .foregroundStyle(Palette.text.opacity(0.7))
                        .padding(.top, 14)
                    VStack(spacing: 0) {
                        ForEach(["松弛了一点", "没有什么变化", "还是想再待一会儿"], id: \.self) { feeling in
                            Button {
                                finishSession(feeling: feeling)
                            } label: {
                                HStack {
                                    Text(feeling)
                                        .font(.bodyFont(14))
                                        .foregroundStyle(Palette.text)
                                    Spacer()
                                    Image(systemName: "arrow.right")
                                        .font(.system(size: 13))
                                        .foregroundStyle(Palette.text.opacity(0.6))
                                }
                                .frame(minHeight: 58)
                                .overlay(alignment: .bottom) {
                                    Rectangle().fill(Palette.border).frame(height: 1)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .overlay(alignment: .top) {
                        Rectangle().fill(Palette.border).frame(height: 1)
                    }
                    .padding(.top, 20)
                    Text("反馈只用于调整你的声音偏好，不做情绪诊断。")
                        .font(.bodyFont(10))
                        .foregroundStyle(Palette.text.opacity(0.5))
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 16)
                }
            }
        }
    }

    private func finishSession(feeling: String) {
        showingFeedback = false
        if player.isPlaying { player.playPause() }
        homeNotice = "已收到「\(feeling)」。下次，小频会记得往这个方向调整。"
        onClose()
    }
}

// MARK: - 快捷口令

private struct QuickChip: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.bodyFont(12))
                .foregroundStyle(Palette.text)
                .frame(minHeight: 44)
                .padding(.horizontal, 13)
                .overlay(Capsule().stroke(Palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 声场调整卡

private struct SoundSettingsCard: View {
    @EnvironmentObject private var player: CalmPlayer
    let onOpenQueue: () -> Void

    @State private var expanded = true

    var body: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { expanded.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 15))
                    Text("调整我的声场")
                        .font(.bodyFont(13))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                }
                .foregroundStyle(Palette.text)
                .frame(minHeight: 54)
            }
            .buttonStyle(.plain)

            if expanded {
                VStack(spacing: 4) {
                    HStack(spacing: 10) {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Palette.text.opacity(0.6))
                        QuietSlider(
                            value: Binding(get: { player.volume }, set: { player.setVolume($0) }),
                            range: 0...1,
                            tint: Palette.sage,
                            label: "整体音量",
                            valueText: "\(Int(player.volume * 100))%",
                            step: 0.05
                        )
                    }
                    HStack(spacing: 10) {
                        Image(systemName: player.playbackMode.icon)
                            .font(.system(size: 13))
                            .foregroundStyle(Palette.text.opacity(0.6))
                            .frame(width: 20)
                        Button {
                            player.cyclePlaybackMode()
                        } label: {
                            HStack {
                                Text("播放模式")
                                    .font(.bodyFont(12))
                                    .foregroundStyle(Palette.text.opacity(0.72))
                                Spacer()
                                Text(player.playbackMode.title)
                                    .font(.bodyFont(12, weight: .medium))
                                    .foregroundStyle(Palette.sage)
                            }
                            .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                    }
                    Button(action: onOpenQueue) {
                        HStack(spacing: 10) {
                            Image(systemName: "list.bullet")
                                .font(.system(size: 13))
                                .foregroundStyle(Palette.text.opacity(0.6))
                                .frame(width: 20)
                            Text("当前合集")
                                .font(.bodyFont(12))
                                .foregroundStyle(Palette.text.opacity(0.72))
                            Spacer()
                            Text("\(player.playbackQueue.count) 首")
                                .font(.bodyFont(12, weight: .medium))
                                .foregroundStyle(Palette.sage)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Palette.text.opacity(0.5))
                        }
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.bottom, 12)
            }
        }
        .overlay(alignment: .top) {
            Rectangle().fill(Palette.border).frame(height: 1)
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(Palette.border).frame(height: 1)
        }
    }
}

// MARK: - 细进度条（2pt 视觉，拖动热区 24pt）

private struct SeekBar: View {
    @Binding var value: Double
    let range: ClosedRange<Double>

    var body: some View {
        GeometryReader { proxy in
            let progress = min(max((value - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Palette.text.opacity(0.2))
                Capsule()
                    .fill(Palette.sage)
                    .frame(width: max(proxy.size.width * progress, 2))
            }
            .frame(height: 2)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        let fraction = min(max(gesture.location.x / max(proxy.size.width, 1), 0), 1)
                        value = range.lowerBound + fraction * (range.upperBound - range.lowerBound)
                    }
            )
        }
    }
}

// MARK: - 当前合集（列表）

struct PlaybackQueueView: View {
    @EnvironmentObject private var player: CalmPlayer
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 13) {
                    HStack {
                        Text("按当前板块顺序播放")
                            .font(.bodyFont(12))
                            .foregroundStyle(Palette.text.opacity(0.6))
                        Spacer()
                        Label(player.playbackMode.title, systemImage: player.playbackMode.icon)
                            .font(.bodyFont(11, weight: .medium))
                            .foregroundStyle(Palette.text.opacity(0.6))
                    }
                    .padding(.bottom, 3)

                    ForEach(Array(player.playbackQueue.enumerated()), id: \.element.id) { index, track in
                        let isCurrent = track.id == player.currentTrack.id
                        Button {
                            player.selectTrack(track, in: player.playbackQueue)
                            dismiss()
                        } label: {
                            HStack(spacing: 13) {
                                TrackArtwork(track: track, size: 54)
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(track.title)
                                        .font(.display(16))
                                        .foregroundStyle(Palette.text)
                                    Text(track.subtitle)
                                        .font(.bodyFont(11))
                                        .foregroundStyle(Palette.text.opacity(0.6))
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                if isCurrent {
                                    Image(systemName: "waveform")
                                        .font(.system(size: 17, weight: .semibold))
                                        .foregroundStyle(Palette.sage)
                                } else {
                                    Text("\(index + 1)")
                                        .font(.bodyFont(12).monospacedDigit())
                                        .foregroundStyle(Palette.text.opacity(0.45))
                                }
                            }
                            .padding(13)
                            .background(isCurrent ? Palette.sage.opacity(0.12) : Palette.surface.opacity(0.35), in: RoundedRectangle(cornerRadius: 19))
                            .overlay(
                                RoundedRectangle(cornerRadius: 19)
                                    .stroke(isCurrent ? Palette.sage.opacity(0.25) : Color.clear, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(20)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("当前合集 · \(player.playbackQueue.count) 首")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
