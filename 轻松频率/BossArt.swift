import SwiftUI

// MARK: - 老板版声音场景（数据 + 插画）

enum BossSceneFilter: String, CaseIterable, Identifiable {
    case all, emotion, sleep, focus

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "全部"
        case .emotion: "情绪"
        case .sleep: "睡眠"
        case .focus: "专注"
        }
    }
}

enum BossScene: String, CaseIterable, Identifiable {
    case rain, sea, forest, space

    var id: String { rawValue }

    var name: String {
        switch self {
        case .rain: "雨夜木屋"
        case .sea: "清晨海边"
        case .forest: "林间书桌"
        case .space: "深空静舱"
        }
    }

    var english: String {
        switch self {
        case .rain: "RAINY CABIN"
        case .sea: "MORNING TIDE"
        case .forest: "FOREST DESK"
        case .space: "QUIET ORBIT"
        }
    }

    var description: String {
        switch self {
        case .rain: "窗外有雨，屋里有光。你不需要回应任何人。"
        case .sea: "让呼吸跟上浪潮，把心里的空间慢慢腾出来。"
        case .forest: "稳定、不抢注意力的背景，让思绪回到眼前这一页。"
        case .space: "把世界的音量调低，只留下缓慢运行的星轨。"
        }
    }

    var duration: String {
        switch self {
        case .rain: "3–30 分钟"
        case .sea: "5–20 分钟"
        case .forest: "25–50 分钟"
        case .space: "10–45 分钟"
        }
    }

    var layers: String {
        switch self {
        case .rain: "细雨 · 壁炉 · 远处琴声"
        case .sea: "浪潮 · 微风 · 柔和泛音"
        case .forest: "树叶 · 远鸟 · 木质低鸣"
        case .space: "低频 · 星轨 · 空间白噪"
        }
    }

    var tags: [BossSceneFilter] {
        switch self {
        case .rain: [.emotion, .sleep]
        case .sea: [.emotion]
        case .forest: [.focus]
        case .space: [.sleep, .focus]
        }
    }

    /// 场景背后映射的本地音频板块
    var categoryID: String {
        switch self {
        case .rain: "04 雨声"
        case .sea: "03 深度放松"
        case .forest: "02 专注"
        case .space: "01 睡眠"
        }
    }

    var tracks: [SoundTrack] {
        SoundTrack.all.filter { $0.category == categoryID }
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
        switch category {
        case "01 睡眠": .space
        case "02 专注": .forest
        case "04 雨声": .rain
        default: .sea
        }
    }
}

// MARK: - 场景插画（逐像素移植老板版 SVG，360×240 画布）

struct BossSceneArt: View {
    let scene: BossScene
    var active: Bool = true

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            Canvas { context, size in
                var ctx = context
                let scale = max(size.width / 360.0, size.height / 240.0)
                ctx.translateBy(x: (size.width - 360 * scale) / 2, y: (size.height - 240 * scale) / 2)
                ctx.scaleBy(x: scale, y: scale)
                BossScenePainter.draw(scene: scene, active: active, time: timeline.date.timeIntervalSince1970, in: &ctx)
            }
        }
        .clipped()
    }
}

private enum ArtPaint {
    static let bg = Color(red: 12.0 / 255, green: 49.0 / 255, blue: 10.0 / 255)      // #0c310a
    static let bgSpace = Color(red: 19.0 / 255, green: 45.0 / 255, blue: 32.0 / 255) // #132d20
    static let bgTop = Color(red: 37.0 / 255, green: 76.0 / 255, blue: 50.0 / 255)   // #254c32
    static let cream = Color(red: 1.0, green: 253.0 / 255, blue: 246.0 / 255)        // #fffdf6
    static let sage = Color(red: 213.0 / 255, green: 231.0 / 255, blue: 152.0 / 255) // #d5e798
    static let peach = Color(red: 252.0 / 255, green: 192.0 / 255, blue: 172.0 / 255)// #fcc0ac
    static let ground = Color(red: 10.0 / 255, green: 41.0 / 255, blue: 13.0 / 255)  // #0a290d
    static let mtnBack = Color(red: 24.0 / 255, green: 63.0 / 255, blue: 37.0 / 255) // #183f25
    static let mtnFront = Color(red: 16.0 / 255, green: 53.0 / 255, blue: 25.0 / 255)// #103519
    static let cabin = Color(red: 10.0 / 255, green: 37.0 / 255, blue: 16.0 / 255)   // #0a2510
    static let cabinStroke = Color(red: 110.0 / 255, green: 134.0 / 255, blue: 81.0 / 255)  // #6e8651
    static let roof = Color(red: 155.0 / 255, green: 172.0 / 255, blue: 119.0 / 255)        // #9bac77
    static let windowCross = Color(red: 109.0 / 255, green: 83.0 / 255, blue: 58.0 / 255)   // #6d533a
    static let door = Color(red: 21.0 / 255, green: 53.0 / 255, blue: 28.0 / 255)           // #15351c
    static let hill = Color(red: 87.0 / 255, green: 119.0 / 255, blue: 46.0 / 255)          // #57772e
    static let seaBody = Color(red: 22.0 / 255, green: 61.0 / 255, blue: 41.0 / 255)        // #163d29
    static let moonShade = Color(red: 42.0 / 255, green: 74.0 / 255, blue: 49.0 / 255)      // #2a4a31
    static let trunk = Color(red: 128.0 / 255, green: 150.0 / 255, blue: 104.0 / 255)       // #809668
    static let pine = Color(red: 27.0 / 255, green: 70.0 / 255, blue: 38.0 / 255)           // #1b4626
    static let pineStroke = Color(red: 111.0 / 255, green: 135.0 / 255, blue: 84.0 / 255)   // #6f8754
}

