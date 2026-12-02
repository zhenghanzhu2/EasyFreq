import SwiftUI

// MARK: - 声音库列表（最近播放 / 收藏夹 / 完整记录）

enum LibraryPage: Identifiable {
    case recent
    case favorites
    case history

    var id: Int {
        switch self {
        case .recent: 0
        case .favorites: 1
        case .history: 2
        }
    }

    var title: String {
        switch self {
        case .recent: "最近播放"
        case .favorites: "收藏夹"
        case .history: "完整记录"
        }
    }
}

struct LibraryListView: View {
    @EnvironmentObject private var player: CalmPlayer
    @Environment(\.dismiss) private var dismiss
    let page: LibraryPage
    let onSelect: (SoundTrack) -> Void

    var body: some View {
        NavigationStack {
            ResponsiveScrollView(showsIndicators: false) {
                LazyVStack(spacing: 12) {
                    if page == .history {
                        historyContent
                    } else {
                        trackContent
                    }
                }
                .padding(20)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle(page.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") { dismiss() }
                        .foregroundStyle(Palette.sage)
                }
            }
        }
    }

    @ViewBuilder
    private var trackContent: some View {
        let tracks = page == .recent ? player.recentTracks : player.favoriteTracks
        if tracks.isEmpty {
            placeholderState(
                icon: page == .recent ? "clock" : "heart",
                title: page == .recent ? "还没有最近播放" : "还没有收藏",
                message: page == .recent ? "播放过的声音会出现在这里。" : "在播放界面点一下爱心，把喜欢的声音留在这里。"
            )
        } else {
            ForEach(tracks) { track in
                Button {
                    onSelect(track)
                } label: {
                    HStack(spacing: 14) {
                        TrackArtwork(track: track, size: 58)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(track.title)
                                .font(.display(17, weight: .medium))
                                .foregroundStyle(Palette.text)
                            Text(track.scene)
                                .font(.bodyFont(12))
                                .foregroundStyle(Palette.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 27))
                            .foregroundStyle(Palette.sage)
                    }
                    .padding(13)
                    .paperCard(cornerRadius: 20, shadowRadius: 7)
                }
                .buttonStyle(.pressFeedback)
            }
        }
    }

    @ViewBuilder
    private var historyContent: some View {
        if player.listeningHistory.isEmpty && player.checkInRecords.isEmpty {
            placeholderState(icon: "clock", title: "还没有活动记录", message: "你的聆听和签到记录会保存在这里。")
        } else {
            if !player.listeningHistory.isEmpty {
                Text("聆听")
                    .font(.display(19, weight: .medium))
                    .foregroundStyle(Palette.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ForEach(player.listeningHistory) { record in
                    let track = player.track(for: record.trackID)
                    HStack(spacing: 12) {
                        TrackArtwork(track: track, size: 48)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(track.title)
                                .font(.bodyFont(14.5, weight: .medium))
                                .foregroundStyle(Palette.text)
                            Text("\(record.date.formatted(date: .abbreviated, time: .shortened)) · \(String(format: "%.1f", record.seconds / 60)) 分钟")
                                .font(.bodyFont(11.5))
                                .foregroundStyle(Palette.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(12)
                    .paperCard(cornerRadius: 18, shadowRadius: 6)
                }
            }
            if !player.checkInRecords.isEmpty {
                Text("签到")
                    .font(.display(19, weight: .medium))
                    .foregroundStyle(Palette.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 10)
                ForEach(player.checkInRecords) { record in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(record.kind.title)
                                .font(.bodyFont(15, weight: .medium))
                                .foregroundStyle(Palette.text)
                            Text(record.date.formatted(date: .abbreviated, time: .shortened))
                                .font(.bodyFont(11.5))
                                .foregroundStyle(Palette.muted)
                            Text(record.summary)
                                .font(.bodyFont(12))
                                .foregroundStyle(Palette.muted)
                                .padding(.top, 2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text("\(record.score)")
                            .font(.display(26))
                            .foregroundStyle(Palette.paperButtonFill)
                    }
                    .padding(15)
                    .paperCard(cornerRadius: 18, shadowRadius: 6)
                }
            }
        }
    }
}

// MARK: - 设置（统一暖燕麦棉纸手账风）

private enum SettingsDestination: Hashable {
    case experience, reminder, offline, accessibility, companion, support, data
}

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("quietflow.appearance") private var appTheme: AppTheme = .dark

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(LiquidGlassSettings.enabledKey) private var liquidGlassEnabled = true
    @AppStorage(LiquidGlassSettings.intensityKey) private var liquidGlassIntensity = LiquidGlassSettings.defaultIntensity

    @State private var destination: SettingsDestination?
    @State private var showingOnboardingReplay = false

    var body: some View {
        NavigationStack {
            ResponsiveScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 22) {
                    // 界面外观（精致斜切主题预览卡）
                    SettingsSection(title: "界面外观") {
                        HStack(spacing: 12) {
                            ForEach(AppTheme.allCases) { theme in
                                let selected = appTheme == theme
                                Button {
                                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                                        appTheme = theme
                                    }
                                } label: {
                                    VStack(spacing: 9) {
                                        ThemePreview(theme: theme, isSelected: selected)
                                        HStack(spacing: 4) {
                                            Image(systemName: theme.icon)
                                                .font(.system(size: 10.5))
                                            Text(theme.title)
                                                .font(.bodyFont(12, weight: selected ? .semibold : .regular))
                                        }
                                        .foregroundStyle(selected ? Palette.sage : Palette.muted)
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.pressFeedback)
                                .accessibilityLabel(theme.title)
                                .accessibilityAddTraits(selected ? .isSelected : [])
                            }
                        }
                        .padding(16)
                    }

                    SettingsSection(title: "液态玻璃") {
                        glassSettings
                    }

                    // 3. 更多设置（统一暖陶橘 & 蜂蜜杏双色调图标）
                    SettingsSection(title: "更多设置") {
                        Button { destination = .experience } label: {
                            SettingsRow(icon: "iphone.gen3", title: "使用方式", subtitle: "本地体验 · 无需登录或订阅", color: Palette.sage, showsChevron: true)
                        }
                        .buttonStyle(.pressFeedback)
                        Divider().overlay(Palette.border).padding(.leading, 62)

                        Button { showingOnboardingReplay = true } label: {
                            SettingsRow(icon: "book.pages", title: "开场绘本", subtitle: "重看轻松频率的三幕介绍", color: Palette.peach, showsChevron: true)
                        }
                        .buttonStyle(.pressFeedback)
                        Divider().overlay(Palette.border).padding(.leading, 62)

                        Button { destination = .reminder } label: {
                            SettingsRow(icon: "bell", title: "聆听提醒", subtitle: "设置每日安静时刻", color: Palette.peach, showsChevron: true)
                        }
                        .buttonStyle(.pressFeedback)
                        Divider().overlay(Palette.border).padding(.leading, 62)

                        Button { destination = .offline } label: {
                            SettingsRow(icon: "arrow.down.circle", title: "离线内容", subtitle: "声景与文章 · 已随应用安装", color: Palette.sage, showsChevron: true)
                        }
                        .buttonStyle(.pressFeedback)
                        Divider().overlay(Palette.border).padding(.leading, 62)

                        Button { destination = .accessibility } label: {
                            SettingsRow(icon: "accessibility", title: "辅助功能", subtitle: "文字大小、动态与触感反馈", color: Palette.sage, showsChevron: true)
                        }
                        .buttonStyle(.pressFeedback)
                        Divider().overlay(Palette.border).padding(.leading, 62)

                        Button { destination = .companion } label: {
                            SettingsRow(icon: "pawprint.fill", title: "橘子与里程碑", subtitle: "语气包、共听收集与无期限共同里程碑", color: Palette.peach, showsChevron: true)
                        }
                        .buttonStyle(.pressFeedback)
                        Divider().overlay(Palette.border).padding(.leading, 62)

                        Button { destination = .support } label: {
                            SettingsRow(icon: "questionmark.circle", title: "支持", subtitle: "使用帮助与联系方式", color: Palette.sage, showsChevron: true)
                        }
                        .buttonStyle(.pressFeedback)
                        Divider().overlay(Palette.border).padding(.leading, 62)

                        Button { destination = .data } label: {
                            SettingsRow(icon: "internaldrive", title: "我的数据", subtitle: "导出或删除本地记录", color: Palette.sage, showsChevron: true)
                        }
                        .buttonStyle(.pressFeedback)
                    }

                    // 4. 关于
                    SettingsSection(title: "关于轻松频率") {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("以原创音乐为核心的本地放松播放器。收藏、聆听与签到数据仅保存在这台设备上，无需账号。文章正文和配图已随应用收录；主动打开官网或联系支持时需要网络。")
                                .font(.bodyFont(13))
                                .foregroundStyle(Palette.text.opacity(0.76))
                                .lineSpacing(5)
                            Text("自查结果只用于记录当下感受，不构成医学诊断。")
                                .font(.bodyFont(11.5))
                                .foregroundStyle(Palette.muted)
                        }
                        .padding(16)
                    }

                    let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
                    Text("轻松频率 \(appVersion) · iPhone 本地体验")
                        .font(.bodyFont(11.5))
                        .foregroundStyle(Palette.muted.opacity(0.8))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationDestination(item: $destination) { destination in
                switch destination {
                case .experience: LocalExperienceView()
                case .reminder: ReminderSettingsView()
                case .offline: OfflineContentView()
                case .accessibility: AccessibilitySettingsView()
                case .companion: CompanionPersonalizationView()
                case .support: SupportView()
                case .data: MyDataView()
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .font(.bodyFont(15, weight: .semibold))
                        .foregroundStyle(Palette.sage)
                }
            }
            .fullScreenCover(isPresented: $showingOnboardingReplay) {
                OnboardingView(
                    mode: .replay,
                    onComplete: { _ in showingOnboardingReplay = false },
                    onSkip: { showingOnboardingReplay = false }
                )
            }
        }
    }

    private var glassSettings: some View {
        VStack(alignment: .leading, spacing: 13) {
            Toggle("液态玻璃", isOn: $liquidGlassEnabled)
                .font(.bodyFont(15, weight: .semibold))
                .tint(Palette.sage)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("效果强度")
                    Spacer()
                    Text("\(Int((liquidGlassIntensity * 100).rounded()))%")
                        .monospacedDigit()
                }
                .font(.bodyFont(12, weight: .medium))
                .foregroundStyle(Palette.muted)
                Slider(value: $liquidGlassIntensity, in: 0...1, step: 0.05) {
                    Text("液态玻璃效果强度")
                }
                .tint(Palette.sage)
                .accessibilityValue("\(Int((liquidGlassIntensity * 100).rounded()))%")
            }
            .disabled(!liquidGlassEnabled || reduceTransparency)
            .opacity(liquidGlassEnabled && !reduceTransparency ? 1 : 0.5)

            ZStack(alignment: .trailing) {
                Color.clear
                Label("效果预览", systemImage: "sun.horizon")
                    .font(.bodyFont(12, weight: .semibold))
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 9)
                    .warmGlassPill(in: Capsule())
                    .padding(11)
            }
            .frame(minHeight: 66)
            .background {
                BossSceneArt(scene: .sea, active: false, painterly: true, maxPixelSize: 320)
                    .accessibilityHidden(true)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))

            if reduceTransparency {
                Text("系统已开启「降低透明度」，当前使用实色外观。")
                    .font(.bodyFont(11.5))
                    .foregroundStyle(Palette.muted)
            }
        }
        .foregroundStyle(Palette.text)
        .padding(16)
    }

    private func settingsIconTile(_ systemName: String, color: Color) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 14.5, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: 34, height: 34)
            .background(Palette.surfaceLight, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Palette.border.opacity(0.75), lineWidth: 0.8)
            )
    }
}

