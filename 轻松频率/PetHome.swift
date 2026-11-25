import ImageIO
import SwiftUI
import UIKit

// MARK: - 新版 2D 治愈动态陪伴首页组件
// 1. 猫固定近景陪伴（Mikan），听歌玩法送皮肤（插槽换装 + 礼盒环）
// 2. 背景可动（动态木窗支持点击切声景 + 低功耗 15fps 浮尘漫射）
// 3. 随猫长大解锁（Lv.1 小窝 -> Lv.2 动态窗景 -> Lv.3 黑胶音乐角 -> Lv.4 星空串灯与隔板吊牌）
// 4. 分姿态双层贴地接触影 + 自适应液态玻璃开关

enum ArtworkImageCache {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 16 * 1024 * 1024
        cache.countLimit = 40
        return cache
    }()

    static func clear() {
        cache.removeAllObjects()
    }

    static func image(_ name: String, maxPixelSize: CGFloat, subdirectory: String? = nil) -> UIImage? {
        let key = "\(subdirectory ?? "")/\(name)@\(Int(maxPixelSize))" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        for ext in ["png", "jpg"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: subdirectory),
                  let image = loadDownsampled(url: url, maxPixelSize: maxPixelSize),
                  let pixels = image.cgImage else { continue }
            cache.setObject(image, forKey: key, cost: pixels.bytesPerRow * pixels.height)
            return image
        }
        return nil
    }

    private static func loadDownsampled(url: URL, maxPixelSize: CGFloat) -> UIImage? {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary) else {
            return nil
        }
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
}

// MARK: - 房间三层同步光感（时段 × 窗外天气 × 台灯），背景与橘子共用同一套参数

struct RoomAmbientLighting: Equatable {
    enum Phase: Equatable { case morning, afternoon, evening, night }

    let phase: Phase
    let isLampOn: Bool
    let isRainy: Bool
    let isSnowy: Bool
    let isFoggy: Bool

    init(colorScheme: ColorScheme, weather: WeatherSnapshot?, isLampOn: Bool, date: Date = Date()) {
        let hour = Calendar.current.component(.hour, from: date)
        if colorScheme == .dark || hour >= 21 || hour < 6 {
            phase = .night
        } else if (17..<21).contains(hour) {
            phase = .evening
        } else if hour < 11 {
            phase = .morning
        } else {
            phase = .afternoon
        }
        self.isLampOn = isLampOn
        isRainy = weather?.isRainy == true
        isSnowy = weather?.isSnowy == true
        isFoggy = weather.map { $0.code == 45 || $0.code == 48 } ?? false
    }

    var isNight: Bool { phase == .night }

    var roomBrightness: Double {
        let base: Double = switch phase {
        case .morning: 1.02
        case .afternoon: 1
        case .evening: 0.88
        case .night: 0.64
        }
        return base * weatherDim
    }

    private var weatherDim: Double {
        isRainy ? 0.90 : (isFoggy ? 0.94 : (isSnowy ? 0.96 : 1.0))
    }

    /// 与网页 room-cat-box 滤镜一致：brightness / saturate / sepia
    var catBrightness: Double {
        switch phase {
        case .night: return (isLampOn ? 0.78 : 0.64) * weatherDim
        case .evening: return (isLampOn ? 0.92 : 0.90) * weatherDim
        case .morning, .afternoon: return weatherDim * (isLampOn ? 1.0 : 0.98)
        }
    }

    var catSaturation: Double {
        if isNight && !isLampOn { return 0.88 }
        return isRainy ? 0.94 : 1.0
    }

    var catSepia: Double {
        (phase == .evening || (isNight && isLampOn)) ? 0.10 : (isLampOn ? 0.05 : 0.02)
    }

    /// 乘色：亮度 × 暖色偏移（模拟 sepia），可被 SwiftUI 平滑插值
    var catMultiply: Color {
        let b = catBrightness
        let s = catSepia
        return Color(red: min(1, b * (1 + s * 0.10)), green: b * (1 - s * 0.16), blue: b * (1 - s * 0.42))
    }
}

func bundleArtwork(_ name: String, maxPixelSize: CGFloat) -> Image {
    if let ui = ArtworkImageCache.image(name, maxPixelSize: maxPixelSize) {
        return Image(uiImage: ui)
    }
    return Image(systemName: "photo")
}

@MainActor
enum HapticFeedback {
    private static let lightGen = UIImpactFeedbackGenerator(style: .light)
    private static let mediumGen = UIImpactFeedbackGenerator(style: .medium)
    private static let softGen = UIImpactFeedbackGenerator(style: .soft)

    static func light() { lightGen.impactOccurred() }
    static func medium() { mediumGen.impactOccurred() }
    static func soft(intensity: CGFloat = 1.0) { softGen.impactOccurred(intensity: intensity) }
}

// MARK: - 问候与场景情绪文案

enum HomeGreeting {
    static var parts: (String, String) {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case 5..<11: return ("早上好", "新的一天，慢慢来就好")
        case 11..<14: return ("中午好", "松松肩膀，听会儿风声")
        case 14..<18: return ("下午好", "留一点安静的时间给自己")
        case 18..<23: return ("晚上好", "今天也辛苦了")
        default: return ("夜深了", "不用急着睡着，我陪你待着")
        }
    }

    static var autoMood: Mood {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case 21..<24, 0..<6: return .sleep
        case 9..<18: return .focus
        default: return .relax
        }
    }

    static func companionBubble(scene: BossScene, isPlaying: Bool, catName: String, neglect: NeglectState) -> String {
        if neglect == .messy || neglect == .lonely {
            return "你回来啦！\(catName)一直在窗边等你"
        }
        guard isPlaying else {
            return "想听点什么？轻点摸摸我，或者推开一扇窗 ♪"
        }
        switch scene {
        case .rain:   return "窗外在下雨，屋里暖暖的，我陪你听雨 ♪"
        case .sea:    return "海浪声很轻，跟着呼吸慢慢松下来吧 ♪"
        case .forest: return "嘘——我在旁边乖乖坐着，陪你专心一会儿"
        case .space:  return "困了就闭上眼吧，今晚我替你守夜 ★"
        case .snow:   return "外面下雪啦，屋里炉火暖呼呼的 ♪"
        case .tram:   return "穿过雨雾的末班车，我们不着急回家"
        }
    }
}

// MARK: - 整只穿戴一体猫精灵（直换烤制整图，消除贴纸割裂感）

struct MikanWholeCatSprite: View {
    let poseName: String
    let equipped: [CatSkinSlot: CatSkin]
    let spriteSize: CGFloat
    var isPlaying: Bool = false
    var compactThumbnail: Bool = false
    var sleepRadioOnLeft: Bool = false

    private var isUprightPose: Bool {
        ["KittenHero", "KittenHeroBlink", "KittenHeroEar", "KittenHeroSmug"].contains(poseName)
    }

    private var activeWholeCatTexture: String? {
        if let head = equipped[.head], let whole = head.wholeCatTextureName {
            return whole
        }
        if let neck = equipped[.neck], let whole = neck.wholeCatTextureName {
            return whole
        }
        return nil
    }

    var body: some View {
        let maxPx: CGFloat = compactThumbnail ? 220 : 720
        ZStack {
            if isUprightPose, let wholeTexture = activeWholeCatTexture {
                bundleArtwork(wholeTexture, maxPixelSize: maxPx)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: spriteSize, height: spriteSize)

                if let comp = equipped[.companion] {
                    CatSkinOverlayView(
                        equipped: [.companion: comp],
                        spriteSize: spriteSize,
                        isPlaying: isPlaying,
                        compactThumbnail: compactThumbnail
                    )
                }
            } else if isUprightPose {
                bundleArtwork(poseName, maxPixelSize: maxPx)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: spriteSize, height: spriteSize)

                CatSkinOverlayView(
                    equipped: equipped,
                    spriteSize: spriteSize,
                    isPlaying: isPlaying,
                    compactThumbnail: compactThumbnail
                )
            } else {
                bundleArtwork(poseName, maxPixelSize: maxPx)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: spriteSize, height: spriteSize)

