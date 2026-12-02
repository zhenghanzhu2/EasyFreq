import SwiftUI

// MARK: - 声音场景（手绘厚涂插画 + R2 均匀分布实时天气/光影粒子）

enum BossSceneFilter: String, CaseIterable, Identifiable {
    case all, sleep, emotion, focus, seasonal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "全部"
        case .sleep: "入睡"
        case .emotion: "放空"
        case .focus: "专注"
        case .seasonal: "季风限定"
        }
    }
}

enum BossScene: String, CaseIterable, Identifiable, Codable {
    case rain, sea, forest, space, snow, tram

    var id: String { rawValue }

    var name: String {
        switch self {
        case .rain: "雨夜木屋"
        case .sea: "清晨海边"
        case .forest: "林间书桌"
        case .space: "深空静舱"
        case .snow: "冬日雪屋"
        case .tram: "深夜电车"
        }
    }

    var shortName: String {
        switch self {
        case .rain: "雨夜"
        case .sea: "海边"
        case .forest: "林间"
        case .space: "深空"
        case .snow: "雪屋"
        case .tram: "电车"
        }
    }

    var artworkName: String {
        "scene_\(rawValue)"
    }

    var icon: String {
        switch self {
        case .rain: "cloud.rain.fill"
        case .sea: "water.waves"
        case .forest: "leaf.fill"
        case .space: "sparkles"
        case .snow: "snowflake"
        case .tram: "tram.fill"
        }
    }

    var english: String {
        switch self {
        case .rain: "RAINY CABIN"
        case .sea: "MORNING TIDE"
        case .forest: "FOREST DESK"
        case .space: "QUIET ORBIT"
        case .snow: "SNOWY CABIN"
        case .tram: "MIDNIGHT TRAM"
        }
    }

    var description: String {
        switch self {
        case .rain: "窗外有雨，屋里有光。你不需要回应任何人。"
        case .sea: "让呼吸跟上浪潮，把心里的空间慢慢腾出来。"
        case .forest: "稳定不抢注意力的松林底噪，让思绪回到眼前这一页。"
        case .space: "把世界的音量调低，只留下缓慢运行的星轨。"
        case .snow: "雪落无声，壁炉木柴发出微微轻响，像裹进一条绒毯。"
        case .tram: "穿过霓虹雨雾的末班电车，不用赶路，只是晃着回家。"
        }
    }

    var whisper: String {
        switch self {
        case .rain: "屋里暖暖的，把思绪交给窗外"
        case .sea: "海风很慢，先松松肩膀"
        case .forest: "不急着写完，我就在桌子旁边陪你"
        case .space: "这里离吵闹很远，可以安心闭眼"
        case .snow: "外面下大雪啦，屋里暖呼呼的"
        case .tram: "还要两站才到家，先靠窗发会儿呆"
        }
    }

    var duration: String {
        switch self {
        case .rain: "适合 3–30 分钟"
        case .sea: "适合 5–20 分钟"
        case .forest: "适合 25–50 分钟"
        case .space: "适合 10–45 分钟"
        case .snow: "适合 15–45 分钟"
        case .tram: "适合 10–30 分钟"
        }
    }

    var layers: String {
        switch self {
        case .rain: "细雨 · 壁炉 · 远处琴声"
        case .sea: "浪潮 · 微风 · 柔和泛音"
        case .forest: "松针 · 远林 · 木质低鸣"
        case .space: "低频 · 星轨 · 空间白噪"
        case .snow: "厚雪 · 壁炉木柴 · 暖屋余响"
        case .tram: "铁轨 · 窗外细雨 · 夜色微光"
        }
    }

    var isSeasonal: Bool {
        self == .snow || self == .tram
    }

    var accentColor: Color {
        switch self {
        case .rain, .snow: Color(red: 0.922, green: 0.573, blue: 0.420)
        case .sea: Color(red: 0.800, green: 0.427, blue: 0.275)
        case .forest: Palette.oliveLeaf
        case .space, .tram: Palette.peach
        }
    }

    var tags: [BossSceneFilter] {
        switch self {
        case .rain: [.sleep, .emotion]
        case .sea: [.emotion]
        case .forest: [.focus]
        case .space: [.sleep, .focus]
        case .snow: [.sleep, .seasonal]
        case .tram: [.emotion, .seasonal]
        }
    }

    /// 场景背后映射的本地音频板块
    var categoryID: String {
        switch self {
        case .rain: "04 雨声"
        case .sea, .tram: "03 深度放松"
        case .forest: "02 专注"
        case .space, .snow: "01 睡眠"
        }
    }

    var tracks: [SoundTrack] {
        let catTracks = SoundTrack.all.filter { $0.category == categoryID }
        switch self {
        case .rain:
            if let quietRain = catTracks.first(where: { $0.resourceName == QuietRainAsset.sourceName }) {
                return [quietRain] + catTracks.filter { $0.id != quietRain.id }
            }
            return catTracks
        case .snow:
            if let s2 = catTracks.first(where: { $0.id == SoundTrack.sleep2.id || $0.resourceName.contains("2") }) {
                return [s2] + catTracks.filter { $0.id != s2.id }
            }
            return catTracks
        case .tram:
            if catTracks.count > 1 {
                return Array(catTracks.dropFirst()) + [catTracks[0]]
            }
            return catTracks
        default:
            return catTracks
        }
    }

    /// 全屏播放页上半区是否使用深色文字（清晨海边、林间书桌顶部为浅暮天）
    var fullScreenTopUsesDarkInk: Bool {
        switch self {
        case .sea, .forest: true
        case .rain, .space, .snow, .tram: false
        }
    }

    static func from(name: String) -> BossScene {
        allCases.first { $0.name == name } ?? .rain
    }
}

extension BossScene {
    /// 每个声景在调音台默认展示的 3 个白噪音槽位
    var defaultAmbientSoundIDs: [String] {
        switch self {
        case .rain: ["thunder", "hearth", "purr"]
        case .sea: ["waves", "wind", "birds"]
        case .forest: ["wind", "birds", "writing"]
        case .space: ["pink_noise", "brown_noise", "purr"]
        case .snow: ["hearth", "snow_wind", "purr"]
        case .tram: ["tram", "rain", "crickets"]
        }
    }

    /// 在声音库抽屉顶部展示的「本场景推荐」（4 个）
    var recommendedAmbientSoundIDs: [String] {
        switch self {
        case .rain: ["thunder", "hearth", "purr", "rain"]
        case .sea: ["waves", "wind", "birds", "purr"]
        case .forest: ["wind", "birds", "writing", "stream"]
        case .space: ["pink_noise", "brown_noise", "purr", "windchime"]
        case .snow: ["hearth", "snow_wind", "purr", "rain"]
        case .tram: ["tram", "rain", "crickets", "purr"]
        }
    }
}

extension Mood {
    var bossScene: BossScene {
        switch self {
        case .relax: .rain
        case .sleep: .rain
        case .focus: .forest
        case .accompany: .sea
        }
    }
}

extension SoundTrack {
    var bossScene: BossScene {
        if id == SoundTrack.sleep2.id || resourceName.contains("睡眠2") {
            return .snow
        }
        switch category {
        case "01 睡眠": return .space
        case "02 专注": return .forest
        case "04 雨声": return .rain
        default: return .sea
        }
    }
}

// MARK: - R2 准随机均匀气象与光影粒子

private struct UniformParticle {
    let u: Double
    let v: Double
    let speed: Double
    let size: Double
    let sway: Double
    let phase: Double
    let alpha: Double
}

private enum UniformParticleTable {
    static let all: [UniformParticle] = (0..<56).map { i in
        let d = Double(i)
        return UniformParticle(
            u: ((d + 0.5) * 0.7548776662).truncatingRemainder(dividingBy: 1.0),
            v: ((d + 0.5) * 0.5698402910).truncatingRemainder(dividingBy: 1.0),
            speed: 0.55 + Double((i * 37) % 10) * 0.08,
            size: 0.90 + Double((i * 19) % 10) * 0.15,
            sway: 0.55 + Double((i * 23) % 7) * 0.14,
            phase: d * 1.73,
            alpha: 0.45 + Double((i * 29) % 10) * 0.05
        )
    }
}

// MARK: - 场景插画（厚涂实景 PNG + 均匀分布动态粒子层）

