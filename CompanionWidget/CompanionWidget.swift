import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

private struct CompanionEntry: TimelineEntry {
    let date: Date
    let snapshot: CompanionWidgetSnapshot
}

private struct CompanionTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> CompanionEntry {
        CompanionEntry(date: Date(), snapshot: .fallback)
    }

    func getSnapshot(in context: Context, completion: @escaping (CompanionEntry) -> Void) {
        completion(CompanionEntry(date: Date(), snapshot: CompanionWidgetSnapshotStore.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CompanionEntry>) -> Void) {
        let entry = CompanionEntry(date: Date(), snapshot: CompanionWidgetSnapshotStore.read())
        let next = Date().addingTimeInterval(20 * 60)
        completion(Timeline(entries: [entry], policy: .after(next)))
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

    var body: some View {
        let snapshot = entry.snapshot
        if family == .systemMedium {
            mediumView(snapshot)
        } else {
            smallView(snapshot)
        }
    }

    private func mediumView(_ snapshot: CompanionWidgetSnapshot) -> some View {
        HStack(spacing: 14) {
            widgetSceneTile(
                snapshot,
                width: 122,
                height: 128,
                cornerRadius: 18,
                catSize: 92
            )

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center) {
                    Text(snapshot.catName)
                        .font(widgetSerifFont(20))
                        .foregroundStyle(primaryInk)
                    Spacer(minLength: 6)
                    statusDot(snapshot)
                }

                Text(snapshot.whisperLine)
                    .font(.system(size: 12))
                    .foregroundStyle(primaryInk.opacity(0.78))
                    .lineSpacing(2.5)
                    .lineLimit(2)
                    .padding(.top, 5)

                Spacer(minLength: 6)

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
                            .background(clay, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: 124, alignment: .leading)
        }
        .padding(14)
    }

    private func smallView(_ snapshot: CompanionWidgetSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                widgetSceneTile(
                    snapshot,
                    width: 58,
                    height: 58,
                    cornerRadius: 14,
                    catSize: 46
                )
                Spacer(minLength: 6)
                statusDot(snapshot)
            }

            Spacer(minLength: 4)

            Text(snapshot.catName)
                .font(widgetSerifFont(17))
                .foregroundStyle(primaryInk)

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
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color(red: 1.0, green: 0.992, blue: 0.984))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(clay, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 6)
        }
        .padding(13)
    }

    private func widgetSceneTile(
        _ snapshot: CompanionWidgetSnapshot,
        width: CGFloat,
        height: CGFloat,
        cornerRadius: CGFloat,
        catSize: CGFloat
    ) -> some View {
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
                catSprite(snapshot: snapshot, size: catSize)
                    .padding(.bottom, 2)
            }
            .frame(width: width, height: height)
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .shadow(color: Color(red: 0.149, green: 0.122, blue: 0.102).opacity(0.14), radius: 7, y: 3)
    }

    @ViewBuilder
    private func catSprite(snapshot: CompanionWidgetSnapshot, size: CGFloat) -> some View {
        let pose = snapshot.isSleeping ? "KittenSleep" : (snapshot.wholeCatTextureName ?? "KittenHero")
        ZStack {
            Image(pose)
                .resizable()
                .scaledToFit()
            if snapshot.hasCompanionRadio {
                if snapshot.isSleeping {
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
        Group {
            if let end = state.timerEndDate {
                Text(timerInterval: min(Date.now, end)...end, countsDown: true, showsHours: false)
            } else if state.remainingSeconds > 0 {
                Text(verbatim: String(format: "%02d:%02d", state.remainingSeconds / 60, state.remainingSeconds % 60))
            } else {
                Text(state.isPlaying == false ? "已暂停" : "持续共听")
            }
        }
        .font(.system(size: 17, weight: .medium, design: .rounded))
        .monospacedDigit()
        .foregroundStyle(apricot)
        .frame(width: 68, alignment: .trailing)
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
            Button(intent: ToggleCompanionPurrIntent()) {
                actionLabel(state.purrEnabled == true ? "呼噜开启中" : "开启呼噜",
                            fill: clay.opacity(state.purrEnabled == true ? 0.42 : 0.20), ink: apricot)
            }
            Link(destination: playerURL) {
                actionLabel("推窗", fill: parchment.opacity(0.08), ink: parchment)
            }
        }
        .buttonStyle(.plain)
    }

    private func actionLabel(_ title: String, fill: Color, ink: Color) -> some View {
        Text(title)
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .foregroundStyle(ink)
            .lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: 34)
            .background(fill, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .contentShape(Rectangle())
    }
}

private struct ActivityTitle: View {
    let state: ListeningState

    var body: some View {
        HStack(spacing: 8) {
            ActivityPortrait(state: state, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(state.sceneName).font(widgetSerifFont(17))
                Text(state.whisperLine ?? state.trackTitle)
                    .font(.caption2).foregroundStyle(parchment.opacity(0.76))
            }
            .lineLimit(1)
        }
        .foregroundStyle(parchment)
    }
}

private struct CompanionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CompanionActivityAttributes.self) { context in
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    ActivityTitle(state: context.state)
                    Spacer()
                    ListeningTimer(state: context.state)
                }
                ActivityActions(state: context.state)
            }
            .padding()
            .activityBackgroundTint(walnut)
            .activitySystemActionForegroundColor(apricot)
            .widgetURL(playerURL)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    ActivityTitle(state: context.state)
                        .dynamicIsland(verticalPlacement: .belowIfTooWide)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ListeningTimer(state: context.state)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    ActivityActions(state: context.state)
                }
            } compactLeading: {
                HStack(spacing: 3) {
                    ActivityPortrait(state: context.state, size: 21)
                    Text(context.state.shortName ?? String(context.state.sceneName.prefix(2))).font(.caption2)
                }
            } compactTrailing: {
                Image(systemName: context.state.isPlaying == false ? "pause.fill" : "chart.bar.fill")
                    .symbolEffect(.variableColor.iterative, isActive: context.state.isPlaying == true)
                    .foregroundStyle(apricot)
            } minimal: {
                ActivityPortrait(state: context.state, size: 21)
            }
            .widgetURL(playerURL)
            .keylineTint(apricot)
        }
    }
}

private struct BedsideLamp: View {
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    let snapshot: CompanionWidgetSnapshot

    var body: some View {
        Button(intent: ToggleCompanionPurrIntent(wakeIfIdle: true)) {
            VStack(alignment: .leading, spacing: 2) {
                Text(snapshot.sceneName)
                    .font(widgetSerifFont(15))
                    .lineLimit(1)
                Text(.currentDate, format: .dateTime.hour().minute())
                    .font(.system(size: 47, weight: .regular, design: .serif))
                    .monospacedDigit().minimumScaleFactor(0.60).lineLimit(1)
                    .layoutPriority(1)
                if let end = snapshot.timerEndDate {
                    Text("\(end, style: .time) \(snapshot.fadesOut == true ? "淡出" : "停止")")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 1)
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
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
            BedsideLamp(snapshot: entry.snapshot)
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
