import SwiftUI

/// The original illustrations are shared by lists, history, cards and the player.
struct SoundGlyph: View {
    let track: SoundTrack
    var tint: Color = .white

    private var artwork: UIImage? {
        guard let url = Bundle.main.url(forResource: "art-\(track.artworkID)", withExtension: "png") else {
            return nil
        }
        return UIImage(contentsOfFile: url.path)
    }

    var body: some View {
        Group {
            if let artwork {
                Image(uiImage: artwork)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: "photo")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(tint)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// A quiet, tactile sound field. Time advances only while audio is playing.
struct AmbientSceneView: View {
    let track: SoundTrack
    let isPlaying: Bool
    let tint: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("quietflow.haptics") private var hapticsEnabled = true
    @State private var breathClock = 0.0
    @State private var lastUpdate: Date?
    @State private var touchLocation: CGPoint?
    @State private var pulseOrigin: CGPoint?
    @State private var pulseStartedAt = Date.distantPast
    @State private var pulseTrigger = 0

    var body: some View {
        GeometryReader { proxy in
            TimelineView(.animation(minimumInterval: reduceMotion ? 1 : 1.0 / 24.0, paused: reduceMotion || !isPlaying)) { timeline in
                let breathe = 1 + sin(breathClock * 0.88) * 0.042
                let artworkSize = min(proxy.size.width * 0.39, 148)

                ZStack {
                    Circle()
                        .fill(RadialGradient(
                            colors: [tint.opacity(isPlaying ? 0.26 : 0.13), tint.opacity(0.055), .clear],
                            center: .center,
                            startRadius: 6,
                            endRadius: artworkSize * 1.26
                        ))
                        .frame(width: artworkSize * 2.6, height: artworkSize * 2.6)
                        .scaleEffect(breathe)

                    Canvas { context, size in
                        drawAtmosphere(context, size: size, time: breathClock, tint: tint)
                        drawParticles(context, size: size, time: breathClock, tint: tint)
                        drawInteraction(context, size: size, now: timeline.date, tint: tint)
                    }

                    SoundGlyph(track: track)
                        .frame(width: artworkSize, height: artworkSize)
                        .scaleEffect(touchLocation == nil ? breathe : 1.055)
                        .rotationEffect(.degrees(sin(breathClock * 0.38) * 1.15))
                        .shadow(color: tint.opacity(isPlaying ? 0.24 : 0.12), radius: 24)
                        .animation(.easeOut(duration: 0.2), value: touchLocation == nil)
                }
                .onChange(of: timeline.date) { _, date in
                    guard isPlaying, !reduceMotion else { return }
                    if let lastUpdate {
                        breathClock += min(max(date.timeIntervalSince(lastUpdate), 0), 0.12)
                    }
                    lastUpdate = date
                }
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    guard !reduceMotion else { return }
                    touchLocation = value.location
                }
                .onEnded { value in
                    guard !reduceMotion else { return }
                    touchLocation = nil
                    pulseOrigin = value.location
                    pulseStartedAt = Date()
                    pulseTrigger += 1
                }
        )
        .onChange(of: isPlaying) { _, _ in
            lastUpdate = nil
            touchLocation = nil
        }
        .onChange(of: track.id) { _, _ in
            breathClock = 0
            lastUpdate = nil
            touchLocation = nil
            pulseOrigin = nil
        }
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.4), trigger: pulseTrigger) { _, _ in
            hapticsEnabled && !reduceMotion
        }
        .accessibilityElement()
        .accessibilityLabel("\(track.title)呼吸声场")
        .accessibilityHint(reduceMotion ? "已遵循系统减少动态效果设置" : isPlaying ? "声场随声音缓慢呼吸；按住插画互动，松开产生涟漪" : "已暂停，声场保持安静")
    }

    private func drawAtmosphere(_ context: GraphicsContext, size: CGSize, time: Double, tint: Color) {
        let center = CGPoint(x: size.width * 0.5, y: size.height * 0.50)
        let unit = min(size.width, size.height)
        for index in 0..<4 {
            let seed = Double(index)
            let expansion = 1 + sin(time * 0.88 - seed * 0.58) * 0.06
            let path = organicPath(
                center: CGPoint(x: center.x + sin(time * 0.15 + seed) * 5, y: center.y),
                radiusX: unit * (0.27 + seed * 0.115) * expansion,
                radiusY: unit * (0.19 + seed * 0.095) * expansion,
                phase: seed * 0.7 + time * 0.035
            )
            context.fill(path, with: .color(tint.opacity(0.075 - seed * 0.011)))
            context.stroke(path, with: .color(tint.opacity(0.18 - seed * 0.027)), lineWidth: 0.8)
        }
    }

    private func organicPath(center: CGPoint, radiusX: Double, radiusY: Double, phase: Double) -> Path {
        var path = Path()
        for index in 0...72 {
            let angle = Double(index) / 72 * Double.pi * 2
            let contour = 1 + sin(angle * 3 + phase) * 0.07 + cos(angle * 2 - phase) * 0.035
            let point = CGPoint(
                x: center.x + cos(angle) * radiusX * contour,
                y: center.y + sin(angle) * radiusY * contour
            )
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }

    private func drawParticles(_ context: GraphicsContext, size: CGSize, time: Double, tint: Color) {
        let width = Double(size.width)
        let height = Double(size.height)
        for index in 0..<15 {
            let seed = Double(index)
            let angle = seed * 2.39 + time * 0.055
            let radiusX = width * (0.35 + abs(sin(seed * 3.17)) * 0.12)
            let radiusY = height * (0.27 + abs(cos(seed * 2.73)) * 0.15)
            var x = width * 0.5 + cos(angle) * radiusX
            var y = height * 0.5 + sin(angle) * radiusY

            if let touchLocation {
                let dx = x - Double(touchLocation.x)
                let dy = y - Double(touchLocation.y)
                let distance = max(hypot(dx, dy), 1)
                let influence = exp(-distance / 105) * 18
                x += dx / distance * influence
                y += dy / distance * influence
            }

            let point = CGPoint(x: x, y: y)
            let opacity = 0.13 + abs(sin(seed + time * 0.5)) * 0.27
            if track.id == "rain" {
                var drop = Path()
                drop.move(to: point)
                drop.addLine(to: CGPoint(x: x - 1.5, y: y + 8))
                context.stroke(drop, with: .color(tint.opacity(opacity)), lineWidth: 1)
            } else {
                let radius = index % 5 == 0 ? 2.0 : 1.15
                context.fill(Path(ellipseIn: CGRect(center: point, radius: radius)), with: .color(tint.opacity(opacity)))
            }
        }
    }

    private func drawInteraction(_ context: GraphicsContext, size: CGSize, now: Date, tint: Color) {
        if let touchLocation {
            for index in 0..<3 {
                let radius = 18.0 + Double(index) * 17
                context.stroke(
                    Path(ellipseIn: CGRect(center: touchLocation, radius: radius)),
                    with: .color(tint.opacity(0.34 - Double(index) * 0.08)),
                    lineWidth: 1
                )
            }
        }
        if let pulseOrigin {
            let progress = now.timeIntervalSince(pulseStartedAt) / 1.25
            if progress >= 0 && progress <= 1 {
                for index in 0..<2 {
                    let delayed = max(0, progress - Double(index) * 0.14)
                    let radius = 12 + delayed * Double(min(size.width, size.height)) * 0.40
                    context.stroke(
                        Path(ellipseIn: CGRect(center: pulseOrigin, radius: radius)),
                        with: .color(tint.opacity((1 - progress) * (0.48 - Double(index) * 0.14))),
                        lineWidth: 1.3
                    )
                }
            }
        }
    }
}

private extension CGRect {
    init(center: CGPoint, radius: Double) {
        let value = CGFloat(radius)
        self.init(x: center.x - value, y: center.y - value, width: value * 2, height: value * 2)
    }
}