                if poseName == "KittenSleep", equipped[.companion] == .retroRadio {
                    bundleArtwork("skin_radioOnly", maxPixelSize: compactThumbnail ? 120 : 220)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: spriteSize * 0.27, height: spriteSize * 0.20)
                        .shadow(color: Color(red: 0.14, green: 0.08, blue: 0.04).opacity(0.32), radius: 2.5, y: 1.5)
                        .position(
                            x: sleepRadioOnLeft ? spriteSize * 0.16 : spriteSize * 0.80,
                            y: spriteSize * 0.72
                        )
                }
            }
        }
        .frame(width: spriteSize, height: spriteSize)
    }
}

// MARK: - 顶栏名牌与心情徽章

struct PetNamePlate: View {
    @EnvironmentObject private var store: PetStore

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "pawprint.fill")
                .font(.system(size: 11))
                .foregroundStyle(Palette.sage)
            Text("\(store.profile.name)")
                .font(.bodyFont(12, weight: .semibold))
            Text("Lv.\(store.stage.rawValue + 1) \(store.stage.title)")
                .font(.bodyFont(11, weight: .medium))
                .foregroundStyle(Palette.sage)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Palette.sage.opacity(0.16), in: Capsule())
        }
        .foregroundStyle(Palette.text)
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .adaptiveGlass(in: Capsule(), interactive: false)
        .accessibilityLabel("\(store.profile.name)，\(store.stage.title)")
    }
}

struct PetMoodBadge: View {
    @EnvironmentObject private var store: PetStore

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "heart.fill")
                .font(.system(size: 11))
            Text(store.neglectState.title)
                .font(.bodyFont(11, weight: .medium))
        }
        .foregroundStyle(Palette.sage)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .adaptiveGlass(in: Capsule(), interactive: false)
    }
}

// MARK: - 多层可动房间背景

struct DynamicRoomBackdropView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let scene: BossScene
    let stage: PetStage
    let isPlaying: Bool
    let isActive: Bool
    let latestMemory: ListeningMemory?
    let onTapPostcard: () -> Void
    var onSelectScene: ((BossScene) -> Void)? = nil
    var weatherSnapshot: WeatherSnapshot? = nil
    let lighting: RoomAmbientLighting
    private var isLampOn: Bool { lighting.isLampOn }
    var onToggleLamp: (() -> Void)? = nil
    var onTapWindow: (() -> Void)? = nil

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                bundleArtwork("art-room", maxPixelSize: 960)
                    .resizable()
                    .scaledToFill()
                    .frame(width: w, height: h)
                    .clipped()
                    .colorMultiply(Color(white: lighting.roomBrightness))
                    .saturation(lighting.catSaturation)

                roomTimeAndWeatherTint


                // 居中的木制窗框（始终解锁开启，窗格线严格裁切在玻璃内框）
                let isCompact = h < 500
                let winWidth = min(138, w * (isCompact ? 0.34 : 0.35))
                let winHeight = min(winWidth * 0.754, h * 0.34)
                Group {
                    if let onTapWindow {
                        Button {
                            HapticFeedback.light()
                            onTapWindow()
                        } label: {
                            RoomLiveWindowFrame(scene: scene, isActive: isActive, weatherOverride: weatherSnapshot)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("动态声景窗，当前\(scene.name)，轻点切换声景")
                    } else if let onSelectScene {
                        Menu {
                            Section("切换窗外声景") {
                                ForEach(BossScene.allCases) { item in
                                    Button {
                                        HapticFeedback.light()
                                        onSelectScene(item)
                                    } label: {
                                        Label(
                                            item.name,
                                            systemImage: item == scene ? "checkmark" : item.icon
                                        )
                                    }
                                }
                            }
                        } label: {
                            RoomLiveWindowFrame(scene: scene, isActive: isActive, weatherOverride: weatherSnapshot)
                        }
                        .accessibilityLabel("动态声景窗，当前\(scene.name)，轻点切换声景")
                    } else {
                        RoomLiveWindowFrame(scene: scene, isActive: isActive, weatherOverride: weatherSnapshot)
                    }
                }
                .colorMultiply(lighting.catMultiply)
                .frame(width: winWidth, height: winHeight)
                .position(x: w * 0.50, y: isCompact ? h * 0.33 : h * 0.295)

                // 柔和窗光外溢与 R2 均匀浮尘粒子（15fps 轻量化渲染）
                TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: !isActive)) { timeline in
                    Canvas { ctx, size in
                        let t = timeline.date.timeIntervalSinceReferenceDate
                        drawSoftWindowGlowAndDust(in: &ctx, size: size, time: t)
                    }
                }
                .allowsHitTesting(false)

                .opacity(lighting.roomBrightness)
                .colorMultiply(lighting.catMultiply)

                // 右侧墙面橡木隔板 + 双牛腿支架 + 台灯 + 唱片机 + 隔板正下方挂绳明信片（紧贴隔板下沿）
                VinylMusicCornerFixture(
                    scene: scene,
                    isPlaying: isPlaying,
                    isLampOn: isLampOn,
                    onToggleLamp: onToggleLamp,
                    onTapPostcard: {
                        HapticFeedback.light()
                        onTapPostcard()
                    }
                )
                .colorMultiply(lighting.catMultiply)
                .scaleEffect(isCompact ? 0.76 : 1.0)
                .position(x: w * 0.832, y: isCompact ? h * 0.35 : h * 0.244)

                VStack {
                    LinearGradient(
                        colors: lighting.isNight
                            ? [
                                Color.black.opacity(0.78),
                                Color.black.opacity(0.46),
                                Color.black.opacity(0.14),
                                .clear
                            ]
                            : [
                                Color(red: 0.965, green: 0.945, blue: 0.914).opacity(0.84),
                                Color(red: 0.965, green: 0.945, blue: 0.914).opacity(0.42),
                                Color(red: 0.965, green: 0.945, blue: 0.914).opacity(0.12),
                                .clear
                            ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 190)
                    Spacer()
                }
                .allowsHitTesting(false)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.65), value: lighting)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.65), value: scene)
        .ignoresSafeArea()
    }

    private var roomTimeAndWeatherTint: some View {
        ZStack {
            scene.accentColor.opacity(lighting.isNight ? 0.03 : 0.06)
            LinearGradient(colors: [.yellow.opacity(0.16), .clear], startPoint: .topLeading, endPoint: .bottom)
                .opacity(lighting.phase == .morning ? 1 : 0)
            LinearGradient(colors: [.orange.opacity(0.18), .brown.opacity(0.14)], startPoint: .top, endPoint: .bottom)
                .opacity(lighting.phase == .evening ? 1 : 0)
            Color(red: 0.28, green: 0.30, blue: 0.38).opacity(lighting.isRainy ? 0.14 : 0)
            Color(white: 0.80).opacity(lighting.isFoggy ? 0.12 : 0)
            Color(red: 0.84, green: 0.89, blue: 0.96).opacity(lighting.isSnowy ? 0.14 : 0)
            Color(red: 0.05, green: 0.04, blue: 0.05)
                .opacity(lighting.isNight ? (isLampOn ? 0.24 : 0.48) : 0)
            RadialGradient(colors: [.orange.opacity(0.22), .clear], center: UnitPoint(x: 0.80, y: 0.24),
                           startRadius: 16, endRadius: 300)
                .opacity(isLampOn ? (lighting.isNight ? 1 : 0.35) : 0)
        }
        .allowsHitTesting(false)
    }

    private func drawSoftWindowGlowAndDust(in ctx: inout GraphicsContext, size: CGSize, time t: Double) {
        let breathe = 0.5 + 0.5 * sin(t * 0.75)
        let windowCenter = CGPoint(x: size.width * 0.50, y: size.height * 0.31)
        let glowRadius = max(size.width * 0.54, 200)
        let spillColor: Color = {
            switch scene {
            case .rain, .tram: return Color(red: 0.94, green: 0.74, blue: 0.78).opacity(0.08 + 0.04 * breathe)
            case .sea:         return Color(red: 1.00, green: 0.92, blue: 0.76).opacity(0.14 + 0.05 * breathe)
            case .forest:      return Color(red: 0.94, green: 0.93, blue: 0.78).opacity(0.11 + 0.04 * breathe)
            case .space:       return Color(red: 0.84, green: 0.75, blue: 0.95).opacity(0.09 + 0.04 * breathe)
            case .snow:        return Color(red: 0.88, green: 0.93, blue: 1.00).opacity(0.10 + 0.04 * breathe)
            }
        }()

        ctx.fill(
            Path(ellipseIn: CGRect(
                x: windowCenter.x - glowRadius,
                y: windowCenter.y - glowRadius * 0.72,
                width: glowRadius * 2,
                height: glowRadius * 1.65
            )),
            with: .radialGradient(
                Gradient(stops: [
                    .init(color: spillColor, location: 0.0),
                    .init(color: spillColor.opacity(0.45), location: 0.45),
                    .init(color: .clear, location: 1.0)
                ]),
                center: windowCenter,
                startRadius: 12,
                endRadius: glowRadius
            )
        )

        let count = 12
        for i in 0..<count {
            let d = Double(i)
            let u = ((d + 0.5) * 0.7548776662).truncatingRemainder(dividingBy: 1.0)
            let v = ((d + 0.5) * 0.5698402910).truncatingRemainder(dividingBy: 1.0)
            let baseX = size.width * CGFloat(0.16 + u * 0.68)
            let baseY = size.height * CGFloat(0.22 + v * 0.44)
            let dx = CGFloat(sin(t * 0.5 + d * 1.73) * 10)
            let dy = CGFloat(cos(t * 0.38 + d * 1.31) * 8)
            let pulse = 0.20 + 0.48 * (0.5 + 0.5 * sin(t * 1.4 + d * 2.1))
            let r: CGFloat = scene == .forest ? 2.2 : 1.7
            let particleColor: Color = scene == .forest
                ? Color(red: 0.96, green: 0.86, blue: 0.62).opacity(pulse * 0.58)
                : Color(red: 1.0, green: 0.95, blue: 0.84).opacity(pulse * 0.44)
            let rect = CGRect(x: baseX + dx - r, y: baseY + dy - r, width: r * 2, height: r * 2)
            ctx.fill(Path(ellipseIn: rect), with: .color(particleColor))
        }
    }
}