/// Applies the GPU Metal rain-on-glass shader at up to 60fps while active and freezes elapsed time when paused.
private struct RainGlassArtwork<Content: View>: View {
    let active: Bool
    let intensity: Double
    let isWarmNight: Bool
    let size: CGSize
    @ViewBuilder let content: () -> Content

    @State private var baseDate = Date()
    @State private var pausedElapsed: TimeInterval = 0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !active)) { timeline in
            let elapsed = active
                ? pausedElapsed + max(0, timeline.date.timeIntervalSince(baseDate))
                : pausedElapsed
            let validSize = size.width > 10 && size.height > 10
            content()
                .layerEffect(
                    ShaderLibrary.rainWindow(
                        .float2(max(size.width, 1), max(size.height, 1)),
                        .float(Float(elapsed)),
                        .float(Float(intensity)),
                        .float(isWarmNight ? 1.0 : 0.0)
                    ),
                    maxSampleOffset: CGSize(width: 42, height: 50),
                    isEnabled: validSize
                )
        }
        .onAppear {
            if active {
                baseDate = Date()
            }
        }
        .onChange(of: active) { wasActive, isNowActive in
            if wasActive && !isNowActive {
                pausedElapsed += max(0, Date().timeIntervalSince(baseDate))
            } else if !wasActive && isNowActive {
                baseDate = Date()
            }
        }
    }
}

struct BossSceneArt: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    let scene: BossScene
    var active: Bool = true
    var painterly: Bool = false
    var portrait: Bool = false
    var fps: Double = 24.0
    var intensity: Double = 0.75
    var weatherOverride: WeatherSnapshot? = nil
    var maxPixelSize: CGFloat? = nil
    var showsStaticRainGlass: Bool = false

    var defersArtwork = false

    private var isRainScene: Bool {
        scene == .rain || scene == .tram || (weatherOverride?.isRainy == true)
    }

    private var usesRainGlassShader: Bool {
        isRainScene && !reduceMotion && scenePhase == .active && (active || showsStaticRainGlass)
    }

    var body: some View {
        ZStack {
            GeometryReader { geo in
                if usesRainGlassShader {
                    RainGlassArtwork(
                        active: active,
                        intensity: intensity,
                        isWarmNight: scene != .tram,
                        size: geo.size
                    ) {
                        artworkLayer(size: geo.size)
                    }
                } else {
                    artworkLayer(size: geo.size)
                }
            }

            if !isRainScene && active && !reduceMotion && scenePhase == .active {
                TimelineView(.animation(minimumInterval: 1.0 / max(fps, 1.0), paused: false)) { timeline in
                    Canvas { context, size in
                        drawWeatherParticles(
                            in: &context,
                            size: size,
                            time: timeline.date.timeIntervalSince1970
                        )
                    }
                }
                .allowsHitTesting(false)
            }
        }
        .clipped()
        .contentShape(Rectangle())
        .brightness(colorScheme == .dark && !portrait ? -0.04 : 0)
        .saturation(colorScheme == .dark && !portrait ? 0.94 : 1)
    }

    @ViewBuilder
    private func artworkLayer(size: CGSize) -> some View {
        if defersArtwork {
            DeferredArtwork(name: scene.artworkName, pixels: maxPixelSize ?? (portrait ? 960 : 620)) {
                fallbackVectorCanvas
            }
            .frame(width: size.width, height: size.height)
            .clipped()
            .contentShape(Rectangle())
        } else if let uiImage = ArtworkImageCache.image(
            scene.artworkName,
            maxPixelSize: maxPixelSize ?? (portrait ? 960 : 620)
        ) {
            Image(uiImage: uiImage)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: size.width, height: size.height)
                .clipped()
                .contentShape(Rectangle())
        } else {
            fallbackVectorCanvas
        }
    }

    private var fallbackVectorCanvas: some View {
        Canvas { context, size in
            var ctx = context
            let canvasWidth: CGFloat = 360.0
            let canvasHeight: CGFloat = portrait ? 780.0 : 240.0
            let scale = max(size.width / canvasWidth, size.height / canvasHeight)
            ctx.translateBy(
                x: (size.width - canvasWidth * scale) / 2,
                y: (size.height - canvasHeight * scale) / 2
            )
            ctx.scaleBy(x: scale, y: scale)
            if portrait {
                BossScenePainter.drawPortrait(scene: scene, active: active, painterly: painterly, time: 0, in: &ctx)
            } else {
                BossScenePainter.draw(scene: scene, active: active, painterly: painterly, time: 0, in: &ctx)
            }
        }
    }

    private func drawWeatherParticles(in ctx: inout GraphicsContext, size: CGSize, time t: Double) {
        let w = size.width
        let h = size.height
        guard w > 10, h > 10 else { return }

        let isCompact = w < 220
        let isRain = scene == .rain || scene == .tram || (weatherOverride?.isRainy == true)
        let isSnow = scene == .snow || (weatherOverride?.isSnowy == true)
        let clampedIntensity = min(max(intensity, 0.25), 1.2)

        if isRain {
            let count = isCompact ? 22 : Int((48.0 * min(1.0, clampedIntensity)).rounded())
            let streakLen: CGFloat = isCompact ? 8 : 16
            let streakDx: CGFloat = isCompact ? 2.5 : 4.2
            let lineWidth: CGFloat = isCompact ? 0.9 : 1.15
            for i in 0..<min(count, UniformParticleTable.all.count) {
                let p = UniformParticleTable.all[i]
                let px = p.u * w
                let py = ((p.v * h + t * (168.0 * p.speed)).truncatingRemainder(dividingBy: h + 24.0)) - 12.0
                var drop = Path()
                drop.move(to: CGPoint(x: px, y: py))
                drop.addLine(to: CGPoint(x: px - streakDx, y: py + streakLen))
                ctx.opacity = p.alpha * 0.65
                ctx.stroke(
                    drop,
                    with: .color(Color(red: 0.98, green: 0.94, blue: 0.89)),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
            }
            ctx.opacity = 1
        } else if isSnow {
            let count = isCompact ? 24 : Int((52.0 * min(1.0, clampedIntensity)).rounded())
            for i in 0..<min(count, UniformParticleTable.all.count) {
                let p = UniformParticleTable.all[i]
                let rawX = p.u * w + sin(t * p.sway + p.phase) * (isCompact ? 5.0 : 14.0)
                let px = (rawX.truncatingRemainder(dividingBy: w) + w).truncatingRemainder(dividingBy: w)
                let py = (p.v * h + t * (isCompact ? 18.0 : 34.0) * p.speed).truncatingRemainder(dividingBy: h)
                let radius = (isCompact ? 1.1 : 1.5) * p.size
                ctx.opacity = p.alpha * 0.85
                ctx.fill(
                    Path(ellipseIn: CGRect(x: px - radius, y: py - radius, width: radius * 2, height: radius * 2)),
                    with: .color(Color(red: 1.0, green: 0.992, blue: 0.984))
                )
            }
            ctx.opacity = 1
        } else if scene == .forest || scene == .space {
            let count = isCompact ? 10 : 20
            let tint = scene == .forest
                ? Color(red: 0.988, green: 0.878, blue: 0.682)
                : Color(red: 0.980, green: 0.941, blue: 0.886)
            for i in 0..<count {
                let p = UniformParticleTable.all[i]
                let rawX = p.u * w + sin(t * 0.55 + p.phase) * (isCompact ? 5.0 : 14.0)
                let rawY = p.v * h + cos(t * 0.42 + p.phase) * (isCompact ? 4.0 : 10.0)
                let px = (rawX.truncatingRemainder(dividingBy: w) + w).truncatingRemainder(dividingBy: w)
                let py = (rawY.truncatingRemainder(dividingBy: h) + h).truncatingRemainder(dividingBy: h)
                let pulse = 0.25 + 0.5 * (0.5 + 0.5 * sin(t * 1.4 + p.phase))
                let radius: CGFloat = isCompact ? 1.2 : 2.1
                ctx.opacity = pulse * 0.72
                ctx.fill(
                    Path(ellipseIn: CGRect(x: px - radius, y: py - radius, width: radius * 2, height: radius * 2)),
                    with: .color(tint)
                )
            }
            ctx.opacity = 1
        }
    }
}

