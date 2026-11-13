import SwiftUI

/// 同一机位的连续三维渲染；动作间保留共同的地面锚点和比例。
struct PhotorealPetRoomView: View {
    let isActive: Bool
    var onCatTap: () -> Void = {}
    private static let registration = CatRenderRegistration.load()
    private static let library = CatAnimationLibrary.load()
    @State private var currentName = "idle_stand"
    @State private var completedCycles = 0
    @State private var hasWalked = false
    @State private var nextRestIsSitting = true
    @State private var settledOffset = CGSize.zero
    @State private var currentOffset = CGSize.zero

    private var clip: CatAnimationClip {
        Self.library?.clips[currentName] ?? .fallback
    }

    var body: some View {
        GeometryReader { geo in
            let registration = Self.registration
            let viewportScale = min(1.25, max(0.5, min(geo.size.width / 402, geo.size.height / 790)))
            let bodyHeight = (registration.displayHeightPoints ?? 144) * viewportScale
            let canvasHeight = bodyHeight / registration.bodyHeightFraction
            let canvasWidth = canvasHeight * registration.canvasWidth / registration.canvasHeight
            let ground = CGPoint(x: geo.size.width * 0.55, y: geo.size.height * 0.72)
            let walk = Self.library?.completeWalkDisplacement(cycles: 2) ?? .zero
            let landing = CGPoint(x: ground.x + (settledOffset.width + walk.width) * canvasWidth,
                                  y: ground.y + (settledOffset.height + walk.height) * canvasHeight)
            let canWalk = abs(walk.width) + abs(walk.height) > 0.001
                && (geo.size.width * 0.30...geo.size.width * 0.72).contains(landing.x)
                && (geo.size.height * 0.64...geo.size.height * 0.78).contains(landing.y)
            let current = clip
            let renderedName = currentName

            PhotorealCatView(isActive: isActive,
                             animationName: current.resource,
                             loops: current.loop,
                             onPlaybackEnd: { playbackEnded(canWalk: canWalk) },
                             onPlaybackTime: current.rootMotion.count > 1 ? { time in
                                 if currentName == renderedName { currentOffset = current.displacement(at: time) }
                             } : nil,
                             onCatTap: onCatTap)
                .frame(width: canvasWidth, height: canvasHeight)
                .position(x: ground.x + (0.5 - registration.anchorX + settledOffset.width + currentOffset.width) * canvasWidth,
                          y: ground.y + (0.5 - registration.anchorY + settledOffset.height + currentOffset.height) * canvasHeight)
        }
    }

    private func playbackEnded(canWalk: Bool) {
        guard Self.library != nil else { return }
        let displacement = clip.totalDisplacement
        settledOffset.width += displacement.width
        settledOffset.height += displacement.height
        currentOffset = .zero
        completedCycles += 1
        switch currentName {
        case "idle_stand":
            guard completedCycles >= 2 else { return }
            if !hasWalked && canWalk {
                hasWalked = true
                transition(to: "walk_start")
            } else {
                transition(to: nextRestIsSitting ? "sit_down" : "lie_down")
                nextRestIsSitting.toggle()
            }
        case "walk_start": transition(to: "walk_normal")
        case "walk_normal":
            if completedCycles >= 2 { transition(to: "walk_stop") }
        case "walk_stop", "stand_up", "rise_from_loaf": transition(to: "idle_stand")
        case "sit_down": transition(to: "idle_sit")
        case "idle_sit":
            if completedCycles >= 3 { transition(to: "stand_up") }
        case "lie_down": transition(to: "idle_loaf")
        case "idle_loaf":
            if completedCycles >= 3 { transition(to: "rise_from_loaf") }
        default: transition(to: "idle_stand")
        }
    }

    private func transition(to name: String) {
        guard Self.library?.clips[name] != nil else { return }
        #if DEBUG
        print("[CatRoom] \(currentName) -> \(name) displacement=\(settledOffset.width),\(settledOffset.height)")
        #endif
        currentName = name
        completedCycles = 0
        currentOffset = .zero
    }
}