private enum BossScenePainter {
    /// 轻量 SVG 路径解析（支持 M/m L/l H/h V/v C/c S/s Z/z 与负数、省略逗号）
    private static func path(_ string: String) -> Path {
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
                // 后续坐标对为隐式 L/l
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
        return path
    }

    private static func cycle(_ t: Double, _ period: Double) -> Double {
        (t / period).truncatingRemainder(dividingBy: 1)
    }

    static func draw(scene: BossScene, active: Bool, time t: Double, in ctx: inout GraphicsContext) {
        // 背景渐变
        let bgColors: [Color] = scene == .space ? [ArtPaint.bgSpace, ArtPaint.bg] : [ArtPaint.bgTop, ArtPaint.bg]
        ctx.fill(
            Path(CGRect(x: 0, y: 0, width: 360, height: 240)),
            with: .linearGradient(
                Gradient(colors: bgColors),
                startPoint: .zero,
                endPoint: CGPoint(x: 306, y: 204)
            )
        )

        // 顶部光晕
        ctx.opacity = 0.58
        ctx.fill(
            Path(ellipseIn: CGRect(x: 270 - 108, y: 40 - 95, width: 216, height: 190)),
            with: .radialGradient(
                Gradient(stops: [
                    .init(color: ArtPaint.cream.opacity(0.72), location: 0),
                    .init(color: ArtPaint.sage.opacity(0.3), location: 0.38),
                    .init(color: ArtPaint.sage.opacity(0), location: 1)
                ]),
                center: CGPoint(x: 270, y: 40),
                startRadius: 0,
                endRadius: 108
            )
        )
        ctx.opacity = 1

        switch scene {
        case .rain: drawRain(time: t, in: &ctx)
        case .sea: drawSea(time: t, in: &ctx)
        case .forest: drawForest(time: t, in: &ctx)
        case .space: drawSpace(active: active, time: t, in: &ctx)
        }

        // 前景地面
        ctx.opacity = 0.8
        ctx.fill(
            path("M0 202 C72 184 116 211 180 196 C244 181 292 193 360 176 V240 H0Z"),
            with: .color(ArtPaint.ground)
        )
        ctx.opacity = 1
    }

    // MARK: 雨夜木屋

    private static func drawRain(time t: Double, in ctx: inout GraphicsContext) {
        // 星
        ctx.fill(path("M0 0"), with: .color(.clear))
        for (x, y, r) in [(48.0, 43.0, 1.1), (98.0, 28.0, 0.8), (184.0, 50.0, 1.0), (304.0, 30.0, 0.9)] {
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(ArtPaint.cream))
        }

        // 远山
        ctx.fill(path("M0 146 L68 82 L122 137 L194 62 L272 139 L320 95 L360 139 V202 H0Z"), with: .color(ArtPaint.mtnBack))
        ctx.fill(path("M0 171 L88 114 L148 164 L236 107 L319 164 L360 139 V207 H0Z"), with: .color(ArtPaint.mtnFront))