private struct PainterlyWoodGrain: View {
    var body: some View {
        Canvas { ctx, size in
            for i in 0..<15 {
                let seed = Double(i) * 1.71
                let y = size.height * CGFloat((seed * 0.173).truncatingRemainder(dividingBy: 1.0))
                var grain = Path()
                grain.move(to: CGPoint(x: -8, y: y))
                grain.addQuadCurve(
                    to: CGPoint(x: size.width + 8, y: y + CGFloat(sin(seed) * 4)),
                    control: CGPoint(x: size.width * 0.48, y: y + CGFloat(cos(seed * 1.3) * 5))
                )
                ctx.stroke(
                    grain,
                    with: .color(Color(red: 0.24, green: 0.13, blue: 0.07).opacity(i.isMultiple(of: 3) ? 0.14 : 0.07)),
                    lineWidth: i.isMultiple(of: 4) ? 1.1 : 0.65
                )
            }
        }
        .allowsHitTesting(false)
    }
}

private struct PaperLampShade: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.width * 0.34, y: 0))
        path.addLine(to: CGPoint(x: rect.width * 0.66, y: 0))
        path.addQuadCurve(
            to: CGPoint(x: rect.width, y: rect.height),
            control: CGPoint(x: rect.width * 0.86, y: rect.height * 0.58)
        )
        path.addQuadCurve(
            to: CGPoint(x: 0, y: rect.height),
            control: CGPoint(x: rect.width * 0.50, y: rect.height * 1.10)
        )
        path.closeSubpath()
        return path
    }
}

private struct RoomLiveWindowFrame: View {
    let scene: BossScene
    let isActive: Bool
    var weatherOverride: WeatherSnapshot? = nil

    private var wood: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.431, green: 0.314, blue: 0.231),
                Color(red: 0.290, green: 0.204, blue: 0.145)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(wood)
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .stroke(Color.white.opacity(0.24), lineWidth: 0.9)
                )
                .shadow(color: Color.black.opacity(0.26), radius: 10, y: 5)

            // 玻璃内框统一裁切背景画与窗格线，确保木框绝不溢出圆角
            ZStack {
                BossSceneArt(
                    scene: scene,
                    active: isActive,
                    painterly: true,
                    fps: 15,
                    intensity: 0.72,
                    weatherOverride: weatherOverride,
                    maxPixelSize: 320
                )
                .id(scene)
                .transition(.opacity)

                Rectangle()
                    .fill(Color(red: 0.267, green: 0.184, blue: 0.129).opacity(0.88))
                    .frame(width: 2.5)
                Rectangle()
                    .fill(Color(red: 0.267, green: 0.184, blue: 0.129).opacity(0.88))
                    .frame(height: 2.5)
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(5.5)
        }
    }
}

private struct ShelfSupportBracketShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.width * 0.1, y: 0))
        p.addLine(to: CGPoint(x: rect.width * 0.92, y: 0))
        p.addLine(to: CGPoint(x: rect.width * 0.92, y: rect.height * 0.28))
        p.addQuadCurve(
            to: CGPoint(x: rect.width * 0.28, y: rect.height * 0.95),
            control: CGPoint(x: rect.width * 0.45, y: rect.height * 0.35)
        )
        p.addLine(to: CGPoint(x: 0, y: rect.height * 0.95))
        p.closeSubpath()
        return p
    }
}

private struct VinylMusicCornerFixture: View {
    let scene: BossScene
    let isPlaying: Bool
    var isLampOn: Bool = true
    var onToggleLamp: (() -> Void)? = nil
    let onTapPostcard: () -> Void

    @State private var lampPulse = false

