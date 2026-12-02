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
        cache.totalCostLimit = 36 * 1024 * 1024
        cache.countLimit = 64
        return cache
    }()

    static func clear() {
        cache.removeAllObjects()
    }

    static func cachedImage(_ name: String, maxPixelSize: CGFloat, subdirectory: String?) -> UIImage? {
        cache.object(forKey: "\(subdirectory ?? "")/\(name)@\(Int(maxPixelSize))" as NSString)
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

// Serialize thumbnail decoding so a fast scroll cannot start a decoder for every row at once.
actor ArtworkDecoder {
    static let shared = ArtworkDecoder()

    func load(_ name: String, pixels: CGFloat, folder: String?) -> UIImage? {
        guard !Task.isCancelled else { return nil }
        return ArtworkImageCache.image(name, maxPixelSize: pixels, subdirectory: folder)
    }
}

struct DeferredArtwork<Fallback: View>: View {
    let name: String
    let pixels: CGFloat
    var folder: String? = nil
    @ViewBuilder let fallback: () -> Fallback

    @State private var result: (key: String, image: UIImage?)?

    private var loadingPlaceholderColor: Color {
        switch name {
        case "scene_rain": return Color(red: 0.16, green: 0.11, blue: 0.16)
        case "scene_space": return Color(red: 0.08, green: 0.10, blue: 0.18)
        case "scene_tram": return Color(red: 0.13, green: 0.13, blue: 0.20)
        case "scene_snow": return Color(red: 0.18, green: 0.20, blue: 0.26)
        case "scene_forest": return Color(red: 0.80, green: 0.83, blue: 0.76)
        case "scene_sea": return Color(red: 0.88, green: 0.83, blue: 0.84)
        default: return Palette.surfaceLight
        }
    }

    var body: some View {
        let key = "\(folder ?? "")/\(name)@\(Int(pixels))"
        Group {
            if let image = (result?.key == key ? result?.image : nil)
                ?? ArtworkImageCache.cachedImage(name, maxPixelSize: pixels, subdirectory: folder) {
                Image(uiImage: image).resizable().interpolation(.high).scaledToFill()
            } else if result?.key == key {
                fallback()
            } else if pixels > 320, let thumbnail = ArtworkImageCache.cachedImage(name, maxPixelSize: 320, subdirectory: folder) {
                Image(uiImage: thumbnail).resizable().scaledToFill()
            } else {
                loadingPlaceholderColor
            }
        }
        .task(id: key) {
            let image = await ArtworkDecoder.shared.load(name, pixels: pixels, folder: folder)
            guard !Task.isCancelled else { return }
            result = (key, image)
        }
        .onDisappear { result = nil }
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

    init(theme: AppTheme, colorScheme: ColorScheme, weather: WeatherSnapshot?, isLampOn: Bool, date: Date = Date()) {
        let hour = Calendar.current.component(.hour, from: date)
        if theme.usesNightLighting(colorScheme: colorScheme, localTimeIsNight: Self.isNightTime(at: date)) {
            phase = .night
        } else if theme == .system && (17..<21).contains(hour) {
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

    static func isNightTime(at date: Date) -> Bool {
        let hour = Calendar.current.component(.hour, from: date)
        return hour >= 21 || hour < 6
    }

    var isNight: Bool { phase == .night }
    var restsWithLampOff: Bool { isNight && !isLampOn }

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

    /// 地面投影水平方向：白天受左窗天光影响向右投（+），夜间开右上角隔板台灯向左下投（-），关灯居中（0）
    var castShadowHorizontalSign: CGFloat {
        switch phase {
        case .morning, .afternoon:
            return (isRainy || isFoggy) ? 0.35 : 0.90
        case .evening:
            return isLampOn ? -0.30 : 0.40
        case .night:
            return isLampOn ? -0.95 : 0.0
        }
    }

    /// 压制房间底图左半侧烤死的白昼晴天光斑，避免夜晚或雨雪天地板仍带强烈日照亮斑
    var bakedDaylightSuppression: Double {
        switch phase {
        case .night:
            return 1.0
        case .evening:
            return 0.62
        case .morning, .afternoon:
            if isRainy { return 0.72 }
            if isSnowy { return 0.58 }
            if isFoggy { return 0.50 }
            return 0.0
        }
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

    private static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: "quietflow.haptics") as? Bool ?? true
    }

    static func light() {
        guard isEnabled else { return }
        lightGen.impactOccurred()
    }

    static func medium() {
        guard isEnabled else { return }
        mediumGen.impactOccurred()
    }

    static func soft(intensity: CGFloat = 1.0) {
        guard isEnabled else { return }
        softGen.impactOccurred(intensity: intensity)
    }

    static func playCatHeartbeat() async {
        guard isEnabled else { return }
        let clock = ContinuousClock()
        var nextBeat = clock.now
        do {
            while !Task.isCancelled {
                guard isEnabled else { return }
                soft(intensity: 0.68)
                try await clock.sleep(until: nextBeat + .milliseconds(170))
                guard isEnabled else { return }
                soft(intensity: 0.34)
                nextBeat += .seconds(1)
                try await clock.sleep(until: nextBeat)
            }
        } catch { return }
    }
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

    static func companionBubble(scene: BossScene) -> String {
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
    var animatesPoses = false
    var bodyScale: CGSize = CGSize(width: 1, height: 1)
    var radioSwing: RoomSwing? = nil
    var showsCatBody: Bool = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isUprightPose: Bool {
        ["KittenHero", "KittenHeroBlink", "KittenHeroEar", "KittenHeroSmug"].contains(poseName)
    }

    private var isBlinkPose: Bool { poseName == "KittenHeroBlink" }
    private var transitionPose: String {
        (animatesPoses && isBlinkPose) ? "KittenHero" : poseName
    }

    private var activeWholeCatTexture: String? {
        // Use the baked whole-cat artwork whenever Mikan is in the upright neutral/blink pose
        // and wearing a single head or neck piece, keeping room, player, wardrobe and export identical.
        let uprightNeutral = poseName == "KittenHero" || poseName == "KittenHeroBlink"
        guard uprightNeutral else { return nil }
        let hasBothHeadAndNeck = equipped[.head] != nil && equipped[.neck] != nil
        guard !hasBothHeadAndNeck else { return nil }
        if let head = equipped[.head], let whole = head.wholeCatTextureName {
            return whole
        }
        if let neck = equipped[.neck], let whole = neck.wholeCatTextureName {
            return whole
        }
        return nil
    }

    private var expressionOffset: CGSize {
        let pixels: CGSize
        switch poseName {
        case "KittenHeroEar": pixels = CGSize(width: -65, height: 39)
        case "KittenHeroSmug": pixels = CGSize(width: -32, height: animatesPoses ? 47 : 35)
        default: pixels = .zero
        }
        let scale = spriteSize / 1024
        return CGSize(width: pixels.width * scale, height: pixels.height * scale)
    }

    private var headPlacement: (angle: Double, x: CGFloat, y: CGFloat, heightScale: CGFloat) {
        switch poseName {
        case "KittenHeroEar": return (-5.3, -6, 4, 1)
        case "KittenHeroSmug": return (2.6, 0, animatesPoses ? -20 : -32, 0.87)
        default: return (0, 0, 0, 1)
        }
    }

    // Opaque contact edge of the cat artwork, excluding the provenance mark and transparent padding.
    var groundContactFraction: CGFloat {
        poseName == "KittenSleep" ? 0.839 : 0.983
    }

    var body: some View {
        ZStack {
            if showsCatBody {
                seatedArtwork
                    .scaleEffect(bodyScale, anchor: .bottom)
            }

            if let companion = equipped[.companion] {
                ZStack {
                    if companion == .retroRadio {
                        let sleeping = poseName == "KittenSleep"
                        let showsRadio = isUprightPose || sleeping
                        let radioX: CGFloat = (sleeping && sleepRadioOnLeft) ? spriteSize * 0.14 : spriteSize * 0.808
                        let radioY: CGFloat = sleeping
                            ? (sleepRadioOnLeft ? spriteSize * 0.748 : spriteSize * 0.726)
                            : spriteSize * 0.836

                        ZStack(alignment: .bottom) {
                            Ellipse()
                                .fill(Color(red: 0.08, green: 0.04, blue: 0.02).opacity(0.42))
                                .frame(width: spriteSize * 0.24, height: spriteSize * 0.036)
                                .blur(radius: 2)
                                .offset(y: spriteSize * 0.012)
                                .opacity(sleeping && sleepRadioOnLeft ? 1 : 0)

                            bundleArtwork("skin_radioOnly", maxPixelSize: compactThumbnail ? 120 : 220)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFit()
                                .frame(width: spriteSize * 0.258, height: spriteSize * 0.190)
                                .saturation(0.94)
                                .roomSwing(radioSwing, anchor: .bottom, durationScale: 0.42)
                                .shadow(color: Color(red: 0.14, green: 0.08, blue: 0.04).opacity(0.28), radius: 2.5, y: 1.5)
                        }
                        .position(x: radioX, y: radioY)
                        .opacity(showsRadio ? 1 : 0)

                        Image(systemName: "music.note")
                            .font(.system(size: max(10, spriteSize * 0.055), weight: .bold))
                            .foregroundStyle(Palette.sage)
                            .position(x: spriteSize * 0.84, y: spriteSize * 0.72)
                            .opacity(isUprightPose && isPlaying && !compactThumbnail ? 1 : 0)
                    } else {
                        CatSkinOverlayView(
                            equipped: [.companion: companion],
                            spriteSize: spriteSize,
                            isPlaying: isPlaying,
                            compactThumbnail: compactThumbnail,
                            radioSwing: radioSwing
                        )
                        .opacity(isUprightPose ? 1 : 0)
                    }
                }
                .frame(width: spriteSize, height: spriteSize)
                .transaction { $0.animation = nil }
            }
        }
        .frame(width: spriteSize, height: spriteSize)
    }

    private var seatedArtwork: some View {
        let wholeTexture = activeWholeCatTexture
        let maxPixels: CGFloat = compactThumbnail ? 220 : min(600, max(360, ceil(spriteSize * 3)))
        let head = headPlacement
        let scale = spriteSize / 1024
        let faceAnchor = UnitPoint(x: 0.503, y: 0.299)

        return ZStack {
            catArtwork(wholeTexture: wholeTexture, maxPixels: maxPixels)

            if isUprightPose {
                if let neck = equipped[.neck], wholeTexture == nil || !neck.usesBundleTexture {
                    CatSkinOverlayView(
                        equipped: [.neck: neck],
                        spriteSize: spriteSize,
                        isPlaying: isPlaying,
                        compactThumbnail: compactThumbnail
                    )
                }
                if let skin = equipped[.head], wholeTexture == nil || !skin.usesBundleTexture {
                    CatSkinOverlayView(
                        equipped: [.head: skin],
                        spriteSize: spriteSize,
                        isPlaying: isPlaying,
                        compactThumbnail: compactThumbnail
                    )
                    .scaleEffect(x: 1, y: head.heightScale, anchor: faceAnchor)
                    .rotationEffect(.degrees(head.angle), anchor: faceAnchor)
                    .offset(x: head.x * scale, y: head.y * scale)
                }
            }

            if isUprightPose, equipped[.head] == .sageHeadphones, isPlaying, !compactThumbnail {
                ZStack {
                    Image(systemName: "wave.3.left")
                        .font(.system(size: spriteSize * 0.048, weight: .semibold))
                        .foregroundStyle(Palette.sage.opacity(0.88))
                        .position(x: spriteSize * 0.20, y: spriteSize * 0.30)
                    Image(systemName: "wave.3.right")
                        .font(.system(size: spriteSize * 0.048, weight: .semibold))
                        .foregroundStyle(Palette.sage.opacity(0.88))
                        .position(x: spriteSize * 0.80, y: spriteSize * 0.24)
                }
                .frame(width: spriteSize, height: spriteSize)
                .scaleEffect(x: 1, y: wholeTexture == nil ? head.heightScale : 1, anchor: faceAnchor)
                .rotationEffect(.degrees(wholeTexture == nil ? head.angle : 0), anchor: faceAnchor)
                .offset(
                    x: wholeTexture == nil ? head.x * scale : 0,
                    y: wholeTexture == nil ? head.y * scale : 0
                )
                .allowsHitTesting(false)
            }
        }
        .transaction { $0.animation = nil }
    }

    @ViewBuilder
    private func catArtwork(wholeTexture: String?, maxPixels: CGFloat) -> some View {
        if let wholeTexture {
            poseImage(wholeTexture, maxPixels: maxPixels)
                .overlay {
                    blinkEyesOverlay(maxPixels: maxPixels)
                        .opacity(isBlinkPose ? 1 : 0)
                        .animation(animatesPoses && !reduceMotion ? .easeInOut(duration: 0.07) : nil, value: isBlinkPose)
                }
        } else if !animatesPoses || !isUprightPose {
            harmonizedFullPoseImage(poseName, maxPixels: maxPixels)
                .offset(expressionOffset)
        } else if transitionPose == "KittenHero" {
            poseImage("KittenHero", maxPixels: maxPixels)
                .overlay {
                    blinkEyesOverlay(maxPixels: maxPixels)
                        .opacity(isBlinkPose ? 1 : 0)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.07), value: isBlinkPose)
                }
        } else {
            // Use the neutral body's pixels below the neck. The complementary masks also preserve
            // the expression's own silhouette at the cheeks and ears.
            let tilt = poseName == "KittenHeroEar"
            let fur = tilt ? Color(red: 0.998, green: 0.996, blue: 0.992)
                : Color(red: 0.995, green: 0.980, blue: 0.956)
            ZStack {
                poseImage("KittenHero", maxPixels: maxPixels)
                    .mask { neckMask(head: false) }
                poseImage(poseName, maxPixels: maxPixels)
                    .offset(expressionOffset)
                    .colorMultiply(fur)
                    .mask { neckMask(head: true) }
                    .blendMode(.plusLighter)
            }
            .compositingGroup()
        }
    }

    @ViewBuilder
    private func blinkEyesOverlay(maxPixels: CGFloat) -> some View {
        poseImage("KittenHeroBlink", maxPixels: maxPixels)
            .mask {
                ZStack {
                    blinkEyeMask(x: 445, y: 328, rx: 58, ry: 52)
                    blinkEyeMask(x: 588, y: 294, rx: 54, ry: 50)
                }
            }
            .transition(.opacity)
    }

    @ViewBuilder
    private func harmonizedFullPoseImage(_ name: String, maxPixels: CGFloat) -> some View {
        switch name {
        case "KittenSleep":
            poseImage(name, maxPixels: maxPixels)
                .saturation(0.94)
                .brightness(0.013)
        case "KittenEat":
            poseImage(name, maxPixels: maxPixels)
                .colorMultiply(Color(red: 1.0, green: 0.993, blue: 0.970))
                .brightness(0.006)
        default:
            poseImage(name, maxPixels: maxPixels)
        }
    }

    private func poseImage(_ name: String, maxPixels: CGFloat) -> some View {
        bundleArtwork(name, maxPixelSize: maxPixels)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: spriteSize, height: spriteSize)
    }

    private func neckMask(head: Bool) -> LinearGradient {
        LinearGradient(stops: [
            .init(color: head ? .white : .clear, location: 0.43),
            .init(color: head ? .clear : .white, location: 0.55)
        ], startPoint: .top, endPoint: .bottom)
    }

    private func blinkEyeMask(x: CGFloat, y: CGFloat, rx: CGFloat, ry: CGFloat) -> some View {
        let scale = spriteSize / 1024
        let diameter = rx * 2 * scale
        return RadialGradient(
            colors: [.white, .clear],
            center: .center,
            startRadius: diameter * 0.36,
            endRadius: diameter * 0.50
        )
        .frame(width: diameter, height: diameter)
        .scaleEffect(x: 1, y: ry / max(1, rx))
        .position(x: x * scale, y: y * scale)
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
    let onPlayToy: (RoomFloorToy) -> Void
    let onToggleRecord: () -> Void
    let curtainClosed: Bool
    let onToggleCurtain: () -> Void
    let onCatchMeteor: () -> Void

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                bundleArtwork("art-room-clean", maxPixelSize: 960)
                    .resizable()
                    .scaledToFill()
                    .frame(width: w, height: h)
                    .clipped()
                    .colorMultiply(Color(white: lighting.roomBrightness))
                    .saturation(lighting.catSaturation)
                    .accessibilityHidden(true)

                roomTimeAndWeatherTint


                // 居中的木制窗框（始终解锁开启，窗格线严格裁切在玻璃内框）
                let isCompact = h < 500
                let winWidth = min(138, w * (isCompact ? 0.34 : 0.35))
                let winHeight = min(winWidth * 0.754, h * 0.34)
                let winY = isCompact ? h * 0.33 : h * 0.295
                Group {
                    if let onTapWindow {
                        Button {
                            HapticFeedback.light()
                            onTapWindow()
                        } label: {
                            RoomLiveWindowFrame(scene: scene, isActive: isActive, weatherOverride: weatherSnapshot)
                        }
                        .buttonStyle(.pressFeedback)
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
                .position(x: w * 0.50, y: winY)

                RoomWindowDetails(
                    scene: scene, lighting: lighting, weather: weatherSnapshot,
                    isActive: isActive, curtainClosed: curtainClosed,
                    onToggleCurtain: onToggleCurtain, onCatchMeteor: onCatchMeteor
                )
                .colorMultiply(lighting.catMultiply)
                .frame(width: winWidth, height: winHeight)
                .position(x: w * 0.50, y: winY)

                // 柔和窗光外溢与 R2 均匀浮尘粒子（15fps 轻量化渲染）
                TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: !isActive)) { timeline in
                    Canvas { ctx, size in
                        let t = timeline.date.timeIntervalSinceReferenceDate
                        drawSoftWindowGlowAndDust(in: &ctx, size: size, time: t)
                    }
                }
                .allowsHitTesting(false)

                .opacity(lighting.roomBrightness * (curtainClosed ? 0.64 : 1))
                .colorMultiply(lighting.catMultiply)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.52), value: curtainClosed)

                // 玩具沿用底图的居中填充坐标，换屏幕比例也会随地板一起裁切。
                let artworkScale = max(w / 900, h / 1284)
                ForEach(RoomFloorToy.allCases, id: \.self) { toy in
                    RoomFloorToyView(
                        toy: toy,
                        center: CGPoint(
                            x: w / 2 + (toy.artworkCenter.x - 450) * artworkScale,
                            y: h / 2 + (toy.artworkCenter.y - 642) * artworkScale
                        ),
                        scale: artworkScale,
                        roomWidth: w,
                        lighting: lighting,
                        onPlay: { onPlayToy(toy) }
                    )
                }

                // 右侧墙面橡木隔板 + 双牛腿支架 + 台灯 + 唱片机 + 隔板正下方挂绳明信片（紧贴隔板下沿）
                VinylMusicCornerFixture(
                    scene: scene,
                    isPlaying: isPlaying,
                    isActive: isActive,
                    isLampOn: isLampOn,
                    isWindy: false,
                    onToggleLamp: onToggleLamp,
                    onToggleRecord: onToggleRecord,
                    onTapPostcard: {
                        HapticFeedback.light()
                        onTapPostcard()
                    }
                )
                .colorMultiply(lighting.catMultiply)
                .scaleEffect(isCompact ? 0.76 : 1.0)
                .position(x: w * 0.832, y: isCompact ? h * 0.35 : h * 0.244)

                if stage.rawValue >= PetStage.adult.rawValue {
                    starryStringLights(width: w, isCompact: isCompact)
                        .allowsHitTesting(false)
                }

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
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: lighting)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.65), value: scene)
        .ignoresSafeArea()
    }

    private func starryStringLights(width w: CGFloat, isCompact: Bool) -> some View {
        let lit = lighting.isNight || lighting.phase == .evening
        let yBase: CGFloat = isCompact ? 54 : 84
        return TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: !isActive || reduceMotion || !lit)) { tick in
            let t = tick.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                let cord = Path { p in
                    p.move(to: CGPoint(x: size.width * 0.04, y: yBase))
                    p.addQuadCurve(
                        to: CGPoint(x: size.width * 0.50, y: yBase + 10),
                        control: CGPoint(x: size.width * 0.27, y: yBase + 22)
                    )
                    p.addQuadCurve(
                        to: CGPoint(x: size.width * 0.96, y: yBase - 2),
                        control: CGPoint(x: size.width * 0.73, y: yBase + 18)
                    )
                }
                ctx.stroke(
                    cord,
                    with: .color(Color(red: 0.34, green: 0.25, blue: 0.19).opacity(lit ? 0.55 : 0.30)),
                    lineWidth: 1
                )

                let bulbOffsets: [(CGFloat, CGFloat)] = [
                    (0.11, 7), (0.20, 12), (0.29, 14), (0.39, 12),
                    (0.50, 10), (0.61, 10), (0.71, 10), (0.81, 8), (0.90, 3)
                ]
                for (index, item) in bulbOffsets.enumerated() {
                    let bx = size.width * item.0
                    let by = yBase + item.1 + 3
                    let pulse = lit ? (0.74 + 0.26 * sin(t * 1.4 + Double(index) * 0.9)) : 0.42
                    if lit {
                        let glowRect = CGRect(x: bx - 10, y: by - 10, width: 20, height: 20)
                        ctx.fill(
                            Path(ellipseIn: glowRect),
                            with: .radialGradient(
                                Gradient(colors: [
                                    Color(red: 1.0, green: 0.85, blue: 0.52).opacity(0.45 * pulse),
                                    .clear
                                ]),
                                center: CGPoint(x: bx, y: by),
                                startRadius: 1,
                                endRadius: 10
                            )
                        )
                    }
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: bx - 2.3, y: by - 2.3, width: 4.6, height: 4.6)),
                        with: .color(Color(red: 1.0, green: 0.92, blue: 0.68).opacity(pulse))
                    )
                }
            }
        }
        .frame(width: w)
    }

    private var roomTimeAndWeatherTint: some View {
        let suppress = lighting.bakedDaylightSuppression
        return ZStack {
            // 柔和压低底图左窗沿与左地板烤死的白昼斜向日照光斑，使夜晚/阴雨地板光感与天空一致
            LinearGradient(
                stops: [
                    .init(color: Color(red: 0.08, green: 0.06, blue: 0.05).opacity(0.30), location: 0.0),
                    .init(color: Color(red: 0.08, green: 0.06, blue: 0.05).opacity(0.14), location: 0.16),
                    .init(color: .clear, location: 0.34)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .opacity(suppress)

            RadialGradient(
                colors: [
                    Color(red: 0.10, green: 0.07, blue: 0.05).opacity(0.24),
                    Color(red: 0.10, green: 0.07, blue: 0.05).opacity(0.10),
                    .clear
                ],
                center: UnitPoint(x: 0.35, y: 0.69),
                startRadius: 12,
                endRadius: 210
            )
            .opacity(suppress)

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

            // 右上角隔板台灯向墙面与左下地板橘子方向自然漫射的暖光场
            RadialGradient(
                stops: [
                    .init(color: Color(red: 1.0, green: 0.78, blue: 0.46).opacity(0.26), location: 0.0),
                    .init(color: Color(red: 1.0, green: 0.72, blue: 0.40).opacity(0.11), location: 0.46),
                    .init(color: .clear, location: 1.0)
                ],
                center: UnitPoint(x: 0.82, y: 0.24),
                startRadius: 14,
                endRadius: 430
            )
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

enum RoomFloorToy: CaseIterable {
    case yarnBall, mouse

    // PNG 透明留白也计入尺寸和锚点。坐标对应 900 × 1284 的房间原画。
    var artworkCenter: CGPoint {
        switch self {
        case .yarnBall: CGPoint(x: 378, y: 959)
        case .mouse: CGPoint(x: 568, y: 946)
        }
    }

    var artworkSize: CGSize {
        switch self {
        case .yarnBall: CGSize(width: 64, height: 64)
        case .mouse: CGSize(width: 128, height: 72)
        }
    }

    var artworkName: String {
        switch self {
        case .yarnBall: "prop_yarnBall"
        case .mouse: "prop_toyMouse"
        }
    }

    var label: String {
        switch self {
        case .yarnBall: "毛线球"
        case .mouse: "玩具老鼠"
        }
    }

    var catBubble: String {
        switch self {
        case .yarnBall: "毛线球滚回来啦，再拨一下？"
        case .mouse: "嗒、嗒。我听见小老鼠跑过去啦。"
        }
    }
}

private struct RoomFloorToyView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("quietflow.haptics") private var hapticsEnabled = true
    let toy: RoomFloorToy
    let center: CGPoint
    let scale: CGFloat
    let roomWidth: CGFloat
    let lighting: RoomAmbientLighting
    let onPlay: () -> Void

    @State private var horizontalOffset: CGFloat = 0
    @State private var lift: CGFloat = 0
    @State private var angle = Angle.zero
    @State private var mouseFacing = 0.0
    @State private var motion: Task<Void, Never>?
    @GestureState private var isTrackingDrag = false

    private var drag: some Gesture<DragGesture.Value> {
        DragGesture(minimumDistance: 7, coordinateSpace: .global)
            .updating($isTrackingDrag) { _, dragging, _ in dragging = true }
            .onChanged { value in
                guard toy == .yarnBall, motion == nil, !reduceMotion,
                      abs(value.translation.width) > abs(value.translation.height) else { return }
                let travel = max(-34 * scale, min(34 * scale, value.translation.width))
                setBallPosition(clampedTravel(travel))
            }
    }

    var body: some View {
        let width = toy.artworkSize.width * scale
        let height = toy.artworkSize.height * scale
        let facing = CGFloat(cos(mouseFacing * .pi / 180))

        bundleArtwork(toy.artworkName, maxPixelSize: toy.artworkSize.width)
            .resizable()
            .frame(width: width, height: height)
            .colorMultiply(lighting.catMultiply)
            .saturation(lighting.catSaturation)
            .rotation3DEffect(.degrees(mouseFacing), axis: (0, 1, 0), perspective: 0)
            .rotationEffect(angle, anchor: toy == .mouse ? .bottomTrailing : .center)
            .offset(y: -lift)
            .background {
                let shadowColor = Color(red: 0.28, green: 0.15, blue: 0.06)
                let lightSign = lighting.castShadowHorizontalSign
                // 老鼠身体重心略偏后臀，转身时仅微移贴地核，不反转房间主光源投射方向
                let bodyAnchorX: CGFloat = toy == .mouse ? (-3.5 * facing) : 0
                let castOffsetX = (lightSign * (toy == .yarnBall ? 9.0 : 8.0) + bodyAnchorX) * scale
                let contactOffsetX = (lightSign * 2.0 + bodyAnchorX * 1.4) * scale
                ZStack {
                    Ellipse()
                        .fill(shadowColor.opacity(0.36))
                        .frame(width: width * 0.77, height: 22 * scale)
                        .rotationEffect(.degrees(Double(lightSign) * (toy == .yarnBall ? 14 : 7)))
                        .blur(radius: 6 * scale + lift * 0.45)
                        .offset(x: castOffsetX, y: 23 * scale)

                    Ellipse()
                        .fill(shadowColor.opacity(0.45))
                        .frame(width: width * (toy == .yarnBall ? 0.38 : 0.56), height: 7 * scale)
                        .blur(radius: 2 * scale)
                        .offset(x: contactOffsetX, y: 21 * scale)
                        .opacity(1 - Double(min(0.65, lift / max(1, 6 * scale))))
                }
                .opacity(lighting.isNight && !lighting.isLampOn ? 0.68 : 1)
                .allowsHitTesting(false)
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
            .gesture(drag.exclusively(before: TapGesture()).onEnded { gesture in
                switch gesture {
                case .first(let drag):
                    guard toy == .yarnBall,
                          abs(drag.translation.width) > abs(drag.translation.height) else {
                        if motion == nil { resetPosition() }
                        return
                    }
                    play(toward: drag.predictedEndTranslation.width)
                case .second:
                    play(toward: -62 * scale)
                }
            })
            .accessibilityLabel(toy.label)
            .accessibilityHint(toy == .yarnBall ? "轻扫也可以滚动" : "轻点拨动")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { play(toward: -62 * scale) }
            .position(x: center.x + horizontalOffset, y: center.y)
            .onChange(of: isTrackingDrag) { _, tracking in
                if !tracking && motion == nil && horizontalOffset != 0 {
                    withAnimation(.easeOut(duration: 0.23)) { resetPosition() }
                }
            }
            .onDisappear {
                motion?.cancel()
                motion = nil
                resetPosition()
            }
            .onChange(of: reduceMotion) { _, reduced in
                if reduced {
                    motion?.cancel()
                    motion = nil
                    resetPosition()
                }
            }
    }

    private func play(toward swipe: CGFloat) {
        guard motion == nil else { return }
        onPlay()
        if hapticsEnabled { HapticFeedback.soft(intensity: 0.55) }
        guard !reduceMotion else { return }

        let distance = toy == .mouse
            ? -53 * scale
            : min(max(abs(swipe), 42 * scale), 72 * scale) * (swipe < 0 ? -1 : 1)
        let destination = clampedTravel(distance)
        let hasTrackedDrag = horizontalOffset != 0

        motion = Task { @MainActor in
            do {
                switch toy {
                case .yarnBall:
                    let rollDuration = hasTrackedDrag ? 0.26 : 0.36
                    withAnimation(.easeOut(duration: rollDuration)) {
                        setBallPosition(destination)
                    }
                    try await Task.sleep(for: .seconds(rollDuration + 0.035))
                    if hapticsEnabled { HapticFeedback.soft(intensity: 0.42) }
                    withAnimation(.spring(response: 0.56, dampingFraction: 0.76)) {
                        resetPosition()
                    }
                    try await Task.sleep(for: .milliseconds(630))
                case .mouse:
                    try await hopMouse(to: destination * 0.53, height: 4, tilt: 4.5, feedback: true)
                    try await hopMouse(to: destination, height: 3, tilt: 2.5, feedback: true)
                    try await Task.sleep(for: .seconds(2.55))
                    try await turnMouse(to: 180)
                    try await hopMouse(to: destination * 0.46, height: 2.8, tilt: -3, feedback: false)
                    try await hopMouse(to: 0, height: 1.9, tilt: -2, feedback: false)
                    try await turnMouse(to: 0)
                }
                motion = nil
            } catch is CancellationError {
                // 离开房间或开启减弱动态效果时，由视图重置位置。
            } catch {
                motion = nil
                resetPosition()
            }
        }
    }

    private func hopMouse(to destination: CGFloat, height: CGFloat, tilt: Double, feedback: Bool) async throws {
        withAnimation(.easeOut(duration: 0.13)) {
            horizontalOffset = destination
            lift = height * scale
            angle = .degrees(tilt)
        }
        try await Task.sleep(for: .milliseconds(119))
        withAnimation(.easeIn(duration: 0.10)) {
            lift = 0
            angle = .zero
        }
        try await Task.sleep(for: .milliseconds(98))
        if feedback && hapticsEnabled { HapticFeedback.soft(intensity: 0.30) }
        try await Task.sleep(for: .milliseconds(36))
    }

    private func turnMouse(to degrees: Double) async throws {
        withAnimation(.easeInOut(duration: 0.17)) { mouseFacing = degrees }
        try await Task.sleep(for: .milliseconds(175))
    }

    private func clampedTravel(_ distance: CGFloat) -> CGFloat {
        let sideClearance = max(22, toy.artworkSize.width * scale / 2)
        let leftLimit = min(0, sideClearance - center.x)
        let rightLimit = max(0, roomWidth - sideClearance - center.x)
        return min(rightLimit, max(leftLimit, distance))
    }

    private func setBallPosition(_ distance: CGFloat) {
        horizontalOffset = distance
        angle = .radians(Double(distance / max(1, 23 * scale)))
    }

    private func resetPosition() {
        horizontalOffset = 0
        lift = 0
        angle = .zero
        mouseFacing = 0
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
                    maxPixelSize: 320,
                    defersArtwork: false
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("quietflow.haptics") private var hapticsEnabled = true
    let scene: BossScene
    let isPlaying: Bool
    let isActive: Bool
    let isLampOn: Bool
    let isWindy: Bool
    let onToggleLamp: (() -> Void)?
    let onToggleRecord: () -> Void
    let onTapPostcard: () -> Void

    @State private var lampPulse = false
    @GestureState private var cordPull: CGFloat = 0
    @State private var discStartedAt: Date?
    @State private var parkedDiscAngle = 0.0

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
            HStack(alignment: .bottom, spacing: 0) {
                Button(action: toggleLamp) {
                    lamp
                        .frame(minWidth: 44, minHeight: 44, alignment: .bottom)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressFeedback)
                .disabled(onToggleLamp == nil)
                .accessibilityLabel(isLampOn ? "关闭台灯" : "打开台灯")

                Button {
                    if hapticsEnabled { HapticFeedback.light() }
                    onToggleRecord()
                } label: {
                    recordPlayer
                        .frame(minWidth: 44, minHeight: 44, alignment: .bottom)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressFeedback)
                .accessibilityLabel(isPlaying ? "抬起唱针，暂停播放" : "落下唱针，开始播放")
            }
            .padding(.bottom, -1)

            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                .fill(shelfWood)
                .frame(width: 88, height: 6.5)
                .overlay(alignment: .top) {
                    Capsule().fill(.white.opacity(0.24)).frame(width: 84, height: 1)
                }
                .shadow(color: .black.opacity(0.28), radius: 3, y: 2.5)
                .allowsHitTesting(false)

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

                HangingScenePostcardView(
                    scene: scene, isWindy: isActive && isWindy, action: onTapPostcard
                )
                .frame(minWidth: 44, minHeight: 44, alignment: .top)
                .offset(x: 8)
                if onToggleLamp != nil {
                    pullCord
                        .offset(x: -40)
                }
            }
            .padding(.top, -0.5)
        }
        .onChange(of: isActive && isLampOn && !reduceMotion, initial: true) { _, animated in
            withAnimation(animated ? .easeInOut(duration: 2.4).repeatForever(autoreverses: true) : nil) {
                lampPulse = animated
            }
        }
        .onChange(of: isActive && isPlaying, initial: true) { _, spinning in
            if spinning {
                discStartedAt = .now
            } else if discStartedAt != nil {
                parkedDiscAngle = discAngle(at: .now).truncatingRemainder(dividingBy: 360)
                discStartedAt = nil
            }
        }
    }

    private var lamp: some View {
        VStack(spacing: 0) {
            PaperLampShade()
                .fill(isLampOn ? Color(red: 0.988, green: 0.898, blue: 0.745) : Color(red: 0.651, green: 0.588, blue: 0.533))
                .frame(width: 22, height: 14)
                .overlay {
                    PaperLampShade()
                        .stroke(Color(red: 0.651, green: 0.510, blue: 0.357), lineWidth: 0.9)
                }
            Rectangle()
                .fill(Color(red: 0.478, green: 0.365, blue: 0.255))
                .frame(width: 2.2, height: 7)
            Capsule()
                .fill(Color(red: 0.478, green: 0.365, blue: 0.255))
                .frame(width: 13, height: 3.2)
        }
        .contentShape(Rectangle())
        .background {
            Circle()
                .fill(RadialGradient(
                    colors: [Color(red: 1, green: 0.78, blue: 0.48).opacity(0.52), .clear],
                    center: .center, startRadius: 2, endRadius: 34
                ))
                .frame(width: 68, height: 68)
                .offset(y: -4)
                .opacity(isLampOn ? (lampPulse ? 1.0 : 0.58) : 0)
                .allowsHitTesting(false)
        }
    }

    private var recordPlayer: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color(red: 0.349, green: 0.239, blue: 0.176))
                .overlay {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(Color(red: 0.541, green: 0.408, blue: 0.322), lineWidth: 0.9)
                }
                .shadow(color: .black.opacity(0.22), radius: 3, y: 2)

            TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !isPlaying || !isActive || reduceMotion)) { tick in
                ZStack {
                    Circle()
                        .fill(Color(red: 0.114, green: 0.094, blue: 0.082))
                        .frame(width: 19, height: 19)
                        .overlay(Circle().stroke(.white.opacity(0.16), lineWidth: 0.6))
                    Circle()
                        .fill(Color(red: 0.910, green: 0.651, blue: 0.392))
                        .frame(width: 5.5, height: 5.5)
                    Circle().fill(.white.opacity(0.70)).frame(width: 1.6, height: 1.6).offset(x: 5)
                }
                .rotationEffect(.degrees(discAngle(at: tick.date)))
            }
            .frame(width: 19, height: 19)
            .offset(x: -3)

            VStack(spacing: 0) {
                Circle().fill(Color(red: 0.78, green: 0.64, blue: 0.47)).frame(width: 3.5, height: 3.5)
                Capsule().fill(Color(red: 0.84, green: 0.74, blue: 0.60)).frame(width: 1.5, height: 9)
            }
            .rotationEffect(.degrees(isPlaying ? 39 : 9), anchor: .top)
            .offset(x: 12, y: -2.5)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: isPlaying)

            Circle()
                .fill(Color(red: 0.91, green: 0.65, blue: 0.39))
                .frame(width: 2.4, height: 2.4)
                .opacity(isPlaying ? 1 : 0.34)
                .offset(x: 14, y: 8)
        }
        .frame(width: 38, height: 26)
    }

    private func discAngle(at date: Date) -> Double {
        parkedDiscAngle + (discStartedAt.map { max(0, date.timeIntervalSince($0)) } ?? 0) * 100
    }

    private var pullCord: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color(red: 0.46, green: 0.34, blue: 0.23))
                .frame(width: 0.8, height: 13 + cordPull)
            Capsule().fill(Color(red: 0.66, green: 0.49, blue: 0.30)).frame(width: 3.5, height: 5)
        }
        .frame(width: 44, height: 44, alignment: .top)
        .contentShape(Rectangle())
        .animation(reduceMotion ? nil : .spring(duration: 0.33, bounce: 0.35), value: cordPull)
        .gesture(DragGesture(minimumDistance: 3)
            .updating($cordPull) { drag, state, _ in
                guard !reduceMotion else { return }
                state = min(13, max(0, drag.translation.height * 0.55))
            }
            .onEnded { drag in
                if drag.translation.height >= 10 { toggleLamp() }
            })
        .accessibilityLabel(isLampOn ? "拉绳关灯" : "拉绳开灯")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { toggleLamp() }
    }

    private func toggleLamp() {
        if hapticsEnabled { HapticFeedback.light() }
        onToggleLamp?()
    }
}