// MARK: - 柔雾暮色调色板

private enum ArtPaint {
    // 通用柔光与纸感高光
    static let cream = Color(red: 0.980, green: 0.941, blue: 0.886)       // #FAF0E2 暖杏奶油白
    static let champagne = Color(red: 0.914, green: 0.808, blue: 0.694)   // #E9CEB1 香槟金
    static let apricotGlow = Color(red: 0.957, green: 0.698, blue: 0.518) // #F4B284 柔杏暖光
    static let blushMist = Color(red: 0.847, green: 0.667, blue: 0.671)   // #D8AAAB 暮色粉雾

    // 1. 雨夜木屋（深紫红暮空 + 紫调暗褐山脉 + 暖杏灯窗）
    static let rainSkyNight = Color(red: 0.145, green: 0.106, blue: 0.192) // #251B31 顶部深暮紫
    static let rainSkyTop = Color(red: 0.282, green: 0.145, blue: 0.220)   // #482538 深梅子紫
    static let rainSkyMid = Color(red: 0.494, green: 0.255, blue: 0.341)   // #7E4157 柔雾紫红
    static let rainSkyBot = Color(red: 0.208, green: 0.125, blue: 0.188)   // #352030 暮夜暗紫
    static let rainMtnBack = Color(red: 0.337, green: 0.204, blue: 0.275)  // #563446 紫褐远山
    static let rainMtnFront = Color(red: 0.235, green: 0.141, blue: 0.204) // #3C2434 暗紫近山
    static let rainCabin = Color(red: 0.275, green: 0.192, blue: 0.231)    // #46313B 复古紫褐木屋
    static let rainCabinStroke = Color(red: 0.569, green: 0.431, blue: 0.467)
    static let rainRoof = Color(red: 0.663, green: 0.506, blue: 0.529)     // #A98187 柔雾灰粉屋顶
    static let rainWindowCross = Color(red: 0.420, green: 0.263, blue: 0.247)
    static let rainDoor = Color(red: 0.212, green: 0.145, blue: 0.184)
    static let rainGround = Color(red: 0.165, green: 0.098, blue: 0.149)   // #2A1926 暮夜大地
    static let rainGroundDeep = Color(red: 0.110, green: 0.067, blue: 0.106)
    static let rainHill = Color(red: 0.463, green: 0.310, blue: 0.369)

    // 2. 清晨海边（香槟金 + 暮色粉 + 熏衣草蓝紫）
    static let seaSkyLight = Color(red: 0.949, green: 0.906, blue: 0.847)  // #F2E7D8 暖香槟晨光
    static let seaSkyTop = Color(red: 0.898, green: 0.824, blue: 0.745)    // #E5D2BE 暖香槟金
    static let seaSkyMid = Color(red: 0.847, green: 0.718, blue: 0.710)    // #D8B7B5 柔雾暮色粉
    static let seaSkyBot = Color(red: 0.690, green: 0.620, blue: 0.694)    // #B09EB1 浅熏衣草紫
    static let seaBodyTop = Color(red: 0.627, green: 0.573, blue: 0.671)   // #A092AB 柔雾熏衣草海
    static let seaBodyMid = Color(red: 0.514, green: 0.467, blue: 0.580)   // #837794 暮色紫蓝海
    static let seaBodyBot = Color(red: 0.408, green: 0.373, blue: 0.486)   // #685F7C 深熏衣草海
    static let seaBodyDeep = Color(red: 0.251, green: 0.224, blue: 0.337)  // #403956 暮海深处
    static let seaMoonShade = Color(red: 0.835, green: 0.741, blue: 0.718)
    static let seaGround = Color(red: 0.365, green: 0.333, blue: 0.443)

    // 3. 林间书桌（灰调鼠尾草绿 + 温和陶土色 + 暖黄萤火）
    static let forestSkyLight = Color(red: 0.878, green: 0.875, blue: 0.839) // #E0DFD6 浅雾纸绿
    static let forestSkyTop = Color(red: 0.643, green: 0.663, blue: 0.631)   // #A4A9A1 柔雾浅灰绿
    static let forestSkyBot = Color(red: 0.412, green: 0.451, blue: 0.420)   // #69736B 复古雾苔绿
    static let forestTrunk = Color(red: 0.588, green: 0.443, blue: 0.376)    // #967160 温和陶土树干
    static let forestPine = Color(red: 0.314, green: 0.373, blue: 0.341)     // #505F57 灰调鼠尾草松
    static let forestPineAlt = Color(red: 0.396, green: 0.427, blue: 0.388)  // #656D63 浅雾橄榄松
    static let forestPineWarm = Color(red: 0.494, green: 0.416, blue: 0.373) // #7E6A5F 淡陶土秋意松
    static let forestPineStroke = Color(red: 0.569, green: 0.608, blue: 0.565)
    static let forestGround = Color(red: 0.251, green: 0.294, blue: 0.271)   // #404B45 灰绿林地
    static let forestGroundDeep = Color(red: 0.141, green: 0.169, blue: 0.157)

    // 4. 深空静舱（暮夜靛紫 + 香槟玫瑰星轨 + 暖杏行星）
    static let spaceSkyTop = Color(red: 0.247, green: 0.192, blue: 0.314)  // #3F3150 暮夜紫蓝
    static let spaceSkyBot = Color(red: 0.118, green: 0.094, blue: 0.173)  // #1E182C 深紫夜空
    static let spaceGround = Color(red: 0.094, green: 0.075, blue: 0.141)  // #181324
}

enum BossScenePainter {
    static func clearCache() {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        pathCache.removeAll()
        grainCache.removeAll()
    }

    private static let cacheLock = NSLock()
    private static var pathCache: [String: Path] = [:]
    private static var grainCache: [String: (light: Path, dark: Path)] = [:]

    /// 轻量 SVG 路径解析（按字符串缓存，避免动画每帧重复分词构图）
    private static func path(_ string: String) -> Path {
        cacheLock.lock()
        if let cached = pathCache[string] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        var tokens: [String] = []
        var cur = ""
        for ch in string {
            if ch == " " || ch == "\t" || ch == "," {
                if !cur.isEmpty { tokens.append(cur); cur = "" }
            } else if ch == "-" && !cur.isEmpty {
                tokens.append(cur); cur = "-"
            } else if ch.isLetter {
                if !cur.isEmpty { tokens.append(cur); cur = "" }
                tokens.append(String(ch))
            } else {
                cur.append(ch)
            }
        }
        if !cur.isEmpty { tokens.append(cur) }

        func isCommand(_ t: String) -> Bool { t.count == 1 && t.first!.isLetter }
        func isNumber(_ t: String) -> Bool {
            guard let f = t.first else { return false }
            return f.isNumber || f == "-" || f == "."
        }

        var path = Path()
        var i = 0
        var x: CGFloat = 0, y: CGFloat = 0
        var start = CGPoint.zero
        var lastC2: CGPoint? = nil

        func num() -> CGFloat {
            let v = CGFloat(Double(tokens[i]) ?? 0)
            i += 1
            return v
        }
        func lineTo(_ px: CGFloat, _ py: CGFloat) {
            path.addLine(to: CGPoint(x: px, y: py))
            x = px; y = py
            lastC2 = nil
        }

        while i < tokens.count {
            let cmd = tokens[i]; i += 1
            switch cmd {
            case "M", "m":
                let rel = cmd == "m"
                var px = num(), py = num()
                if rel { px += x; py += y }
                path.move(to: CGPoint(x: px, y: py))
                x = px; y = py; start = CGPoint(x: x, y: y); lastC2 = nil
                while i + 1 < tokens.count, isNumber(tokens[i]), isNumber(tokens[i + 1]) {
                    var lx = num(), ly = num()
                    if rel { lx += x; ly += y }
                    lineTo(lx, ly)
                }
            case "L", "l":
                let rel = cmd == "l"
                while i + 1 < tokens.count, isNumber(tokens[i]), isNumber(tokens[i + 1]) {
                    var lx = num(), ly = num()
                    if rel { lx += x; ly += y }
                    lineTo(lx, ly)
                }
            case "H", "h":
                let rel = cmd == "h"
                while i < tokens.count, isNumber(tokens[i]) {
                    var px = num()
                    if rel { px += x }
                    lineTo(px, y)
                }
            case "V", "v":
                let rel = cmd == "v"
                while i < tokens.count, isNumber(tokens[i]) {
                    var py = num()
                    if rel { py += y }
                    lineTo(x, py)
                }
            case "C", "c":
                let rel = cmd == "c"
                while i + 5 < tokens.count, isNumber(tokens[i]) {
                    var x1 = num(), y1 = num(), x2 = num(), y2 = num(), px = num(), py = num()
                    if rel { x1 += x; y1 += y; x2 += x; y2 += y; px += x; py += y }
                    path.addCurve(to: CGPoint(x: px, y: py), control1: CGPoint(x: x1, y: y1), control2: CGPoint(x: x2, y: y2))
                    lastC2 = CGPoint(x: x2, y: y2)
                    x = px; y = py
                }
            case "S", "s":
                let rel = cmd == "s"
                while i + 3 < tokens.count, isNumber(tokens[i]) {
                    var x2 = num(), y2 = num(), px = num(), py = num()
                    if rel { x2 += x; y2 += y; px += x; py += y }
                    let x1 = lastC2.map { 2 * x - $0.x } ?? x
                    let y1 = lastC2.map { 2 * y - $0.y } ?? y
                    path.addCurve(to: CGPoint(x: px, y: py), control1: CGPoint(x: x1, y: y1), control2: CGPoint(x: x2, y: y2))
                    lastC2 = CGPoint(x: x2, y: y2)
                    x = px; y = py
                }
            case "Z", "z":
                path.closeSubpath()
                x = start.x; y = start.y
                lastC2 = nil
            default:
                break
            }
        }
        _ = isCommand
        cacheLock.lock()
        pathCache[string] = path
        cacheLock.unlock()
        return path
    }