        // 雨丝（下落动画）
        let rainPhase = cycle(t, 2.8)
        var rain = ctx
        rain.translateBy(x: 0, y: -8 + 22 * rainPhase)
        rain.opacity = 0.2 + 0.3 * rainPhase
        rain.stroke(
            path("M30 24 l-8 20 M68 12 l-8 20 M115 47 l-8 20 M156 17 l-8 20 M214 26 l-8 20 M257 6 l-8 20 M318 55 l-8 20 M341 16 l-8 20 M43 81 l-8 20 M278 74 l-8 20"),
            with: .color(ArtPaint.sage),
            style: StrokeStyle(lineWidth: 1, lineCap: .round)
        )

        // 木屋
        var cabin = ctx
        cabin.translateBy(x: 208, y: 132)
        cabin.fill(path("M0 25 L42 0 L87 25 V76 H0 Z"), with: .color(ArtPaint.cabin))
        cabin.stroke(path("M0 25 L42 0 L87 25 V76 H0 Z"), with: .color(ArtPaint.cabinStroke), style: StrokeStyle(lineWidth: 1.2))
        cabin.stroke(path("M-8 27 L42 -5 L95 27"), with: .color(ArtPaint.roof), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        cabin.opacity = 0.92
        cabin.fill(Path(CGRect(x: 17, y: 39, width: 18, height: 20)), with: .color(ArtPaint.peach))
        cabin.opacity = 1
        cabin.stroke(path("M26 39 V59 M17 49 H35"), with: .color(ArtPaint.windowCross), style: StrokeStyle(lineWidth: 1))
        cabin.fill(Path(CGRect(x: 56, y: 42, width: 15, height: 34)), with: .color(ArtPaint.door))
        cabin.stroke(Path(CGRect(x: 56, y: 42, width: 15, height: 34)), with: .color(ArtPaint.cabinStroke), style: StrokeStyle(lineWidth: 1))
        cabin.fill(path("M69 3 V-16 H77 V9 Z"), with: .color(ArtPaint.cabin))
        cabin.stroke(path("M69 3 V-16 H77 V9 Z"), with: .color(ArtPaint.cabinStroke), style: StrokeStyle(lineWidth: 1))

        // 近景曲线
        ctx.opacity = 0.55
        ctx.stroke(
            path("M33 215 c56 -15 97 -12 147 -4 c55 9 102 4 180 -12"),
            with: .color(ArtPaint.hill),
            style: StrokeStyle(lineWidth: 1.2)
        )
        ctx.opacity = 1
    }

    // MARK: 清晨海边

    private static func drawSea(time t: Double, in ctx: inout GraphicsContext) {
        // 月
        ctx.opacity = 0.85
        ctx.fill(Path(ellipseIn: CGRect(x: 267 - 24, y: 54 - 24, width: 48, height: 48)), with: .color(ArtPaint.cream))
        ctx.opacity = 0.45
        ctx.fill(Path(ellipseIn: CGRect(x: 258 - 24, y: 48 - 24, width: 48, height: 48)), with: .color(ArtPaint.moonShade))
        ctx.opacity = 1

        // 海面
        ctx.fill(path("M0 128 C68 115 112 135 180 124 C248 113 298 128 360 119 V240 H0Z"), with: .color(ArtPaint.seaBody))

        // 浪（漂移动画）
        let waveOffset = 8 * sin(2 * .pi * t / 14)
        var waves = ctx
        waves.translateBy(x: waveOffset, y: 0)
        var style = StrokeStyle(lineWidth: 1.5, lineCap: .round)
        waves.opacity = 0.55
        waves.stroke(path("M-20 151 c40 -15 68 14 108 0 s68 14 108 0 68 14 108 0 68 14 108 0"), with: .color(ArtPaint.sage), style: style)
        waves.opacity = 0.35
        waves.stroke(path("M-30 173 c46 -12 74 12 120 0 s74 12 120 0 74 12 120 0 74 12 120 0"), with: .color(ArtPaint.cream), style: StrokeStyle(lineWidth: 1, lineCap: .round))
        waves.opacity = 0.3
        waves.stroke(path("M-10 197 c38 -11 66 10 104 0 s66 10 104 0 66 10 104 0 66 10 104 0"), with: .color(ArtPaint.sage), style: StrokeStyle(lineWidth: 1, lineCap: .round))
        waves.opacity = 0.3
        waves.stroke(path("M222 91 c16 4 30 4 46 0 M205 105 c29 5 54 5 82 0 M188 120 c42 6 78 6 116 0"), with: .color(ArtPaint.cream), style: StrokeStyle(lineWidth: 1, lineCap: .round))
        _ = style
    }

