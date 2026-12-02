import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title)
                .font(.bodyFont(12, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(Palette.muted)
                .padding(.leading, 6)
            VStack(spacing: 0) { content }
                .paperCard(cornerRadius: 20, shadowRadius: 8)
        }
    }
}

struct SettingsRow: View {
    let icon: String
    let title: String
    var subtitle: String = ""
    var color: Color = Palette.sage
    var showsChevron = false

    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: icon)
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 34, height: 34)
                .background(Palette.surfaceLight, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Palette.border.opacity(0.75), lineWidth: 0.8)
                )
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.bodyFont(15, weight: .medium))
                    .foregroundStyle(Palette.text)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.bodyFont(12))
                        .foregroundStyle(Palette.muted)
                        .lineSpacing(2)
                }
            }
            Spacer(minLength: 6)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Palette.muted.opacity(0.75))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .contentShape(Rectangle())
    }
}

struct SettingsDetailView<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        ResponsiveScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) { content }
                .padding(20)
        }
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct SettingsNote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.bodyFont(12.5))
            .foregroundStyle(Palette.muted)
            .lineSpacing(4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(15)
            .background(Palette.surfaceLight, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Palette.border.opacity(0.7), lineWidth: 0.8)
            )
    }
}

struct LocalExperienceView: View {
    var body: some View {
        SettingsDetailView(title: "使用方式") {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: "iphone.gen3")
                    .font(.system(size: 34))
                    .foregroundStyle(Palette.sage)
                Text("你的安静空间，只属于这台设备")
                    .font(.display(22, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Text("轻松频率目前不需要账号，也没有订阅项目。全部窗景声景、收藏、聆听历史和状态签到均可直接使用。")
                    .font(.bodyFont(14))
                    .foregroundStyle(Palette.muted)
                    .lineSpacing(5)
            }
            .padding(20)
            .paperCard(cornerRadius: 22, shadowRadius: 8)

            SettingsSection(title: "数据与设备") {
                NavigationLink { MyDataView() } label: {
                    SettingsRow(icon: "internaldrive", title: "我的数据", subtitle: "查看、导出或删除本地记录", color: Palette.sage, showsChevron: true)
                }
                .buttonStyle(.pressFeedback)
            }
            SettingsNote(text: "更换设备或卸载应用不会迁移本地记录。需要保留时，请先在「我的数据」导出。官网文章和联系支持需要网络，播放声景不需要。")
        }
    }
}

@MainActor
private func updateListeningReminder(enabled: Bool, at time: Date) async -> Bool {
    let center = UNUserNotificationCenter.current()
    let identifier = "quietflow.listening-reminder.daily"
    center.removePendingNotificationRequests(withIdentifiers: [identifier])
    guard enabled else {
        UserDefaults.standard.set(false, forKey: "quietflow.reminder.enabled")
        return true
    }
    var settings = await center.notificationSettings()
    if settings.authorizationStatus == .notDetermined {
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        settings = await center.notificationSettings()
    }
    guard [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus) else {
        UserDefaults.standard.set(false, forKey: "quietflow.reminder.enabled")
        return false
    }
    let content = UNMutableNotificationContent()
    content.title = "给自己一点安静时间"
    content.body = "打开轻松频率，听一段声音，慢慢回到自己的节奏。"
    content.sound = .default
    let components = Calendar.current.dateComponents([.hour, .minute], from: time)
    let request = UNNotificationRequest(
        identifier: identifier,
        content: content,
        trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
    )
    do {
        try await center.add(request)
        UserDefaults.standard.set(true, forKey: "quietflow.reminder.enabled")
        return true
    } catch {
        UserDefaults.standard.set(false, forKey: "quietflow.reminder.enabled")
        return false
    }
}

