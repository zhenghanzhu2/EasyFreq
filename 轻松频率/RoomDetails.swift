import SwiftUI

struct RoomSwing: Equatable {
    var degrees = 0.0
    private let id = UUID()
}

extension View {
    @ViewBuilder
    func roomSwing(_ swing: RoomSwing?, anchor: UnitPoint = .top, durationScale: Double = 1) -> some View {
        if let swing {
            keyframeAnimator(initialValue: 0.0, trigger: swing) { content, angle in
                content.rotationEffect(.degrees(angle), anchor: anchor)
            } keyframes: { _ in
                KeyframeTrack(\.self) {
                    CubicKeyframe(swing.degrees, duration: 0.18 * durationScale)
                    CubicKeyframe(-swing.degrees * 0.65, duration: 0.33 * durationScale)
                    CubicKeyframe(swing.degrees * 0.36, duration: 0.29 * durationScale)
                    CubicKeyframe(-swing.degrees * 0.16, duration: 0.25 * durationScale)
                    CubicKeyframe(0, duration: 0.25 * durationScale)
                }
            }
        } else {
            self
        }
    }
}

struct RoomWindowDetails: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("quietflow.haptics") private var hapticsEnabled = true
    let scene: BossScene
    let lighting: RoomAmbientLighting
    let weather: WeatherSnapshot?
    let isActive: Bool
    let curtainClosed: Bool
    let onToggleCurtain: () -> Void
    let onCatchMeteor: () -> Void
    @State private var previewCoverage: CGFloat?
    @GestureState private var isPullingCurtain = false

    private var restingCoverage: CGFloat { curtainClosed ? 1 : 0 }
    private var curtainTravel: Animation? {
        reduceMotion ? nil : .timingCurve(0.22, 0.72, 0.27, 1, duration: 0.48)
    }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            let hasRain = scene == .rain || weather?.isRainy == true
            let isCabinWindow = scene != .space && scene != .tram
            let span = max(8, width - 10)
            let travel = max(1, span - 8)
            let coverage = previewCoverage ?? restingCoverage
            let curtainWidth = 8 + travel * coverage
            let pullX = min(width - 8, max(12, width - 5 - curtainWidth))
            ZStack {
                WindowVisitorView(scene: scene, isActive: isActive && !curtainClosed, onCatchMeteor: onCatchMeteor)
                    .padding(6)
                    .clipShape(RoundedRectangle(cornerRadius: 13))

                sheerCurtain
                    .frame(width: curtainWidth)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                    .padding(5)
                    .allowsHitTesting(false)

                if isCabinWindow {
                    WindowSillObject(isCandle: lighting.isNight, isActive: isActive)
                        .position(x: width * 0.56, y: height - 22)
                }

                if isCabinWindow && (hasRain || scene == .sea || weather.map({ $0.code <= 1 }) == true) {
                    WindowHanger(isRainDoll: hasRain)
                        .position(x: 18, y: 22)
                }

                curtainPull(travel: travel)
                    .position(x: pullX, y: max(66, height * 0.64))
            }
        }
        .onChange(of: isPullingCurtain) { _, pulling in
            if !pulling && previewCoverage != nil { releaseCurtain(toggle: false) }
        }
        .onChange(of: reduceMotion) { _, reduced in
            if reduced { previewCoverage = nil }
        }
    }

    private var sheerCurtain: some View {
        let cream = Color(red: 1, green: 0.96, blue: 0.88)
        let pleatShadow = Color(red: 0.63, green: 0.51, blue: 0.41)
        return HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { fold in
                Rectangle()
                    .fill(.linearGradient(stops: [
                        .init(color: pleatShadow.opacity(0.25 + Double(fold % 3) * 0.07), location: 0),
                        .init(color: cream.opacity(0.62), location: 0.24),
                        .init(color: cream.opacity(0.34), location: 0.67),
                        .init(color: pleatShadow.opacity(0.28), location: 1)
                    ], startPoint: .leading, endPoint: .trailing))
            }
        }
        .overlay {
            LinearGradient(colors: [cream.opacity(0.31), .clear, pleatShadow.opacity(0.12)],
                           startPoint: .top, endPoint: .bottom)
        }
        .overlay(alignment: .top) { Rectangle().fill(cream.opacity(0.42)).frame(height: 1.2) }
        .overlay(alignment: .bottom) { Rectangle().fill(cream.opacity(0.35)).frame(height: 1.5) }
        .overlay(alignment: .leading) { Rectangle().fill(cream.opacity(0.43)).frame(width: 0.75) }
        .shadow(color: pleatShadow.opacity(0.32), radius: 1.7, x: -1)
    }

    private func curtainPull(travel: CGFloat) -> some View {
        let brass = Color(red: 0.82, green: 0.69, blue: 0.49)
        return VStack(spacing: 0.6) {
            Capsule().fill(brass).frame(width: 1.1, height: 16)
            Capsule()
                .fill(Color(red: 0.36, green: 0.25, blue: 0.16).opacity(0.65))
                .overlay { Capsule().strokeBorder(brass, lineWidth: 1.1) }
                .frame(width: 6, height: 8.5)
                .overlay(alignment: .topLeading) {
                    Circle().fill(.white.opacity(0.64)).frame(width: 1.4).offset(x: 1.3, y: 1.4)
                }
        }
        .shadow(color: .black.opacity(0.26), radius: 1)
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 7, coordinateSpace: .global)
            .updating($isPullingCurtain) { _, pulling, _ in pulling = true }
            .onChanged { drag in
                guard !reduceMotion, abs(drag.translation.width) > abs(drag.translation.height) else { return }
                previewCoverage = min(1, max(0, restingCoverage - drag.translation.width / travel))
            }
            .exclusively(before: TapGesture()).onEnded { gesture in
                switch gesture {
                case .first(let drag):
                    let projected = drag.predictedEndTranslation.width
                    let horizontal = abs(drag.translation.width) > abs(drag.translation.height)
                    let inDirection = curtainClosed ? projected > 14 : projected < -14
                    releaseCurtain(toggle: horizontal && inDirection)
                case .second:
                    releaseCurtain(toggle: true)
                }
        })
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(curtainClosed ? "拉开纱帘" : "拉上纱帘")
        .accessibilityHint(curtainClosed ? "也可以向右轻扫" : "也可以向左轻扫")
        .accessibilityAction { releaseCurtain(toggle: true) }
    }

    private func releaseCurtain(toggle: Bool) {
        if toggle && hapticsEnabled { HapticFeedback.soft(intensity: 0.32) }
        withAnimation(curtainTravel) {
            if toggle { onToggleCurtain() }
            previewCoverage = nil
        }
    }
}