    // MARK: 林间书桌

    private static func drawForest(time t: Double, in ctx: inout GraphicsContext) {
        // 雾气
        ctx.opacity = 0.055
        ctx.stroke(path("M0 84 c68 20 116 -19 180 0 c67 20 111 -14 180 2"), with: .color(ArtPaint.sage), style: StrokeStyle(lineWidth: 18))
        ctx.opacity = 1

        // 树干
        ctx.opacity = 0.75
        ctx.stroke(
            path("M42 210 V74 M93 213 V38 M151 211 V87 M221 211 V48 M292 209 V70 M330 214 V27"),
            with: .color(ArtPaint.trunk),
            style: StrokeStyle(lineWidth: 2)
        )
        ctx.opacity = 1

        // 树冠
        for tree in ["M42 24 L8 121 H76 Z", "M93 0 L49 126 H137 Z", "M151 43 L113 151 H189 Z", "M221 6 L173 138 H269 Z", "M292 27 L251 142 H333 Z", "M330 -8 L285 126 H375 Z"] {
            ctx.fill(path(tree), with: .color(ArtPaint.pine))
            ctx.stroke(path(tree), with: .color(ArtPaint.pineStroke), style: StrokeStyle(lineWidth: 1, lineJoin: .round))
        }

        // 萤火虫（明暗动画）
        let glow = 0.35 + 0.65 * (0.5 + 0.5 * sin(2 * .pi * t / 8))
        ctx.opacity = glow
        for (x, y, r) in [(66.0, 157.0, 2.0), (174.0, 133.0, 1.6), (259.0, 163.0, 1.8), (316.0, 123.0, 1.3)] {
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(ArtPaint.sage))
        }
        ctx.opacity = 1

        // 低雾
        ctx.opacity = 0.06
        ctx.stroke(path("M11 186 c77 15 132 -11 199 0 c62 10 98 3 150 -6"), with: .color(ArtPaint.sage), style: StrokeStyle(lineWidth: 9))
        ctx.opacity = 1
    }

    // MARK: 深空静舱

    private static func drawSpace(active: Bool, time t: Double, in ctx: inout GraphicsContext) {
        // 星
        ctx.opacity = 0.7
        for (x, y, r) in [(38.0, 39.0, 1.0), (74.0, 93.0, 0.8), (135.0, 31.0, 1.2), (299.0, 110.0, 1.0), (329.0, 45.0, 0.7), (214.0, 19.0, 0.8)] {
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(ArtPaint.cream))
        }
        ctx.opacity = 1

        // 星轨（播放时旋转）
        let spin = active ? 2 * .pi * cycle(t, 18) : 0
        var orbits = ctx
        orbits.translateBy(x: 180, y: 115)
        orbits.rotate(by: .radians(spin))
        for (rx, ry, base, opacity) in [(115.0, 45.0, -16.0, 0.28), (86.0, 86.0, 32.0, 0.18), (52.0, 104.0, 65.0, 0.18)] {
            var one = orbits
            one.rotate(by: .degrees(base))
            one.opacity = opacity
            one.stroke(
                Path(ellipseIn: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2)),
                with: .color(ArtPaint.sage),
                style: StrokeStyle(lineWidth: 1)
            )
        }

        // 核心光球
        ctx.opacity = 0.9
        ctx.fill(
            Path(ellipseIn: CGRect(x: 180 - 47, y: 115 - 47, width: 94, height: 94)),
            with: .radialGradient(
                Gradient(stops: [
                    .init(color: ArtPaint.cream.opacity(0.72), location: 0),
                    .init(color: ArtPaint.sage.opacity(0.3), location: 0.38),
                    .init(color: ArtPaint.sage.opacity(0), location: 1)
                ]),
                center: CGPoint(x: 180, y: 115),
                startRadius: 0,
                endRadius: 47
            )
        )
        ctx.opacity = 0.8
        ctx.fill(Path(ellipseIn: CGRect(x: 180 - 18, y: 115 - 18, width: 36, height: 36)), with: .color(ArtPaint.sage))
        ctx.opacity = 0.85
        ctx.fill(Path(ellipseIn: CGRect(x: 180 - 9, y: 115 - 9, width: 18, height: 18)), with: .color(ArtPaint.cream))
        ctx.opacity = 1

        // 桃色小行星
        ctx.fill(Path(ellipseIn: CGRect(x: 286 - 5, y: 82 - 5, width: 10, height: 10)), with: .color(ArtPaint.peach))
    }
}