struct ReminderSettingsView: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("quietflow.reminder.enabled") private var savedEnabled = false
    @AppStorage("quietflow.reminder.minutes") private var savedMinutes = 21 * 60 + 30
    @State private var enabled = false
    @State private var time = Date()
    @State private var permission: UNAuthorizationStatus = .notDetermined
    @State private var updating = false
    @State private var showingError = false
    @State private var desiredReminder: (enabled: Bool, time: Date)? = nil
    @State private var scheduleRevision = 0

    var body: some View {
        SettingsDetailView(title: "聆听提醒") {
            VStack(alignment: .leading, spacing: 15) {
                Toggle(isOn: Binding(get: { enabled }, set: { changeReminder($0) })) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("每日提醒")
                            .font(.bodyFont(16, weight: .semibold))
                        Text("在选定时间留一点安静给自己")
                            .font(.bodyFont(12))
                            .foregroundStyle(Palette.muted)
                    }
                }
                .tint(Palette.sage)
                if updating { ProgressView().tint(Palette.sage) }
                if enabled {
                    Divider().overlay(Palette.border)
                    DatePicker("提醒时间", selection: $time, displayedComponents: .hourAndMinute)
                        .font(.bodyFont(15, weight: .medium))
                        .tint(Palette.sage)
                        .onChange(of: time) { _, newTime in
                            savedMinutes = Calendar.current.component(.hour, from: newTime) * 60 + Calendar.current.component(.minute, from: newTime)
                            guard enabled else { return }
                            changeReminder(true)
                        }
                    Text("每天 \(time.formatted(date: .omitted, time: .shortened)) · 本机通知")
                        .font(.bodyFont(12))
                        .foregroundStyle(Palette.muted)
                }
            }
            .foregroundStyle(Palette.text)
            .padding(18)
            .paperCard(cornerRadius: 20, shadowRadius: 8)

            if permission == .denied {
                SettingsNote(text: "系统通知权限已关闭。请在系统设置中允许通知后，再回来开启提醒。")
                Link(destination: URL(string: UIApplication.openSettingsURLString)!) {
                    SettingsRow(icon: "gear", title: "打开系统设置", color: Palette.sage, showsChevron: true)
                }
                .paperCard(cornerRadius: 20, shadowRadius: 8)
            }
            SettingsNote(text: "提醒是每天重复的本地通知，不需要账号或联网。系统处于静音或专注模式时，提醒的展示方式由系统决定。卸载应用会删除提醒。")
        }
        .task {
            var components = DateComponents()
            components.hour = savedMinutes / 60
            components.minute = savedMinutes % 60
            time = Calendar.current.date(from: components) ?? Date()
            await refreshReminder()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await refreshReminder() }
            }
        }
        .alert("提醒未能开启", isPresented: $showingError) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("请检查系统通知权限，或稍后重试。")
        }
    }

    private func refreshReminder() async {
        permission = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        if savedEnabled && [.authorized, .provisional, .ephemeral].contains(permission) {
            enabled = await updateListeningReminder(enabled: true, at: time)
        } else if ![.authorized, .provisional, .ephemeral].contains(permission) {
            enabled = false
            savedEnabled = false
        }
    }

    private func changeReminder(_ value: Bool) {
        enabled = value
        desiredReminder = (value, time)
        scheduleRevision += 1
        guard !updating else { return }
        updating = true
        Task {
            var applied: Int
            var lastResult = (requestedEnabled: value, success: true)
            repeat {
                applied = scheduleRevision
                let target = desiredReminder ?? (enabled, time)
                let success = await updateListeningReminder(enabled: target.enabled, at: target.time)
                lastResult = (target.enabled, success)
            } while applied != scheduleRevision

            permission = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
            let finalEnabled = lastResult.requestedEnabled && lastResult.success
            enabled = finalEnabled
            savedEnabled = finalEnabled
            showingError = lastResult.requestedEnabled && !lastResult.success
            updating = false
        }
    }
}

private struct OfflineItem: Identifiable {
    let id: String
    let title: String
    let detail: String
    let bytes: Int64
}