    private var shelfWood: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.780, green: 0.612, blue: 0.431),
                Color(red: 0.588, green: 0.427, blue: 0.278),
                Color(red: 0.463, green: 0.318, blue: 0.196)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            Button {
                HapticFeedback.light()
                onToggleLamp?()
            } label: {
                VStack(spacing: 0) {
                    HStack(alignment: .bottom, spacing: 6) {
                        // 温暖台灯
                        VStack(spacing: 0) {
                            PaperLampShade()
                                .fill(isLampOn ? Color(red: 0.988, green: 0.898, blue: 0.745) : Color(red: 0.651, green: 0.588, blue: 0.533))
                                .frame(width: 22, height: 14)
                                .overlay {
                                    PaperLampShade()
                                        .stroke(Color(red: 0.651, green: 0.510, blue: 0.357), lineWidth: 0.9)
                                }
                            Rectangle()
                                .fill(Color(red: 0.478, green: 0.353, blue: 0.259))
                                .frame(width: 2.2, height: 7)
                            Capsule()
                                .fill(Color(red: 0.478, green: 0.353, blue: 0.259))
                                .frame(width: 13, height: 3.2)
                        }
                        .background {
                            Circle()
                                    .fill(
                                        RadialGradient(
                                            colors: [
                                                Color(red: 1.0, green: 0.78, blue: 0.48).opacity(lampPulse ? 0.52 : 0.30),
                                                .clear
                                            ],
                                            center: .center,
                                            startRadius: 2,
                                            endRadius: 34
                                        )
                                    )
                                    .frame(width: 68, height: 68)
                                    .offset(y: -4)
                                    .opacity(isLampOn ? 1 : 0)
                        }

                        // 复古黑胶唱机
                        ZStack {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color(red: 0.349, green: 0.239, blue: 0.176))
                                .frame(width: 38, height: 26)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(Color(red: 0.541, green: 0.408, blue: 0.322), lineWidth: 0.9)
                                )
                                .shadow(color: Color.black.opacity(0.22), radius: 3, y: 2)

                            TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !isPlaying)) { timeline in
                                let spinAngle = (timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.6) / 3.6) * 360.0
                                ZStack {
                                    Circle()
                                        .fill(Color(red: 0.114, green: 0.094, blue: 0.082))
                                        .frame(width: 19, height: 19)
                                        .overlay(Circle().stroke(Color.white.opacity(0.16), lineWidth: 0.6))
                                    Circle()
                                        .fill(Color(red: 0.910, green: 0.651, blue: 0.392))
                                        .frame(width: 5.5, height: 5.5)
                                    Circle()
                                        .fill(Color.white.opacity(0.7))
                                        .frame(width: 1.6, height: 1.6)
                                        .offset(x: 5)
                                }
                                .rotationEffect(.degrees(spinAngle))
                            }

                            Circle()
                                .fill(Color(red: 0.910, green: 0.651, blue: 0.392))
                                .opacity(isLampOn ? 1.0 : 0.28)
                                .frame(width: 4, height: 4)
                                .shadow(color: isLampOn ? Color(red: 0.910, green: 0.651, blue: 0.392) : .clear, radius: 4)
                                .offset(x: 13.5, y: 7.5)
                        }
                    }
                    .padding(.bottom, -1)

                    // 橡木壁架板
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .fill(shelfWood)
                        .frame(width: 82, height: 6.5)
                        .overlay(alignment: .top) {
                            Capsule()
                                .fill(Color(red: 1.0, green: 0.96, blue: 0.89).opacity(0.50))
                                .frame(width: 78, height: 1)
                        }
                        .shadow(color: Color(red: 0.16, green: 0.10, blue: 0.05).opacity(0.28), radius: 3, y: 2.5)
                }
            }
            .buttonStyle(.plain)
            .allowsHitTesting(onToggleLamp != nil)
            .accessibilityLabel(isLampOn ? "关闭壁炉暖灯" : "打开壁炉暖灯")

            // 紧贴隔板底部的双胡桃木支架与垂挂共听明信片
            ZStack(alignment: .top) {
                HStack(spacing: 42) {
                    ShelfSupportBracketShape()
                        .fill(Color(red: 0.369, green: 0.259, blue: 0.188))
                        .frame(width: 11, height: 11)
                    ShelfSupportBracketShape()
                        .fill(Color(red: 0.369, green: 0.259, blue: 0.188))
                        .frame(width: 11, height: 11)
                        .scaleEffect(x: -1, y: 1)
                }
                .shadow(color: Color(red: 0.15, green: 0.09, blue: 0.05).opacity(0.24), radius: 2, y: 1.5)

                HangingScenePostcardView(scene: scene, action: onTapPostcard)
            }
            .padding(.top, -0.5)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) {
                lampPulse = true
            }
        }
    }
}

private struct HangingScenePostcardView: View {
    let scene: BossScene
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: -2) {
                Canvas { ctx, size in
                    var cord = Path()
                    cord.move(to: CGPoint(x: size.width * 0.5, y: 0))
                    cord.addLine(to: CGPoint(x: 5, y: size.height))
                    cord.move(to: CGPoint(x: size.width * 0.5, y: 0))
                    cord.addLine(to: CGPoint(x: size.width - 5, y: size.height))
                    ctx.stroke(cord, with: .color(Color(red: 0.42, green: 0.31, blue: 0.23)), style: StrokeStyle(lineWidth: 1.25, lineCap: .round))
                    ctx.fill(Path(ellipseIn: CGRect(x: 3.6, y: size.height - 2.6, width: 2.8, height: 2.8)), with: .color(Color(red: 0.71, green: 0.54, blue: 0.35)))
                    ctx.fill(Path(ellipseIn: CGRect(x: size.width - 6.4, y: size.height - 2.6, width: 2.8, height: 2.8)), with: .color(Color(red: 0.71, green: 0.54, blue: 0.35)))
                }
                .frame(width: 26, height: 15)

                VStack(alignment: .leading, spacing: 2.5) {
                    BossSceneArt(scene: scene, active: false, painterly: true, maxPixelSize: 160)
                        .frame(width: 28, height: 28)
                        .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
                    Capsule()
                        .fill(Color(red: 0.216, green: 0.169, blue: 0.129).opacity(0.28))
                        .frame(width: 19, height: 2)
                }
                .padding(3)
                .padding(.bottom, 3)
                .background(Color(red: 1.0, green: 0.992, blue: 0.984), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .stroke(Color(red: 0.486, green: 0.361, blue: 0.267), lineWidth: 1.8)
                )
                .shadow(color: Color(red: 0.13, green: 0.09, blue: 0.05).opacity(0.24), radius: 5, y: 3)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("导出当前声景「\(scene.name)」纪念明信片")
    }
}

private struct FairyStringLightsView: View {
    let isActive: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: !isActive)) { timeline in
            Canvas { ctx, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                var wire = Path()
                wire.move(to: CGPoint(x: 16, y: 8))
                wire.addQuadCurve(
                    to: CGPoint(x: size.width - 16, y: 12),
                    control: CGPoint(x: size.width * 0.5, y: 46)
                )
                ctx.stroke(wire, with: .color(Color.white.opacity(0.26)), lineWidth: 1)

                let count = 7
                for i in 0..<count {
                    let u = CGFloat(i + 1) / CGFloat(count + 1)
                    let x = 16 + (size.width - 32) * u
                    let sag = 4 * u * (1 - u) * 32
                    let y = 10 + sag
                    let glow = 0.45 + 0.55 * (0.5 + 0.5 * sin(t * 2.1 + Double(i) * 0.9))
                    let glowRect = CGRect(x: x - 9, y: y - 7, width: 18, height: 18)
                    ctx.fill(
                        Path(ellipseIn: glowRect),
                        with: .radialGradient(
                            Gradient(colors: [Color(red: 1.0, green: 0.86, blue: 0.52).opacity(glow * 0.7), .clear]),
                            center: CGPoint(x: x, y: y + 2),
                            startRadius: 1,
                            endRadius: 9
                        )
                    )
                    let bulbRect = CGRect(x: x - 3, y: y - 1, width: 6, height: 6)
                    ctx.fill(Path(ellipseIn: bulbRect), with: .color(Color(red: 1.0, green: 0.95, blue: 0.78)))
                }
            }
        }
    }
}

// MARK: - 2D 治愈插画猫陪伴舞台（双层贴地阴影 + 部位分区互动 + 动作库）

struct CompanionCat2DStageView: View {
    @EnvironmentObject private var store: PetStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("quietflow.haptics") private var hapticsEnabled = true
    let scene: BossScene
    let isPlaying: Bool
    let isActive: Bool
    let lighting: RoomAmbientLighting
    @Binding var externalBubble: String?

    private enum ActionPose {
        case idle, blink, ear, smug, eat, play, scratch
    }

    @State private var pose: ActionPose = .idle
    @State private var isSleeping = false
    @State private var isPurring = false
    @State private var musicSway = false
    @State private var petBounce = false
    @State private var showPurrRing = false
    @State private var purrRipple = false
    @State private var heartFloating = false
    @State private var localBubble: String = ""
    @State private var bubbleVisible = true

    @State private var purrTimer: Timer?
    @State private var longPressDelayWork: DispatchWorkItem?
    @State private var poseResetWork: DispatchWorkItem?
    @State private var suppressNextTap = false

    private var currentSpriteName: String {
        if isSleeping { return "KittenSleep" }
        if isPurring { return "KittenHeroBlink" }
        switch pose {
        case .blink:   return "KittenHeroBlink"
        case .ear:     return "KittenHeroEar"
        case .smug:    return "KittenHeroSmug"
        case .eat:     return "KittenEat"
        case .play:    return "KittenPlay"
        case .scratch: return "KittenScratch"
        case .idle:    return "KittenHero"
        }
    }

    private var isLyingOrActionPose: Bool {
        isSleeping || pose == .play || pose == .eat || pose == .scratch
    }

    private func spriteAlignmentOffset(for name: String, spriteSize: CGFloat) -> CGSize {
        let px = spriteSize / 1024.0
        switch name {
        case "KittenHeroBlink":
            return CGSize(width: -52.5 * px, height: 39.5 * px)
        case "KittenHeroEar":
            return CGSize(width: -65.0 * px, height: 40.5 * px)
        default:
            return .zero
        }
    }

