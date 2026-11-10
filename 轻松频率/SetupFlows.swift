import SwiftUI

// MARK: - 睡前降落 / 专注空间（老板版设置流程）

enum SetupScreen: Identifiable {
    case sleep
    case focus

    var id: String {
        switch self {
        case .sleep: "sleep"
        case .focus: "focus"
        }
    }
}

struct SleepSetupView: View {
    @EnvironmentObject private var player: CalmPlayer
    let onBack: () -> Void
    let onStart: () -> Void

    @State private var minutes = 20
    @State private var keepRain = true
    @State private var showingBrainDump = false
    @State private var dumpSaved = false

    @AppStorage("easyfreq.braindump") private var savedDump = ""

    private var recommendedTrack: SoundTrack {
        SoundTrack.all.first { $0.category == "01 睡眠" } ?? .sleep
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                PageHeaderBar(title: "睡前降落", onBack: onBack)
                    .padding(.top, 22)

                // 推荐横幅
                ZStack(alignment: .bottomLeading) {
                    BossSceneArt(scene: .rain, active: true)
                        .frame(height: 184)
                    LinearGradient(
                        colors: [.clear, Palette.background.opacity(0.72)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    Text("今晚推荐 · \(recommendedTrack.title)")
                        .font(.bodyFont(12))
                        .tracking(1)
                        .foregroundStyle(Palette.text)
                        .padding(16)
                }
                .clipShape(RoundedRectangle(cornerRadius: 24))
                .padding(.top, 20)

                // 文案
                VStack(alignment: .leading, spacing: 12) {
                    GreetingLabel(text: "结束这一天")
                    Text("今晚不用急着睡着，\n我们先一起慢下来。")
                        .font(.display(28))
                        .lineSpacing(8)
                        .foregroundStyle(Palette.text)
                    Text("小频会陪你完成一段柔和的降落。没有打卡，也没有睡眠质量评分。")
                        .font(.bodyFont(13))
                        .lineSpacing(8)
                        .foregroundStyle(Palette.text.opacity(0.72))
                }
                .padding(.top, 26)

                // 三个步骤
                VStack(spacing: 0) {
                    SleepStep(index: "01", title: "放下思绪", detail: "把脑内待办轻轻收起来", time: "2 分钟")
                    SleepStep(index: "02", title: "身体松弛", detail: "声音与光影一起放慢", time: "5 分钟")
                    SleepStep(index: "03", title: "进入雨夜", detail: "声场逐渐变暗、变远", time: "直至结束")
                }
                .overlay(alignment: .top) { Rectangle().fill(Palette.border).frame(height: 1) }
                .overlay(alignment: .bottom) { Rectangle().fill(Palette.border).frame(height: 1) }
                .padding(.top, 26)

                // 时长
                VStack(spacing: 12) {
                    HStack {
                        Text("陪伴时长")
                            .font(.bodyFont(13))
                            .foregroundStyle(Palette.text)
                        Spacer()
                        Text("\(minutes) 分钟")
                            .font(.bodyFont(12, weight: .medium))
                            .foregroundStyle(Palette.sage)
                    }
                    HStack(spacing: 8) {
                        ForEach([15, 20, 30], id: \.self) { value in
                            OptionChip(title: "\(value) 分钟", active: minutes == value) {
                                minutes = value
                            }
                        }
                    }
                }
                .padding(.top, 24)

                // 结尾雨声开关
                Button {
                    withAnimation(.easeOut(duration: 0.18)) { keepRain.toggle() }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("结束后留一点雨声")
                                .font(.bodyFont(13, weight: .medium))
                                .foregroundStyle(Palette.text)
                            Text(keepRain ? "音乐退场，雨声会轻轻留下" : "结束时所有声音一起淡出")
                                .font(.bodyFont(11))
                                .foregroundStyle(Palette.text.opacity(0.58))
                        }
                        Spacer()
                        Capsule()
                            .fill(keepRain ? Palette.sage : Palette.text.opacity(0.15))
                            .frame(width: 44, height: 26)
                            .overlay(alignment: keepRain ? .trailing : .leading) {
                                Circle()
                                    .fill(keepRain ? Palette.background : Palette.text)
                                    .frame(width: 18, height: 18)
                                    .padding(4)
                            }
                            .animation(.easeOut(duration: 0.18), value: keepRain)
                    }
                    .frame(minHeight: 68)
                }
                .buttonStyle(.plain)
                .overlay(alignment: .top) { Rectangle().fill(Palette.border).frame(height: 1) }
                .overlay(alignment: .bottom) { Rectangle().fill(Palette.border).frame(height: 1) }
                .padding(.top, 24)

                // 脑内待办
                SecondaryPillButton(
                    title: dumpSaved ? "脑内待办已收好" : "先把脑内待办放到这里",
                    systemImage: "pencil.and.list.clipboard",
                    checked: dumpSaved
                ) {
                    showingBrainDump = true
                }
                .padding(.top, 16)

                // 开始
                PrimaryPillButton(title: "开始睡前降落", systemImage: "moon.stars") {
                    player.selectTrack(recommendedTrack)
                    player.setDuration(minutes)
                    if !player.isPlaying { player.playPause() }
                    onStart()
                }
                .padding(.top, 20)
                .padding(.bottom, 40)
            }
            .padding(.horizontal, 22)
        }
        .background(Palette.background.ignoresSafeArea())
        .overlay {
            if showingBrainDump {
                BrainDumpModal(
                    savedText: savedDump,
                    onClose: { showingBrainDump = false },
                    onSave: { text in
                        savedDump = text
                        dumpSaved = !text.isEmpty
                        showingBrainDump = false
                    }
                )
            }
        }
    }
}