private struct OfflineInventory {
    let audioItems: [OfflineItem]
    let articleBytes: Int64

    // The app bundle stays immutable for the lifetime of this process.
    static let load = Task.detached(priority: .utility) {
        OfflineInventory(audioItems: readAudioItems(), articleBytes: readArticleBytes())
    }

    private static func readAudioItems() -> [OfflineItem] {
        SoundTrack.all.map { track in
            let url = track.audioURL
            let bytes = (try? url?.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            let format = url?.pathExtension.uppercased() ?? "缺失"
            return OfflineItem(
                id: track.id,
                title: track.title,
                detail: url == nil ? "资源缺失，请重新安装应用" : "\(format) · 已随应用安装 · 可离线播放",
                bytes: Int64(bytes)
            )
        }
    }

    private static func readArticleBytes() -> Int64 {
        guard let folder = Bundle.main.resourceURL?.appending(path: "Science", directoryHint: .isDirectory),
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey]) else {
            return 0
        }
        return files.reduce(0) { total, url in
            total + Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
    }
}

struct OfflineContentView: View {
    @State private var inventory: OfflineInventory?

    var body: some View {
        SettingsDetailView(title: "离线内容") {
            SettingsNote(text: "所有已安装内容都会保留在本机，无需额外下载，也不会在后台消耗流量。这里显示的是应用包内资源的实际大小。")
            if let inventory {
                SettingsSection(title: "声景") {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(inventory.audioItems.enumerated()), id: \.element.id) { index, item in
                            if index > 0 { Divider().overlay(Palette.border).padding(.leading, 62) }
                            SettingsRow(
                                icon: item.bytes > 0 ? "checkmark.circle.fill" : "exclamationmark.circle",
                                title: item.title,
                                subtitle: "\(item.detail) · \(ByteCountFormatter.string(fromByteCount: item.bytes, countStyle: .file))",
                                color: item.bytes > 0 ? Palette.sage : Palette.peach
                            )
                        }
                    }
                }
                SettingsSection(title: "阅读") {
                    SettingsRow(
                        icon: "book.closed.fill",
                        title: "聆听科学 · 10 篇文章",
                        subtitle: "正文与配图已收录 · \(ByteCountFormatter.string(fromByteCount: inventory.articleBytes, countStyle: .file))",
                        color: Palette.peach
                    )
                }
            } else {
                ProgressView("正在读取离线内容")
            }
            SettingsNote(text: "这些内容是应用安装包的一部分，不能单独删除；如需释放空间，可通过系统管理应用。收听或阅读本身不需要网络。")
        }
        .task {
            let result = await OfflineInventory.load.value
            if !Task.isCancelled { inventory = result }
        }
    }
}

struct AccessibilitySettingsView: View {
    @AppStorage("quietflow.haptics") private var haptics = true
    @AppStorage("quietflow.articleTextSize") private var textSize = 18.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SettingsDetailView(title: "辅助功能") {
            SettingsSection(title: "阅读") {
                VStack(alignment: .leading, spacing: 14) {
                    Text("文章正文字号")
                        .font(.bodyFont(15, weight: .semibold))
                        .foregroundStyle(Palette.text)
                    Text("声音有节律，阅读有自己的速度。")
                        .font(.system(size: textSize, design: .rounded))
                        .foregroundStyle(Palette.text)
                        .lineSpacing(textSize * 0.35)
                    Slider(value: $textSize, in: 16...24, step: 1) {
                        Text("正文字号")
                    } minimumValueLabel: {
                        Text("A").font(.bodyFont(13))
                    } maximumValueLabel: {
                        Text("A").font(.bodyFont(21))
                    }
                    .tint(Palette.sage)
                    Text("\(Int(textSize)) 点 · 在「聆听科学」阅读页即时生效")
                        .font(.bodyFont(12))
                        .foregroundStyle(Palette.muted)
                }
                .padding(16)
            }
            SettingsSection(title: "动态与触感") {
                Toggle(isOn: $haptics) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("橘子呼噜与互动触感")
                            .font(.bodyFont(15, weight: .medium))
                        Text("抚摸橘子、长按呼噜共振与轻触交互时振动")
                            .font(.bodyFont(12))
                            .foregroundStyle(Palette.muted)
                    }
                }
                .foregroundStyle(Palette.text)
                .tint(Palette.sage)
                .padding(16)
            }
            SettingsNote(text: reduceMotion ? "系统已开启「减少动态效果」，已减弱连续动画。你可以在系统辅助功能设置中调整。" : "界面动效会跟随系统的「减少动态效果」设置；应用也支持 VoiceOver 阅读主要操作。")
            Link(destination: URL(string: UIApplication.openSettingsURLString)!) {
                SettingsRow(icon: "gear", title: "打开本应用的系统设置", subtitle: "查看权限与偏好；减少动态效果和旁白可在「设置 → 辅助功能」调整", color: Palette.sage, showsChevron: true)
            }
            .paperCard(cornerRadius: 20, shadowRadius: 8)
        }
    }
}