private struct HangingScenePostcardView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let scene: BossScene
    let isWindy: Bool
    let action: () -> Void
    private struct Swing: Equatable {
        let angle: Double
        let speed: Double
        let start = Date.now

        func angle(at date: Date) -> Double {
            let t = max(0, date.timeIntervalSince(start))
            let damping = 3.5
            let frequency = 10.2
            return exp(-damping * t) * (angle * cos(frequency * t)
                + (speed + damping * angle) / frequency * sin(frequency * t))
        }
    }

    @State private var swing: Swing?
    @State private var heldAngle: Double?
    @State private var angleAtGrab = 0.0
    @GestureState private var isDragging = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 45.0, paused: swing == nil || reduceMotion)) { tick in
            let angle = heldAngle ?? swing?.angle(at: tick.date) ?? 0
            postcard
                .rotation3DEffect(.degrees(angle * 0.28), axis: (0, 1, 0), anchor: .top)
                .rotationEffect(.degrees(angle), anchor: .top)
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 7, coordinateSpace: .global)
            .updating($isDragging) { _, dragging, _ in dragging = true }
            .onChanged { drag in
                guard !reduceMotion else { return }
                if heldAngle == nil {
                    angleAtGrab = swing?.angle(at: .now) ?? 0
                    swing = nil
                }
                heldAngle = max(-13, min(13, angleAtGrab - drag.translation.width * 0.64))
            }
            .exclusively(before: TapGesture()).onEnded { gesture in
                switch gesture {
                case .first(let drag):
                    let projectedTravel = drag.predictedEndTranslation.width - drag.translation.width
                    release(speed: max(-75, min(75, -projectedTravel * 2.8)))
                case .second:
                    action()
                }
            })
        .accessibilityLabel("导出当前声景「\(scene.name)」纪念明信片")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { action() }
        .accessibilityAction(named: Text("拨动明信片")) { release(speed: 72) }
        .onChange(of: isDragging) { _, dragging in
            if !dragging && heldAngle != nil { release(speed: 0) }
        }
        .onChange(of: reduceMotion) { _, reduced in
            if reduced {
                heldAngle = nil
                swing = nil
            }
        }
        .task(id: swing) {
            guard swing != nil else { return }
            do { try await Task.sleep(for: .seconds(1.45)) }
            catch { return }
            swing = nil
        }
        .task(id: isWindy && !reduceMotion) {
            guard isWindy, !reduceMotion else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(Double.random(in: 24...40))) }
                catch { return }
                if heldAngle == nil && swing == nil { release(speed: 37) }
            }
        }
    }

    private func release(speed: Double) {
        guard !reduceMotion else { return }
        swing = Swing(angle: heldAngle ?? swing?.angle(at: .now) ?? 0, speed: speed)
        heldAngle = nil
    }

    private var postcard: some View {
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
                BossSceneArt(scene: scene, active: false, painterly: true, maxPixelSize: 160, defersArtwork: false)
                    .frame(width: 28, height: 28)
                    .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
                Capsule()
                    .fill(Color(red: 0.216, green: 0.169, blue: 0.129).opacity(0.28))
                    .frame(width: 19, height: 2)
            }
            .padding(3)
            .padding(.bottom, 3)
            .background(
                LinearGradient(colors: [Color(red: 1, green: 0.985, blue: 0.95),
                                        Color(red: 0.93, green: 0.88, blue: 0.80)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 5, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .stroke(Color(red: 0.486, green: 0.361, blue: 0.267), lineWidth: 1.8)
            )
            .shadow(color: Color(red: 0.13, green: 0.09, blue: 0.05).opacity(0.24), radius: 5, y: 3)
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
    let isVisible: Bool
    let lighting: RoomAmbientLighting
    @Binding var externalBubble: String?
    @Binding var playedRoomToy: RoomFloorToy?
    @Binding var isSleeping: Bool
    let onTapRadio: () -> Void

    private enum ActionPose {
        case idle, blink, ear, smug, eat, play, scratch
    }

    private struct ToyReaction: Equatable {
        let toy: RoomFloorToy
        private let id = UUID()
    }

    @State private var pose: ActionPose = .idle
    @State private var isPurring = false
    @State private var breathingExpanded = false
    @State private var petBounce = false
    @State private var showPurrRing = false
    @State private var purrRipple = false
    @State private var heartVisible = false
    @State private var heartRise = false
    @State private var reactionBubble: CompanionReaction?
    @State private var idleThought: String?
    @State private var toyTilt = 0.0
    @State private var toyReaction: ToyReaction?
    @State private var radioSwing = RoomSwing()

    @State private var longPressDelayWork: DispatchWorkItem?
    @State private var poseResetWork: DispatchWorkItem?
    @State private var bounceResetWork: DispatchWorkItem?
    @State private var pulseResetWork: DispatchWorkItem?
    @State private var heartResetWork: DispatchWorkItem?
    @State private var welcomedNeglectState: NeglectState? = nil
    @State private var touchingCat = false
    @State private var lastPurrEndTime: Date = .distantPast
    @State private var didPurrThisTouch = false
    @GestureState private var isPressingCat = false

    private var isResting: Bool { isSleeping || lighting.restsWithLampOff }

    private var idleLines: [String] {
        var lines = [
            "我盯着毛线球呢，拨一下给我看看？",
            "点点小老鼠，它会在我面前跑两步。",
            "摸摸我的头吧。手指多停一会儿，就能摸到我的心跳。",
            "灯下面的细绳，往下拉一下就能关灯。",
            "指尖扫过明信片，它会像挂在风里一样晃。",
            "窗边的小拉环，点一下就能拉上纱帘。",
            "搁板上的黑胶也能点，看看唱针会怎么动。",
            "想让我打个盹？在我身上轻点两下。",
            "点点窗玻璃，我陪你换个风景听。",
            "想带走今天的风景？点一下挂着的明信片。"
        ]
        if scene != .space && scene != .tram {
            lines.append("窗台的小摆件也可以点，我最喜欢看它晃。")
        }
        if store.equippedSkins[.companion] == .retroRadio {
            lines.insert("点点我爪边的收音机，下一首交给我。", at: 2)
        }
        return lines
    }

    private var currentSpriteName: String {
        if isResting { return "KittenSleep" }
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
        isResting || pose == .play || pose == .eat || pose == .scratch
    }

    private var bodyScale: CGSize {
        let touch: CGFloat = touchingCat ? 0.98 : 1
        let breath: CGFloat = breathingExpanded ? 1.008 : 1
        return CGSize(width: touch * (petBounce ? 1.04 : 1), height: touch * breath * (petBounce ? 0.96 : 1))
    }

    private func poseGroundOffsetY(spriteSize: CGFloat) -> CGFloat {
        if isResting { return spriteSize * 0.11 }
        switch pose {
        case .play:    return spriteSize * 0.065
        case .eat:     return spriteSize * 0.035
        case .scratch: return spriteSize * 0.025
        default:       return 0
        }
    }

    private func shadowMetrics(spriteSize: CGFloat) -> (width: CGFloat, height: CGFloat, offsetX: CGFloat, offsetY: CGFloat) {
        let dir = lighting.castShadowHorizontalSign
        if isResting {
            return (spriteSize * 0.84, spriteSize * 0.19, dir * 7.5, spriteSize * 0.36)
        }
        switch pose {
        case .play:
            return (spriteSize * 0.80, spriteSize * 0.20, dir * 7.5, spriteSize * 0.355)
        case .eat:
            return (spriteSize * 0.66, spriteSize * 0.16, dir * 6.0, spriteSize * 0.365)
        case .scratch:
            return (spriteSize * 0.64, spriteSize * 0.15, dir * 5.5, spriteSize * 0.365)
        default:
            return (spriteSize * 0.56, spriteSize * 0.14, dir * 5.5, spriteSize * 0.37)
        }
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let compactHeight = h < 620
            // 橘子落点与网页版保持一致（居中靠下木地板区域，对话框落在窗户下方）
            let spriteSize = compactHeight
                ? min(176, max(148, min(w * 0.45, h * 0.285)))
                : min(192, max(168, w * 0.47))
            let groundPt = CGPoint(x: w * 0.50, y: compactHeight ? h * 0.635 : h * 0.605)
            let catCenterY = groundPt.y + poseGroundOffsetY(spriteSize: spriteSize)
            let reacting = pose == .play || (pose == .ear && toyReaction != nil)
            let lean = reacting && !reduceMotion ? toyTilt : 0
            let catCenterX = groundPt.x + lean * 2
            let shadow = shadowMetrics(spriteSize: spriteSize)
            ZStack {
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

                    Circle()
                        .stroke(Palette.peach.opacity(showPurrRing ? (purrRipple ? 0 : 0.72) : 0), lineWidth: 2)
                        .frame(width: spriteSize * 0.72, height: spriteSize * 0.72)
                        .scaleEffect(purrRipple ? 1.42 : 0.78)
                        .position(x: catCenterX, y: catCenterY)
                        .allowsHitTesting(false)

                    // 双层真实木地板暖接触影
                    ZStack {
                        Ellipse()
                            .fill(Color(red: 0.24, green: 0.14, blue: 0.06).opacity(isLyingOrActionPose ? 0.30 : 0.26))
                            .frame(width: shadow.width * 1.08, height: shadow.height * 1.18)
                            .blur(radius: 9)
                            .position(x: catCenterX + shadow.offsetX, y: groundPt.y + shadow.offsetY + 2)

                        Ellipse()
                            .fill(Color(red: 0.18, green: 0.09, blue: 0.04).opacity(isLyingOrActionPose ? 0.44 : 0.38))
                            .frame(width: shadow.width * 0.80, height: shadow.height * 0.56)
                            .blur(radius: 3.5)
                            .position(x: catCenterX + shadow.offsetX, y: groundPt.y + shadow.offsetY - 1)
                    }
                    .allowsHitTesting(false)
                    .opacity(lighting.isNight && !lighting.isLampOn ? 0.72 : 1)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: lighting)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: currentSpriteName)

                    // Mikan 2D 整图一体穿搭（轻点抚摸 · 长按呼噜共振 · 双击小睡）
                    let roomCatSprite = MikanWholeCatSprite(
                        poseName: currentSpriteName,
                        equipped: store.equippedSkins,
                        spriteSize: spriteSize,
                        isPlaying: isPlaying,
                        animatesPoses: true,
                        bodyScale: bodyScale,
                        radioSwing: radioSwing
                    )
                    let catOnlyRoomSprite = MikanWholeCatSprite(
                        poseName: currentSpriteName,
                        equipped: store.equippedSkins.filter { $0.key != .companion },
                        spriteSize: spriteSize,
                        isPlaying: isPlaying,
                        animatesPoses: true,
                        bodyScale: bodyScale,
                        radioSwing: radioSwing
                    )
                    let shelfRimStrength: Double = lighting.isLampOn ? (lighting.isNight ? 0.52 : (lighting.phase == .evening ? 0.24 : 0)) : 0
                    ZStack {
                        roomCatSprite
                            .colorMultiply(lighting.catMultiply)
                            .saturation(lighting.catSaturation)

                        // 右上角隔板台灯落在橘子右上耳廓与肩背绒毛上的柔和暖金轮廓光（仅裁切纯猫体轮廓光并由 .opacity 平滑驱动，基底猫体无外层遮罩与闪烁）
                        ZStack {
                            LinearGradient(
                                stops: [
                                    .init(color: Color(red: 1.0, green: 0.84, blue: 0.54), location: 0.0),
                                    .init(color: Color(red: 1.0, green: 0.80, blue: 0.48).opacity(0.45), location: 0.42),
                                    .init(color: .clear, location: 0.76)
                                ],
                                startPoint: .topTrailing,
                                endPoint: .bottomLeading
                            )

                            catOnlyRoomSprite
                                .offset(x: -spriteSize * 0.024, y: spriteSize * 0.014)
                                .blur(radius: spriteSize * 0.020)
                                .blendMode(.destinationOut)
                        }
                        .frame(width: spriteSize, height: spriteSize)
                        .compositingGroup()
                        .mask { catOnlyRoomSprite }
                        .opacity(shelfRimStrength)
                        .blendMode(.screen)
                    }
                    .rotationEffect(.degrees(lean), anchor: UnitPoint(x: 0.5, y: 0.82))
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: lighting)
                    .shadow(
                        color: Color(red: 0.20, green: 0.11, blue: 0.05).opacity(isLyingOrActionPose ? 0.28 : 0.18),
                        radius: isLyingOrActionPose ? 4.5 : 3.0,
                        x: lighting.castShadowHorizontalSign * 1.6,
                        y: isLyingOrActionPose ? 5.5 : 3.0
                    )
                    .frame(width: spriteSize, height: spriteSize)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        cancelPendingLongPress()
                        if didPurrThisTouch {
                            didPurrThisTouch = false
                            return
                        }
                        toggleSleep()
                    }
                    .onTapGesture(count: 1) { tapLoc in
                        cancelPendingLongPress()
                        if didPurrThisTouch || Date().timeIntervalSince(lastPurrEndTime) <= 0.35 {
                            didPurrThisTouch = false
                            return
                        }
                        handleZoneTap(at: tapLoc, boxSize: spriteSize)
                    }
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 0)
                            .updating($isPressingCat) { value, state, _ in
                                let moved = hypot(value.translation.width, value.translation.height)
                                state = moved <= 44
                            }
                    )
                    .onChange(of: isPressingCat) { _, pressing in
                        handleLongPressState(pressing)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel("\(store.profile.name)，轻触头或肚皮互动，长按感受掌心心跳，双击哄睡")
                    .position(x: catCenterX, y: catCenterY)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.23), value: lean)

                    if store.equippedSkins[.companion] == .retroRadio, isResting || !isLyingOrActionPose {
                        radioControl
                            .position(
                                x: groundPt.x + spriteSize * 0.30,
                                y: catCenterY + spriteSize * (isResting ? 0.22 : 0.33)
                            )
                    }

                    HStack(spacing: 10) {
                        Image(systemName: "heart.fill")
                            .foregroundStyle(Palette.peach)
                        Image(systemName: "music.note")
                            .foregroundStyle(Palette.sage)
                    }
                    .font(.system(size: 16, weight: .semibold))
                    .offset(y: heartRise ? -42 : 0)
                    .opacity(heartVisible ? 0.95 : 0)
                    .position(x: catCenterX + 28, y: groundPt.y - spriteSize * 0.36)
                    .allowsHitTesting(false)

                }
                ZStack {
                    if let bubble = reactionBubble?.text ?? idleThought {
                        let maxBubbleWidth = max(1, min(288, w - 32))
                        let sideInset = maxBubbleWidth / 2 + 16
                        let bubblePointerFill = lighting.isNight
                            ? Color(red: 0.165, green: 0.133, blue: 0.118).opacity(0.84)
                            : Color(red: 1.000, green: 0.992, blue: 0.984).opacity(0.82)
                        let bubbleInk = lighting.isNight
                            ? Color(red: 0.961, green: 0.925, blue: 0.898)
                            : Color(red: 0.216, green: 0.169, blue: 0.129)
                        let bubbleBottomY = max(compactHeight ? 120 : 156, catCenterY - spriteSize * (isResting ? 0.28 : 0.42))

                        Color.clear
                            .frame(width: maxBubbleWidth, height: 1)
                            .overlay(alignment: .bottom) {
                                Text(bubble)
                                    .font(.footnote.weight(.medium))
                                    .lineSpacing(3.5)
                                    .multilineTextAlignment(.center)
                                    .foregroundStyle(bubbleInk)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.horizontal, 15)
                                    .padding(.vertical, 9)
                                    .frame(maxWidth: maxBubbleWidth)
                                    .warmGlassPill(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                    .overlay(alignment: .bottom) {
                                        SpeechBubblePointer()
                                            .fill(bubblePointerFill)
                                            .frame(width: 9, height: 5)
                                            .offset(y: 4.5)
                                    }
                            }
                            .position(
                                x: min(w - sideInset, max(sideInset, groundPt.x)),
                                y: bubbleBottomY
                            )
                            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                            .transition(.opacity)
                    }
                }
                .environment(\.colorScheme, lighting.isNight ? .dark : .light)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.26), value: reactionBubble?.text ?? idleThought)
                .allowsHitTesting(false)
            }
            .task(id: isActive ? Int(spriteSize) : 0) {
                guard isActive else { return }
                let warmPixels = min(600, max(360, ceil(spriteSize * 3)))
                try? await Task.sleep(for: .milliseconds(300))
                for name in ["KittenHero", "KittenHeroBlink", "KittenHeroEar", "KittenHeroSmug"] {
                    guard !Task.isCancelled else { return }
                    _ = await ArtworkDecoder.shared.load(name, pixels: warmPixels, folder: nil)
                }
            }
            .modifier(OccasionalCompanionThought(
                lines: idleLines,
                isActive: isVisible && !isResting && !touchingCat && !isPurring && reactionBubble == nil && store.voiceStyle != .quiet,
                text: $idleThought
            ))
            .task(id: reactionBubble) {
                guard reactionBubble != nil else { return }
                do {
                    try await Task.sleep(for: .seconds(5))
                    presentTemporaryBubble(nil)
                } catch { return }
            }
            .onAppear {
                presentWelcomeBackIfNeeded()
            }
            .onChange(of: isActive && isPlaying && !isResting && !reduceMotion, initial: true) { _, animated in
                withAnimation(animated ? .easeInOut(duration: 2.1).repeatForever(autoreverses: true) : nil) {
                    breathingExpanded = animated
                }
            }
            .onDisappear {
                stopContinuousPurr(silent: true)
                poseResetWork?.cancel()
                poseResetWork = nil
                bounceResetWork?.cancel()
                bounceResetWork = nil
                pulseResetWork?.cancel()
                pulseResetWork = nil
                heartResetWork?.cancel()
                heartResetWork = nil
                didPurrThisTouch = false
                var reset = Transaction()
                reset.disablesAnimations = true
                withTransaction(reset) {
                    pose = .idle
                    showPurrRing = false
                    purrRipple = false
                    heartVisible = false
                    heartRise = false
                    petBounce = false
                }
            }
            .onChange(of: isVisible) { _, active in
                if active {
                    presentWelcomeBackIfNeeded()
                } else {
                    stopContinuousPurr(silent: true)
                    presentTemporaryBubble(nil)
                }
            }
            .onChange(of: scene) { _, newScene in
                guard isVisible, !isResting else { return }
                presentTemporaryBubble(HomeGreeting.companionBubble(scene: newScene))
            }
            .onChange(of: isPlaying) { _, playing in
                guard isVisible else { return }
                guard !lighting.restsWithLampOff else { return }
                if playing {
                    isSleeping = false
                    setTemporaryPose(.smug, duration: 1.8)
                    presentTemporaryBubble(HomeGreeting.companionBubble(scene: scene))
                } else if !isSleeping {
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
            .onChange(of: playedRoomToy) { _, toy in
                guard let toy else { return }
                playedRoomToy = nil
                guard !lighting.restsWithLampOff else { return }
                toyReaction = ToyReaction(toy: toy)
            }
            .task(id: toyReaction) {
                guard let toy = toyReaction?.toy else { return }
                await react(to: toy)
            }
            .onChange(of: lighting.restsWithLampOff) { _, resting in
                if resting {
                    toyReaction = nil
                    poseResetWork?.cancel()
                    pose = .idle
                }
            }
            .task(id: isPurring && hapticsEnabled && isVisible) {
                guard isPurring, hapticsEnabled, isVisible else { return }
                await HapticFeedback.playCatHeartbeat()
            }
            .task(id: isActive) {
                guard isActive else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(3.6))
                    guard !Task.isCancelled, isActive, !isResting, !isPurring, pose == .idle else { continue }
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

    private func react(to toy: RoomFloorToy) async {
        stopContinuousPurr(silent: true)
        isSleeping = false
        let direction = toy == .yarnBall ? -1.0 : 1.0
        do {
            if !reduceMotion {
                setTemporaryPose(.ear, duration: 0.34, tilt: 1.4 * direction)
                try await Task.sleep(for: .milliseconds(160))
            }
            setTemporaryPose(.play, duration: 1.42, tilt: 3 * direction)
            presentTemporaryBubble(toy.catBubble)
            try await Task.sleep(for: .seconds(3.65))
            toyReaction = nil
        } catch { return }
    }

    private var radioControl: some View {
        Button {
            if hapticsEnabled { HapticFeedback.soft(intensity: 0.42) }
            if !reduceMotion { radioSwing = RoomSwing(degrees: 6) }
            RoomSound.play(.tuner)
            onTapRadio()
        } label: {
            Color.clear
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .overlay {
                    Color.clear
                        .frame(width: 25, height: 22)
                        .keyframeAnimator(initialValue: 0.0, trigger: radioSwing) { _, progress in
                            HStack(spacing: 2.5) {
                                Image(systemName: "music.note")
                                Image(systemName: "music.note")
                                    .offset(y: -5)
                                Image(systemName: "music.note")
                                    .offset(y: -10)
                            }
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(Palette.sage)
                            .offset(x: progress * 10, y: -13 - progress * 31)
                            .opacity(max(0, sin(progress * .pi)))
                        } keyframes: { _ in
                            KeyframeTrack(\.self) {
                                LinearKeyframe(0.0, duration: 0.01)
                                LinearKeyframe(1.0, duration: 0.9)
                            }
                        }
                        .allowsHitTesting(false)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("轻拨复古收音机，切下一首")
    }

    private func setTemporaryPose(_ nextPose: ActionPose, duration: TimeInterval, tilt: Double = 0) {
        poseResetWork?.cancel()
        toyTilt = tilt
        pose = nextPose
        let work = DispatchWorkItem {
            if !isPurring {
                pose = .idle
            }
        }
        poseResetWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }

    private func presentTemporaryBubble(_ text: String?) {
        guard text == nil || isVisible else { return }
        reactionBubble = text.map(CompanionReaction.init)
    }

    private func presentWelcomeBackIfNeeded() {
        guard isVisible,
              (store.neglectState == .messy || store.neglectState == .lonely),
              welcomedNeglectState != store.neglectState else { return }
        welcomedNeglectState = store.neglectState
        if store.voiceStyle != .quiet {
            presentTemporaryBubble(store.voiceStyle.welcomeBack)
        }
        store.acknowledgeNeglectGreeting()
    }

    private func handleZoneTap(at tapLoc: CGPoint, boxSize: CGFloat) {
        toyReaction = nil
        if lighting.restsWithLampOff {
            if hapticsEnabled { HapticFeedback.soft(intensity: 0.45) }
            store.pat()
            presentTemporaryBubble("灯关着，我蜷着听声音陪你。")
            return
        }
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
        guard !reduceMotion else { return }
        bounceResetWork?.cancel()
        withAnimation(.spring(response: 0.22, dampingFraction: 0.55)) {
            petBounce = true
        }
        let work = DispatchWorkItem {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.7)) {
                petBounce = false
            }
        }
        bounceResetWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.24, execute: work)
    }

    private func spawnHeartPulse() {
        pulseResetWork?.cancel()
        heartResetWork?.cancel()

        var reset = Transaction()
        reset.disablesAnimations = true
        withTransaction(reset) {
            showPurrRing = true
            purrRipple = false
            heartVisible = true
            heartRise = false
        }

        DispatchQueue.main.async {
            if !reduceMotion {
                withAnimation(.easeOut(duration: 0.85)) { purrRipple = true }
                withAnimation(.easeOut(duration: 1.05)) { heartRise = true }
            }
        }

        let ringWork = DispatchWorkItem { showPurrRing = false }
        pulseResetWork = ringWork
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9, execute: ringWork)

        let heartWork = DispatchWorkItem {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
                heartVisible = false
            }
        }
        heartResetWork = heartWork
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.15, execute: heartWork)
    }

    private func cancelPendingLongPress() {
        longPressDelayWork?.cancel()
        longPressDelayWork = nil
        touchingCat = false
    }

    private func handleLongPressState(_ pressing: Bool) {
        touchingCat = pressing
        if pressing {
            didPurrThisTouch = false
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
                lastPurrEndTime = Date()
                stopContinuousPurr()
            }
        }
    }

    private func toggleSleep() {
        toyReaction = nil
        if lighting.restsWithLampOff {
            presentTemporaryBubble("灯关着，我就窝在这里陪你。")
            return
        }
        if hapticsEnabled {
            HapticFeedback.soft()
        }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) {
            isSleeping.toggle()
        }
        presentTemporaryBubble(isSleeping ? "先蜷成一团打个盹……" : "伸个懒腰，醒啦 ♪")
    }

    private func triggerPetPurr() {
        if lighting.restsWithLampOff {
            if hapticsEnabled { HapticFeedback.soft(intensity: 0.45) }
            store.pat()
            presentTemporaryBubble("灯关着，我蜷着听声音陪你。")
            return
        }
        if isSleeping {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.24)) { isSleeping = false }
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
        guard !isPurring, !lighting.restsWithLampOff else { return }
        didPurrThisTouch = true
        pulseResetWork?.cancel()
        pulseResetWork = nil
        heartResetWork?.cancel()
        heartResetWork = nil
        toyReaction = nil
        isSleeping = false
        poseResetWork?.cancel()
        pose = .idle
        var reset = Transaction()
        reset.disablesAnimations = true
        withTransaction(reset) {
            showPurrRing = false
            purrRipple = false
            heartRise = false
            heartVisible = true
        }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
            isPurring = true
        }
        DispatchQueue.main.async {
            guard isPurring else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.75)) {
                heartRise = true
            }
        }
        store.pat()
        presentTemporaryBubble("咕噜……一拍一拍，慢慢来 ♥")
    }

    private func stopContinuousPurr(silent: Bool = false) {
        longPressDelayWork?.cancel()
        longPressDelayWork = nil
        touchingCat = false
        guard isPurring else { return }
        heartResetWork?.cancel()
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
            isPurring = false
            heartVisible = false
        }
        let resetWork = DispatchWorkItem {
            var reset = Transaction()
            reset.disablesAnimations = true
            withTransaction(reset) {
                heartRise = false
            }
        }
        heartResetWork = resetWork
        DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0.01 : 0.28), execute: resetWork)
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
    var radioSwing: RoomSwing? = nil

    var body: some View {
        let s = spriteSize
        let maxPx: CGFloat = compactThumbnail ? 180 : min(600, max(360, ceil(s * 3)))
        ZStack {
            if let neckSkin = equipped[.neck] {
                if neckSkin.usesBundleTexture {
                    skinTexture(neckSkin.textureName, maxPixelSize: maxPx, size: s, shadowColor: .clear, shadowRadius: 0, shadowY: 0, saturation: 1.0, brightness: 0)
                } else {
                    proceduralNeckDecor(skin: neckSkin, s: s)
                }
            }

            if let headSkin = equipped[.head] {
                if headSkin.usesBundleTexture {
                    skinTexture(headSkin.textureName, maxPixelSize: maxPx, size: s, shadowColor: .clear, shadowRadius: 0, shadowY: 0, saturation: 1.0, brightness: 0)
                } else {
                    proceduralHeadDecor(skin: headSkin, s: s)
                }
            }

            if let compSkin = equipped[.companion] {
                if compSkin.usesBundleTexture {
                    skinTexture(compSkin.textureName, maxPixelSize: maxPx, size: s, shadowColor: Color(red: 0.22, green: 0.12, blue: 0.05).opacity(0.22), shadowRadius: 2.5, shadowY: 2, saturation: 0.92, brightness: 0)
                        .roomSwing(compSkin == .retroRadio ? radioSwing : nil,
                                   anchor: UnitPoint(x: 0.80, y: 0.83), durationScale: 0.42)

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

// MARK: - 小猫衣橱半屏弹窗

struct CatWardrobeSheet: View {
    @EnvironmentObject private var store: PetStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var gridColumns: [GridItem] {
        dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.flexible()), GridItem(.flexible())]
    }

    var body: some View {
        NavigationStack {
            ResponsiveScrollView(showsIndicators: false) {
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

                    if store.pendingGiftCount > 0 {
                        Button {
                            HapticFeedback.light()
                            _ = store.claimSkinDrop()
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "gift.fill")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(Palette.paperButtonInk)
                                    .frame(width: 36, height: 36)
                                    .background(Palette.paperButtonFill, in: Circle())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("有 \(store.pendingGiftCount) 个共听礼盒待拆开")
                                        .font(.bodyFont(13.5, weight: .semibold))
                                        .foregroundStyle(Palette.text)
                                    Text("轻点拆开，随机解锁装扮或奖励小鱼干")
                                        .font(.bodyFont(11))
                                        .foregroundStyle(Palette.sage)
                                }
                                .multilineTextAlignment(.leading)
                                Spacer()
                                Image(systemName: "sparkles")
                                    .foregroundStyle(Palette.sage)
                            }
                            .padding(14)
                            .paperCard(cornerRadius: 18, shadowRadius: 6)
                        }
                        .buttonStyle(.pressFeedback)
                    }

                    LazyVGrid(columns: gridColumns, spacing: 10) {
                        ForEach(CatSkin.commemorativeCatalog) { skin in
                            skinCard(skin)
                        }
                    }

                    HStack {
                        Text("小鱼干兑换 · 搭配饰品")
                            .font(.bodyFont(13, weight: .semibold))
                            .foregroundStyle(Palette.text)
                        Spacer()
                        Label("\(store.fish)", systemImage: "fish.fill")
                            .font(.bodyFont(12, weight: .semibold))
                            .foregroundStyle(Palette.sage)
                            .accessibilityLabel("\(store.fish) 个小鱼干")
                    }
                    .padding(.top, 6)

                    LazyVGrid(columns: gridColumns, spacing: 10) {
                        ForEach(CatSkin.allCases.filter { !$0.usesBundleTexture }) { skin in
                            accessorySkinCard(skin)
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
                    .multilineTextAlignment(.leading)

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
        .buttonStyle(.pressFeedback)
        .accessibilityAddTraits(equipped ? .isSelected : [])
    }

    private func accessorySkinCard(_ skin: CatSkin) -> some View {
        let unlocked = store.unlockedSkins.contains(skin)
        let equipped = store.isEquipped(skin)
        let affordable = store.fish >= skin.fishCost

        return Button {
            HapticFeedback.light()
            if unlocked {
                store.toggleEquip(skin)
            } else {
                _ = store.unlockWithFish(skin)
            }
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
                    Text(skin.slot.rawValue)
                        .font(.bodyFont(10, weight: .medium))
                        .foregroundStyle(Palette.muted)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Palette.surfaceLight, in: Capsule())
                }

                Text(skin.title)
                    .font(.bodyFont(13.5, weight: .semibold))
                    .foregroundStyle(Palette.text)

                Text(skin.subtitle)
                    .font(.bodyFont(10.5))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack {
                    if equipped {
                        Label("穿戴中", systemImage: "checkmark.circle.fill")
                            .font(.bodyFont(11, weight: .semibold))
                            .foregroundStyle(Palette.sage)
                    } else if unlocked {
                        Text("轻点换上")
                            .font(.bodyFont(11, weight: .medium))
                            .foregroundStyle(Palette.text.opacity(0.75))
                    } else {
                        Label("\(skin.fishCost) 鱼干兑换", systemImage: "fish.fill")
                            .font(.bodyFont(11, weight: .semibold))
                            .foregroundStyle(affordable ? Palette.paperButtonFill : Palette.muted)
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
        .buttonStyle(.pressFeedback)
        .accessibilityAddTraits(equipped ? .isSelected : [])
    }
}
