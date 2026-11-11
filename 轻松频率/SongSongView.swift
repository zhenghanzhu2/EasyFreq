import SwiftUI
import Speech
import AVFoundation

// MARK: - 情绪规则（不用 AI 模型：关键词匹配 → 动作回应 → 板块推歌）

enum PetEmotion: String {
    case tired, sleepy, distracted, lonely, happy
}

private struct PetRule {
    let keywords: [String]
    let emotion: PetEmotion
    let image: String      // 松松表情图
    let status: String     // 界面提示语
    let category: String?  // 推歌板块；nil 表示用按时段的今日推荐
}

private enum PetRules {
    static let all: [PetRule] = [
        PetRule(
            keywords: ["累", "疲惫", "辛苦", "好累", "压力大", "焦虑", "烦", "紧绷", "喘不过气", "加班", "紧绷绷"],
            emotion: .tired, image: "PetRelax",
            status: "松松蹭了蹭你，放一首慢慢放松的",
            category: "03 深度放松"
        ),
        PetRule(
            keywords: ["睡不着", "失眠", "睡觉", "晚安", "困", "入睡", "熬夜", "晚睡", "睡眠"],
            emotion: .sleepy, image: "PetSleepy",
            status: "松松打了个哈欠，陪你慢慢入睡",
            category: "01 睡眠"
        ),
        PetRule(
            keywords: ["专注", "工作", "学习", "静不下", "分心", "效率", "看书", "写作业", "开会", "静不下来"],
            emotion: .distracted, image: "PetFocus",
            status: "松松认真地看着你，守一段专注时间",
            category: "02 专注"
        ),
        PetRule(
            keywords: ["陪", "孤独", "难过", "想哭", "emo", "孤单", "心情差", "丧", "委屈", "寂寞"],
            emotion: .lonely, image: "PetWave",
            status: "松松跑过来陪着你，放一点雨声",
            category: "04 雨声"
        ),
        PetRule(
            keywords: ["开心", "不错", "心情好", "棒", "太好了", "哈哈", "舒服", "挺好"],
            emotion: .happy, image: "PetJoy",
            status: "松松开心得转了个圈，送你一首今天合适的",
            category: nil
        ),
    ]

    static let fallback = PetRule(
        keywords: [], emotion: .happy, image: "PetThink",
        status: "松松歪着头想了想，为你挑了一首刚刚好的",
        category: nil
    )

    static func match(_ input: String) -> PetRule {
        for rule in all where rule.keywords.contains(where: { input.contains($0) }) {
            return rule
        }
        return fallback
    }
}

// MARK: - 松松互动页

private struct PetPose {
    var scale: CGFloat = 1
    var rotation: Double = 0
    var offset: CGSize = .zero
    static let identity = PetPose()
}

struct SongSongView: View {
    @EnvironmentObject private var player: CalmPlayer
    @Environment(\.dismiss) private var dismiss

    @State private var input = ""
    @State private var petImage = "PetHero"
    @State private var pose = PetPose.identity
    @State private var status = "打字或按住说话，告诉松松你今天怎么样"
    @State private var busy = false
    @State private var breathe: CGFloat = 1
    @StateObject private var listener = VoiceInputListener()

    private let chips = ["好累", "睡不着", "静不下来", "有点emo", "今天还不错"]

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()

            VStack(spacing: 0) {

                // 顶栏
                HStack {
                    Text("松松")
                        .font(.bodyFont(17, weight: .semibold))
                        .tracking(2)
                        .foregroundStyle(Palette.text)
                    Spacer()
                    Button {
                        listener.stop()
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Palette.text.opacity(0.7))
                            .frame(width: 34, height: 34)
                            .background(Palette.surface.opacity(0.5), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 22)
                .frame(height: 58)

                Spacer()

                // 松松形象（点击会挥手）
                ZStack {
                    RadialGradient(
                        colors: [Palette.sage.opacity(0.16), Color.clear],
                        center: .center,
                        startRadius: 30,
                        endRadius: 190
                    )
                    Image(petImage)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 248)
                        .scaleEffect(pose.scale * breathe)
                        .rotationEffect(.degrees(pose.rotation))
                        .offset(pose.offset)
                        .shadow(color: Palette.sage.opacity(0.25), radius: 28, y: 12)
                }
                .frame(height: 310)
                .contentShape(Rectangle())
                .onTapGesture {
                    guard !busy else { return }
                    Task { await waveHello() }
                }

                Text(status)
                    .font(.bodyFont(13))
                    .tracking(0.5)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Palette.text.opacity(0.72))
                    .frame(maxWidth: 280)
                    .frame(height: 44)

                Spacer()