private struct SleepStep: View {
    let index: String
    let title: String
    let detail: String
    let time: String

    var body: some View {
        HStack(spacing: 10) {
            Text(index)
                .font(.bodyFont(11))
                .foregroundStyle(Palette.sage)
                .frame(width: 28, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.bodyFont(14, weight: .medium))
                    .foregroundStyle(Palette.text)
                Text(detail)
                    .font(.bodyFont(11))
                    .foregroundStyle(Palette.text.opacity(0.56))
            }
            Spacer()
            Text(time)
                .font(.bodyFont(11))
                .foregroundStyle(Palette.text.opacity(0.62))
        }
        .frame(minHeight: 74)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Palette.border).frame(height: 1)
        }
    }
}

struct FocusSetupView: View {
    @EnvironmentObject private var player: CalmPlayer
    let onBack: () -> Void
    let onStart: () -> Void

    @State private var minutes = 25

    private var focusTracks: [SoundTrack] {
        SoundTrack.all.filter { $0.category == "02 专注" }
    }

    @State private var sceneID: String = ""

    private var selectedTrack: SoundTrack {
        focusTracks.first { $0.id == sceneID } ?? focusTracks.first ?? .focus
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                PageHeaderBar(title: "专注空间", onBack: onBack)
                    .padding(.top, 22)

                // 同心圆视觉
                ZStack {
                    Circle().stroke(Palette.sage.opacity(0.2), lineWidth: 1).frame(width: 218, height: 218)
                    Circle().stroke(Palette.sage.opacity(0.34), lineWidth: 1).frame(width: 164, height: 164)
                    Circle().fill(Palette.sage.opacity(0.06)).frame(width: 116, height: 116)
                    VStack(spacing: 2) {
                        Image(systemName: "scope")
                            .font(.system(size: 26))
                            .foregroundStyle(Palette.sage)
                        Text("\(minutes)")
                            .font(.display(48))
                            .foregroundStyle(Palette.text)
                        Text("分钟，不被打扰")
                            .font(.bodyFont(11))
                            .foregroundStyle(Palette.text.opacity(0.64))
                    }
                }
                .frame(height: 250)
                .frame(maxWidth: .infinity)

                // 文案
                VStack(alignment: .leading, spacing: 12) {
                    GreetingLabel(text: "守住眼前这一段时间")
                    Text("世界先等一下，\n我只做这一件事。")
                        .font(.display(28))
                        .lineSpacing(8)
                        .foregroundStyle(Palette.text)
                    Text("声音稳定、可预期，没有突然出现的旋律，也不会在中途打断你。")
                        .font(.bodyFont(13))
                        .lineSpacing(8)
                        .foregroundStyle(Palette.text.opacity(0.72))
                }
                .padding(.top, 12)

                // 时长
                VStack(spacing: 12) {
                    HStack {
                        Text("专注时长")
                            .font(.bodyFont(13))
                            .foregroundStyle(Palette.text)
                        Spacer()
                        Text("\(minutes) 分钟")
                            .font(.bodyFont(12, weight: .medium))
                            .foregroundStyle(Palette.sage)
                    }
                    HStack(spacing: 8) {
                        ForEach([25, 45, 50], id: \.self) { value in
                            OptionChip(title: "\(value) 分钟", active: minutes == value) {
                                minutes = value
                            }
                        }
                    }
                }
                .padding(.top, 26)

                // 背景声场
                VStack(spacing: 12) {
                    HStack {
                        Text("背景声场")
                            .font(.bodyFont(13))
                            .foregroundStyle(Palette.text)
                        Spacer()
                        Text(selectedTrack.title)
                            .font(.bodyFont(12, weight: .medium))
                            .foregroundStyle(Palette.sage)
                    }
                    HStack(spacing: 8) {
                        ForEach(focusTracks) { track in
                            OptionChip(title: track.title, active: sceneID == track.id) {
                                sceneID = track.id
                            }
                        }
                    }
                }
                .padding(.top, 24)

                // 承诺
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "water.waves")
                        .font(.system(size: 15))
                        .foregroundStyle(Palette.sage)
                        .padding(.top, 2)
                    Text("开始后只保留时间与暂停按钮。想调整声场时，也可以随时打开。")
                        .font(.bodyFont(12))
                        .lineSpacing(5)
                        .foregroundStyle(Palette.text.opacity(0.66))
                }
                .padding(.vertical, 14)
                .overlay(alignment: .top) { Rectangle().fill(Palette.border).frame(height: 1) }
                .overlay(alignment: .bottom) { Rectangle().fill(Palette.border).frame(height: 1) }
                .padding(.top, 24)

                PrimaryPillButton(title: "进入专注空间", systemImage: "scope") {
                    player.selectTrack(selectedTrack)
                    player.setDuration(minutes)
                    if !player.isPlaying { player.playPause() }
                    onStart()
                }
                .padding(.top, 20)
                .padding(.bottom, 40)
            }
            .padding(.horizontal, 22)
        }
        .background(Palette.background.ignoresSafeArea())
        .onAppear {
            if sceneID.isEmpty { sceneID = focusTracks.first?.id ?? "" }
        }
    }
}