private struct WindowSillObject: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isCandle: Bool
    let isActive: Bool
    @State private var candleIsLit = true
    @State private var lastTap = Date.distantPast

    var body: some View {
        Button {
            lastTap = .now
            if isCandle { candleIsLit.toggle() }
        } label: {
            TimelineView(.animation(minimumInterval: 0.10, paused: !isActive || reduceMotion)) { tick in
                let age = max(0, tick.date.timeIntervalSince(lastTap))
                let t = reduceMotion ? 0 : tick.date.timeIntervalSinceReferenceDate
                ZStack(alignment: .bottom) {
                    if isCandle {
                        candle(time: t)
                    } else {
                        cup
                    }

                    if !isCandle || (!candleIsLit && age < 1.6 && !reduceMotion) {
                        vapor(time: t, age: age)
                            .frame(width: 26, height: 22)
                            .offset(y: -13)
                    }
                }
                .frame(width: 44, height: 44, alignment: .bottom)
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isCandle ? (candleIsLit ? "吹灭窗台蜡烛" : "点亮窗台蜡烛") : "吹散热茶的蒸汽")
    }

    private var cup: some View {
        ZStack {
            Capsule()
                .fill(Color(red: 0.81, green: 0.72, blue: 0.59))
                .frame(width: 21, height: 3)
                .offset(y: 4)
            Circle()
                .strokeBorder(Color(red: 0.86, green: 0.76, blue: 0.62), lineWidth: 1.3)
                .frame(width: 6, height: 6)
                .offset(x: 7)
            UnevenRoundedRectangle(bottomLeadingRadius: 4, bottomTrailingRadius: 4)
                .fill(LinearGradient(colors: [Color(red: 0.95, green: 0.87, blue: 0.73),
                                             Color(red: 0.73, green: 0.61, blue: 0.48)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 12, height: 8)
                .overlay(alignment: .top) { Ellipse().fill(.brown).frame(width: 11, height: 2) }
        }
        .frame(height: 12)
        .shadow(color: Color(red: 0.23, green: 0.15, blue: 0.08).opacity(0.48), radius: 1.2, x: 1, y: 1.4)
    }

    private func candle(time: Double) -> some View {
        VStack(spacing: 0) {
            if candleIsLit {
                // 窗内静风环境仅保留微弱热对流轻晃，不再随室外狂风剧烈摆动
                Ellipse().fill(LinearGradient(colors: [.yellow.opacity(0.66), .yellow, .white], startPoint: .top, endPoint: .bottom))
                    .frame(width: 4.4, height: 7.5 + sin(time * 5.2) * 0.55)
                    .rotationEffect(.degrees(sin(time * 3.6) * 3.8), anchor: .bottom)
                    .shadow(color: .orange.opacity(0.76), radius: 4)
            }
            Capsule().fill(.black.opacity(0.7)).frame(width: 1, height: 2.7)
            RoundedRectangle(cornerRadius: 2)
                .fill(LinearGradient(colors: [Color(red: 0.91, green: 0.77, blue: 0.53), .brown],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(width: 8, height: 10)
        }
        .padding(.bottom, 2)
    }

    private func vapor(time: Double, age: Double) -> some View {
        Canvas { context, size in
            let puff = age < 1.6 ? sin(age / 1.6 * .pi) : 0
            for index in 0..<(isCandle ? 1 : 2) {
                let x = size.width * 0.5 + Double(index) * 4
                let bend = sin(time * 2 + Double(index)) * 2 + puff * 8
                var smoke = Path()
                smoke.move(to: CGPoint(x: x, y: size.height - 1))
                smoke.addQuadCurve(to: CGPoint(x: x + bend, y: 8), control: CGPoint(x: x - 5 + bend, y: 14))
                smoke.addQuadCurve(to: CGPoint(x: x + bend * 1.5 - 2, y: 1), control: CGPoint(x: x + bend + 4, y: 4))
                let opacity = isCandle ? max(0, 0.53 - age * 0.31) : 0.54 - puff * 0.34
                context.stroke(smoke, with: .linearGradient(
                    Gradient(colors: [.white.opacity(opacity), .white.opacity(opacity * 0.12), .clear]),
                    startPoint: CGPoint(x: 0, y: size.height), endPoint: CGPoint(x: 0, y: 0)),
                               style: StrokeStyle(lineWidth: 0.77, lineCap: .round))
            }
        }
        .allowsHitTesting(false)
    }
}

private struct WindowHanger: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isRainDoll: Bool
    @State private var swing = RoomSwing()

    var body: some View {
        Button {
            if !reduceMotion { swing = RoomSwing(degrees: 14) }
            if !isRainDoll { RoomSound.play(.chime) }
        } label: {
            VStack(spacing: 0) {
                Capsule().fill(.brown.opacity(0.8)).frame(width: 0.9, height: 9)
                if isRainDoll {
                    Circle().fill(.white.opacity(0.94)).frame(width: 6, height: 6)
                        .overlay {
                            HStack(spacing: 1.2) {
                                Circle().frame(width: 0.9)
                                Circle().frame(width: 0.9)
                            }
                            .foregroundStyle(.brown)
                        }
                    UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 1,
                                          bottomTrailingRadius: 1, topTrailingRadius: 4)
                        .fill(.white.opacity(0.86))
                        .frame(width: 9, height: 8)
                } else {
                    Capsule()
                        .fill(.cyan.opacity(0.28))
                        .overlay(Capsule().strokeBorder(.white.opacity(0.79), lineWidth: 0.8))
                        .frame(width: 6, height: 9)
                    Rectangle().fill(.white.opacity(0.67)).frame(width: 1, height: 5)
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color(red: 0.58, green: 0.74, blue: 0.75))
                        .frame(width: 3.7, height: 6)
                }
            }
            .roomSwing(swing)
            .shadow(color: .black.opacity(0.3), radius: 1)
            .frame(width: 44, height: 44, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isRainDoll ? "拨动晴天娃娃" : "拨动玻璃风铃")
    }
}

private struct WindowVisitorView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let scene: BossScene
    let isActive: Bool
    let onCatchMeteor: () -> Void
    @State private var passageStart: Date?
    @State private var caught = false

    private var hasVisitor: Bool { scene == .sea || scene == .forest || scene == .space }
    private var passageLength: Double { scene == .sea ? 16 : 8 }

    var body: some View {
        GeometryReader { geo in
            if let passageStart, !caught {
                TimelineView(.animation(minimumInterval: 1.0 / 12.0)) { tick in
                    let progress = min(1, max(0, tick.date.timeIntervalSince(passageStart) / passageLength))
                    let w = geo.size.width
                    let h = geo.size.height
                    let fade = min(1, progress * 7, (1 - progress) * 8)
                    switch scene {
                    case .sea:
                        sailboat
                            .position(x: w * (0.08 + progress * 0.84), y: h * 0.50)
                            .opacity(fade)
                            .allowsHitTesting(false)
                    case .forest:
                        Canvas { ctx, size in
                            for index in 0..<3 {
                                let i = Double(index)
                                let x = size.width * (0.26 + progress * 0.44 + i * 0.12)
                                let y = size.height * (0.54 + sin(progress * 7 + i) * 0.11 + i * 0.05)
                                let r = 2.3 + sin(progress * 13 + i)
                                ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)),
                                         with: .color(.yellow.opacity(fade * 0.73)))
                            }
                        }
                        .allowsHitTesting(false)
                    case .space:
                        Button {
                            caught = true
                            onCatchMeteor()
                        } label: {
                            Capsule()
                                .fill(LinearGradient(colors: [.clear, .white.opacity(0.91)], startPoint: .leading, endPoint: .trailing))
                                .frame(width: 18, height: 1.5)
                                .rotationEffect(.degrees(25))
                                .shadow(color: .white.opacity(0.5), radius: 1)
                                .frame(width: 30, height: 29)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .position(x: w * (0.16 + progress * 0.70), y: h * (0.13 + progress * 0.47))
                        .opacity(fade)
                        .accessibilityLabel("点一下流星许愿")
                    default:
                        EmptyView()
                    }
                }
            }
        }
        .task(id: VisitorSchedule(scene: scene, active: isActive && !reduceMotion)) {
            passageStart = nil
            guard isActive, !reduceMotion, hasVisitor else { return }
            while !Task.isCancelled {
                let delay = scene == .space ? Double.random(in: 110...184) : Double.random(in: 48...92)
                do {
                    try await Task.sleep(for: .seconds(delay))
                    caught = false
                    passageStart = .now
                    try await Task.sleep(for: .seconds(passageLength))
                    passageStart = nil
                } catch { return }
            }
        }
    }

    private struct VisitorSchedule: Equatable {
        var scene: BossScene
        var active: Bool
    }

    private var sailboat: some View {
        Canvas { ctx, size in
            var sail = Path()
            sail.move(to: CGPoint(x: 5, y: 0))
            sail.addLine(to: CGPoint(x: 10, y: 6))
            sail.addLine(to: CGPoint(x: 4, y: 6))
            sail.closeSubpath()
            ctx.fill(sail, with: .color(Color(red: 1, green: 0.94, blue: 0.79)))
            var hull = Path()
            hull.move(to: CGPoint(x: 1, y: 7))
            hull.addQuadCurve(to: CGPoint(x: size.width - 1, y: 7), control: CGPoint(x: 6, y: 11))
            hull.closeSubpath()
            ctx.fill(hull, with: .color(Color(red: 0.32, green: 0.26, blue: 0.23)))
        }
        .frame(width: 12, height: 10)
    }
}