struct SupportView: View {
    @EnvironmentObject private var player: CalmPlayer

    var body: some View {
        SettingsDetailView(title: "支持") {
            Text("需要一点帮助？")
                .font(.display(24, weight: .semibold))
                .foregroundStyle(Palette.text)
            SettingsSection(title: "常见问题") {
                helpRow("音频需要联网吗？", answer: "不需要。全部 6 个窗景与本地专辑音频都已包含在安装包中，可以离线播放。首次安装后无需等待下载。")
                Divider().overlay(Palette.border).padding(.leading, 16)
                helpRow("怎样获得更好的聆听体验？", answer: "选择安静环境，以舒适音量聆听。涉及双耳节拍的内容需要左右声道分离，建议使用立体声耳机。")
                Divider().overlay(Palette.border).padding(.leading, 16)
                helpRow("签到结果是诊断吗？", answer: "不是。状态签到用于记录当下感受，不构成医学诊断。持续不适或影响生活时，请寻求专业支持。")
            }
            SettingsSection(title: "联系我们") {
                Link(destination: URL(string: "mailto:qspv@soka.tv?subject=%E8%BD%BB%E6%9D%BE%E9%A2%91%E7%8E%87%20App%20%E5%8F%8D%E9%A6%88")!) {
                    SettingsRow(icon: "envelope", title: "邮件反馈", subtitle: "qspv@soka.tv", color: Palette.sage, showsChevron: true)
                }
                Divider().overlay(Palette.border).padding(.leading, 62)
                Link(destination: URL(string: "tel:0755-83259870")!) {
                    SettingsRow(icon: "phone", title: "联系电话", subtitle: "0755-83259870", color: Palette.peach, showsChevron: true)
                }
                Divider().overlay(Palette.border).padding(.leading, 62)
                Link(destination: URL(string: "https://easyfreq.cn/explore")!) {
                    SettingsRow(icon: "safari", title: "访问轻松频率官网", subtitle: "easyfreq.cn/explore · 需要网络", color: Palette.sage, showsChevron: true)
                }
            }
            SettingsNote(text: "深圳音序科技有限公司 · 公众号「EasyFreq」。邮件和电话会交由系统对应的应用处理。")
        }
    }

    private func helpRow(_ title: String, answer: String) -> some View {
        DisclosureGroup {
            Text(answer)
                .font(.bodyFont(13))
                .foregroundStyle(Palette.muted)
                .lineSpacing(4)
                .padding(.top, 8)
        } label: {
            Text(title)
                .font(.bodyFont(14.5, weight: .semibold))
                .foregroundStyle(Palette.text)
        }
        .tint(Palette.sage)
        .padding(16)
    }
}