// MARK: - 脑内待办抽屉

struct BrainDumpModal: View {
    let savedText: String
    let onClose: () -> Void
    let onSave: (String) -> Void

    @State private var text: String = ""

    var body: some View {
        ModalSheet(title: "把明天先放到这里", onClose: onClose) {
            Text("不用整理，也不用担心措辞。写下来之后，今晚可以先不带着它。")
                .font(.bodyFont(13))
                .lineSpacing(6)
                .foregroundStyle(Palette.text.opacity(0.7))
                .padding(.top, 14)

            VStack(alignment: .leading, spacing: 8) {
                Text("脑内待办")
                    .font(.bodyFont(12))
                    .foregroundStyle(Palette.sage)
                TextEditor(text: $text)
                    .font(.bodyFont(14))
                    .foregroundStyle(Palette.text)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 120)
                    .padding(12)
                    .background(Palette.surface.opacity(0.28), in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Palette.border, lineWidth: 1))
                    .overlay(alignment: .topLeading) {
                        if text.isEmpty {
                            Text("比如：明早记得回复那封信……")
                                .font(.bodyFont(14))
                                .foregroundStyle(Palette.text.opacity(0.4))
                                .padding(.top, 21)
                                .padding(.leading, 17)
                                .allowsHitTesting(false)
                        }
                    }
            }
            .padding(.top, 20)

            PrimaryPillButton(title: "替我收好，今晚不再提醒", systemImage: "checkmark") {
                onSave(text)
            }
            .padding(.top, 16)

            Text("内容只保存在这台设备上，不会上传。")
                .font(.bodyFont(10))
                .foregroundStyle(Palette.text.opacity(0.5))
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 14)
        }
        .onAppear { text = savedText }
    }
}