// MARK: - 45° 斜切主题骨架预览卡（无汉字劈裂）

private struct DiagonalHalfShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct ThemePreview: View {
    let theme: AppTheme
    let isSelected: Bool

    private let lightBg = Color(red: 0.965, green: 0.945, blue: 0.914)    // #F6F1E9
    private let lightCard = Color(red: 1.000, green: 0.992, blue: 0.984)  // #FFFDFB
    private let lightLine = Color(red: 0.216, green: 0.169, blue: 0.129).opacity(0.22)

    private let darkBg = Color(red: 0.118, green: 0.098, blue: 0.086)     // #1E1916
    private let darkCard = Color(red: 0.184, green: 0.153, blue: 0.133)   // #2F2722
    private let darkLine = Color(red: 0.980, green: 0.949, blue: 0.910).opacity(0.26)

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                switch theme {
                case .light:
                    miniCanvas(bg: lightBg, card: lightCard, line: lightLine)
                case .dark:
                    miniCanvas(bg: darkBg, card: darkCard, line: darkLine)
                case .system:
                    ZStack {
                        miniCanvas(bg: lightBg, card: lightCard, line: lightLine)
                        miniCanvas(bg: darkBg, card: darkCard, line: darkLine)
                            .clipShape(DiagonalHalfShape())
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 70)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(isSelected ? Palette.sage : Palette.border, lineWidth: isSelected ? 2 : 1)
            )

            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.sage)
                    .background(Circle().fill(Palette.surface).padding(2))
                    .offset(x: -5, y: 5)
            }
        }
    }

    private func miniCanvas(bg: Color, card: Color, line: Color) -> some View {
        ZStack {
            bg
            VStack(alignment: .leading, spacing: 6) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(card)
                    .frame(height: 26)
                    .overlay(alignment: .leading) {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(Palette.sage)
                                .frame(width: 11, height: 11)
                            VStack(alignment: .leading, spacing: 3) {
                                Capsule().fill(line).frame(width: 28, height: 3)
                                Capsule().fill(line.opacity(0.65)).frame(width: 18, height: 2.5)
                            }
                        }
                        .padding(.horizontal, 7)
                    }

                HStack(spacing: 5) {
                    Capsule().fill(Palette.sage.opacity(0.85)).frame(width: 22, height: 6)
                    Capsule().fill(card).frame(height: 6)
                }
            }
            .padding(10)
        }
    }
}