    private func poseGroundOffsetY(spriteSize: CGFloat) -> CGFloat {
        if isSleeping { return spriteSize * 0.11 }
        switch pose {
        case .play:    return spriteSize * 0.065
        case .eat:     return spriteSize * 0.035
        case .scratch: return spriteSize * 0.025
        default:       return 0
        }
    }

    private func shadowMetrics(spriteSize: CGFloat) -> (width: CGFloat, height: CGFloat, offsetX: CGFloat, offsetY: CGFloat) {
        if isSleeping {
            return (spriteSize * 0.84, spriteSize * 0.19, 2, spriteSize * 0.36)
        }
        switch pose {
        case .play:
            return (spriteSize * 0.80, spriteSize * 0.20, 4, spriteSize * 0.355)
        case .eat:
            return (spriteSize * 0.66, spriteSize * 0.16, 2, spriteSize * 0.365)
        case .scratch:
            return (spriteSize * 0.64, spriteSize * 0.15, 2, spriteSize * 0.365)
        default:
            return (spriteSize * 0.56, spriteSize * 0.14, 2, spriteSize * 0.37)
        }
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            // 橘子落点与网页版保持一致（居中靠下木地板区域，对话框落在窗户下方）
            let spriteSize = min(192, max(168, w * 0.47))
            let groundPt = CGPoint(x: w * 0.50, y: h * 0.605)
            let exprOffset = spriteAlignmentOffset(for: currentSpriteName, spriteSize: spriteSize)
            let catCenterY = groundPt.y + poseGroundOffsetY(spriteSize: spriteSize)
            let shadow = shadowMetrics(spriteSize: spriteSize)

            ZStack {
                if isPurring {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Palette.peach.opacity(0.32), .clear],
                                center: .center,
                                startRadius: 10,
                                endRadius: spriteSize * 0.58
                            )
                        )
                        .frame(width: spriteSize * 1.15, height: spriteSize * 1.15)
                        .position(x: groundPt.x, y: catCenterY)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }

                if showPurrRing {
                    Circle()
                        .stroke(Palette.peach.opacity(purrRipple ? 0 : 0.72), lineWidth: 2)
                        .frame(width: spriteSize * 0.72, height: spriteSize * 0.72)
                        .scaleEffect(purrRipple ? 1.42 : 0.78)
                        .position(x: groundPt.x, y: catCenterY)
                        .allowsHitTesting(false)
                }

                // 双层真实木地板暖接触影
                ZStack {
                    Ellipse()
                        .fill(Color(red: 0.24, green: 0.14, blue: 0.06).opacity(isLyingOrActionPose ? 0.30 : 0.26))
                        .frame(width: shadow.width * 1.08, height: shadow.height * 1.18)
                        .blur(radius: 9)
                        .position(x: groundPt.x + shadow.offsetX, y: groundPt.y + shadow.offsetY + 2)

                    Ellipse()
                        .fill(Color(red: 0.18, green: 0.09, blue: 0.04).opacity(isLyingOrActionPose ? 0.44 : 0.38))
                        .frame(width: shadow.width * 0.80, height: shadow.height * 0.56)
                        .blur(radius: 3.5)
                        .position(x: groundPt.x + shadow.offsetX, y: groundPt.y + shadow.offsetY - 1)
                }
                .allowsHitTesting(false)
                .opacity(lighting.isNight && !lighting.isLampOn ? 0.72 : 1)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.65), value: lighting)
                .animation(.easeOut(duration: 0.22), value: currentSpriteName)

                // Mikan 2D 整图一体穿搭（轻点抚摸 · 长按呼噜共振 · 双击小睡）
                MikanWholeCatSprite(
                    poseName: currentSpriteName,
                    equipped: store.equippedSkins,
                    spriteSize: spriteSize,
                    isPlaying: isPlaying,
                    compactThumbnail: false
                )
                .colorMultiply(lighting.catMultiply)
                .saturation(lighting.catSaturation)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.65), value: lighting)
                .offset(exprOffset)
                .compositingGroup()
                .shadow(
                    color: Color(red: 0.20, green: 0.11, blue: 0.05).opacity(isLyingOrActionPose ? 0.28 : 0.18),
                    radius: isLyingOrActionPose ? 4.5 : 3.0,
                    x: 1,
                    y: isLyingOrActionPose ? 5.5 : 3.0
                )
                .rotationEffect(.degrees(isPlaying && !isSleeping && pose == .idle ? (musicSway ? 1.6 : -1.6) : 0), anchor: .bottom)
                .scaleEffect(
                    x: petBounce ? 1.04 : (musicSway ? 1.012 : 1.0),
                    y: petBounce ? 0.96 : (isSleeping ? (musicSway ? 0.992 : 1.015) : (musicSway ? 0.988 : 1.02)),
                    anchor: .bottom
                )
                .frame(width: spriteSize, height: spriteSize)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    toggleSleep()
                }
                .onTapGesture(count: 1) { tapLoc in
                    if suppressNextTap {
                        suppressNextTap = false
                        return
                    }
                    handleZoneTap(at: tapLoc, boxSize: spriteSize)
                }
                .onLongPressGesture(minimumDuration: 0.25, maximumDistance: 44, pressing: { pressing in
                    handleLongPressState(pressing)
                }, perform: {})
                .accessibilityLabel("\(store.profile.name)，轻触头或肚皮互动，长按呼噜震动，双击哄睡")
                .position(x: groundPt.x, y: catCenterY)

                // 轻量互动提示胶囊（与网页版 bottom: 147px 位置一致）
                if !isSleeping {
                    Text("轻点橘子回应，长按感受掌心呼噜共振")
                        .font(.bodyFont(11, weight: .medium))
                        .tracking(0.2)
                        .foregroundStyle(Palette.text.opacity(0.82))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .warmGlassPill(in: Capsule())
                        .position(x: groundPt.x, y: h * 0.808)
                        .allowsHitTesting(false)
                }

                if heartFloating {
                    HStack(spacing: 10) {
                        Image(systemName: "heart.fill")
                            .foregroundStyle(Palette.peach)
                        Image(systemName: "music.note")
                            .foregroundStyle(Palette.sage)
                    }
                    .font(.system(size: 16, weight: .semibold))
                    .offset(y: heartFloating ? -42 : 0)
                    .opacity(heartFloating ? 0.95 : 0)
                    .position(x: groundPt.x + 28, y: groundPt.y - spriteSize * 0.36)
                    .allowsHitTesting(false)
                }

                if bubbleVisible, !localBubble.isEmpty {
                    let bubblePointerFill = colorScheme == .dark
                        ? Color(red: 0.165, green: 0.133, blue: 0.118).opacity(0.84)
                        : Color(red: 1.000, green: 0.992, blue: 0.984).opacity(0.82)

                    Text(localBubble)
                        .font(.bodyFont(12, weight: .medium))
                        .lineSpacing(3.5)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Palette.text)
                        .lineLimit(2)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 9)
                        .frame(maxWidth: 288)
                        .warmGlassPill(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(alignment: .bottom) {
                            SpeechBubblePointer()
                                .fill(bubblePointerFill)
                                .frame(width: 9, height: 5)
                                .offset(y: 4.5)
                        }
                        .position(
                            x: min(w - 115, max(115, groundPt.x)),
                            y: max(195, catCenterY - spriteSize * (isSleeping ? 0.34 : 0.50) - 26)
                        )
                        .transition(.opacity.combined(with: .scale(scale: 0.94)))
                        .allowsHitTesting(false)
                }
            }
            .onAppear {
                localBubble = HomeGreeting.companionBubble(
                    scene: scene,
                    isPlaying: isPlaying,
                    catName: store.profile.name,
                    neglect: store.neglectState
                )
                if !reduceMotion {
                    withAnimation(.easeInOut(duration: 2.1).repeatForever(autoreverses: true)) {
                        musicSway = true
                    }
                }
            }
            .onDisappear {
                stopContinuousPurr(silent: true)
                poseResetWork?.cancel()
            }
            .onChange(of: isActive) { _, active in
                if !active {
                    stopContinuousPurr(silent: true)
                }
            }
            .onChange(of: scene) { _, newScene in
                presentTemporaryBubble(
                    HomeGreeting.companionBubble(
                        scene: newScene,
                        isPlaying: isPlaying,
                        catName: store.profile.name,
                        neglect: .normal
                    )
                )
            }
            .onChange(of: isPlaying) { _, playing in
                if playing {
                    isSleeping = false
                    setTemporaryPose(.smug, duration: 1.8)
                    presentTemporaryBubble(
                        HomeGreeting.companionBubble(
                            scene: scene,
                            isPlaying: true,
                            catName: store.profile.name,
                            neglect: .normal
                        )
                    )
                } else {
                    setTemporaryPose(.ear, duration: 1.4)
                    presentTemporaryBubble("音乐暂停啦，我歪着耳朵陪你歇会儿")
                }
            }
            .onChange(of: externalBubble) { _, msg in
                if let msg, !msg.isEmpty {
                    presentTemporaryBubble(msg)
                    externalBubble = nil
                }
            }
            .task(id: isActive) {
                guard isActive else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(3.6))
                    guard !Task.isCancelled, isActive, !isSleeping, !isPurring, pose == .idle else { continue }
                    let roll = Double.random(in: 0...1)
                    if isPlaying && roll < 0.36 {
                        setTemporaryPose(.smug, duration: 1.5)
                    } else if roll < 0.72 {
                        setTemporaryPose(.blink, duration: 0.20)
                    } else {
                        setTemporaryPose(.ear, duration: 0.65)
                    }
                }
            }
        }
    }

    private func setTemporaryPose(_ nextPose: ActionPose, duration: TimeInterval) {
        poseResetWork?.cancel()
        pose = nextPose
        let work = DispatchWorkItem {
            if !isPurring {
                pose = .idle
            }
        }
        poseResetWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }

    private func presentTemporaryBubble(_ text: String) {
        withAnimation(.easeOut(duration: 0.22)) {
            localBubble = text
            bubbleVisible = true
        }
    }

    private func handleZoneTap(at tapLoc: CGPoint, boxSize: CGFloat) {
        let relY = tapLoc.y / max(1, boxSize)
        if !isSleeping && relY > 0.58 {
            if hapticsEnabled {
                HapticFeedback.soft(intensity: 0.7)
            }
            store.playAlone()
            bounceOnce()
            setTemporaryPose(.play, duration: 1.65)
            presentTemporaryBubble("痒痒！翻个肚皮跟你玩一会儿 ♪")
            return
        }
        triggerPetPurr()
    }

    private func feedSnackAction() {
        if hapticsEnabled {
            HapticFeedback.medium()
        }
        if store.useItem(.snack) {
            bounceOnce()
            spawnHeartPulse()
            setTemporaryPose(.eat, duration: 1.8)
            presentTemporaryBubble("咔滋咔滋… 谢谢你的小零食，超开心！")
        } else {
            bounceOnce()
            setTemporaryPose(.eat, duration: 1.2)
            presentTemporaryBubble("听会儿歌就会掉小零食啦，先舔舔嘴 ♪")
        }
    }

    private func scratchPlayAction() {
        if hapticsEnabled {
            HapticFeedback.light()
        }
        store.playWithWand()
        bounceOnce()
        setTemporaryPose(.scratch, duration: 1.5)
        presentTemporaryBubble("呼啦呼啦——伸爪挠挠，精神十足！")
    }

    private func bounceOnce() {
        withAnimation(.spring(response: 0.22, dampingFraction: 0.55)) {
            petBounce = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.7)) {
                petBounce = false
            }
        }
    }

    private func spawnHeartPulse() {
        showPurrRing = true
        purrRipple = false
        withAnimation(.easeOut(duration: 0.85)) { purrRipple = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { showPurrRing = false }

        withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { heartFloating = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            withAnimation(.easeOut(duration: 0.25)) { heartFloating = false }
        }
    }

    private func handleLongPressState(_ pressing: Bool) {
        if pressing {
            longPressDelayWork?.cancel()
            let work = DispatchWorkItem {
                startContinuousPurr()
            }
            longPressDelayWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
        } else {
            longPressDelayWork?.cancel()
            longPressDelayWork = nil
            if isPurring {
                suppressNextTap = true
                stopContinuousPurr()
            }
        }
    }

    private func toggleSleep() {
        if hapticsEnabled {
            HapticFeedback.soft()
        }
        withAnimation(.easeInOut(duration: 0.28)) {
            isSleeping.toggle()
        }
        presentTemporaryBubble(isSleeping ? "先蜷成一团打个盹……" : "伸个懒腰，醒啦 ♪")
    }

    private func triggerPetPurr() {
        if isSleeping {
            withAnimation(.easeInOut(duration: 0.24)) { isSleeping = false }
            presentTemporaryBubble("唔…醒啦，陪你待一会儿")
            return
        }

        if hapticsEnabled {
            HapticFeedback.soft(intensity: 0.75)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                HapticFeedback.soft(intensity: 0.55)
            }
        }

        store.pat()
        bounceOnce()
        setTemporaryPose(.smug, duration: 1.6)
        spawnHeartPulse()

        let lines = store.voiceStyle.purrLines
        presentTemporaryBubble(lines.randomElement() ?? lines[0])
    }

    private func startContinuousPurr() {
        guard !isPurring else { return }
        isSleeping = false
        poseResetWork?.cancel()
        pose = .idle
        withAnimation(.easeInOut(duration: 0.22)) {
            isPurring = true
            heartFloating = true
        }
        store.pat()
        presentTemporaryBubble("咕噜… 咕噜… 好舒服 ♥")

        if hapticsEnabled {
            HapticFeedback.soft(intensity: 0.8)
        }
        purrTimer?.invalidate()
        purrTimer = Timer.scheduledTimer(withTimeInterval: 0.22, repeats: true) { _ in
            Task { @MainActor in
                if hapticsEnabled {
                    HapticFeedback.soft(intensity: 0.65)
                }
            }
        }
    }

    private func stopContinuousPurr(silent: Bool = false) {
        longPressDelayWork?.cancel()
        longPressDelayWork = nil
        purrTimer?.invalidate()
        purrTimer = nil
        guard isPurring else { return }
        withAnimation(.easeOut(duration: 0.25)) {
            isPurring = false
            heartFloating = false
        }
        if !silent {
            presentTemporaryBubble("还要再摸一会儿吗？")
        }
    }
}

