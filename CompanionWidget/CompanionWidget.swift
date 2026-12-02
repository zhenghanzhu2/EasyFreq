import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

private struct CompanionEntry: TimelineEntry {
    let date: Date
    let snapshot: CompanionWidgetSnapshot

    var effectiveIsSleeping: Bool {
        guard !snapshot.isPlaying else { return false }
        let hour = Calendar.current.component(.hour, from: date)
        return hour >= 22 || hour < 6
    }
}

private struct CompanionTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> CompanionEntry {
        CompanionEntry(date: Date(), snapshot: .fallback)
    }

    func getSnapshot(in context: Context, completion: @escaping (CompanionEntry) -> Void) {
        completion(CompanionEntry(date: Date(), snapshot: normalizedSnapshot(CompanionWidgetSnapshotStore.read(), at: Date())))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CompanionEntry>) -> Void) {
        let now = Date()
        let raw = CompanionWidgetSnapshotStore.read()
        let baseSnapshot = normalizedSnapshot(raw, at: now)

        var entries: [CompanionEntry] = [CompanionEntry(date: now, snapshot: baseSnapshot)]
        var boundaries: [Date] = []

        let stoppedSnapshot: CompanionWidgetSnapshot = {
            var copy = baseSnapshot
            copy.isPlaying = false
            copy.purrEnabled = false
            copy.timerEndDate = nil
            copy.whisperLine = "休息中，点一下继续共听"
            return copy
        }()

        if let end = raw.timerEndDate, end > now {
            boundaries.append(end)
        }

        let calendar = Calendar.current
        let horizon = now.addingTimeInterval(24 * 3600)
        if let todayStart = calendar.dateInterval(of: .day, for: now)?.start {
            for dayOffset in 0...1 {
                guard let day = calendar.date(byAdding: .day, value: dayOffset, to: todayStart) else { continue }
                for hour in [6, 22] {
                    if let transition = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day),
                       transition > now, transition <= horizon {
                        boundaries.append(transition)
                    }
                }
            }
        }

        for date in Set(boundaries).sorted() {
            let snap: CompanionWidgetSnapshot
            if let end = raw.timerEndDate, date >= end {
                snap = stoppedSnapshot
            } else {
                snap = baseSnapshot
            }
            if snap.timerEndDate == date || !snap.isPlaying {
                entries.append(CompanionEntry(date: date, snapshot: snap))
            }
        }

        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func normalizedSnapshot(_ raw: CompanionWidgetSnapshot, at date: Date) -> CompanionWidgetSnapshot {
        var copy = raw
        if let end = raw.timerEndDate, end <= date {
            copy.isPlaying = false
            copy.purrEnabled = false
            copy.timerEndDate = nil
            copy.whisperLine = "休息中，点一下继续共听"
        }
        return copy
    }
}

private func widgetSerifFont(_ size: CGFloat) -> Font {
    .system(size: size, weight: .semibold, design: .serif)
}