private struct CatAnimationClip: Decodable {
    struct Point: Decodable {
        let x: CGFloat
        let y: CGFloat
    }
    let resource: String
    let duration: Double
    let loop: Bool
    /// 镜头归一化坐标，包含 t=duration 的虚拟终点；不是猜测的屏幕速度。
    let rootMotion: [Point]

    static let fallback = Self(resource: "kitten_idle", duration: 6, loop: true, rootMotion: [])
    var totalDisplacement: CGSize {
        guard let last = rootMotion.last else { return .zero }
        return CGSize(width: last.x, height: last.y)
    }
    func displacement(at seconds: Double) -> CGSize {
        guard duration > 0, seconds.isFinite, rootMotion.count > 1 else { return .zero }
        let frame = min(1, max(0, seconds / duration)) * Double(rootMotion.count - 1)
        let lo = min(rootMotion.count - 1, Int(frame))
        let hi = min(rootMotion.count - 1, lo + 1)
        let fraction = CGFloat(frame - Double(lo))
        return CGSize(width: rootMotion[lo].x + (rootMotion[hi].x - rootMotion[lo].x) * fraction,
                      height: rootMotion[lo].y + (rootMotion[hi].y - rootMotion[lo].y) * fraction)
    }
}

private struct CatAnimationLibrary: Decodable {
    let clips: [String: CatAnimationClip]

    func completeWalkDisplacement(cycles: Int) -> CGSize {
        guard let start = clips["walk_start"], let walk = clips["walk_normal"], let stop = clips["walk_stop"] else { return .zero }
        return CGSize(width: start.totalDisplacement.width + walk.totalDisplacement.width * CGFloat(cycles) + stop.totalDisplacement.width,
                      height: start.totalDisplacement.height + walk.totalDisplacement.height * CGFloat(cycles) + stop.totalDisplacement.height)
    }

    static func load() -> Self? {
        guard let url = Bundle.main.url(forResource: "kitten_clips", withExtension: "json", subdirectory: "Photoreal"),
              let data = try? Data(contentsOf: url),
              let value = try? JSONDecoder().decode(Self.self, from: data) else { return nil }
        let required = ["idle_stand", "sit_down", "idle_sit", "stand_up", "lie_down", "idle_loaf", "rise_from_loaf"]
        guard required.allSatisfy({ value.clips[$0] != nil }), value.clips.values.allSatisfy({ clip in
            clip.duration.isFinite && clip.duration > 0 && !clip.resource.contains("/")
            && clip.rootMotion.allSatisfy { $0.x.isFinite && $0.y.isFinite }
            && Bundle.main.url(forResource: clip.resource, withExtension: "mov", subdirectory: "Photoreal") != nil
        }) else { return nil }
        return value
    }
}

private struct CatRenderRegistration: Decodable {
    let canvasWidth: CGFloat
    let canvasHeight: CGFloat
    let anchorX: CGFloat
    let anchorY: CGFloat
    let bodyHeightFraction: CGFloat
    let displayHeightPoints: CGFloat?

    static func load() -> Self {
        if let url = Bundle.main.url(forResource: "kitten_registration", withExtension: "json", subdirectory: "Photoreal"),
           let data = try? Data(contentsOf: url),
           let value = try? JSONDecoder().decode(Self.self, from: data),
           value.canvasWidth.isFinite, value.canvasHeight.isFinite,
           value.canvasWidth > 0, value.canvasHeight > 0,
           (0...1).contains(value.anchorX), (0...1).contains(value.anchorY),
           (0.1...1).contains(value.bodyHeightFraction),
           value.displayHeightPoints.map({ (64...180).contains($0) }) ?? true {
            return value
        }
        return Self(canvasWidth: 512, canvasHeight: 640, anchorX: 0.5, anchorY: 0.84, bodyHeightFraction: 0.76, displayHeightPoints: nil)
    }
}