private struct LocalDataArchive: Codable {
    let app: String
    let exportedAt: Date
    let favorites: [SoundTrack]
    let listeningHistory: [ListeningRecord]
    let checkInRecords: [CheckInRecord]
}

private struct LocalDataExport: Transferable {
    let archive: LocalDataArchive

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { item in
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            return try encoder.encode(item.archive)
        }
        .suggestedFileName("轻松频率-本地数据.json")
    }
}

struct MyDataView: View {
    @EnvironmentObject private var player: CalmPlayer
    @State private var clearing: DataClearAction?

    private var export: LocalDataExport {
        let archive = LocalDataArchive(
            app: "轻松频率",
            exportedAt: Date(),
            favorites: player.favoriteTracks,
            listeningHistory: player.listeningHistory,
            checkInRecords: player.checkInRecords
        )
        return LocalDataExport(archive: archive)
    }

    var body: some View {
        SettingsDetailView(title: "我的数据") {
            SettingsNote(text: "收藏、聆听历史和签到答案仅保存在这台设备上，不需要登录，也不会自动上传。导出的 JSON 文件由你自行保存和分享。")
            HStack(spacing: 0) {
                dataStat("\(player.favoriteTracks.count)", label: "收藏声景")
                dataStat("\(player.listeningHistory.count)", label: "聆听记录")
                dataStat("\(player.checkInRecords.count)", label: "签到记录")
            }
            .padding(.vertical, 18)
            .paperCard(cornerRadius: 20, shadowRadius: 8)

            ShareLink(item: export, preview: SharePreview("轻松频率 · 本地数据", icon: Image(systemName: "square.and.arrow.up"))) {
                SettingsRow(icon: "square.and.arrow.up", title: "导出我的数据", subtitle: "收藏、聆听历史与签到答案 · JSON", color: Palette.sage)
            }
            .buttonStyle(.pressFeedback)
            .paperCard(cornerRadius: 20, shadowRadius: 8)
            SettingsSection(title: "删除本地记录") {
                Button { clearing = .favorites } label: {
                    SettingsRow(icon: "heart", title: "清除全部收藏", subtitle: "不影响聆听与签到记录", color: Palette.peach)
                }
                .buttonStyle(.pressFeedback)
                Divider().overlay(Palette.border).padding(.leading, 62)
                Button { clearing = .history } label: {
                    SettingsRow(icon: "trash", title: "删除聆听与签到记录", subtitle: "不影响收藏，此操作不能撤销", color: Palette.peach)
                }
                .buttonStyle(.pressFeedback)
            }
            SettingsNote(text: "删除只影响本机数据，不会删除应用内的音频或文章。正在播放时删除记录，会保留当前声音，但重新开始计时。")
        }
        .confirmationDialog(
            clearing?.title ?? "",
            isPresented: Binding(get: { clearing != nil }, set: { if !$0 { clearing = nil } }),
            titleVisibility: .visible,
            presenting: clearing
        ) { action in
            Button(action.confirmTitle, role: .destructive) {
                switch action {
                case .favorites: player.clearFavorites()
                case .history: player.clearListeningData()
                }
                clearing = nil
            }
            Button("取消", role: .cancel) { clearing = nil }
        } message: { _ in
            Text("此操作不能撤销。需要保留时，请先导出我的数据。")
        }
    }

    private func dataStat(_ value: String, label: String) -> some View {
        VStack(spacing: 6) {
            Text(value)
                .font(.display(26, weight: .semibold))
                .foregroundStyle(Palette.text)
            Text(label)
                .font(.bodyFont(11.5))
                .foregroundStyle(Palette.muted)
        }
        .frame(maxWidth: .infinity)
    }
}

private enum DataClearAction {
    case favorites
    case history

    var title: String {
        switch self {
        case .favorites: "清除全部收藏？"
        case .history: "删除聆听与签到记录？"
        }
    }

    var confirmTitle: String {
        switch self {
        case .favorites: "清除收藏"
        case .history: "删除记录"
        }
    }
}