    private static func cycle(_ t: Double, _ period: Double) -> Double {
        (t / period).truncatingRemainder(dividingBy: 1)
    }

    private static func softPine(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: x, y: y))
        p.addCurve(
            to: CGPoint(x: x + w * 0.28, y: y + h * 0.36),
            control1: CGPoint(x: x + w * 0.05, y: y + h * 0.13),
            control2: CGPoint(x: x + w * 0.23, y: y + h * 0.27)
        )
        p.addLine(to: CGPoint(x: x + w * 0.15, y: y + h * 0.37))
        p.addCurve(
            to: CGPoint(x: x + w * 0.40, y: y + h * 0.67),
            control1: CGPoint(x: x + w * 0.27, y: y + h * 0.46),
            control2: CGPoint(x: x + w * 0.36, y: y + h * 0.58)
        )
        p.addLine(to: CGPoint(x: x + w * 0.24, y: y + h * 0.68))
        p.addCurve(
            to: CGPoint(x: x + w * 0.48, y: y + h * 0.92),
            control1: CGPoint(x: x + w * 0.34, y: y + h * 0.76),
            control2: CGPoint(x: x + w * 0.45, y: y + h * 0.85)
        )
        p.addQuadCurve(
            to: CGPoint(x: x - w * 0.48, y: y + h * 0.92),
            control: CGPoint(x: x, y: y + h * 1.01)
        )
        p.addCurve(
            to: CGPoint(x: x - w * 0.24, y: y + h * 0.68),
            control1: CGPoint(x: x - w * 0.45, y: y + h * 0.85),
            control2: CGPoint(x: x - w * 0.34, y: y + h * 0.76)
        )
        p.addLine(to: CGPoint(x: x - w * 0.40, y: y + h * 0.67))
        p.addCurve(
            to: CGPoint(x: x - w * 0.15, y: y + h * 0.37),
            control1: CGPoint(x: x - w * 0.36, y: y + h * 0.58),
            control2: CGPoint(x: x - w * 0.27, y: y + h * 0.46)
        )
        p.addLine(to: CGPoint(x: x - w * 0.28, y: y + h * 0.36))
        p.addCurve(
            to: CGPoint(x: x, y: y),
            control1: CGPoint(x: x - w * 0.23, y: y + h * 0.27),
            control2: CGPoint(x: x - w * 0.05, y: y + h * 0.13)
        )
        p.closeSubpath()
        return p
    }

    // MARK: - 横版构图（360×240，卡片与首页小窗）

    static func draw(scene: BossScene, active: Bool, painterly: Bool, time t: Double, in ctx: inout GraphicsContext) {
        let bgColors: [Color]
        let startPt: CGPoint
        let endPt: CGPoint
        switch scene {
        case .rain, .tram, .snow:
            bgColors = [ArtPaint.rainSkyTop, ArtPaint.rainSkyMid, ArtPaint.rainSkyBot]
            startPt = CGPoint(x: 180, y: 0)
            endPt = CGPoint(x: 180, y: 215)
        case .sea:
            bgColors = [ArtPaint.seaSkyTop, ArtPaint.seaSkyMid, ArtPaint.seaSkyBot]
            startPt = CGPoint(x: 180, y: 0)
            endPt = CGPoint(x: 180, y: 155)
        case .forest:
            bgColors = [ArtPaint.forestSkyTop, ArtPaint.forestSkyBot]
            startPt = CGPoint(x: 180, y: 0)
            endPt = CGPoint(x: 240, y: 215)
        case .space:
            bgColors = [ArtPaint.spaceSkyTop, ArtPaint.spaceSkyBot]
            startPt = .zero
            endPt = CGPoint(x: 306, y: 204)
        }

        ctx.fill(
            Path(CGRect(x: 0, y: 0, width: 360, height: 240)),
            with: .linearGradient(Gradient(colors: bgColors), startPoint: startPt, endPoint: endPt)
        )

        let glowCenter: CGPoint = (scene == .rain || scene == .snow || scene == .tram) ? CGPoint(x: 205, y: 68) : CGPoint(x: 268, y: 46)
        let glowTint: Color = (scene == .rain || scene == .snow || scene == .tram) ? ArtPaint.blushMist : ArtPaint.champagne
        ctx.opacity = painterly ? 0.44 : 0.52
        ctx.fill(
            Path(ellipseIn: CGRect(x: glowCenter.x - 115, y: glowCenter.y - 95, width: 230, height: 190)),
            with: .radialGradient(
                Gradient(stops: [
                    .init(color: ArtPaint.cream.opacity(0.68), location: 0),
                    .init(color: glowTint.opacity(0.30), location: 0.42),
                    .init(color: glowTint.opacity(0), location: 1)
                ]),
                center: glowCenter,
                startRadius: 0,
                endRadius: 115
            )
        )
        ctx.opacity = 1

        switch scene {
        case .rain, .tram, .snow: drawRain(time: t, painterly: painterly, in: &ctx)
        case .sea: drawSea(time: t, painterly: painterly, in: &ctx)
        case .forest: drawForest(time: t, painterly: painterly, in: &ctx)
        case .space: drawSpace(active: active, time: t, painterly: painterly, in: &ctx)
        }

        let groundColor: Color
        let groundOpacity: Double
        switch scene {
        case .rain, .tram, .snow: groundColor = ArtPaint.rainGround; groundOpacity = painterly ? 0.86 : 0.92
        case .sea: groundColor = ArtPaint.seaGround; groundOpacity = painterly ? 0.34 : 0.42
        case .forest: groundColor = ArtPaint.forestGround; groundOpacity = painterly ? 0.72 : 0.80
        case .space: groundColor = ArtPaint.spaceGround; groundOpacity = painterly ? 0.76 : 0.84
        }

        ctx.opacity = groundOpacity
        ctx.fill(
            path("M0 202 C72 184 116 211 180 196 C244 181 292 193 360 176 V240 H0Z"),
            with: .color(groundColor)
        )
        ctx.opacity = 1

        if painterly {
            ctx.opacity = scene == .sea ? 0.22 : 0.13
            ctx.stroke(
                path("M0 202 C72 184 116 211 180 196 C244 181 292 193 360 176"),
                with: .color(ArtPaint.cream),
                style: StrokeStyle(lineWidth: 1.9, lineCap: .round)
            )
            ctx.opacity = 1
            drawPaperGrain(width: 360, height: 240, count: 76, in: &ctx)
        }
    }

    // MARK: - 竖版全屏三分构图（360×780，全屏沉浸播放页专用）

    static func drawPortrait(scene: BossScene, active: Bool, painterly: Bool, time t: Double, in ctx: inout GraphicsContext) {
        switch scene {
        case .rain, .tram, .snow: drawPortraitRain(time: t, painterly: painterly, in: &ctx)
        case .sea: drawPortraitSea(time: t, painterly: painterly, in: &ctx)
        case .forest: drawPortraitForest(time: t, painterly: painterly, in: &ctx)
        case .space: drawPortraitSpace(active: active, time: t, painterly: painterly, in: &ctx)
        }

        if painterly {
            drawPaperGrain(width: 360, height: 780, count: 140, in: &ctx)
        }
    }

    private static func drawPaperGrain(width: Double, height: Double, count: Int, in ctx: inout GraphicsContext) {
        ctx.fill(
            Path(CGRect(x: 0, y: 0, width: width, height: height)),
            with: .color(Color(red: 0.96, green: 0.88, blue: 0.80).opacity(0.028))
        )
        let key = "\(Int(width))x\(Int(height))x\(count)"
        cacheLock.lock()
        let cached = grainCache[key]
        cacheLock.unlock()

        let grains: (light: Path, dark: Path)
        if let cached {
            grains = cached
        } else {
            var lightPath = Path()
            var darkPath = Path()
            for i in 0..<count {
                let seed = Double(i)
                let x = (seed * 47.13).truncatingRemainder(dividingBy: width)
                let y = (seed * 113.71).truncatingRemainder(dividingBy: height)
                let r = 0.35 + (seed.truncatingRemainder(dividingBy: 4)) * 0.13
                let rect = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
                if i.isMultiple(of: 2) {
                    lightPath.addEllipse(in: rect)
                } else {
                    darkPath.addEllipse(in: rect)
                }
            }
            grains = (lightPath, darkPath)
            cacheLock.lock()
            grainCache[key] = grains
            cacheLock.unlock()
        }

        ctx.fill(grains.light, with: .color(ArtPaint.cream.opacity(0.05)))
        ctx.fill(grains.dark, with: .color(ArtPaint.rainGround.opacity(0.035)))
    }

    // MARK: 竖版 · 雨夜木屋

    private static func drawPortraitRain(time t: Double, painterly: Bool, in ctx: inout GraphicsContext) {
        // 顶部深暮紫 -> 中段柔雾紫红 -> 底部暗紫
        ctx.fill(
            Path(CGRect(x: 0, y: 0, width: 360, height: 780)),
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: ArtPaint.rainSkyNight, location: 0.00),
                    .init(color: ArtPaint.rainSkyTop, location: 0.24),
                    .init(color: ArtPaint.rainSkyMid, location: 0.48),
                    .init(color: ArtPaint.rainSkyBot, location: 0.64),
                    .init(color: ArtPaint.rainGroundDeep, location: 1.00)
                ]),
                startPoint: CGPoint(x: 180, y: 0),
                endPoint: CGPoint(x: 180, y: 780)
            )
        )

        // 中段山后柔粉光晕
        ctx.opacity = 0.32
        ctx.fill(
            Path(ellipseIn: CGRect(x: 215 - 150, y: 365 - 110, width: 300, height: 220)),
            with: .radialGradient(
                Gradient(stops: [
                    .init(color: ArtPaint.blushMist.opacity(0.55), location: 0),
                    .init(color: ArtPaint.blushMist.opacity(0), location: 1)
                ]),
                center: CGPoint(x: 215, y: 365),
                startRadius: 0,
                endRadius: 150
            )
        )
        ctx.opacity = 1

        // 顶部夜空稀疏微星
        let stars: [(Double, Double, Double)] = [
            (46, 86, 1.0), (112, 58, 0.8), (274, 72, 1.1),
            (318, 148, 0.9), (64, 212, 0.85), (296, 254, 1.0),
            (182, 268, 0.8)
        ]
        for (x, y, r) in stars {
            ctx.fill(
                Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                with: .color(ArtPaint.cream.opacity(0.62))
            )
        }

        // 覆盖全天空的纤细雨丝（不会被放大成粗线条）
        let rainPhase1 = cycle(t, 2.8)
        var rain1 = ctx
        rain1.translateBy(x: 0, y: -10 + 26 * rainPhase1)
        rain1.opacity = 0.16 + 0.22 * rainPhase1
        rain1.stroke(
            path("M36 48 l-7 22 M94 96 l-7 22 M162 42 l-7 22 M238 82 l-7 22 M310 56 l-7 22 M52 178 l-7 22 M128 214 l-7 22 M214 196 l-7 22 M296 172 l-7 22 M34 294 l-7 22 M116 322 l-7 22 M268 308 l-7 22 M334 282 l-7 22"),
            with: .color(ArtPaint.cream),
            style: StrokeStyle(lineWidth: 1.05, lineCap: .round)
        )
        let rainPhase2 = cycle(t + 1.4, 3.4)
        var rain2 = ctx
        rain2.translateBy(x: 4, y: -14 + 30 * rainPhase2)
        rain2.opacity = 0.12 + 0.16 * rainPhase2
        rain2.stroke(
            path("M70 132 l-6 18 M194 128 l-6 18 M282 120 l-6 18 M88 262 l-6 18 M174 292 l-6 18 M316 232 l-6 18 M48 368 l-6 18 M232 356 l-6 18"),
            with: .color(ArtPaint.blushMist),
            style: StrokeStyle(lineWidth: 1.2, lineCap: .round)
        )

        // 中段山峦 + 完整不裁切的木屋（y: 335 ~ 485）
        var mid = ctx
        mid.translateBy(x: 0, y: 278)
        mid.fill(path("M0 146 L68 82 L122 137 L194 62 L272 139 L320 95 L360 139 V218 H0Z"), with: .color(ArtPaint.rainMtnBack))
        mid.fill(path("M0 171 L88 114 L148 164 L236 107 L319 164 L360 139 V222 H0Z"), with: .color(ArtPaint.rainMtnFront))
        if painterly {
            var wash = mid
            wash.translateBy(x: 2, y: 1)
            wash.opacity = 0.10
            wash.fill(path("M0 146 L68 82 L122 137 L194 62 L272 139 L320 95 L360 139 V218 H0Z"), with: .color(ArtPaint.blushMist))
        }
        drawRainCabin(at: CGPoint(x: 204, y: 128), painterly: painterly, in: &mid)

        // 下半区深暮紫大地（平稳托住底部橘子胶囊、倒计时与控件）
        ctx.fill(
            path("M0 478 C72 462 116 486 180 473 C244 460 292 470 360 456 V780 H0Z"),
            with: .linearGradient(
                Gradient(colors: [ArtPaint.rainGround, ArtPaint.rainGroundDeep]),
                startPoint: CGPoint(x: 180, y: 456),
                endPoint: CGPoint(x: 180, y: 780)
            )
        )
        ctx.opacity = 0.14
        ctx.stroke(
            path("M0 478 C72 462 116 486 180 473 C244 460 292 470 360 456"),
            with: .color(ArtPaint.cream),
            style: StrokeStyle(lineWidth: 1.6, lineCap: .round)
        )
        ctx.opacity = 1
    }

    // MARK: 竖版 · 清晨海边

    private static func drawPortraitSea(time t: Double, painterly: Bool, in ctx: inout GraphicsContext) {
        // 上半区温暖香槟晨光 -> 暮色粉 -> 柔雾熏衣草地平线
        ctx.fill(
            Path(CGRect(x: 0, y: 0, width: 360, height: 460)),
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: ArtPaint.seaSkyLight, location: 0.00),
                    .init(color: ArtPaint.seaSkyTop, location: 0.44),
                    .init(color: ArtPaint.seaSkyMid, location: 0.76),
                    .init(color: ArtPaint.seaSkyBot, location: 1.00)
                ]),
                startPoint: CGPoint(x: 180, y: 0),
                endPoint: CGPoint(x: 180, y: 440)
            )
        )

        // 中右方柔雾杏白圆月（避开顶部标题区，落在视野黄金位置）
        let moonCenter = CGPoint(x: 272, y: 318)
        ctx.opacity = 0.42
        ctx.fill(
            Path(ellipseIn: CGRect(x: moonCenter.x - 46, y: moonCenter.y - 46, width: 92, height: 92)),
            with: .radialGradient(
                Gradient(colors: [ArtPaint.cream.opacity(0.92), ArtPaint.cream.opacity(0)]),
                center: moonCenter,
                startRadius: 10,
                endRadius: 46
            )
        )
        ctx.opacity = 0.96
        ctx.fill(Path(ellipseIn: CGRect(x: moonCenter.x - 24, y: moonCenter.y - 24, width: 48, height: 48)), with: .color(ArtPaint.cream))
        ctx.opacity = 0.24
        ctx.fill(Path(ellipseIn: CGRect(x: moonCenter.x - 32, y: moonCenter.y - 30, width: 48, height: 48)), with: .color(ArtPaint.seaMoonShade))
        ctx.opacity = 1

        // 完整海面（y: 392 一直平顺过渡到 780 深暮紫海，底部控件清晰无压迫）
        let sea = path("M0 398 C68 386 112 405 180 394 C248 384 298 398 360 390 V780 H0Z")
        ctx.fill(
            sea,
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: ArtPaint.seaBodyTop, location: 0.00),
                    .init(color: ArtPaint.seaBodyMid, location: 0.24),
                    .init(color: ArtPaint.seaBodyBot, location: 0.56),
                    .init(color: ArtPaint.seaBodyDeep, location: 1.00)
                ]),
                startPoint: CGPoint(x: 180, y: 386),
                endPoint: CGPoint(x: 180, y: 780)
            )
        )

        // 霞光色带与柔和海浪
        var waveLayer = ctx
        waveLayer.translateBy(x: 0, y: 272)
        waveLayer.opacity = 0.28
        waveLayer.fill(
            path("M-8 145 C65 132 118 151 185 139 C250 128 304 143 368 132 V166 C294 175 244 158 177 169 C108 180 52 164 -8 177 Z"),
            with: .color(ArtPaint.champagne)
        )
        waveLayer.opacity = 0.20
        waveLayer.fill(
            path("M-8 174 C70 158 125 181 193 168 C260 155 307 176 368 160 V199 C300 208 245 190 179 201 C110 212 49 196 -8 208 Z"),
            with: .color(ArtPaint.blushMist)
        )

        let waveOffset = 8 * sin(2 * .pi * t / 14)
        var waves = waveLayer
        waves.translateBy(x: waveOffset, y: 0)
        waves.opacity = 0.22
        waves.stroke(path("M-20 151 c40 -15 68 14 108 0 s68 14 108 0 68 14 108 0 68 14 108 0 68 14 108 0"), with: .color(ArtPaint.cream), style: StrokeStyle(lineWidth: 4.8, lineCap: .round))
        waves.opacity = 0.72
        waves.stroke(path("M-20 151 c40 -15 68 14 108 0 s68 14 108 0 68 14 108 0 68 14 108 0 68 14 108 0"), with: .color(ArtPaint.cream), style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
        waves.opacity = 0.54
        waves.stroke(path("M-30 175 c46 -12 74 12 120 0 s74 12 120 0 74 12 120 0 74 12 120 0"), with: .color(ArtPaint.champagne), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
        waves.opacity = 0.36
        waves.stroke(path("M-10 202 c38 -11 66 10 104 0 s66 10 104 0 66 10 104 0 66 10 104 0"), with: .color(ArtPaint.cream), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))
        // 月下波光
        waves.opacity = 0.44
        waves.stroke(path("M232 98 c14 3 28 3 44 0 M216 112 c26 4 50 4 76 0 M202 126 c38 5 72 5 106 0"), with: .color(ArtPaint.cream), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
    }

    // MARK: 竖版 · 林间书桌

    private static func drawPortraitForest(time t: Double, painterly: Bool, in ctx: inout GraphicsContext) {
        // 顶部浅雾纸绿（保证深色标题清晰）-> 中段复古雾苔绿
        ctx.fill(
            Path(CGRect(x: 0, y: 0, width: 360, height: 780)),
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: ArtPaint.forestSkyLight, location: 0.00),
                    .init(color: ArtPaint.forestSkyTop, location: 0.36),
                    .init(color: ArtPaint.forestSkyBot, location: 0.58),
                    .init(color: ArtPaint.forestGroundDeep, location: 1.00)
                ]),
                startPoint: CGPoint(x: 180, y: 0),
                endPoint: CGPoint(x: 180, y: 780)
            )
        )

        // 中段松林与萤火虫
        var mid = ctx
        mid.translateBy(x: 0, y: 278)
        drawForest(time: t, painterly: painterly, in: &mid)

        // 下半区深林地
        ctx.fill(
            path("M0 478 C72 462 116 486 180 473 C244 460 292 470 360 456 V780 H0Z"),
            with: .linearGradient(
                Gradient(colors: [ArtPaint.forestGround, ArtPaint.forestGroundDeep]),
                startPoint: CGPoint(x: 180, y: 456),
                endPoint: CGPoint(x: 180, y: 780)
            )
        )
        ctx.opacity = 0.14
        ctx.stroke(
            path("M0 478 C72 462 116 486 180 473 C244 460 292 470 360 456"),
            with: .color(ArtPaint.cream),
            style: StrokeStyle(lineWidth: 1.6, lineCap: .round)
        )
        ctx.opacity = 1
    }

    // MARK: 竖版 · 深空静舱

    private static func drawPortraitSpace(active: Bool, time t: Double, painterly: Bool, in ctx: inout GraphicsContext) {
        ctx.fill(
            Path(CGRect(x: 0, y: 0, width: 360, height: 780)),
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: ArtPaint.spaceSkyBot, location: 0.00),
                    .init(color: ArtPaint.spaceSkyTop, location: 0.44),
                    .init(color: ArtPaint.spaceGround, location: 1.00)
                ]),
                startPoint: CGPoint(x: 180, y: 0),
                endPoint: CGPoint(x: 180, y: 780)
            )
        )

        // 顶部柔和微星
        let upperStars: [(Double, Double, Double)] = [
            (48, 72, 1.0), (144, 54, 0.8), (288, 88, 1.1),
            (318, 174, 0.85), (72, 198, 0.9), (244, 236, 0.8)
        ]
        for (index, star) in upperStars.enumerated() {
            let (x, y, r) = star
            let pulse = 0.44 + 0.42 * (0.5 + 0.5 * sin(t * 1.1 + Double(index) * 1.6))
            ctx.opacity = pulse
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(ArtPaint.cream))
        }
        ctx.opacity = 1

        // 完整星轨与香槟核心星球落在中段（y ≈ 380）
        var mid = ctx
        mid.translateBy(x: 0, y: 268)
        drawSpace(active: active, time: t, painterly: painterly, in: &mid)

        ctx.opacity = 0.72
        ctx.fill(
            path("M0 510 C84 494 140 516 210 502 C276 490 318 500 360 488 V780 H0Z"),
            with: .color(ArtPaint.spaceGround)
        )
        ctx.opacity = 1
    }

    // MARK: - 场景元素绘制（横/竖复用）

    private static func drawRainCabin(at origin: CGPoint, painterly: Bool, in ctx: inout GraphicsContext) {
        var cabin = ctx
        cabin.translateBy(x: origin.x, y: origin.y)
        cabin.fill(
            Path(ellipseIn: CGRect(x: -10, y: 14, width: 72, height: 72)),
            with: .radialGradient(
                Gradient(colors: [ArtPaint.apricotGlow.opacity(0.42), ArtPaint.apricotGlow.opacity(0)]),
                center: CGPoint(x: 26, y: 49),
                startRadius: 4,
                endRadius: 36
            )
        )
        cabin.fill(path("M0 25 L42 0 L87 25 V76 H0 Z"), with: .color(ArtPaint.rainCabin))
        cabin.stroke(path("M0 25 L42 0 L87 25 V76 H0 Z"), with: .color(ArtPaint.rainCabinStroke), style: StrokeStyle(lineWidth: 1.2))
        cabin.stroke(path("M-8 27 L42 -5 L95 27"), with: .color(ArtPaint.rainRoof), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        if painterly {
            cabin.opacity = 0.24
            cabin.stroke(path("M-7 28 L42 -4 L94 28"), with: .color(ArtPaint.cream), style: StrokeStyle(lineWidth: 3.4, lineCap: .round))
            cabin.opacity = 1
        }
        cabin.opacity = 0.96
        cabin.fill(Path(CGRect(x: 17, y: 39, width: 18, height: 20)), with: .color(ArtPaint.apricotGlow))
        cabin.opacity = 1
        cabin.stroke(path("M26 39 V59 M17 49 H35"), with: .color(ArtPaint.rainWindowCross), style: StrokeStyle(lineWidth: 1))
        cabin.fill(Path(CGRect(x: 56, y: 42, width: 15, height: 34)), with: .color(ArtPaint.rainDoor))
        cabin.stroke(Path(CGRect(x: 56, y: 42, width: 15, height: 34)), with: .color(ArtPaint.rainCabinStroke), style: StrokeStyle(lineWidth: 1))
        cabin.fill(path("M69 3 V-16 H77 V9 Z"), with: .color(ArtPaint.rainCabin))
        cabin.stroke(path("M69 3 V-16 H77 V9 Z"), with: .color(ArtPaint.rainCabinStroke), style: StrokeStyle(lineWidth: 1))
    }

    private static func drawRain(time t: Double, painterly: Bool, in ctx: inout GraphicsContext) {
        for (x, y, r) in [(48.0, 43.0, 1.1), (98.0, 28.0, 0.85), (184.0, 50.0, 1.0), (304.0, 30.0, 0.9)] {
            ctx.fill(
                Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                with: .color(ArtPaint.cream.opacity(0.85))
            )
        }

        ctx.fill(path("M0 146 L68 82 L122 137 L194 62 L272 139 L320 95 L360 139 V202 H0Z"), with: .color(ArtPaint.rainMtnBack))
        ctx.fill(path("M0 171 L88 114 L148 164 L236 107 L319 164 L360 139 V207 H0Z"), with: .color(ArtPaint.rainMtnFront))
        if painterly {
            var wash = ctx
            wash.translateBy(x: 2, y: 1)
            wash.opacity = 0.12
            wash.fill(path("M0 146 L68 82 L122 137 L194 62 L272 139 L320 95 L360 139 V202 H0Z"), with: .color(ArtPaint.blushMist))
            wash.opacity = 0.10
            wash.fill(path("M0 171 L88 114 L148 164 L236 107 L319 164 L360 139 V207 H0Z"), with: .color(ArtPaint.champagne))
        }

        let rainPhase = cycle(t, 2.8)
        var rain = ctx
        rain.translateBy(x: 0, y: -8 + 22 * rainPhase)
        rain.opacity = 0.22 + 0.28 * rainPhase
        rain.stroke(
            path("M30 24 l-8 20 M68 12 l-8 20 M115 47 l-8 20 M156 17 l-8 20 M214 26 l-8 20 M257 6 l-8 20 M318 55 l-8 20 M341 16 l-8 20 M43 81 l-8 20 M278 74 l-8 20"),
            with: .color(ArtPaint.cream),
            style: StrokeStyle(lineWidth: painterly ? 1.15 : 1, lineCap: .round)
        )
        if painterly {
            var softRain = ctx
            let secondPhase = cycle(t + 1.35, 3.45)
            softRain.translateBy(x: 3, y: -13 + 26 * secondPhase)
            softRain.opacity = 0.16 + 0.18 * secondPhase
            softRain.stroke(
                path("M17 42 l-5 14 M52 17 l-7 18 M91 60 l-6 17 M137 28 l-6 16 M190 9 l-7 18 M235 55 l-6 15 M296 21 l-6 18 M353 70 l-7 17 M104 93 l-5 14 M242 88 l-6 16"),
                with: .color(ArtPaint.blushMist),
                style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
            )
        }

        drawRainCabin(at: CGPoint(x: 208, y: 132), painterly: painterly, in: &ctx)

        ctx.opacity = 0.55
        ctx.stroke(
            path("M33 215 c56 -15 97 -12 147 -4 c55 9 102 4 180 -12"),
            with: .color(ArtPaint.rainHill),
            style: StrokeStyle(lineWidth: 1.2)
        )
        ctx.opacity = 1
    }

    private static func drawSea(time t: Double, painterly: Bool, in ctx: inout GraphicsContext) {
        ctx.opacity = 0.34
        ctx.fill(
            Path(ellipseIn: CGRect(x: 267 - 36, y: 54 - 36, width: 72, height: 72)),
            with: .radialGradient(
                Gradient(colors: [ArtPaint.cream.opacity(0.85), ArtPaint.cream.opacity(0)]),
                center: CGPoint(x: 267, y: 54),
                startRadius: 8,
                endRadius: 36
            )
        )
        ctx.opacity = 0.94
        ctx.fill(Path(ellipseIn: CGRect(x: 267 - 24, y: 54 - 24, width: 48, height: 48)), with: .color(ArtPaint.cream))
        ctx.opacity = 0.30
        ctx.fill(Path(ellipseIn: CGRect(x: 258 - 24, y: 48 - 24, width: 48, height: 48)), with: .color(ArtPaint.seaMoonShade))
        ctx.opacity = 1

        let sea = path("M0 128 C68 115 112 135 180 124 C248 113 298 128 360 119 V240 H0Z")
        ctx.fill(
            sea,
            with: .linearGradient(
                Gradient(colors: [ArtPaint.seaBodyTop, ArtPaint.seaBodyMid, ArtPaint.seaBodyBot]),
                startPoint: CGPoint(x: 180, y: 118),
                endPoint: CGPoint(x: 180, y: 240)
            )
        )
        ctx.opacity = painterly ? 0.32 : 0.24
        ctx.fill(
            path("M-8 145 C65 132 118 151 185 139 C250 128 304 143 368 132 V166 C294 175 244 158 177 169 C108 180 52 164 -8 177 Z"),
            with: .color(ArtPaint.champagne)
        )
        ctx.opacity = painterly ? 0.24 : 0.18
        ctx.fill(
            path("M-8 174 C70 158 125 181 193 168 C260 155 307 176 368 160 V199 C300 208 245 190 179 201 C110 212 49 196 -8 208 Z"),
            with: .color(ArtPaint.blushMist)
        )
        ctx.opacity = 1

        let waveOffset = 8 * sin(2 * .pi * t / 14)
        var waves = ctx
        waves.translateBy(x: waveOffset, y: 0)
        if painterly {
            waves.opacity = 0.22
            waves.stroke(path("M-20 151 c40 -15 68 14 108 0 s68 14 108 0 68 14 108 0 68 14 108 0 68 14 108 0"), with: .color(ArtPaint.cream), style: StrokeStyle(lineWidth: 5.0, lineCap: .round))
            waves.opacity = 0.16
            waves.stroke(path("M-30 174 c46 -12 74 12 120 0 s74 12 120 0 74 12 120 0 74 12 120 0"), with: .color(ArtPaint.champagne), style: StrokeStyle(lineWidth: 4.0, lineCap: .round))
        }
        waves.opacity = 0.72
        waves.stroke(path("M-20 151 c40 -15 68 14 108 0 s68 14 108 0 68 14 108 0 68 14 108 0 68 14 108 0"), with: .color(ArtPaint.cream), style: StrokeStyle(lineWidth: painterly ? 1.8 : 1.5, lineCap: .round))
        waves.opacity = 0.56
        waves.stroke(path("M-30 173 c46 -12 74 12 120 0 s74 12 120 0 74 12 120 0 74 12 120 0"), with: .color(ArtPaint.champagne), style: StrokeStyle(lineWidth: painterly ? 1.3 : 1, lineCap: .round))
        waves.opacity = 0.42
        waves.stroke(path("M-10 197 c38 -11 66 10 104 0 s66 10 104 0 66 10 104 0 66 10 104 0"), with: .color(ArtPaint.cream), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
        waves.opacity = 0.46
        waves.stroke(path("M222 91 c16 4 30 4 46 0 M205 105 c29 5 54 5 82 0 M188 120 c42 6 78 6 116 0"), with: .color(ArtPaint.cream), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
        if painterly {
            waves.opacity = 0.48
            waves.stroke(
                path("M37 145 l9 1 M126 157 l12 -1 M232 143 l8 1 M61 180 l11 1 M181 177 l8 -1 M280 188 l12 0"),
                with: .color(ArtPaint.cream),
                style: StrokeStyle(lineWidth: 2.0, lineCap: .round)
            )
        }
    }

    private static func drawForest(time t: Double, painterly: Bool, in ctx: inout GraphicsContext) {
        ctx.opacity = painterly ? 0.14 : 0.10
        ctx.stroke(path("M0 84 c68 20 116 -19 180 0 c67 20 111 -14 180 2"), with: .color(ArtPaint.cream), style: StrokeStyle(lineWidth: 18))
        ctx.opacity = 1

        ctx.opacity = 0.85
        ctx.stroke(
            path("M42 210 V74 M93 213 V38 M151 211 V87 M221 211 V48 M292 209 V70 M330 214 V27"),
            with: .color(ArtPaint.forestTrunk),
            style: StrokeStyle(lineWidth: painterly ? 2.6 : 2.2, lineCap: .round)
        )
        ctx.opacity = 1

        let trees: [(CGFloat, CGFloat, CGFloat, CGFloat, Color)] = [
            (42, 24, 68, 104, ArtPaint.forestPineAlt),
            (93, 0, 88, 135, ArtPaint.forestPine),
            (151, 43, 76, 116, ArtPaint.forestPineWarm),
            (221, 6, 96, 140, ArtPaint.forestPine),
            (292, 27, 82, 122, ArtPaint.forestPineAlt),
            (330, -8, 90, 143, ArtPaint.forestPine)
        ]
        for (x, y, w, h, baseTone) in trees {
            let crown = softPine(x, y, w, h)
            ctx.fill(
                crown,
                with: .linearGradient(
                    Gradient(colors: [
                        ArtPaint.forestPineStroke.opacity(0.65),
                        baseTone,
                        Color(red: 0.22, green: 0.26, blue: 0.24)
                    ]),
                    startPoint: CGPoint(x: x - w * 0.2, y: y),
                    endPoint: CGPoint(x: x + w * 0.25, y: y + h)
                )
            )
            ctx.stroke(
                crown,
                with: .color(ArtPaint.cream.opacity(0.22)),
                style: StrokeStyle(lineWidth: 1.0, lineJoin: .round)
            )
        }

        let flies: [(Double, Double, Double)] = [(66, 157, 2.0), (174, 133, 1.7), (259, 163, 1.9), (316, 123, 1.4)]
        for (index, fly) in flies.enumerated() {
            let (baseX, baseY, r) = fly
            let dx = painterly ? sin(t * 0.55 + Double(index) * 1.8) * 5 : 0
            let dy = painterly ? cos(t * 0.42 + Double(index) * 1.3) * 4 : 0
            let pulse = 0.40 + 0.60 * (0.5 + 0.5 * sin(t * 1.4 + Double(index) * 1.7))
            let x = baseX + dx
            let y = baseY + dy
            let halo = 8 + r * 2.4
            ctx.fill(
                Path(ellipseIn: CGRect(x: x - halo, y: y - halo, width: halo * 2, height: halo * 2)),
                with: .radialGradient(
                    Gradient(colors: [ArtPaint.apricotGlow.opacity(pulse * 0.46), ArtPaint.apricotGlow.opacity(0)]),
                    center: CGPoint(x: x, y: y),
                    startRadius: 0,
                    endRadius: halo
                )
            )
            ctx.fill(
                Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                with: .color(ArtPaint.cream.opacity(0.65 + pulse * 0.35))
            )
        }

        ctx.opacity = painterly ? 0.14 : 0.10
        ctx.stroke(path("M11 186 c77 15 132 -11 199 0 c62 10 98 3 150 -6"), with: .color(ArtPaint.champagne), style: StrokeStyle(lineWidth: 9, lineCap: .round))
        if painterly {
            ctx.opacity = 0.08
            ctx.stroke(path("M-8 171 c70 13 126 -8 193 2 c65 10 112 1 181 -7"), with: .color(ArtPaint.cream), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        }
        ctx.opacity = 1
    }

    private static func drawSpace(active: Bool, time t: Double, painterly: Bool, in ctx: inout GraphicsContext) {
        let stars: [(Double, Double, Double)] = [(38, 39, 1), (74, 93, 0.8), (135, 31, 1.2), (299, 110, 1), (329, 45, 0.7), (214, 19, 0.8)]
        for (index, star) in stars.enumerated() {
            let (x, y, r) = star
            let pulse = painterly ? 0.46 + 0.44 * (0.5 + 0.5 * sin(t * 1.2 + Double(index) * 1.4)) : 0.72
            if painterly && index.isMultiple(of: 2) {
                let halo = r * 5
                ctx.fill(
                    Path(ellipseIn: CGRect(x: x - halo, y: y - halo, width: halo * 2, height: halo * 2)),
                    with: .radialGradient(
                        Gradient(colors: [ArtPaint.cream.opacity(pulse * 0.28), ArtPaint.cream.opacity(0)]),
                        center: CGPoint(x: x, y: y),
                        startRadius: 0,
                        endRadius: halo
                    )
                )
            }
            ctx.opacity = pulse
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(ArtPaint.cream))
        }
        ctx.opacity = 1

        let spin = active ? 2 * .pi * cycle(t, 18) : 0
        var orbits = ctx
        orbits.translateBy(x: 180, y: 115)
        orbits.rotate(by: .radians(spin))
        for (rx, ry, base, opacity) in [(115.0, 45.0, -16.0, 0.30), (86.0, 86.0, 32.0, 0.20), (52.0, 104.0, 65.0, 0.20)] {
            var one = orbits
            one.rotate(by: .degrees(base))
            let orbit = Path(ellipseIn: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2))
            if painterly {
                one.opacity = opacity * 0.55
                one.stroke(orbit, with: .color(ArtPaint.blushMist), style: StrokeStyle(lineWidth: 4.0, lineCap: .round))
                one.opacity = opacity + 0.18
                one.stroke(orbit, with: .color(ArtPaint.champagne), style: StrokeStyle(lineWidth: 1.15, lineCap: .round))
                one.opacity = 0.72
                for j in 0..<4 {
                    let angle = Double(j) * 1.73 + Double(base) * 0.02
                    let x = cos(angle) * rx
                    let y = sin(angle) * ry
                    let r = j.isMultiple(of: 2) ? 1.7 : 1.1
                    one.fill(
                        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                        with: .color(j.isMultiple(of: 2) ? ArtPaint.cream : ArtPaint.champagne)
                    )
                }
            } else {
                one.opacity = opacity
                one.stroke(orbit, with: .color(ArtPaint.champagne), style: StrokeStyle(lineWidth: 1))
            }
        }

        if painterly {
            ctx.opacity = 0.18
            ctx.fill(Path(ellipseIn: CGRect(x: 180 - 39, y: 115 - 35, width: 82, height: 73)), with: .color(ArtPaint.blushMist))
        }
        ctx.opacity = 0.92
        ctx.fill(
            Path(ellipseIn: CGRect(x: 180 - 47, y: 115 - 47, width: 94, height: 94)),
            with: .radialGradient(
                Gradient(stops: [
                    .init(color: ArtPaint.cream.opacity(0.76), location: 0),
                    .init(color: ArtPaint.champagne.opacity(0.34), location: 0.40),
                    .init(color: ArtPaint.blushMist.opacity(0), location: 1)
                ]),
                center: CGPoint(x: 180, y: 115),
                startRadius: 0,
                endRadius: 47
            )
        )
        ctx.opacity = 0.84
        ctx.fill(Path(ellipseIn: CGRect(x: 180 - 18, y: 115 - 18, width: 36, height: 36)), with: .color(ArtPaint.champagne))
        ctx.opacity = 0.90
        ctx.fill(Path(ellipseIn: CGRect(x: 180 - 9, y: 115 - 9, width: 18, height: 18)), with: .color(ArtPaint.cream))
        ctx.opacity = 1

        if painterly {
            ctx.opacity = 0.24
            ctx.fill(Path(ellipseIn: CGRect(x: 286 - 10, y: 82 - 9, width: 20, height: 18)), with: .color(ArtPaint.apricotGlow))
            ctx.opacity = 1
        }
        ctx.fill(Path(ellipseIn: CGRect(x: 286 - 5, y: 82 - 5, width: 10, height: 10)), with: .color(ArtPaint.apricotGlow))
    }
}