struct CompanionReaction: Equatable {
    let text: String
    private let id = UUID()
}

struct OccasionalCompanionThought: ViewModifier {
    let lines: [String]
    let isActive: Bool
    @Binding var text: String?
    @State private var nextIndex = 0
    @State private var nextEligibleAt: Date? = nil

    func body(content: Content) -> some View {
        content.task(id: isActive) {
            text = nil
            guard !lines.isEmpty else { return }
            guard isActive else {
                if nextEligibleAt != nil {
                    nextEligibleAt = Date().addingTimeInterval(Double.random(in: 26...38))
                }
                return
            }
            do {
                let initialWait = max(5.0, nextEligibleAt?.timeIntervalSinceNow ?? 5.0)
                try await Task.sleep(for: .seconds(initialWait))
                nextEligibleAt = Date()
                while !Task.isCancelled {
                    text = lines[nextIndex % lines.count]
                    nextIndex += 1
                    try await Task.sleep(for: .seconds(6))
                    text = nil
                    let cooldown = Double.random(in: 26...38)
                    nextEligibleAt = Date().addingTimeInterval(cooldown)
                    try await Task.sleep(for: .seconds(cooldown))
                }
            } catch { return }
        }
    }
}

struct RoomWeatherSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var measuredHeight: CGFloat?
    @State private var bottomSafeArea: CGFloat = 0

    let state: WeatherService.State
    let timeLabel: String
    let recommended: BossScene
    var isRefreshing: Bool = false
    @Binding var followsWeather: Bool
    let onRefresh: () -> Void
    let onPlay: () -> Void

    private var snapshot: WeatherSnapshot? {
        guard case .loaded(let snapshot, _) = state else { return nil }
        return snapshot
    }

    private var refreshingNow: Bool {
        isRefreshing || state == .locating
    }

    var body: some View {
        ResponsiveScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    Text("窗外天气")
                        .font(.title2.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    Button {
                        onRefresh()
                    } label: {
                        Group {
                            if refreshingNow {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 14, weight: .semibold))
                            }
                        }
                        .frame(width: 44, height: 44)
                        .background(Palette.background, in: Circle())
                        .contentShape(Circle())
                    }
                    .buttonStyle(.pressFeedback)
                    .disabled(refreshingNow)
                    .accessibilityLabel("刷新天气")

                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .frame(width: 44, height: 44)
                            .background(Palette.background, in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.pressFeedback)
                    .accessibilityLabel("关闭天气")
                }

                if let snapshot {
                    currentConditions(snapshot)
                    weatherReadings(snapshot)
                } else {
                    unavailableWeather
                }

                Divider().overlay(Palette.border)

                VStack(spacing: 10) {
                    Toggle("房间跟随天气", isOn: $followsWeather)
                        .font(.subheadline.weight(.medium))
                        .tint(Palette.sage)
                        .frame(minHeight: 44)

                    Button(action: onPlay) {
                        HStack(spacing: 9) {
                            Image(systemName: "play.fill")
                                .imageScale(.small)
                                .accessibilityHidden(true)
                            Text("播放「\(recommended.name)」")
                                .multilineTextAlignment(.center)
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.paperButtonInk)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Palette.paperButtonFill, in: RoundedRectangle(cornerRadius: 15))
                        .contentShape(RoundedRectangle(cornerRadius: 15))
                    }
                    .buttonStyle(.pressFeedback)
                }
            }
            .padding(.horizontal, 23)
            .padding(.top, 14)
            .padding(.bottom, 13)
            .frame(maxWidth: 500)
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { ceil($0.size.height) } action: { height in
                if height > 0 { measuredHeight = height }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { inset in
            bottomSafeArea = inset
        }
        .foregroundStyle(Palette.text)
        .presentationBackground(Palette.surface)
        .presentationDetents([
            .height((measuredHeight ?? (snapshot == nil ? 330 : 410)) + bottomSafeArea),
            .large
        ])
        .presentationContentInteraction(.scrolls)
        .presentationDragIndicator(.visible)
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            switch state {
            case .denied, .failed, .idle:
                onRefresh()
            case .locating where !isRefreshing:
                onRefresh()
            default:
                break
            }
        }
    }

    private func currentConditions(_ snapshot: WeatherSnapshot) -> some View {
        let degrees = Int(snapshot.temperature.rounded())
        return HStack(alignment: .center, spacing: 15) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(snapshot.city.isEmpty ? "当前位置" : snapshot.city) · \(timeLabel)")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Palette.muted)

                Text("\(degrees)°")
                    .font(.display(65, weight: .regular))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .accessibilityLabel("气温\(degrees)摄氏度")

                Label {
                    Text(snapshot.description)
                        .font(.headline)
                } icon: {
                    Image(systemName: snapshot.symbol)
                        .foregroundStyle(
                            snapshot.effectiveIsDay && snapshot.code <= 1 ? Palette.honeyWarm : Palette.mistSlate
                        )
                        .accessibilityHidden(true)
                }

                if let updatedText = updatedLabel(snapshot.fetchedAt) {
                    Text(updatedText)
                        .font(.caption)
                        .foregroundStyle(Palette.muted.opacity(0.85))
                }
            }
            .accessibilityElement(children: .combine)
            .frame(maxWidth: .infinity, alignment: .leading)

            if !dynamicTypeSize.isAccessibilitySize {
                weatherVignette(for: recommended)
                    .frame(width: 127, height: 132)
                    .accessibilityHidden(true)
            }
        }
    }

    private func updatedLabel(_ date: Date?) -> String? {
        guard let date else { return nil }
        let minutes = max(0, Int(Date().timeIntervalSince(date) / 60))
        if minutes < 1 { return "刚刚更新" }
        if minutes < 60 { return "\(minutes) 分钟前更新" }
        let hours = minutes / 60
        return "\(hours) 小时前更新"
    }

    private func weatherVignette(for style: BossScene) -> some View {
        let window = RoundedRectangle(cornerRadius: 18)
        return window
            .fill(Palette.kraftSoft)
            .padding(0.5)
            .overlay {
                BossSceneArt(scene: style, active: false, painterly: true, maxPixelSize: 420)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .padding(5)
            }
            .overlay { window.strokeBorder(Palette.border, lineWidth: 1) }
    }

    private func weatherReadings(_ snapshot: WeatherSnapshot) -> some View {
        let columns = dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible(), spacing: 12, alignment: .leading)]
            : Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .leading), count: snapshot.windSpeed == nil ? 2 : 3)

        return LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
            reading("体感", value: "\(Int(snapshot.feelsLike.rounded()))°", symbol: "thermometer.medium")
            reading("湿度", value: "\(snapshot.humidity)%", symbol: "drop")
            if let wind = snapshot.windSpeed {
                reading("风速", value: "\(Int(wind.rounded())) km/h", symbol: "wind")
            }
        }
        .padding(.vertical, 4)
    }

    private func reading(_ title: String, value: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Label(title, systemImage: symbol)
                .font(.footnote)
                .foregroundStyle(Palette.muted)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var unavailableWeather: some View {
        VStack(alignment: .leading, spacing: 7) {
            switch state {
            case .locating:
                ProgressView("正在获取本地天气")
                    .font(.subheadline)
                    .frame(minHeight: 60)
            case .denied:
                Label("定位权限已关闭", systemImage: "location.slash")
                    .font(.headline)
                HStack(spacing: 16) {
                    if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                        Link("前往设置", destination: settingsURL)
                            .frame(minHeight: 44)
                            .foregroundStyle(Palette.paperButtonFill)
                    }
                    Button("重新获取", action: onRefresh)
                        .frame(minHeight: 44)
                        .foregroundStyle(Palette.paperButtonFill)
                }
            default:
                Label("暂时读不到天气", systemImage: "cloud")
                    .font(.headline)
                Button("重新获取", action: onRefresh)
                    .frame(minHeight: 44)
                    .foregroundStyle(Palette.paperButtonFill)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Palette.background, in: RoundedRectangle(cornerRadius: 15))
    }
}