                // 快捷情绪
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(chips, id: \.self) { chip in
                            Button {
                                submit(chip)
                            } label: {
                                Text(chip)
                                    .font(.bodyFont(12, weight: .medium))
                                    .foregroundStyle(Palette.sage)
                                    .padding(.horizontal, 14)
                                    .frame(height: 34)
                                    .background(Palette.sage.opacity(0.1), in: Capsule())
                                    .overlay(Capsule().stroke(Palette.sage.opacity(0.35), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                            .disabled(busy)
                            .opacity(busy ? 0.5 : 1)
                        }
                    }
                    .padding(.horizontal, 22)
                }

                // 输入区：语音 + 文字
                HStack(spacing: 10) {
                    Button {
                        if listener.recording {
                            listener.stop()
                            if !listener.heard.isEmpty {
                                submit(listener.heard)
                            }
                        } else {
                            listener.start()
                        }
                    } label: {
                        Image(systemName: listener.recording ? "stop.fill" : "mic.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(listener.recording ? Palette.background : Palette.sage)
                            .frame(width: 42, height: 42)
                            .background(listener.recording ? Palette.peach : Palette.sage.opacity(0.12), in: Circle())
                            .overlay(Circle().stroke(Palette.sage.opacity(listener.recording ? 0 : 0.35), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(busy)
                    .onChange(of: listener.recording) { _, recording in
                        if recording {
                            status = "松松竖着耳朵在听……再点一下结束"
                        }
                    }
                    .onChange(of: listener.heard) { _, heard in
                        if listener.recording, !heard.isEmpty {
                            input = heard
                        }
                    }
                    .onChange(of: listener.problem) { _, problem in
                        if let problem {
                            status = problem
                        }
                    }

                    TextField("今天过得怎么样？", text: $input)
                        .font(.bodyFont(14))
                        .foregroundStyle(Palette.text)
                        .padding(.horizontal, 14)
                        .frame(height: 42)
                        .background(Palette.surface.opacity(0.5), in: RoundedRectangle(cornerRadius: 21))
                        .overlay(RoundedRectangle(cornerRadius: 21).stroke(Palette.border, lineWidth: 1))
                        .submitLabel(.send)
                        .onSubmit { submit(input) }

                    Button {
                        submit(input)
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Palette.background)
                            .frame(width: 42, height: 42)
                            .background(input.isEmpty || busy ? Palette.sage.opacity(0.3) : Palette.sage, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(input.isEmpty || busy)
                }
                .padding(.horizontal, 22)
                .padding(.top, 14)
                .padding(.bottom, 26)
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) {
                breathe = 1.04
            }
        }
        .onDisappear { listener.stop() }
    }

    // MARK: 提交：匹配情绪 → 动作回应 → 推歌

    private func submit(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !busy else { return }
        input = ""
        listener.heard = ""
        let rule = PetRules.match(trimmed)
        Task { await respond(to: rule) }
    }

    private func respond(to rule: PetRule) async {
        busy = true
        petImage = rule.image
        status = rule.status

        switch rule.emotion {
        case .tired, .lonely: await nuzzle()
        case .sleepy: await doze()
        case .distracted: await leanIn()
        case .happy: await rule.category == nil && rule.image == "PetThink" ? tilt() : spin()
        }

        // 推歌：板块内随机（没匹配到就按时段推荐）
        let track: SoundTrack
        if let category = rule.category {
            let pool = SoundTrack.all.filter { $0.category == category && $0.id != player.currentTrack.id }
            track = pool.randomElement()
                ?? SoundTrack.all.first { $0.category == category }
                ?? player.dailyRecommendation.track
        } else {
            track = player.dailyRecommendation.track
        }

        player.selectTrack(track)
        if !player.isPlaying { player.playPause() }
        try? await Task.sleep(nanoseconds: 800_000_000)
        busy = false
        dismiss()
    }

    // MARK: 动作（纯代码动画）

    /// 挥手打招呼（点一下松松）
    private func waveHello() async {
        petImage = "PetWave"
        status = "松松朝你挥了挥爪子"
        for _ in 0..<2 {
            withAnimation(.easeInOut(duration: 0.22)) {
                pose = PetPose(scale: 1.06, rotation: -7, offset: CGSize(width: 0, height: -8))
            }
            try? await Task.sleep(nanoseconds: 220_000_000)
            withAnimation(.easeInOut(duration: 0.22)) { pose = .identity }
            try? await Task.sleep(nanoseconds: 220_000_000)
        }
        status = "打字或按住说话，告诉松松你今天怎么样"
    }

    /// 蹭一蹭
    private func nuzzle() async {
        for _ in 0..<2 {
            withAnimation(.easeInOut(duration: 0.3)) {
                pose = PetPose(scale: 1.08, rotation: -8, offset: CGSize(width: -16, height: 8))
            }
            try? await Task.sleep(nanoseconds: 300_000_000)
            withAnimation(.easeInOut(duration: 0.3)) {
                pose = PetPose(scale: 1.06, rotation: 5, offset: CGSize(width: 12, height: 6))
            }
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
        withAnimation(.spring(response: 0.4)) { pose = .identity }
        try? await Task.sleep(nanoseconds: 250_000_000)
    }

    /// 打瞌睡：慢慢前后摇
    private func doze() async {
        withAnimation(.easeInOut(duration: 0.9)) {
            pose = PetPose(scale: 0.96, rotation: 5, offset: CGSize(width: 0, height: 6))
        }
        try? await Task.sleep(nanoseconds: 900_000_000)
        withAnimation(.easeInOut(duration: 0.9)) { pose = .identity }
        try? await Task.sleep(nanoseconds: 900_000_000)
    }

    /// 专注凝视：靠近你
    private func leanIn() async {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
            pose = PetPose(scale: 1.12, rotation: 0, offset: CGSize(width: 0, height: 10))
        }
        try? await Task.sleep(nanoseconds: 900_000_000)
        withAnimation(.easeInOut(duration: 0.4)) { pose = .identity }
    }

    /// 开心转圈
    private func spin() async {
        withAnimation(.spring(response: 0.7, dampingFraction: 0.7)) {
            pose = PetPose(scale: 1.05, rotation: 360, offset: CGSize(width: 0, height: -14))
        }
        try? await Task.sleep(nanoseconds: 700_000_000)
        withAnimation(.easeInOut(duration: 0.3)) { pose = .identity }
        try? await Task.sleep(nanoseconds: 300_000_000)
    }

    /// 歪头思考
    private func tilt() async {
        for _ in 0..<2 {
            withAnimation(.easeInOut(duration: 0.32)) {
                pose = PetPose(scale: 1.03, rotation: 11, offset: .zero)
            }
            try? await Task.sleep(nanoseconds: 320_000_000)
            withAnimation(.easeInOut(duration: 0.32)) {
                pose = PetPose(scale: 1.03, rotation: -8, offset: .zero)
            }
            try? await Task.sleep(nanoseconds: 320_000_000)
        }
        withAnimation(.spring(response: 0.35)) { pose = .identity }
        try? await Task.sleep(nanoseconds: 250_000_000)
    }
}

// MARK: - 语音输入（设备端识别，不联网、不用 AI）

final class VoiceInputListener: ObservableObject {
    @Published var recording = false
    @Published var heard = ""
    /// 语音不可用时的提示（识别器缺失 / 麦克风被拒 / 启动失败）
    @Published var problem: String?

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN"))
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private let engine = AVAudioEngine()

    /// 识别器是否可用（模拟器或旧设备上可能不可用）
    var canListen: Bool {
        recognizer?.isAvailable == true
    }

    func toggle() {
        if recording {
            stop()
        } else {
            start()
        }
    }

    func start() {
        guard let recognizer, recognizer.isAvailable else {
            problem = "这台设备暂时不支持语音识别，打字告诉松松吧"
            return
        }
        SFSpeechRecognizer.requestAuthorization { [weak self] auth in
            DispatchQueue.main.async {
                guard auth == .authorized else {
                    self?.problem = "语音识别权限没开，去设置里允许一下，或者打字告诉松松"
                    return
                }
                self?.requestMicrophoneAndBegin()
            }
        }
    }

    private func requestMicrophoneAndBegin() {
        let session = AVAudioSession.sharedInstance()
        switch session.recordPermission {
        case .undetermined:
            session.requestRecordPermission { [weak self] granted in
                DispatchQueue.main.async {
                    if granted {
                        self?.begin()
                    } else {
                        self?.problem = "麦克风权限没开，松松听不到你说话，打字也可以"
                    }
                }
            }
        case .granted:
            begin()
        case .denied:
            problem = "麦克风权限没开，松松听不到你说话，打字也可以"
        @unknown default:
            problem = "这台设备暂时不支持语音识别，打字告诉松松吧"
        }
    }

    private func begin() {
        stopEngine()
        heard = ""

        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .duckOthers])
        try? session.setActive(true)

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        self.request = request

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            problem = "这台设备没有可用的麦克风，打字告诉松松吧"
            stopEngine()
            return
        }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.request?.append(buffer)
        }
        engine.prepare()
        guard (try? engine.start()) != nil else {
            problem = "麦克风启动失败，打字告诉松松吧"
            stopEngine()
            return
        }

        task = recognizer?.recognitionTask(with: request) { [weak self] result, error in
            if let text = result?.bestTranscription.formattedString {
                DispatchQueue.main.async { self?.heard = text }
            }
            if error != nil, result?.isFinal != true {
                DispatchQueue.main.async {
                    if self?.heard.isEmpty == true {
                        self?.problem = "没听清，再试一次或者打字告诉松松"
                    }
                }
            }
        }
        recording = true
    }

    func stop() {
        stopEngine()
        guard recording else { return }
        recording = false
        // 还回播放会话，音乐不受影响
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.allowAirPlay, .allowBluetoothA2DP])
        try? session.setActive(true)
    }

    private func stopEngine() {
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        request = nil
        task?.cancel()
        task = nil
    }
}