// MARK: - 状态签到

struct CheckInContainerView: View {
    @EnvironmentObject private var player: CalmPlayer
    @Environment(\.dismiss) private var dismiss
    @State private var kind: CheckInKind?
    @State private var step = 0
    @State private var answers: [Int] = []
    @State private var completedRecord: CheckInRecord?

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.background.ignoresSafeArea()
                if let completedRecord {
                    resultView(record: completedRecord)
                } else if let kind {
                    questionView(kind: kind)
                } else {
                    chooserView
                }
            }
            .navigationTitle(completedRecord == nil ? "状态签到" : "签到完成")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") { dismiss() }
                        .foregroundStyle(Palette.sage)
                }
            }
        }
        .presentationDetents([.large])
        .presentationBackground(Palette.background)
    }

    private var chooserView: some View {
        ResponsiveScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                Text("你希望完成哪一次自查？")
                    .font(.display(25))
                    .foregroundStyle(Palette.text)
                Text("选择最贴近此刻需要的一项，答案只保存在本机。")
                    .font(.bodyFont(13))
                    .foregroundStyle(Palette.muted)
                ForEach(CheckInKind.allCases) { item in
                    Button {
                        kind = item
                        step = 0
                        answers = []
                    } label: {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Image(systemName: item == .anxiety ? "wind" : "figure.mind.and.body")
                                    .font(.system(size: 32))
                                Spacer()
                                Text("\(item.questions.count) 个问题")
                                    .font(.bodyFont(12, weight: .medium))
                            }
                            Text(item.title)
                                .font(.display(24))
                            Text(item.subtitle)
                                .font(.bodyFont(14))
                                .lineSpacing(4)
                            Text("开始自查")
                                .font(.bodyFont(14, weight: .semibold))
                                .foregroundStyle(Palette.paperButtonFill)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 10)
                                .background(Palette.background.opacity(0.94), in: Capsule())
                        }
                        .foregroundStyle(Palette.paperButtonInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                        .background(Palette.paperButtonFill, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    }
                    .buttonStyle(.pressFeedback)
                }
                Text("这是一项日常状态记录，不是医学量表或诊断。")
                    .font(.bodyFont(12))
                    .foregroundStyle(Palette.muted)
            }
            .padding(20)
        }
    }

    private func questionView(kind: CheckInKind) -> some View {
        ResponsiveScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(kind.title) · 第 \(step + 1)/\(kind.questions.count) 题")
                        .font(.bodyFont(13, weight: .medium))
                        .foregroundStyle(Palette.sage)
                    ProgressView(value: Double(step), total: Double(kind.questions.count))
                        .tint(Palette.sage)
                }
                Text("最近两周，这句话与你的感受有多相符？")
                    .font(.bodyFont(13))
                    .foregroundStyle(Palette.muted)
                Text(kind.questions[step])
                    .font(.display(27))
                    .foregroundStyle(Palette.text)
                    .lineSpacing(6)
                    .padding(.bottom, 8)
                VStack(spacing: 12) {
                    let questionIndex = step
                    ForEach(Array(CheckInOptions.titles.enumerated()), id: \.offset) { index, title in
                        Button {
                            answer(index, for: questionIndex)
                        } label: {
                            HStack {
                                Text(title)
                                    .font(.bodyFont(16, weight: .medium))
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Palette.muted)
                            }
                            .foregroundStyle(Palette.text)
                            .padding(18)
                            .paperCard(cornerRadius: 18, shadowRadius: 6)
                        }
                        .buttonStyle(.pressFeedback)
                    }
                }
                if step > 0 {
                    Button {
                        guard step > 0, !answers.isEmpty, completedRecord == nil else { return }
                        answers.removeLast()
                        step -= 1
                    } label: {
                        Text("上一题")
                            .font(.bodyFont(14, weight: .medium))
                            .foregroundStyle(Palette.muted)
                            .frame(minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressFeedback)
                }
            }
            .padding(20)
            .padding(.bottom, 12)
        }
    }

    private func answer(_ value: Int, for questionIndex: Int) {
        guard let kind, completedRecord == nil, step == questionIndex, answers.count == questionIndex else { return }
        answers.append(value)
        if answers.count == kind.questions.count {
            completedRecord = player.saveCheckIn(kind: kind, answers: answers)
        } else {
            step += 1
        }
    }

    private func resultView(record: CheckInRecord) -> some View {
        ResponsiveScrollView(showsIndicators: false) {
            VStack(spacing: 24) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 66))
                    .foregroundStyle(Palette.sage)
                    .padding(.top, 24)
                Text("这一次感受，已被认真记录")
                    .font(.display(24))
                    .foregroundStyle(Palette.text)
                    .multilineTextAlignment(.center)
                Text("\(record.score) / \(record.maximumScore)")
                    .font(.display(48))
                    .foregroundStyle(Palette.paperButtonFill)
                Text(record.summary)
                    .font(.bodyFont(16))
                    .foregroundStyle(Palette.text)
                    .multilineTextAlignment(.center)
                    .lineSpacing(5)
                    .padding(.horizontal, 10)
                Text("分数只用于和自己的身体感受做对照，不用于诊断。如果不适持续或影响生活，请考虑寻求专业支持。")
                    .font(.bodyFont(12))
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                Button {
                    dismiss()
                } label: {
                    Text("完成")
                        .font(.bodyFont(16, weight: .semibold))
                        .foregroundStyle(Palette.paperButtonInk)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Palette.paperButtonFill, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.pressFeedback)
                .padding(.top, 12)
            }
            .padding(24)
        }
    }
}