private struct WidgetBackgroundGradient: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        LinearGradient(
            colors: colorScheme == .dark
                ? [Color(red: 0.173, green: 0.129, blue: 0.114), Color(red: 0.110, green: 0.082, blue: 0.075)]
                : [Color(red: 0.980, green: 0.945, blue: 0.886), Color(red: 0.945, green: 0.875, blue: 0.776)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

private struct CompanionWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme
    let entry: CompanionEntry

    private var primaryInk: Color {
        colorScheme == .dark
            ? Color(red: 0.961, green: 0.925, blue: 0.898)
            : Color(red: 0.216, green: 0.169, blue: 0.129)
    }

    private var pausedDot: Color {
        Color(red: 0.620, green: 0.545, blue: 0.482)
    }

    private var pillFill: Color {
        colorScheme == .dark
            ? Color(red: 0.72, green: 0.36, blue: 0.22)
            : Color(red: 0.659, green: 0.329, blue: 0.200)
    }

    var body: some View {
        if family == .systemMedium {
            mediumView(entry)
        } else {
            smallView(entry)
        }
    }

    private func mediumView(_ entry: CompanionEntry) -> some View {
        let snapshot = entry.snapshot
        return GeometryReader { geo in
            let pad = min(14, max(10, geo.size.height * 0.085))
            let tileSide = min(122, max(92, geo.size.height - pad * 2))
            let catSize = tileSide * 0.74

            HStack(spacing: 14) {
                widgetSceneTile(
                    entry,
                    width: tileSide,
                    height: tileSide,
                    cornerRadius: 18,
                    catSize: catSize
                )

                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .center) {
                        Text(snapshot.catName)
                            .font(widgetSerifFont(20))
                            .foregroundStyle(primaryInk)
                            .lineLimit(1)
                        Spacer(minLength: 6)
                        statusDot(snapshot)
                    }

                    Text(snapshot.whisperLine)
                        .font(.system(size: 12))
                        .foregroundStyle(primaryInk.opacity(0.78))
                        .lineSpacing(2.5)
                        .lineLimit(2)
                        .padding(.top, 5)

                    Spacer(minLength: 4)

                    HStack(alignment: .center, spacing: 8) {
                        Text(snapshot.sceneName)
                            .font(.system(size: 11.5))
                            .foregroundStyle(primaryInk.opacity(0.65))
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        Button(intent: ToggleCompanionPlaybackIntent()) {
                            Text(snapshot.isPlaying ? "暂停" : "开始共听")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(Color(red: 1.0, green: 0.992, blue: 0.984))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(pillFill, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: tileSide, alignment: .leading)
            }
            .padding(pad)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
    }

    private func smallView(_ entry: CompanionEntry) -> some View {
        let snapshot = entry.snapshot
        return GeometryReader { geo in
            let compact = geo.size.height < 152
            let pad: CGFloat = compact ? 10 : 13
            let tileSide: CGFloat = compact ? 48 : 58
            let catSize: CGFloat = compact ? 38 : 46
            let titleSize: CGFloat = compact ? 15.5 : 17
            let bottomPadTop: CGFloat = compact ? 4 : 6

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    widgetSceneTile(
                        entry,
                        width: tileSide,
                        height: tileSide,
                        cornerRadius: compact ? 12 : 14,
                        catSize: catSize
                    )
                    Spacer(minLength: 6)
                    statusDot(snapshot)
                }

                Spacer(minLength: 2)

                Text(snapshot.catName)
                    .font(widgetSerifFont(titleSize))
                    .foregroundStyle(primaryInk)
                    .lineLimit(1)

                Text(snapshot.whisperLine)
                    .font(.system(size: 10.5))
                    .foregroundStyle(primaryInk.opacity(0.76))
                    .lineLimit(1)
                    .padding(.top, 2)

                HStack(alignment: .center, spacing: 4) {
                    Text(snapshot.sceneName)
                        .font(.system(size: 10.5))
                        .foregroundStyle(primaryInk.opacity(0.64))
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Button(intent: ToggleCompanionPlaybackIntent()) {
                        Text(snapshot.isPlaying ? "暂停" : "播放")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color(red: 1.0, green: 0.992, blue: 0.984))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(pillFill, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, bottomPadTop)
            }
            .padding(pad)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func widgetSceneTile(
        _ entry: CompanionEntry,
        width: CGFloat,
        height: CGFloat,
        cornerRadius: CGFloat,
        catSize: CGFloat
    ) -> some View {
        let snapshot = entry.snapshot
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        return ZStack {
            Color(red: 0.157, green: 0.098, blue: 0.153)

            Image(snapshot.sceneArtworkName)
                .resizable()
                .scaledToFill()
                .frame(width: width, height: height)
                .clipped()

            VStack(spacing: 0) {
                Spacer(minLength: 0)
                catSprite(entry: entry, size: catSize)
                    .padding(.bottom, 2)
            }
            .frame(width: width, height: height)
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .shadow(color: Color(red: 0.149, green: 0.122, blue: 0.102).opacity(0.14), radius: 7, y: 3)
    }

    @ViewBuilder
    private func catSprite(entry: CompanionEntry, size: CGFloat) -> some View {
        let snapshot = entry.snapshot
        let sleeping = entry.effectiveIsSleeping
        let pose = sleeping ? "KittenSleep" : (snapshot.wholeCatTextureName ?? "KittenHero")
        ZStack {
            Image(pose)
                .resizable()
                .scaledToFit()
            if snapshot.hasCompanionRadio {
                if sleeping {
                    Image("skin_radioOnly").resizable().scaledToFit()
                        .frame(width: size * 0.27, height: size * 0.20)
                        .position(x: size * 0.78, y: size * 0.74)
                } else {
                    Image("skin_retroRadio").resizable().scaledToFit()
                }
            }
        }
        .frame(width: size, height: size)
    }

    private func statusDot(_ snapshot: CompanionWidgetSnapshot) -> some View {
        Circle()
            .fill(snapshot.isPlaying ? clay : pausedDot)
            .frame(width: 8, height: 8)
    }
}

struct CompanionWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CompanionWidget", provider: CompanionTimelineProvider()) { entry in
            CompanionWidgetView(entry: entry)
                .widgetURL(playerURL)
                .containerBackground(for: .widget) {
                    WidgetBackgroundGradient()
                }
        }
        .configurationDisplayName("橘子")
        .description("实时同步橘子的窗景与穿搭，轻点即可开启共听。")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

private let playerURL = URL(string: "easyfreq://open-player")!
private let walnut = Color(red: 0.086, green: 0.063, blue: 0.055)
private let parchment = Color(red: 0.98, green: 0.93, blue: 0.87)
private let clay = Color(red: 0.80, green: 0.427, blue: 0.275)
private let apricot = Color(red: 0.933, green: 0.729, blue: 0.482)

private typealias ListeningState = CompanionActivityAttributes.ContentState

private struct ActivityPortrait: View {
    let state: ListeningState
    let size: CGFloat

    var body: some View {
        ZStack {
            Image(state.sceneArtworkName ?? "scene_rain")
                .resizable().scaledToFill()
            Image(state.wholeCatTextureName ?? "KittenHero")
                .resizable().scaledToFit()
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.28))
        .accessibilityHidden(true)
    }
}

private struct ListeningTimer: View {
    let state: ListeningState

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            if state.isPlaying != false, let end = state.timerEndDate {
                Text(timerInterval: min(Date.now, end)...end, countsDown: true, showsHours: false)
                    .font(.system(size: 16, weight: .medium, design: .rounded))
            } else if state.remainingSeconds > 0 {
                Text(verbatim: String(format: "%02d:%02d", state.remainingSeconds / 60, state.remainingSeconds % 60))
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                if state.isPlaying == false {
                    Text("已暂停")
                        .font(.caption2)
                        .foregroundStyle(parchment.opacity(0.72))
                }
            } else {
                Text(state.isPlaying == false ? "已暂停" : "持续共听").font(.caption)
            }
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.78)
        .frame(minWidth: 56, alignment: .trailing)
        .foregroundStyle(apricot)
        .accessibilityElement(children: .combine)
    }
}

private struct ActivityActions: View {
    let state: ListeningState

    var body: some View {
        HStack(spacing: 8) {
            Button(intent: ToggleCompanionPlaybackIntent()) {
                actionLabel(state.isPlaying == false ? "继续共听" : "暂停共听",
                            fill: parchment.opacity(0.14), ink: parchment)
            }
            Button(intent: ToggleCompanionPurrIntent(wakeIfIdle: state.isPlaying != true)) {
                actionLabel(state.purrEnabled == true ? "关闭呼噜" : "开启呼噜",
                            fill: clay.opacity(state.purrEnabled == true ? 0.42 : 0.20), ink: apricot)
            }
            Link(destination: playerURL) {
                actionLabel("回到窗台", fill: parchment.opacity(0.08), ink: parchment)
            }
        }
        .buttonStyle(.plain)
    }

    private func actionLabel(_ title: String, fill: Color, ink: Color) -> some View {
        Text(title)
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .foregroundStyle(ink)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(fill, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .contentShape(Rectangle())
    }
}

private struct ActivityHeader: View {
    let state: ListeningState

    private var title: String {
        state.trackTitle.isEmpty ? state.sceneName : state.trackTitle
    }

    var body: some View {
        HStack(spacing: 9) {
            ActivityPortrait(state: state, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(widgetSerifFont(16))
                    .minimumScaleFactor(0.85)
                if state.sceneName != title {
                    Text(state.sceneName)
                        .font(.caption2)
                        .foregroundStyle(parchment.opacity(0.76))
                }
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 2)
            ListeningTimer(state: state)
        }
        .foregroundStyle(parchment)
    }
}

private struct CompanionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CompanionActivityAttributes.self) { context in
            VStack(alignment: .leading, spacing: 12) {
                ActivityHeader(state: context.state)
                ActivityActions(state: context.state)
            }
            .padding()
            .activityBackgroundTint(walnut)
            .activitySystemActionForegroundColor(apricot)
            .widgetURL(playerURL)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 9) {
                        ActivityHeader(state: context.state)
                        ActivityActions(state: context.state)
                    }
                    .padding(.horizontal, 9)
                    .padding(.bottom, 7)
                }
            } compactLeading: {
                HStack(spacing: 3) {
                    ActivityPortrait(state: context.state, size: 21)
                    Text(context.state.shortName ?? String(context.state.sceneName.prefix(2))).font(.caption2)
                }
            } compactTrailing: {
                CompactWaveformIcon(playing: context.state.isPlaying == true)
            } minimal: {
                ActivityPortrait(state: context.state, size: 21)
            }
            .widgetURL(playerURL)
            .keylineTint(apricot)
        }
    }
}