// MARK: - 皮肤渲染层

struct CatSkinOverlayView: View {
    let equipped: [CatSkinSlot: CatSkin]
    let spriteSize: CGFloat
    let isPlaying: Bool
    var compactThumbnail: Bool = false

    var body: some View {
        let s = spriteSize
        let maxPx: CGFloat = compactThumbnail ? 180 : 720
        ZStack {
            if let neckSkin = equipped[.neck] {
                if neckSkin.usesBundleTexture {
                    skinTexture(neckSkin.textureName, maxPixelSize: maxPx, size: s, shadowColor: Color(red: 0.26, green: 0.14, blue: 0.06).opacity(0.24), shadowRadius: 2.2, shadowY: 2, saturation: 0.90, brightness: -0.02)
                } else {
                    proceduralNeckDecor(skin: neckSkin, s: s)
                }
            }

            if let headSkin = equipped[.head] {
                if headSkin.usesBundleTexture {
                    skinTexture(headSkin.textureName, maxPixelSize: maxPx, size: s, shadowColor: Color(red: 0.26, green: 0.14, blue: 0.06).opacity(0.28), shadowRadius: 2.6, shadowY: 2.5, saturation: 0.86, brightness: -0.025)

                    if headSkin == .sageHeadphones && isPlaying && !compactThumbnail {
                        Image(systemName: "wave.3.left")
                            .font(.system(size: s * 0.048, weight: .semibold))
                            .foregroundStyle(Palette.sage.opacity(0.88))
                            .position(x: s * 0.20, y: s * 0.30)
                        Image(systemName: "wave.3.right")
                            .font(.system(size: s * 0.048, weight: .semibold))
                            .foregroundStyle(Palette.sage.opacity(0.88))
                            .position(x: s * 0.80, y: s * 0.24)
                    }
                } else {
                    proceduralHeadDecor(skin: headSkin, s: s)
                }
            }

            if let compSkin = equipped[.companion] {
                if compSkin.usesBundleTexture {
                    skinTexture(compSkin.textureName, maxPixelSize: maxPx, size: s, shadowColor: Color(red: 0.22, green: 0.12, blue: 0.05).opacity(0.22), shadowRadius: 2.5, shadowY: 2, saturation: 0.92, brightness: 0)

                    if compSkin == .retroRadio && isPlaying && !compactThumbnail {
                        Image(systemName: "music.note")
                            .font(.system(size: max(10, s * 0.055), weight: .bold))
                            .foregroundStyle(Palette.sage)
                            .position(x: s * 0.84, y: s * 0.72)
                    }
                } else {
                    proceduralCompanionDecor(skin: compSkin, s: s)
                }
            }
        }
        .frame(width: s, height: s)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func skinTexture(
        _ name: String,
        maxPixelSize: CGFloat,
        size s: CGFloat,
        shadowColor: Color,
        shadowRadius: CGFloat,
        shadowY: CGFloat,
        saturation: Double,
        brightness: Double
    ) -> some View {
        if compactThumbnail {
            bundleArtwork(name, maxPixelSize: maxPixelSize)
                .resizable()
                .scaledToFit()
                .frame(width: s, height: s)
        } else {
            bundleArtwork(name, maxPixelSize: maxPixelSize)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: s, height: s)
                .saturation(saturation)
                .brightness(brightness)
                .shadow(color: shadowColor, radius: shadowRadius, y: shadowY)
        }
    }

