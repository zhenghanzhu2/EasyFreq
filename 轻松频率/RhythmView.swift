import SwiftUI

// MARK: - 节奏：真实聆听数据 + 功能入口（对齐老板版排版）

struct RhythmView: View {
    @EnvironmentObject private var player: CalmPlayer
    let onPlay: (SoundTrack, [SoundTrack]) -> Void
    let onOpenLibrary: (LibraryPage) -> Void
    let onOpenSettings: () -> Void
    let onOpenScience: () -> Void
    let onOpenCheckIn: () -> Void

    private var hasData: Bool { !player.listeningHistory.isEmpty }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                // 品牌栏
                HStack {
                    BrandView()
                    Spacer()
                    Button(action: onOpenSettings) {
                        Image(systemName: "gearshape")
                            .font(.system(size: 19, weight: .medium))
                            .foregroundStyle(Palette.text)
                            .frame(width: 44, height: 44)
                            .background(Palette.surface.opacity(0.24), in: Circle())
                            .overlay(Circle().stroke(Palette.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("设置")
                }
                .frame(minHeight: 48)
                .padding(.top, 22)

                VStack(alignment: .leading, spacing: 8) {
                    GreetingLabel(text: "不比较，也不打分")
                    Text("看见自己的节奏，\n不必成为 KPI。")
                        .font(.display(30))
                        .lineSpacing(8)
                        .foregroundStyle(Palette.text)
                }
                .padding(.top, 26)

                if hasData {
                    weeklySection
                    preferenceSection
                } else {
                    // 空状态引导
                    VStack(spacing: 12) {
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 30))
                            .foregroundStyle(Palette.sage)
                        Text("还没有足够的聆听记录")
                            .font(.display(18))
                            .foregroundStyle(Palette.text)
                        Text("回到「此刻」开始第一段声音，这里会长出属于你的节奏。")
                            .font(.bodyFont(12))
                            .lineSpacing(5)
                            .foregroundStyle(Palette.text.opacity(0.6))
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 44)
                    .overlay(alignment: .top) {
                        Rectangle().fill(Palette.border).frame(height: 1).padding(.top, 30)
                    }
                }

                recentSection

                toolsSection

                Text("数据仅保存在本机，由你决定是否记录，并可随时删除。")
                    .font(.bodyFont(10))
                    .lineSpacing(6)
                    .foregroundStyle(Palette.text.opacity(0.5))
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .padding(.top, 24)
                    .padding(.bottom, 24)
            }
            .padding(.horizontal, 22)
        }
        .background(Palette.background)
    }

    // MARK: 这一周

    private var weeklySection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader(kicker: "这一周", title: "你给自己留了 \(Int(player.totalListenedSeconds / 60)) 分钟")

            HStack(alignment: .bottom, spacing: 10) {
                ForEach(weekMinutes, id: \.day) { item in
                    VStack(spacing: 8) {
                        Spacer(minLength: 0)
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(item.isTop ? Palette.peach : Palette.sage.opacity(0.76))
                            .frame(width: 22, height: max(6, 126 * item.fraction))
                        Text(item.day)
                            .font(.bodyFont(10))
                            .foregroundStyle(Palette.text.opacity(0.55))
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 158)
            .padding(.top, 22)

            if let favorite = favoriteSceneLine {
                Text(favorite)
                    .font(.bodyFont(12))
                    .foregroundStyle(Palette.text.opacity(0.66))
                    .padding(.top, 14)
            }
        }
        .padding(.top, 30)
        .overlay(alignment: .top) {
            Rectangle().fill(Palette.border).frame(height: 1).padding(.top, 30)
        }
    }

    private struct WeekMinute {
        let day: String
        let fraction: Double
        let isTop: Bool
    }

    private var weekMinutes: [WeekMinute] {
        let calendar = Calendar.current
        // 本周一作为起点
        let today = calendar.startOfDay(for: Date())
        let weekday = calendar.component(.weekday, from: today)
        let mondayOffset = (weekday + 5) % 7
        guard let monday = calendar.date(byAdding: .day, value: -mondayOffset, to: today) else { return [] }

        var values: [Double] = []
        for index in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: index, to: monday) else { return [] }
            let next = calendar.date(byAdding: .day, value: 1, to: day) ?? day
            let seconds = player.listeningHistory
                .filter { $0.date >= day && $0.date < next }
                .reduce(0) { $0 + $1.seconds }
            values.append(seconds / 60)
        }
        let maxValue = values.max() ?? 0
        let labels = ["一", "二", "三", "四", "五", "六", "日"]
        return values.enumerated().map { index, minutes in
            WeekMinute(
                day: labels[index],
                fraction: maxValue > 0 ? minutes / maxValue : 0,
                isTop: minutes > 0 && minutes == maxValue
            )
        }
    }

    private var favoriteSceneLine: String? {
        let counts = Dictionary(grouping: player.listeningHistory, by: { $0.trackID })
            .mapValues { $0.count }
        guard let top = counts.max(by: { $0.value < $1.value }) else { return nil }
        let track = player.track(for: top.key)
        return "《\(track.scene)》，是你最常回去的地方。"
    }

    // MARK: 偏好

    private var preferenceSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader(kicker: "小频更懂你了", title: "你的声音偏好")

            PreferenceLine(label: "偏爱的声音", value: topCategoryName)
            PreferenceLine(label: "最常在", value: peakHourLabel)
            PreferenceLine(label: "有效的陪伴", value: averageSessionLabel)
        }
        .padding(.top, 30)
        .overlay(alignment: .top) {
            Rectangle().fill(Palette.border).frame(height: 1).padding(.top, 30)
        }
    }

    private var topCategoryName: String {
        let counts = Dictionary(grouping: player.listeningHistory, by: { player.track(for: $0.trackID).category })
            .mapValues { $0.count }
        guard let top = counts.max(by: { $0.value < $1.value }) else { return "还在摸索中" }
        let title = ExploreCategory.library(tracks: SoundTrack.all).first { $0.id == top.key }?.title
        return title ?? top.key
    }

    private var peakHourLabel: String {
        guard !player.listeningHistory.isEmpty else { return "还在摸索中" }
        let hours = player.listeningHistory.map { Calendar.current.component(.hour, from: $0.date) }
        guard let top = Dictionary(grouping: hours, by: { $0 }).max(by: { $0.value.count < $1.value.count })?.key else {
            return "还在摸索中"
        }
        return String(format: "%02d:00 前后", top)
    }

    private var averageSessionLabel: String {
        let average = player.averageListenedSeconds / 60
        guard average > 0 else { return "还在摸索中" }
        return String(format: "平均 %.0f 分钟", average)
    }

    // MARK: 最近停靠

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader(kicker: "最近停靠", title: "再回到那个地方")

            let recent = player.recentTracks
            if recent.isEmpty {
                Text("播放过的声音会停靠在这里。")
                    .font(.bodyFont(12))
                    .foregroundStyle(Palette.text.opacity(0.52))
                    .padding(.top, 16)
            } else {
                ForEach(Array(recent.prefix(3).enumerated()), id: \.element.id) { index, track in
                    Button {
                        onPlay(track, SoundTrack.all.filter { $0.category == track.category })
                    } label: {
                        HStack(spacing: 10) {
                            Text(String(format: "0%d", index + 1))
                                .font(.bodyFont(10))
                                .tracking(1)
                                .foregroundStyle(Palette.sage)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(track.title)
                                    .font(.bodyFont(13, weight: .medium))
                                    .foregroundStyle(Palette.text)
                                Text(track.scene)
                                    .font(.bodyFont(10))
                                    .foregroundStyle(Palette.text.opacity(0.54))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "arrow.right")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Palette.text.opacity(0.6))
                        }
                        .padding(.vertical, 14)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(Palette.border).frame(height: 1)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            // 声音库入口（保留最近/收藏/完整记录功能）
            HStack(spacing: 10) {
                libraryEntry(icon: "clock.arrow.circlepath", title: "最近播放") { onOpenLibrary(.recent) }
                libraryEntry(icon: "heart.fill", title: "收藏夹") { onOpenLibrary(.favorites) }
                libraryEntry(icon: "list.bullet.rectangle", title: "完整记录") { onOpenLibrary(.history) }
            }
            .padding(.top, 20)
        }
        .padding(.top, 30)
        .overlay(alignment: .top) {
            Rectangle().fill(Palette.border).frame(height: 1).padding(.top, 30)
        }
    }

    private func libraryEntry(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundStyle(Palette.sage)
                Text(title)
                    .font(.bodyFont(11))
                    .foregroundStyle(Palette.text.opacity(0.72))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 74)
            .background(Palette.surface.opacity(0.28), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: 工具入口（保留全部功能）

    private var toolsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader(kicker: "陪你照顾自己", title: "更多工具")

            VStack(spacing: 2) {
                ToolRow(icon: "sparkles", title: player.listeningStreak > 0 ? "已连续聆听 \(player.listeningStreak) 天" : "从第一段声音开始", subtitle: "每天几分钟，创造自己的安静记录") {}
                    .overlay(alignment: .bottom) { Rectangle().fill(Palette.border).frame(height: 1) }
                ToolRow(icon: "face.smiling", title: "状态签到", subtitle: "用简单自查记录紧绷与压力") {
                    onOpenCheckIn()
                }
                .overlay(alignment: .bottom) { Rectangle().fill(Palette.border).frame(height: 1) }
                ToolRow(icon: "book.pages", title: "聆听科学", subtitle: "声音如何带你进入状态") {
                    onOpenScience()
                }
            }
            .overlay(alignment: .top) { Rectangle().fill(Palette.border).frame(height: 1) }
            .padding(.top, 8)
        }
        .padding(.top, 30)
        .overlay(alignment: .top) {
            Rectangle().fill(Palette.border).frame(height: 1).padding(.top, 30)
        }
    }

    private func sectionHeader(kicker: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(kicker)
                .font(.bodyFont(11))
                .tracking(1)
                .foregroundStyle(Palette.text.opacity(0.54))
            Text(title)
                .font(.display(20))
                .foregroundStyle(Palette.text)
        }
        .padding(.top, 22)
    }
}

private struct PreferenceLine: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .font(.bodyFont(12))
                .foregroundStyle(Palette.text.opacity(0.58))
            Spacer()
            Text(value)
                .font(.bodyFont(12))
                .foregroundStyle(Palette.text)
        }
        .frame(minHeight: 50)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Palette.border).frame(height: 1)
        }
    }
}

private struct ToolRow: View {
    let icon: String
    let title: String
    let subtitle: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 13) {
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .foregroundStyle(Palette.sage)
                    .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.bodyFont(13, weight: .medium))
                        .foregroundStyle(Palette.text)
                    Text(subtitle)
                        .font(.bodyFont(11))
                        .foregroundStyle(Palette.text.opacity(0.54))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.text.opacity(0.5))
            }
            .padding(.vertical, 14)
        }
        .buttonStyle(.plain)
    }
}