private struct CompactWaveformIcon: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let playing: Bool

    var body: some View {
        Image(systemName: "waveform")
            .font(.system(size: 13.5, weight: .semibold))
            .symbolEffect(
                .variableColor.iterative.reversing.dimInactiveLayers,
                options: .repeat(.continuous),
                isActive: playing && !reduceMotion
            )
            .foregroundStyle(playing ? apricot : apricot.opacity(0.38))
            .padding(.trailing, 2)
            .accessibilityLabel(playing ? "正在共听" : "已暂停")
    }
}

private struct BedsideLamp: View {
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    let entry: CompanionEntry

    var body: some View {
        let snapshot = entry.snapshot
        VStack(alignment: .leading, spacing: 2) {
            Text(snapshot.sceneName)
                .font(widgetSerifFont(15))
                .lineLimit(1)
            Text(.currentDate, format: .dateTime.hour().minute())
                .font(.system(size: 47, weight: .regular, design: .serif))
                .monospacedDigit().minimumScaleFactor(0.60).lineLimit(1)
                .layoutPriority(1)
            if let end = snapshot.timerEndDate, end > entry.date {
                Text("\(end, style: .time) \(snapshot.fadesOut == true ? "淡出" : "停止")")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 1)
            Button(intent: ToggleCompanionPurrIntent(wakeIfIdle: true)) {
                HStack(alignment: .bottom, spacing: 3) {
                    Text(snapshot.purrEnabled == true ? "关闭呼噜" : "轻触呼噜")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(showsBackground ? apricot : .primary)
                        .padding(.bottom, 4)
                    Spacer(minLength: 0)
                    Image("KittenSleep").resizable().scaledToFit()
                        .frame(width: 54, height: 43)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(snapshot.purrEnabled == true ? "关闭呼噜声" : "轻触开启呼噜声")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(showsBackground ? parchment : Color.primary)
        .containerBackground(for: .widget) {
            RadialGradient(colors: [Color(red: 0.36, green: 0.20, blue: 0.14), walnut],
                           center: .bottomTrailing, startRadius: 3, endRadius: 130)
        }
        .widgetURL(playerURL)
    }
}

private struct CompanionStandByWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CompanionStandBy", provider: CompanionTimelineProvider()) { entry in
            BedsideLamp(entry: entry)
        }
        .configurationDisplayName("床头伴睡夜灯")
        .description("看时间、听声景，轻触橘子的呼噜声。")
        .supportedFamilies([.systemSmall])
    }
}

@main
struct CompanionWidgetBundle: WidgetBundle {
    var body: some Widget {
        CompanionWidget()
        CompanionLiveActivity()
        CompanionStandByWidget()
    }
}