    @ViewBuilder
    private func proceduralHeadDecor(skin: CatSkin, s: CGFloat) -> some View {
        switch skin {
        case .cherryBeret:
            Ellipse()
                .fill(
                    LinearGradient(
                        colors: [Palette.sage, Palette.peach],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: s * 0.24, height: s * 0.11)
                .overlay(
                    Ellipse()
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.28), .clear],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .padding(s * 0.01)
                )
                .rotationEffect(.degrees(-14))
                .overlay {
                    Capsule()
                        .fill(Palette.text.opacity(0.45))
                        .frame(width: s * 0.025, height: s * 0.015)
                        .offset(y: -s * 0.045)
                }
                .shadow(color: Color.black.opacity(0.18), radius: 2.5, y: 1.5)
                .position(x: s * 0.47, y: s * 0.20)
        case .meadowCrown:
            HStack(spacing: s * 0.015) {
                ForEach(0..<3, id: \.self) { idx in
                    Image(systemName: idx == 1 ? "sparkles" : "leaf.fill")
                        .font(.system(size: s * 0.05))
                        .foregroundStyle(idx == 1 ? Palette.peach : Palette.sage)
                        .offset(y: idx == 1 ? -s * 0.015 : 0)
                }
            }
            .position(x: s * 0.50, y: s * 0.21)
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func proceduralNeckDecor(skin: CatSkin, s: CGFloat) -> some View {
        switch skin {
        case .skyBowtie:
            HStack(spacing: 1) {
                TriangleShape()
                    .fill(
                        LinearGradient(
                            colors: [Palette.sage, Palette.sage.opacity(0.80)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: s * 0.055, height: s * 0.055)
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Palette.peach, Palette.sage],
                            center: .topLeading,
                            startRadius: 1,
                            endRadius: s * 0.03
                        )
                    )
                    .frame(width: s * 0.034, height: s * 0.034)
                TriangleShape()
                    .fill(
                        LinearGradient(
                            colors: [Palette.sage, Palette.sage.opacity(0.80)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .rotationEffect(.degrees(180))
                    .frame(width: s * 0.055, height: s * 0.055)
            }
            .shadow(color: Color.black.opacity(0.16), radius: 2, y: 1.5)
            .position(x: s * 0.50, y: s * 0.58)
        case .sunsetScarf:
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [Palette.peach, Palette.sage],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: s * 0.26, height: s * 0.055)
                .overlay(
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.28), .clear],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .padding(1)
                )
                .shadow(color: Color.black.opacity(0.16), radius: 2, y: 1.5)
                .position(x: s * 0.50, y: s * 0.58)
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func proceduralCompanionDecor(skin: CatSkin, s: CGFloat) -> some View {
        switch skin {
        case .plushFish:
            ZStack {
                Ellipse()
                    .fill(Color.black.opacity(0.18))
                    .frame(width: s * 0.145, height: s * 0.042)
                    .blur(radius: 2)
                    .offset(x: 1, y: s * 0.035)

                HStack(spacing: -s * 0.014) {
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [Palette.peach, Palette.sage],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: s * 0.105, height: s * 0.062)

                        Capsule()
                            .fill(Color(red: 0.99, green: 0.95, blue: 0.88).opacity(0.70))
                            .frame(width: s * 0.056, height: s * 0.024)
                            .offset(x: s * 0.020, y: s * 0.011)

                        Capsule()
                            .fill(Color.white.opacity(0.32))
                            .frame(width: s * 0.052, height: s * 0.011)
                            .offset(x: s * 0.018, y: -s * 0.016)

                        Circle()
                            .fill(Color(red: 0.22, green: 0.15, blue: 0.11))
                            .frame(width: max(2.2, s * 0.014), height: max(2.2, s * 0.014))
                            .offset(x: s * 0.018, y: -s * 0.008)
                    }

                    CrescentTailShape()
                        .fill(Palette.sage.opacity(0.92))
                        .frame(width: s * 0.044, height: s * 0.056)
                }
                .rotationEffect(.degrees(-14))
                .shadow(color: Color(red: 0.24, green: 0.12, blue: 0.05).opacity(0.22), radius: 2.5, y: 1.5)
            }
            .position(x: s * 0.82, y: s * 0.81)
        case .nightLamp:
            VStack(spacing: 0) {
                UnevenRoundedRectangle(
                    cornerRadii: .init(topLeading: s * 0.04, bottomLeading: 3, bottomTrailing: 3, topTrailing: s * 0.04)
                )
                .fill(
                    RadialGradient(
                        colors: [Color(red: 1.0, green: 0.94, blue: 0.74), Palette.peach],
                        center: .center,
                        startRadius: 1,
                        endRadius: s * 0.05
                    )
                )
                .frame(width: s * 0.085, height: s * 0.052)
                Rectangle()
                    .fill(Color(red: 0.72, green: 0.56, blue: 0.34))
                    .frame(width: 2.2, height: s * 0.036)
                Capsule()
                    .fill(Color(red: 0.36, green: 0.24, blue: 0.16))
                    .frame(width: s * 0.060, height: s * 0.016)
            }
            .shadow(color: Palette.peach.opacity(0.42), radius: 6)
            .position(x: s * 0.22, y: s * 0.75)
        default:
            EmptyView()
        }
    }
}

private struct SpeechBubblePointer: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

private struct CrescentTailShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.midX, y: rect.minY)
        )
        p.addQuadCurve(
            to: CGPoint(x: rect.midX * 1.1, y: rect.midY),
            control: CGPoint(x: rect.midX * 1.25, y: rect.midY * 0.78)
        )
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.maxY),
            control: CGPoint(x: rect.midX * 1.25, y: rect.midY * 1.22)
        )
        p.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.midY),
            control: CGPoint(x: rect.midX, y: rect.maxY)
        )
        p.closeSubpath()
        return p
    }
}

private struct TriangleShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

// MARK: - 首页陪伴与成长二级详情弹层

struct HomeCompanionDetailSheet: View {
    @EnvironmentObject private var player: CalmPlayer
    @EnvironmentObject private var store: PetStore
    @Environment(\.dismiss) private var dismiss

    let currentScene: BossScene
    let onSelectScene: (BossScene) -> Void
    let onOpenMusic: () -> Void
    let onClaimedGift: (String) -> Void

    private var minutesToday: Int {
        let today = Calendar.current.startOfDay(for: Date())
        let seconds = player.listeningHistory
            .filter { $0.date >= today }
            .reduce(0.0) { $0 + $1.seconds }
        return Int(seconds / 60)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center) {
                    Text("\(store.profile.name)的陪伴记录")
                        .font(.display(20, weight: .semibold))
                        .foregroundStyle(Palette.text)
                    Spacer()
                    Button(action: onOpenMusic) {
                        Label("去选音乐", systemImage: "music.note.list")
                            .font(.bodyFont(12, weight: .semibold))
                            .foregroundStyle(Palette.sage)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                    .adaptiveGlass(in: Capsule())
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Lv.\(store.stage.rawValue + 1) \(store.stage.title)")
                            .font(.bodyFont(13.5, weight: .semibold))
                            .foregroundStyle(Palette.text)
                        Text("· \(store.stage.unlockHeadline)")
                            .font(.bodyFont(12))
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1)
                        Spacer()
                        Text("今日 \(minutesToday) 分钟")
                            .font(.bodyFont(11.5, weight: .semibold))
                            .foregroundStyle(Palette.sage)
                    }

                    GeometryReader { barGeo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Palette.text.opacity(0.10))
                            Capsule().fill(Palette.sage)
                                .frame(width: max(12, barGeo.size.width * store.stageProgress))
                        }
                    }
                    .frame(height: 7)

                    Text(store.stage.unlockDetail)
                        .font(.bodyFont(11.5))
                        .foregroundStyle(Palette.muted)
                        .lineSpacing(3)
                }
                .padding(15)
                .background(Palette.surface.opacity(0.75), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Palette.border, lineWidth: 1))

                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Image(systemName: "gift.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(Palette.peach)
                            .frame(width: 32, height: 32)
                            .background(Palette.peach.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.pendingGiftCount > 0 ? "皮肤礼盒已就绪（×\(store.pendingGiftCount)）" : "下一份皮肤礼盒")
                                .font(.bodyFont(13, weight: .semibold))
                                .foregroundStyle(Palette.text)
                            Text(store.pendingGiftCount > 0 ? "拆开可获得新装扮并立刻试穿" : "再共听 \(store.minutesToNextSkinDrop) 分钟即可掉落")
                                .font(.bodyFont(11))
                                .foregroundStyle(Palette.muted)
                        }
                        Spacer()
                        if store.pendingGiftCount > 0 {
                            Button("拆开") {
                                HapticFeedback.medium()
                                if let newSkin = store.claimSkinDrop() {
                                    onClaimedGift("哇！拆出了新皮肤「\(newSkin.title)」，好看吗？")
                                } else {
                                    onClaimedGift("礼盒拆开啦，获得了满满小鱼干和零食！")
                                }
                                dismiss()
                            }
                            .font(.bodyFont(12, weight: .semibold))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Palette.sage, in: Capsule())
                            .buttonStyle(.plain)
                        }
                    }

                    if let latest = store.memories.first {
                        Divider().overlay(Palette.border)
                        HStack(spacing: 8) {
                            Image(systemName: "ticket.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(Palette.sage)
                            Text(latest.summaryLine)
                                .font(.bodyFont(11.5))
                                .foregroundStyle(Palette.text.opacity(0.82))
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                    }
                }
                .padding(14)
                .background(Palette.surface.opacity(0.75), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Palette.border, lineWidth: 1))

                #if DEBUG
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("阶段房间预览（调试）")
                            .font(.bodyFont(11, weight: .medium))
                            .foregroundStyle(Palette.muted)
                        Spacer()
                        Button("+模拟掉礼盒") {
                            store.simulateGiftDropForDemo()
                            onClaimedGift("叮！听歌陪伴攒满一圈，快拆礼盒吧 🎁")
                        }
                        .font(.bodyFont(11, weight: .semibold))
                        .foregroundStyle(Palette.peach)
                    }

                    HStack(spacing: 6) {
                        ForEach(PetStage.allCases) { st in
                            let active = store.stage == st
                            Button {
                                store.previewStageOverride = st
                                onClaimedGift("切换至「Lv.\(st.rawValue + 1) \(st.title)」：\(st.unlockHeadline)")
                            } label: {
                                Text("Lv.\(st.rawValue + 1) \(st.title)")
                                    .font(.bodyFont(11, weight: active ? .semibold : .regular))
                                    .foregroundStyle(active ? Palette.sage : Palette.text.opacity(0.72))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 7)
                                    .background(
                                        active ? Palette.sage.opacity(0.16) : Palette.surfaceLight,
                                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.top, 2)
                #endif
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 22)
        }
        .background(Palette.background.ignoresSafeArea())
    }
}

// MARK: - 小猫衣橱半屏弹窗

struct CatWardrobeSheet: View {
    @EnvironmentObject private var store: PetStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    ZStack {
                        RadialGradient(
                            colors: [
                                Palette.peach.opacity(0.18),
                                Palette.surfaceLight.opacity(0.45),
                                .clear
                            ],
                            center: .center,
                            startRadius: 12,
                            endRadius: 132
                        )
                        .allowsHitTesting(false)

                        VStack(spacing: 8) {
                            ZStack {
                                Ellipse()
                                    .fill(Color(red: 0.24, green: 0.14, blue: 0.06).opacity(0.20))
                                    .frame(width: 96, height: 18)
                                    .blur(radius: 5)
                                    .offset(y: 58)

                                MikanWholeCatSprite(
                                    poseName: "KittenHero",
                                    equipped: store.equippedSkins,
                                    spriteSize: 148,
                                    isPlaying: true,
                                    compactThumbnail: false
                                )
                            }
                            .compositingGroup()

                            Text("共听留下的记忆纪念物")
                                .font(.bodyFont(12.5, weight: .medium))
                                .foregroundStyle(Palette.text.opacity(0.88))
                            Text("整只穿搭与声景同色织入 · 无等级与金币门槛")
                                .font(.bodyFont(11))
                                .foregroundStyle(Palette.muted)
                        }
                        .padding(.vertical, 16)
                        .frame(maxWidth: .infinity)
                    }
                    .paperCard(cornerRadius: 24, shadowRadius: 10)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(CatSkin.commemorativeCatalog) { skin in
                            skinCard(skin)
                        }
                    }
                }
                .padding(18)
            }
            .background(Palette.background)
            .navigationTitle("小猫纪念衣橱")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .font(.bodyFont(14, weight: .medium))
                        .foregroundStyle(Palette.sage)
                }
            }
        }
    }

    private func skinCard(_ skin: CatSkin) -> some View {
        let equipped = store.isEquipped(skin)

        return Button {
            HapticFeedback.light()
            store.toggleCommemorativeSkin(skin)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    MikanWholeCatSprite(
                        poseName: "KittenHero",
                        equipped: [skin.slot: skin],
                        spriteSize: 58,
                        isPlaying: false,
                        compactThumbnail: true
                    )
                    .frame(width: 58, height: 58)
                    .background(Palette.surfaceLight, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    Spacer()
                    Text(skin.slot == .companion ? "爪边摆件" : "整套穿搭")
                        .font(.bodyFont(10, weight: .medium))
                        .foregroundStyle(Palette.muted)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Palette.surfaceLight, in: Capsule())
                }

                Text(skin.title)
                    .font(.bodyFont(13.5, weight: .semibold))
                    .foregroundStyle(Palette.text)

                Text(skin.storySubtitle)
                    .font(.bodyFont(10.5))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(2)

                HStack {
                    if equipped {
                        Label("穿戴中", systemImage: "checkmark.circle.fill")
                            .font(.bodyFont(11, weight: .semibold))
                            .foregroundStyle(Palette.sage)
                    } else {
                        Text("轻点换上")
                            .font(.bodyFont(11, weight: .medium))
                            .foregroundStyle(Palette.text.opacity(0.75))
                    }
                    Spacer()
                }
                .padding(.top, 2)
            }
            .padding(13)
            .background(
                Palette.surface,
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(equipped ? Palette.sage.opacity(0.08) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(equipped ? Palette.sage : Palette.border, lineWidth: equipped ? 1.5 : 0.9)
            )
            .shadow(color: equipped ? Palette.sage.opacity(0.14) : Palette.cardShadow, radius: equipped ? 8 : 5, y: 2)
        }
        .buttonStyle(.plain)
    }
}
