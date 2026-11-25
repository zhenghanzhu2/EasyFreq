import AppKit
import CoreGraphics
import Foundation

struct SeededRNG {
    var state: UInt64
    init(seed: UInt64) { self.state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }
    mutating func nextUInt64() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func nextCGFloat() -> CGFloat {
        CGFloat(Double(nextUInt64() >> 11) / Double(1 << 53))
    }
    mutating func range(_ lo: CGFloat, _ hi: CGFloat) -> CGFloat {
        lo + (hi - lo) * nextCGFloat()
    }
}

func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
    CGColor(srgbRed: r / 255.0, green: g / 255.0, blue: b / 255.0, alpha: a)
}

let W = 1024
let H = 1024

let heroPath = "/Users/lobleu7/Downloads/EasyFreq-新版首页副本/轻松频率/Artwork/Cats/Mikan/Poses/KittenHero.png"
let heroCG = NSImage(contentsOfFile: heroPath)!.cgImage(forProposedRect: nil, context: nil, hints: nil)!

// Extract KittenHero alpha map (top-down row 0..1023) for genuine 3D ear-in-front occlusion!
var heroRGBA = [UInt8](repeating: 0, count: W * H * 4)
do {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let c = CGContext(data: &heroRGBA, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.draw(heroCG, in: CGRect(x: 0, y: 0, width: W, height: H))
}

func makeTopDownContext(width: Int = W, height: Int = H) -> CGContext {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high
    ctx.translateBy(x: 0, y: CGFloat(height))
    ctx.scaleBy(x: 1, y: -1)
    return ctx
}

/// Punches out pixels where Mikan's real ear sits IN FRONT of an accessory inside a polygon region!
func applyEarForegroundOcclusion(_ cgImage: CGImage, earBoxes: [(xMin: Int, xMax: Int, yMin: Int, yMax: Int, slopeLeft: Bool)]) -> CGImage {
    var data = [UInt8](repeating: 0, count: W * H * 4)
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: &data, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: W, height: H))

    for box in earBoxes {
        for y in max(0, box.yMin)..<min(H, box.yMax) {
            for x in max(0, box.xMin)..<min(W, box.xMax) {
                let idx = (y * W + x) * 4
                guard data[idx + 3] > 0 else { continue }
                // Exclude central forehead crown (only mask true ear triangles!)
                if box.slopeLeft {
                    // Left ear triangle: x < 395 - (y - 230)*0.15
                    if Double(x) > 392.0 - Double(max(0, 220 - y)) * 0.28 { continue }
                } else {
                    // Right ear triangle: x > 548 + (200 - y)*0.12
                    if Double(x) < 552.0 + Double(max(0, 195 - y)) * 0.22 { continue }
                }
                let catA = CGFloat(heroRGBA[idx + 3]) / 255.0
                if catA > 0.15 {
                    let keep = max(0.0, 1.0 - min(1.0, (catA - 0.15) / 0.65))
                    data[idx + 0] = UInt8(CGFloat(data[idx + 0]) * keep)
                    data[idx + 1] = UInt8(CGFloat(data[idx + 1]) * keep)
                    data[idx + 2] = UInt8(CGFloat(data[idx + 2]) * keep)
                    data[idx + 3] = UInt8(CGFloat(data[idx + 3]) * keep)
                }
            }
        }
    }
    return ctx.makeImage()!
}

func savePNG(_ cgImage: CGImage, to path: String) throws {
    let rep = NSBitmapImageRep(cgImage: cgImage)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "SkinGen", code: 1)
    }
    try data.write(to: URL(fileURLWithPath: path))
}

func drawFiberStroke(_ ctx: CGContext, from p0: CGPoint, control pc: CGPoint, to p1: CGPoint, width: CGFloat, color: CGColor) {
    ctx.saveGState()
    let p = CGMutablePath()
    p.move(to: p0)
    p.addQuadCurve(to: p1, control: pc)
    ctx.addPath(p)
    ctx.setStrokeColor(color)
    ctx.setLineWidth(width)
    ctx.setLineCap(.round)
    ctx.strokePath()
    ctx.restoreGState()
}

func drawSoftDab(_ ctx: CGContext, center: CGPoint, rx: CGFloat, ry: CGFloat, angle: CGFloat = 0, innerColor: CGColor, outerColor: CGColor? = nil) {
    ctx.saveGState()
    ctx.translateBy(x: center.x, y: center.y)
    ctx.rotate(by: angle)
    ctx.scaleBy(x: rx, y: ry)
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let clearMatch: CGColor = outerColor ?? innerColor.copy(alpha: 0.0)!
    if let grad = CGGradient(colorsSpace: cs, colors: [innerColor, clearMatch] as CFArray, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(grad, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1.0, options: [])
    }
    ctx.restoreGState()
}

func fillLinearGradient(_ ctx: CGContext, path: CGPath, colors: [CGColor], locations: [CGFloat], start: CGPoint, end: CGPoint) {
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    if let grad = CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: locations) {
        ctx.drawLinearGradient(grad, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    ctx.restoreGState()
}

// ============================================================================
// 1. skin_forestScarf.png — Plump Cozy Hand-Knitted Forest Muffler
// ============================================================================
func renderForestScarf() -> CGImage {
    let ctx = makeTopDownContext()
    var rng = SeededRNG(seed: 1011)

    ctx.saveGState()
    ctx.translateBy(x: 534, y: 486)
    ctx.rotate(by: -4.5 * .pi / 180.0)

    // Warm roasted-chestnut contact shadow onto chest fur
    drawSoftDab(ctx, center: CGPoint(x: 4, y: 42), rx: 178, ry: 52, innerColor: rgba(96, 46, 14, 0.38))
    drawSoftDab(ctx, center: CGPoint(x: 56, y: 104), rx: 68, ry: 90, angle: -0.15, innerColor: rgba(88, 42, 12, 0.32))

    // Back hanging knit tail
    let backTail = CGMutablePath()
    backTail.move(to: CGPoint(x: 6, y: 14))
    backTail.addCurve(to: CGPoint(x: 40, y: 136), control1: CGPoint(x: 16, y: 60), control2: CGPoint(x: 24, y: 104))
    backTail.addQuadCurve(to: CGPoint(x: -22, y: 130), control: CGPoint(x: 10, y: 144))
    backTail.addCurve(to: CGPoint(x: -30, y: 12), control1: CGPoint(x: -28, y: 90), control2: CGPoint(x: -30, y: 48))
    backTail.closeSubpath()
    fillLinearGradient(
        ctx, path: backTail,
        colors: [rgba(54, 88, 56), rgba(78, 118, 78), rgba(46, 76, 50)],
        locations: [0.0, 0.55, 1.0],
        start: CGPoint(x: -20, y: 12), end: CGPoint(x: 28, y: 136)
    )

    // Plump chunky C-shaped knit muffler hugging neck
    let collar = CGMutablePath()
    collar.move(to: CGPoint(x: -164, y: -28))
    collar.addCurve(
        to: CGPoint(x: 164, y: -24),
        control1: CGPoint(x: -78, y: 20),
        control2: CGPoint(x: 78, y: 22)
    )
    collar.addQuadCurve(to: CGPoint(x: 172, y: 24), control: CGPoint(x: 188, y: 0))
    collar.addCurve(
        to: CGPoint(x: -170, y: 20),
        control1: CGPoint(x: 86, y: 72),
        control2: CGPoint(x: -86, y: 70)
    )
    collar.addQuadCurve(to: CGPoint(x: -164, y: -28), control: CGPoint(x: -188, y: -4))
    collar.closeSubpath()

    fillLinearGradient(
        ctx, path: collar,
        colors: [
            rgba(154, 194, 138), // warm golden-sage sunlit ridge
            rgba(98, 144, 96),   // rich sage wool
            rgba(62, 102, 66),   // forest green core
            rgba(40, 68, 44)     // deep cozy underside
        ],
        locations: [0.0, 0.36, 0.76, 1.0],
        start: CGPoint(x: 40, y: -28),
        end: CGPoint(x: -15, y: 66)
    )

    ctx.saveGState()
    ctx.addPath(collar)
    ctx.clip()
    drawSoftDab(ctx, center: CGPoint(x: 98, y: -4), rx: 105, ry: 34, innerColor: rgba(244, 248, 204, 0.46))
    // Horizontal cable-knit twist ridge in the middle of muffler
    let midTwist = CGMutablePath()
    midTwist.move(to: CGPoint(x: -165, y: -2))
    midTwist.addCurve(to: CGPoint(x: 165, y: 2), control1: CGPoint(x: -75, y: 46), control2: CGPoint(x: 75, y: 48))
    ctx.addPath(midTwist)
    ctx.setStrokeColor(rgba(36, 62, 40, 0.32))
    ctx.setLineWidth(4.5)
    ctx.strokePath()

    for idx in -17...17 {
        let t = CGFloat(idx) / 17.0
        let cx = t * 162.0
        let archY = (1.0 - t * t) * 32.0
        let groove = CGMutablePath()
        groove.move(to: CGPoint(x: cx - 2, y: -28 + archY * 0.65))
        groove.addQuadCurve(to: CGPoint(x: cx - 3, y: 32 + archY), control: CGPoint(x: cx + 4, y: 4 + archY))
        ctx.addPath(groove)
        ctx.setStrokeColor(rgba(32, 58, 38, 0.40))
        ctx.setLineWidth(2.6)
        ctx.strokePath()

        for row in 0..<6 {
            let ry = -19.0 + archY * 0.70 + CGFloat(row) * 9.0
            drawFiberStroke(ctx, from: CGPoint(x: cx - 4.0, y: ry), control: CGPoint(x: cx - 1.2, y: ry + 5.0), to: CGPoint(x: cx + 0.5, y: ry + 7.2), width: 2.3, color: rgba(202, 230, 182, idx > -2 ? 0.48 : 0.28))
            drawFiberStroke(ctx, from: CGPoint(x: cx + 4.2, y: ry), control: CGPoint(x: cx + 1.5, y: ry + 5.0), to: CGPoint(x: cx - 0.3, y: ry + 7.2), width: 2.0, color: rgba(164, 202, 150, 0.36))
        }
    }
    drawSoftDab(ctx, center: CGPoint(x: 0, y: -16), rx: 142, ry: 20, innerColor: rgba(74, 42, 16, 0.32))
    ctx.restoreGState()

    // Front cozy scarf tail
    let frontTail = CGMutablePath()
    frontTail.move(to: CGPoint(x: 24, y: 8))
    frontTail.addCurve(to: CGPoint(x: 102, y: 146), control1: CGPoint(x: 62, y: 50), control2: CGPoint(x: 92, y: 102))
    frontTail.addQuadCurve(to: CGPoint(x: 30, y: 154), control: CGPoint(x: 66, y: 160))
    frontTail.addCurve(to: CGPoint(x: 4, y: 18), control1: CGPoint(x: 18, y: 108), control2: CGPoint(x: 8, y: 58))
    frontTail.closeSubpath()

    ctx.saveGState()
    ctx.translateBy(x: -6, y: 8)
    ctx.addPath(frontTail)
    ctx.setFillColor(rgba(36, 52, 34, 0.38))
    ctx.fillPath()
    ctx.restoreGState()

    fillLinearGradient(
        ctx, path: frontTail,
        colors: [rgba(146, 186, 134), rgba(92, 138, 92), rgba(56, 94, 62)],
        locations: [0.0, 0.55, 1.0],
        start: CGPoint(x: 78, y: 14), end: CGPoint(x: 24, y: 150)
    )

    ctx.saveGState()
    ctx.addPath(frontTail)
    ctx.clip()
    for (stripeOffset, lw) in [(0.0 as CGFloat, 8.5 as CGFloat), (15.0, 5.0)] {
        let st = CGMutablePath()
        st.move(to: CGPoint(x: 12, y: 114 + stripeOffset))
        st.addQuadCurve(to: CGPoint(x: 102, y: 106 + stripeOffset), control: CGPoint(x: 58, y: 118 + stripeOffset))
        ctx.addPath(st)
        ctx.setStrokeColor(rgba(250, 241, 220, 0.94))
        ctx.setLineWidth(lw)
        ctx.strokePath()
    }
    for col in 0..<7 {
        let u = CGFloat(col) / 6.0
        for r in 0..<12 {
            let v = CGFloat(r) / 11.0
            let px = 14 + u * 60 + v * 18
            let py = 22 + v * 118
            drawFiberStroke(ctx, from: CGPoint(x: px - 2.5, y: py), control: CGPoint(x: px, y: py + 5), to: CGPoint(x: px + 2, y: py + 8), width: 1.9, color: rgba(212, 236, 192, 0.32))
        }
    }
    ctx.restoreGState()

    // Plump cozy knot
    let knot = CGMutablePath()
    knot.addRoundedRect(in: CGRect(x: 2, y: -10, width: 56, height: 50), cornerWidth: 22, cornerHeight: 22)
    fillLinearGradient(
        ctx, path: knot,
        colors: [rgba(158, 198, 146), rgba(96, 142, 96), rgba(52, 86, 56)],
        locations: [0.0, 0.5, 1.0],
        start: CGPoint(x: 48, y: -10), end: CGPoint(x: 10, y: 40)
    )
    ctx.saveGState()
    ctx.addPath(knot)
    ctx.clip()
    for k in 0..<8 {
        let ky = -6.0 + CGFloat(k) * 6.5
        drawFiberStroke(ctx, from: CGPoint(x: 6, y: ky), control: CGPoint(x: 30, y: ky + 5), to: CGPoint(x: 54, y: ky - 1), width: 2.4, color: rgba(212, 236, 192, 0.40))
    }
    ctx.restoreGState()

    // Yarn fringe tassels
    for f in 0..<10 {
        let u = CGFloat(f) / 9.0
        let fx = 33.0 + u * 65.0
        let fy = 152.0 - u * 7.0
        let dx = rng.range(-4, 7)
        let len = rng.range(14, 22)
        drawFiberStroke(ctx, from: CGPoint(x: fx, y: fy - 2), control: CGPoint(x: fx + dx * 0.5, y: fy + len * 0.5), to: CGPoint(x: fx + dx, y: fy + len), width: 3.6, color: rgba(242, 228, 202, 0.95))
        drawFiberStroke(ctx, from: CGPoint(x: fx + 1, y: fy - 2), control: CGPoint(x: fx + dx * 0.6, y: fy + len * 0.5), to: CGPoint(x: fx + dx + 1, y: fy + len - 1), width: 1.5, color: rgba(255, 251, 240, 0.88))
    }

    // Fluffy mohair halo + white chin fur overlapping top rim!
    for _ in 0..<260 {
        let t = rng.range(-1.0, 1.0)
        let bx = t * 168.0
        let archY = (1.0 - t * t) * 32.0
        let topEdge = rng.nextCGFloat() < 0.58
        let by = (topEdge ? -22.0 + archY * 0.65 : 28.0 + archY) + rng.range(-3, 3)
        let ang = (topEdge ? .pi * 0.5 : .pi * 0.5) + rng.range(-0.65, 0.65)
        let l = rng.range(6, 15)
        if topEdge && abs(t) < 0.70 {
            // Mikan's white chin fur brushing DOWN over the top rim of the scarf!
            drawFiberStroke(ctx, from: CGPoint(x: bx, y: by - 6), control: CGPoint(x: bx + cos(ang) * l * 0.4, y: by + 2), to: CGPoint(x: bx + rng.range(-4, 4), y: by + l * 0.7), width: rng.range(1.4, 2.4), color: rgba(255, 250, 240, rng.range(0.45, 0.82)))
        } else {
            drawFiberStroke(ctx, from: CGPoint(x: bx, y: by), control: CGPoint(x: bx + rng.range(-4, 4), y: by + rng.range(-6, 6)), to: CGPoint(x: bx + rng.range(-8, 8), y: by + (topEdge ? -9 : 9)), width: rng.range(1.1, 2.0), color: rgba(206, 232, 188, rng.range(0.30, 0.62)))
        }
    }

    ctx.restoreGState()
    return ctx.makeImage()!
}

// ============================================================================
// 2. skin_sageHeadphones.png — Retro Sage Headphones (Behind-Ear 3D Wrap!)
// ============================================================================
func renderSageHeadphones() -> CGImage {
    let ctx = makeTopDownContext()
    var rng = SeededRNG(seed: 2022)

    ctx.saveGState()
    ctx.translateBy(x: 506, y: 262)
    ctx.rotate(by: -8.5 * .pi / 180.0)

    // Soft crown shadow where padded band hugs top of head between ears
    drawSoftDab(ctx, center: CGPoint(x: -6, y: -124), rx: 98, ry: 22, innerColor: rgba(96, 48, 12, 0.30))

    // Brushed brass telescopic sliders
    for side in [-1.0, 1.0] as [CGFloat] {
        let rod = CGMutablePath()
        rod.move(to: CGPoint(x: side * 190, y: -52))
        rod.addQuadCurve(to: CGPoint(x: side * 214, y: 12), control: CGPoint(x: side * 210, y: -22))
        ctx.saveGState()
        ctx.addPath(rod)
        ctx.setStrokeColor(rgba(164, 114, 54))
        ctx.setLineWidth(12)
        ctx.setLineCap(.round)
        ctx.strokePath()
        ctx.addPath(rod)
        ctx.setStrokeColor(rgba(250, 226, 172, 0.90))
        ctx.setLineWidth(4.5)
        ctx.strokePath()
        ctx.restoreGState()
    }

    // Thick stitched cream-leather headband arching over crown (ears will cleanly occlude sides!)
    let bandOuter = CGMutablePath()
    bandOuter.move(to: CGPoint(x: -196, y: -46))
    bandOuter.addCurve(
        to: CGPoint(x: 196, y: -46),
        control1: CGPoint(x: -138, y: -198),
        control2: CGPoint(x: 138, y: -198)
    )
    bandOuter.addCurve(
        to: CGPoint(x: 176, y: -32),
        control1: CGPoint(x: 192, y: -38),
        control2: CGPoint(x: 184, y: -32)
    )
    bandOuter.addCurve(
        to: CGPoint(x: -176, y: -32),
        control1: CGPoint(x: 124, y: -164),
        control2: CGPoint(x: -124, y: -164)
    )
    bandOuter.closeSubpath()

    fillLinearGradient(
        ctx, path: bandOuter,
        colors: [rgba(255, 250, 238), rgba(238, 222, 198), rgba(192, 168, 140)],
        locations: [0.0, 0.55, 1.0],
        start: CGPoint(x: 24, y: -180), end: CGPoint(x: -12, y: -36)
    )

    let stitchPath = CGMutablePath()
    stitchPath.move(to: CGPoint(x: -184, y: -41))
    stitchPath.addCurve(to: CGPoint(x: 184, y: -41), control1: CGPoint(x: -130, y: -184), control2: CGPoint(x: 130, y: -184))
    ctx.saveGState()
    ctx.addPath(stitchPath)
    ctx.setStrokeColor(rgba(158, 130, 98, 0.58))
    ctx.setLineWidth(2.2)
    ctx.setLineDash(phase: 0, lengths: [5, 4])
    ctx.strokePath()
    ctx.restoreGState()

    // Plump 3D sage-green earcups hugging Mikan's fluffy cheeks right below ear bases
    for side in [-1.0, 1.0] as [CGFloat] {
        ctx.saveGState()
        ctx.translateBy(x: side * 214, y: 38)
        ctx.rotate(by: side * -0.15)

        drawSoftDab(ctx, center: CGPoint(x: -side * 20, y: 4), rx: 42, ry: 74, innerColor: rgba(98, 48, 14, 0.42))

        // Plush cream memory-foam cushion
        let cushionRect = CGRect(x: side < 0 ? -12 : -30, y: -60, width: 42, height: 120)
        let cushion = CGPath(roundedRect: cushionRect, cornerWidth: 21, cornerHeight: 21, transform: nil)
        fillLinearGradient(
            ctx, path: cushion,
            colors: [rgba(252, 243, 226), rgba(226, 208, 182), rgba(176, 150, 122)],
            locations: [0.0, 0.6, 1.0],
            start: CGPoint(x: 0, y: -60), end: CGPoint(x: 0, y: 60)
        )

        // Plump matte sage-celadon painted dome shell
        let shellRect = CGRect(x: side < 0 ? -50 : -8, y: -66, width: 58, height: 132)
        let shell = CGPath(roundedRect: shellRect, cornerWidth: 29, cornerHeight: 29, transform: nil)
        fillLinearGradient(
            ctx, path: shell,
            colors: [
                rgba(176, 212, 168),
                rgba(116, 160, 116),
                rgba(72, 110, 76),
                rgba(46, 74, 50)
            ],
            locations: [0.0, 0.38, 0.78, 1.0],
            start: CGPoint(x: 12, y: -66), end: CGPoint(x: -12, y: 66)
        )

        ctx.saveGState()
        ctx.addPath(shell)
        ctx.clip()
        let shellMidX: CGFloat = side < 0 ? -21 : 21
        drawSoftDab(ctx, center: CGPoint(x: shellMidX + 4, y: -30), rx: 24, ry: 40, innerColor: rgba(242, 252, 218, 0.56))
        for _ in 0..<55 {
            let gy = rng.range(-58, 58)
            let gx = shellMidX + rng.range(-20, 20)
            drawFiberStroke(ctx, from: CGPoint(x: gx, y: gy - 5), control: CGPoint(x: gx + 1, y: gy), to: CGPoint(x: gx, y: gy + 5), width: 1.5, color: rgba(255, 250, 235, rng.range(0.07, 0.18)))
        }
        ctx.restoreGState()

        let ringMidX: CGFloat = side < 0 ? -25 : 25
        let accentOval = CGPath(ellipseIn: CGRect(x: ringMidX - 11, y: -32, width: 22, height: 64), transform: nil)
        ctx.saveGState()
        ctx.addPath(accentOval)
        ctx.setStrokeColor(rgba(244, 214, 156, 0.88))
        ctx.setLineWidth(2.8)
        ctx.strokePath()
        ctx.restoreGState()

        let brassCap = CGPath(ellipseIn: CGRect(x: ringMidX - 7, y: -7, width: 14, height: 14), transform: nil)
        fillLinearGradient(ctx, path: brassCap, colors: [rgba(255, 238, 190), rgba(178, 128, 64)], locations: [0, 1], start: CGPoint(x: ringMidX, y: -7), end: CGPoint(x: ringMidX, y: 7))

        // Cheek fur overlapping inner cushion edge so earcups nestle INSIDE Mikan's fluffy fur!
        let innerEdgeX: CGFloat = side < 0 ? 20 : -20
        for _ in 0..<48 {
            let fy = rng.range(-52, 52)
            let fx = innerEdgeX + rng.range(-4, 4)
            let dir: CGFloat = side < 0 ? -1.0 : 1.0
            let len = rng.range(9, 19)
            drawFiberStroke(
                ctx,
                from: CGPoint(x: fx - dir * 5, y: fy),
                control: CGPoint(x: fx + dir * len * 0.5, y: fy + rng.range(-3, 3)),
                to: CGPoint(x: fx + dir * len, y: fy + rng.range(-6, 6)),
                width: rng.range(1.4, 2.4),
                color: side > 0 ? rgba(255, 236, 192, rng.range(0.45, 0.82)) : rgba(242, 172, 98, rng.range(0.42, 0.78))
            )
        }
        ctx.restoreGState()
    }

    ctx.restoreGState()

    // Apply genuine 3D ear occlusion: headband passes BEHIND Mikan's left & right pink ears!
    return applyEarForegroundOcclusion(
        ctx.makeImage()!,
        earBoxes: [
            (xMin: 255, xMax: 392, yMin: 80, yMax: 235, slopeLeft: true),
            (xMin: 552, xMax: 720, yMin: 15, yMax: 195, slopeLeft: false)
        ]
    )
}

// ============================================================================
// 3. skin_rainBucketHat.png — Cozy Buttercup Rain Bucket Hat (Ears Poking Out!)
// ============================================================================
func renderRainBucketHat() -> CGImage {
    let ctx = makeTopDownContext()
    var rng = SeededRNG(seed: 3033)

    ctx.saveGState()
    ctx.translateBy(x: 474, y: 136)
    ctx.rotate(by: -10.5 * .pi / 180.0)

    drawSoftDab(ctx, center: CGPoint(x: 0, y: 48), rx: 148, ry: 32, innerColor: rgba(102, 50, 10, 0.38))

    // Plump rounded fisherman crown
    let crown = CGMutablePath()
    crown.move(to: CGPoint(x: -124, y: 20))
    crown.addCurve(to: CGPoint(x: -96, y: -68), control1: CGPoint(x: -122, y: -16), control2: CGPoint(x: -112, y: -54))
    crown.addCurve(to: CGPoint(x: 96, y: -68), control1: CGPoint(x: -46, y: -88), control2: CGPoint(x: 46, y: -88))
    crown.addCurve(to: CGPoint(x: 124, y: 20), control1: CGPoint(x: 112, y: -54), control2: CGPoint(x: 122, y: -16))
    crown.closeSubpath()

    fillLinearGradient(
        ctx, path: crown,
        colors: [
            rgba(255, 236, 136),
            rgba(248, 200, 70),
            rgba(218, 152, 34),
            rgba(176, 110, 18)
        ],
        locations: [0.0, 0.42, 0.80, 1.0],
        start: CGPoint(x: 90, y: -78), end: CGPoint(x: -100, y: 20)
    )

    ctx.saveGState()
    ctx.addPath(crown)
    ctx.clip()
    drawSoftDab(ctx, center: CGPoint(x: 52, y: -42), rx: 70, ry: 42, innerColor: rgba(255, 250, 204, 0.52))
    // Subtle vertical panel seam lines
    for sx in [-52.0, 56.0] as [CGFloat] {
        drawFiberStroke(ctx, from: CGPoint(x: sx * 0.82, y: -74), control: CGPoint(x: sx * 0.94, y: -28), to: CGPoint(x: sx, y: 18), width: 1.8, color: rgba(168, 104, 16, 0.30))
    }
    for _ in 0..<200 {
        let tx = rng.range(-122, 122)
        let ty = rng.range(-82, 20)
        drawFiberStroke(ctx, from: CGPoint(x: tx - 4, y: ty - 2), control: CGPoint(x: tx, y: ty), to: CGPoint(x: tx + 4, y: ty + 2), width: 1.1, color: rgba(255, 248, 212, rng.range(0.09, 0.22)))
    }
    let ribbon = CGMutablePath()
    ribbon.move(to: CGPoint(x: -126, y: 4))
    ribbon.addQuadCurve(to: CGPoint(x: 126, y: 4), control: CGPoint(x: 0, y: 20))
    ribbon.addLine(to: CGPoint(x: 126, y: 21))
    ribbon.addQuadCurve(to: CGPoint(x: -126, y: 21), control: CGPoint(x: 0, y: 37))
    ribbon.closeSubpath()
    fillLinearGradient(ctx, path: ribbon, colors: [rgba(252, 243, 220), rgba(214, 194, 158)], locations: [0, 1], start: CGPoint(x: 65, y: 4), end: CGPoint(x: -65, y: 22))
    ctx.restoreGState()

    // Cute embroidered sky-blue raindrop badge on cream felt oval patch
    ctx.saveGState()
    ctx.translateBy(x: 4, y: -25)
    let felt = CGPath(ellipseIn: CGRect(x: -21, y: -24, width: 42, height: 48), transform: nil)
    fillLinearGradient(ctx, path: felt, colors: [rgba(255, 251, 238), rgba(236, 222, 194)], locations: [0, 1], start: CGPoint(x: 10, y: -24), end: CGPoint(x: -10, y: 24))
    let drop = CGMutablePath()
    drop.move(to: CGPoint(x: 0, y: -16))
    drop.addCurve(to: CGPoint(x: 12, y: 5), control1: CGPoint(x: 7, y: -5), control2: CGPoint(x: 12, y: -1))
    drop.addArc(center: CGPoint(x: 0, y: 5), radius: 12, startAngle: 0, endAngle: .pi, clockwise: false)
    drop.addCurve(to: CGPoint(x: 0, y: -16), control1: CGPoint(x: -12, y: -1), control2: CGPoint(x: -7, y: -5))
    drop.closeSubpath()
    fillLinearGradient(ctx, path: drop, colors: [rgba(148, 216, 255), rgba(68, 144, 214), rgba(42, 102, 168)], locations: [0, 0.55, 1], start: CGPoint(x: 6, y: -14), end: CGPoint(x: -6, y: 16))
    drawSoftDab(ctx, center: CGPoint(x: 4, y: 2), rx: 4, ry: 6, angle: -0.2, innerColor: rgba(244, 253, 255, 0.85))
    ctx.addPath(felt)
    ctx.setStrokeColor(rgba(196, 152, 68, 0.65))
    ctx.setLineWidth(1.6)
    ctx.setLineDash(phase: 0, lengths: [3.2, 2.4])
    ctx.strokePath()
    ctx.restoreGState()

    // Wavy relaxed fisherman brim curving over forehead
    let brim = CGMutablePath()
    brim.move(to: CGPoint(x: -164, y: 22))
    brim.addCurve(
        to: CGPoint(x: 164, y: 22),
        control1: CGPoint(x: -76, y: -4),
        control2: CGPoint(x: 76, y: -4)
    )
    brim.addQuadCurve(to: CGPoint(x: 178, y: 38), control: CGPoint(x: 184, y: 28))
    brim.addCurve(
        to: CGPoint(x: -178, y: 38),
        control1: CGPoint(x: 82, y: 68),
        control2: CGPoint(x: -82, y: 68)
    )
    brim.addQuadCurve(to: CGPoint(x: -164, y: 22), control: CGPoint(x: -184, y: 28))
    brim.closeSubpath()

    fillLinearGradient(
        ctx, path: brim,
        colors: [rgba(255, 238, 140), rgba(244, 192, 64), rgba(196, 132, 24)],
        locations: [0.0, 0.52, 1.0],
        start: CGPoint(x: 85, y: 8), end: CGPoint(x: -85, y: 58)
    )

    for offset in [0.0, 7.5] as [CGFloat] {
        let seam = CGMutablePath()
        seam.move(to: CGPoint(x: -162, y: 31 + offset * 0.6))
        seam.addCurve(to: CGPoint(x: 162, y: 31 + offset * 0.6), control1: CGPoint(x: -74, y: 52 + offset), control2: CGPoint(x: 74, y: 52 + offset))
        ctx.saveGState()
        ctx.addPath(seam)
        ctx.setStrokeColor(rgba(255, 248, 210, 0.66))
        ctx.setLineWidth(1.7)
        ctx.setLineDash(phase: 0, lengths: [4.5, 3.5])
        ctx.strokePath()
        ctx.restoreGState()
    }

    ctx.restoreGState()

    // Let only Mikan's upper ear tips poke out behind/above the brim while keeping the wide floppy fisherman brim full!
    return applyEarForegroundOcclusion(
        ctx.makeImage()!,
        earBoxes: [
            (xMin: 255, xMax: 332, yMin: 85, yMax: 150, slopeLeft: true),
            (xMin: 605, xMax: 720, yMin: 15, yMax: 118, slopeLeft: false)
        ]
    )
}

// ============================================================================
// 4. skin_daisyClip.png — Lush Botanical Chamomile Daisy Ear Clip
// ============================================================================
func renderDaisyClip() -> CGImage {
    let ctx = makeTopDownContext()
    var rng = SeededRNG(seed: 4044)

    ctx.saveGState()
    ctx.translateBy(x: 356, y: 208)
    ctx.rotate(by: -14.0 * .pi / 180.0)
    ctx.scaleBy(x: 1.15, y: 1.15)

    drawSoftDab(ctx, center: CGPoint(x: 2, y: 8), rx: 66, ry: 60, innerColor: rgba(98, 44, 10, 0.44))

    for (ang, scale, lx, ly) in [(-2.45 as CGFloat, 1.04 as CGFloat, -36.0 as CGFloat, 20.0 as CGFloat), (0.68, 0.92, 34.0, 26.0)] {
        ctx.saveGState()
        ctx.translateBy(x: lx, y: ly)
        ctx.rotate(by: ang)
        ctx.scaleBy(x: scale, y: scale)
        let leaf = CGMutablePath()
        leaf.move(to: .zero)
        leaf.addCurve(to: CGPoint(x: 54, y: 0), control1: CGPoint(x: 16, y: -23), control2: CGPoint(x: 40, y: -17))
        leaf.addCurve(to: .zero, control1: CGPoint(x: 40, y: 19), control2: CGPoint(x: 16, y: 23))
        leaf.closeSubpath()
        fillLinearGradient(ctx, path: leaf, colors: [rgba(170, 208, 136), rgba(104, 152, 88), rgba(62, 102, 56)], locations: [0, 0.55, 1], start: CGPoint(x: 44, y: -12), end: CGPoint(x: 8, y: 14))
        drawFiberStroke(ctx, from: CGPoint(x: 4, y: 0), control: CGPoint(x: 28, y: -1), to: CGPoint(x: 48, y: 0), width: 1.9, color: rgba(230, 246, 196, 0.76))
        ctx.restoreGState()
    }

    let petalCount = 12
    for pass in 0..<2 {
        for i in 0..<petalCount {
            if (i % 2) != pass { continue }
            let baseAngle = (CGFloat(i) / CGFloat(petalCount)) * .pi * 2.0 + rng.range(-0.04, 0.04)
            let pLen = rng.range(48, 56)
            let pWid = rng.range(16.5, 19.5)

            ctx.saveGState()
            ctx.rotate(by: baseAngle)
            drawSoftDab(ctx, center: CGPoint(x: 25, y: 3), rx: pLen * 0.45, ry: pWid * 0.55, innerColor: rgba(138, 90, 34, 0.22))

            let petal = CGMutablePath()
            petal.move(to: CGPoint(x: 8, y: 0))
            petal.addCurve(to: CGPoint(x: pLen, y: 0), control1: CGPoint(x: 18, y: -pWid), control2: CGPoint(x: pLen - 6, y: -pWid * 0.78))
            petal.addCurve(to: CGPoint(x: 8, y: 0), control1: CGPoint(x: pLen - 6, y: pWid * 0.78), control2: CGPoint(x: 18, y: pWid))
            petal.closeSubpath()

            let sunlit = sin(baseAngle - 0.6) > -0.2
            fillLinearGradient(
                ctx, path: petal,
                colors: [
                    rgba(242, 214, 166),
                    sunlit ? rgba(255, 253, 246) : rgba(248, 241, 228),
                    rgba(255, 255, 253)
                ],
                locations: [0.0, 0.42, 1.0],
                start: CGPoint(x: 8, y: 0), end: CGPoint(x: pLen, y: 0)
            )
            drawFiberStroke(ctx, from: CGPoint(x: 14, y: -2), control: CGPoint(x: pLen * 0.55, y: -3), to: CGPoint(x: pLen - 7, y: -1), width: 1.1, color: rgba(224, 206, 178, 0.50))
            drawFiberStroke(ctx, from: CGPoint(x: 14, y: 2.5), control: CGPoint(x: pLen * 0.55, y: 3), to: CGPoint(x: pLen - 8, y: 1.5), width: 1.0, color: rgba(224, 206, 178, 0.42))
            ctx.restoreGState()
        }
    }

    let centerDisk = CGPath(ellipseIn: CGRect(x: -20, y: -19, width: 40, height: 38), transform: nil)
    fillLinearGradient(
        ctx, path: centerDisk,
        colors: [rgba(255, 222, 92), rgba(240, 166, 32), rgba(178, 98, 12)],
        locations: [0.0, 0.58, 1.0],
        start: CGPoint(x: 8, y: -15), end: CGPoint(x: -10, y: 17)
    )
    for idx in 0..<160 {
        let r = sqrt(CGFloat(idx) / 160.0) * 18.2
        let theta = CGFloat(idx) * 2.3999632
        let px = cos(theta) * r
        let py = sin(theta) * r * 0.94
        let dotCol = (px - py > -2)
            ? rgba(255, 244, 152, rng.range(0.58, 0.95))
            : rgba(164, 88, 12, rng.range(0.48, 0.82))
        ctx.setFillColor(dotCol)
        ctx.fillEllipse(in: CGRect(x: px - 1.7, y: py - 1.7, width: 3.4, height: 3.4))
    }

    for _ in 0..<22 {
        let fx = rng.range(-36, 18)
        let fy = rng.range(28, 46)
        drawFiberStroke(ctx, from: CGPoint(x: fx - 4, y: fy + 10), control: CGPoint(x: fx, y: fy + 2), to: CGPoint(x: fx + 3, y: fy - 6), width: 1.7, color: rgba(244, 174, 96, 0.62))
    }

    ctx.restoreGState()
    return ctx.makeImage()!
}

// ============================================================================
// 5. skin_cloudSleepCap.png — Starry Fleece Nightcap (3D Behind-Right-Ear Drape!)
// ============================================================================
func renderCloudSleepCap() -> CGImage {
    let ctx = makeTopDownContext()
    var rng = SeededRNG(seed: 5055)

    // Part A: Slouchy cone + sherpa cuff (cone drapes BEHIND Mikan's right ear!)
    ctx.saveGState()
    ctx.translateBy(x: 480, y: 138)
    ctx.rotate(by: -9.5 * .pi / 180.0)

    drawSoftDab(ctx, center: CGPoint(x: 0, y: 28), rx: 122, ry: 24, innerColor: rgba(82, 42, 14, 0.36))

    let cone = CGMutablePath()
    cone.move(to: CGPoint(x: -112, y: 12))
    cone.addCurve(
        to: CGPoint(x: 98, y: -82),
        control1: CGPoint(x: -100, y: -78),
        control2: CGPoint(x: 6, y: -118)
    )
    cone.addCurve(
        to: CGPoint(x: 266, y: 108),
        control1: CGPoint(x: 192, y: -48),
        control2: CGPoint(x: 254, y: 32)
    )
    cone.addQuadCurve(to: CGPoint(x: 232, y: 118), control: CGPoint(x: 248, y: 120))
    cone.addCurve(
        to: CGPoint(x: 102, y: 8),
        control1: CGPoint(x: 204, y: 48),
        control2: CGPoint(x: 156, y: -12)
    )
    cone.closeSubpath()

    fillLinearGradient(
        ctx, path: cone,
        colors: [
            rgba(168, 194, 240),
            rgba(114, 142, 202),
            rgba(76, 100, 160),
            rgba(52, 72, 124)
        ],
        locations: [0.0, 0.42, 0.78, 1.0],
        start: CGPoint(x: 90, y: -98), end: CGPoint(x: 20, y: 74)
    )

    ctx.saveGState()
    ctx.addPath(cone)
    ctx.clip()
    drawSoftDab(ctx, center: CGPoint(x: 44, y: -58), rx: 86, ry: 36, angle: 0.25, innerColor: rgba(222, 236, 255, 0.46))
    drawFiberStroke(ctx, from: CGPoint(x: 24, y: -12), control: CGPoint(x: 88, y: -34), to: CGPoint(x: 152, y: -4), width: 4.2, color: rgba(46, 64, 114, 0.34))
    for (sx, sy, sr) in [(-28.0 as CGFloat, -38.0 as CGFloat, 8.5 as CGFloat), (46.0, -56.0, 10.0), (222.0, 56.0, 7.5)] {
        let star = CGMutablePath()
        for k in 0..<8 {
            let a = CGFloat(k) * .pi / 4.0
            let rad = (k % 2 == 0) ? sr : sr * 0.36
            let pt = CGPoint(x: sx + cos(a) * rad, y: sy + sin(a) * rad)
            if k == 0 { star.move(to: pt) } else { star.addLine(to: pt) }
        }
        star.closeSubpath()
        ctx.addPath(star)
        ctx.setFillColor(rgba(255, 236, 154, 0.92))
        ctx.fillPath()
    }
    ctx.restoreGState()

    // Thick cloud-fluffy cream sherpa wool cuff nestled between Mikan's two ears!
    for idx in 0..<13 {
        let u = CGFloat(idx) / 12.0
        let cx = -108.0 + u * 216.0
        let cy = 12.0 + (1.0 - pow((u - 0.5) * 2.0, 2)) * 13.0 + rng.range(-2, 2)
        let r = rng.range(19, 25)
        let puff = CGPath(ellipseIn: CGRect(x: cx - r, y: cy - r * 0.85, width: r * 2, height: r * 1.7), transform: nil)
        fillLinearGradient(
            ctx, path: puff,
            colors: [rgba(255, 253, 246), rgba(246, 238, 220), rgba(212, 194, 168)],
            locations: [0.0, 0.65, 1.0],
            start: CGPoint(x: cx + 6, y: cy - r), end: CGPoint(x: cx - 4, y: cy + r)
        )
    }
    for _ in 0..<150 {
        let u = rng.range(0, 1)
        let fx = -112.0 + u * 224.0
        let fy = 15.0 + rng.range(-14, 16)
        let a = rng.range(0, .pi * 2)
        let l = rng.range(5, 11)
        drawFiberStroke(ctx, from: CGPoint(x: fx, y: fy), control: CGPoint(x: fx + cos(a + 0.4) * l * 0.6, y: fy + sin(a + 0.4) * l * 0.6), to: CGPoint(x: fx + cos(a) * l, y: fy + sin(a) * l), width: 1.6, color: rgba(255, 252, 244, rng.range(0.48, 0.88)))
    }
    ctx.restoreGState()

    // Occlude cone behind Mikan's right ear so the blue cap drapes naturally BEHIND the right ear!
    let occludedCone = applyEarForegroundOcclusion(
        ctx.makeImage()!,
        earBoxes: [
            (xMin: 255, xMax: 365, yMin: 85, yMax: 215, slopeLeft: true),
            (xMin: 565, xMax: 725, yMin: 15, yMax: 195, slopeLeft: false)
        ]
    )

    // Part B: Draw the big ultra-fluffy cream pom-pom dangling IN FRONT beside right ear/cheek!
    let finalCtx = makeTopDownContext()
    finalCtx.saveGState()
    // Draw occludedCone unflipped
    finalCtx.translateBy(x: 0, y: CGFloat(H))
    finalCtx.scaleBy(x: 1, y: -1)
    finalCtx.draw(occludedCone, in: CGRect(x: 0, y: 0, width: W, height: H))
    finalCtx.restoreGState()

    finalCtx.saveGState()
    finalCtx.translateBy(x: 480, y: 138)
    finalCtx.rotate(by: -9.5 * .pi / 180.0)
    let pomCenter = CGPoint(x: 252, y: 124)
    drawSoftDab(finalCtx, center: CGPoint(x: pomCenter.x - 6, y: pomCenter.y + 6), rx: 44, ry: 44, innerColor: rgba(82, 46, 18, 0.28))
    let pomCore = CGPath(ellipseIn: CGRect(x: pomCenter.x - 35, y: pomCenter.y - 35, width: 70, height: 70), transform: nil)
    fillLinearGradient(
        finalCtx, path: pomCore,
        colors: [rgba(255, 254, 248), rgba(246, 236, 218), rgba(206, 188, 162)],
        locations: [0.0, 0.62, 1.0],
        start: CGPoint(x: pomCenter.x + 16, y: pomCenter.y - 26),
        end: CGPoint(x: pomCenter.x - 18, y: pomCenter.y + 28)
    )
    for _ in 0..<210 {
        let a = rng.range(0, .pi * 2)
        let r0 = rng.range(20, 32)
        let r1 = r0 + rng.range(8, 17)
        let p0 = CGPoint(x: pomCenter.x + cos(a) * r0, y: pomCenter.y + sin(a) * r0)
        let pc = CGPoint(x: pomCenter.x + cos(a + 0.12) * ((r0 + r1) * 0.5), y: pomCenter.y + sin(a + 0.12) * ((r0 + r1) * 0.5))
        let p1 = CGPoint(x: pomCenter.x + cos(a) * r1, y: pomCenter.y + sin(a) * r1)
        let sunlit = cos(a - 0.5) > -0.3
        drawFiberStroke(finalCtx, from: p0, control: pc, to: p1, width: rng.range(1.4, 2.5), color: sunlit ? rgba(255, 253, 245, rng.range(0.58, 0.94)) : rgba(226, 210, 186, rng.range(0.48, 0.82)))
    }
    finalCtx.restoreGState()
    return finalCtx.makeImage()!
}

// ============================================================================
// 6. skin_retroRadio.png — Substantial Warm Walnut Tabletop Speaker
// ============================================================================
func renderRetroRadio() -> CGImage {
    let ctx = makeTopDownContext()
    var rng = SeededRNG(seed: 6066)

    ctx.saveGState()
    ctx.translateBy(x: 822, y: 842)
    ctx.rotate(by: -2.2 * .pi / 180.0)
    ctx.scaleBy(x: 1.18, y: 1.18)

    drawSoftDab(ctx, center: CGPoint(x: 2, y: 68), rx: 112, ry: 24, innerColor: rgba(58, 30, 10, 0.48))

    for fx in [-68.0, 68.0] as [CGFloat] {
        let foot = CGPath(roundedRect: CGRect(x: fx - 10, y: 52, width: 20, height: 15), cornerWidth: 6, cornerHeight: 6, transform: nil)
        fillLinearGradient(ctx, path: foot, colors: [rgba(202, 150, 84), rgba(112, 70, 34)], locations: [0, 1], start: CGPoint(x: fx, y: 52), end: CGPoint(x: fx, y: 67))
    }

    let bodyOuter = CGPath(roundedRect: CGRect(x: -98, y: -64, width: 196, height: 124), cornerWidth: 26, cornerHeight: 26, transform: nil)
    fillLinearGradient(
        ctx, path: bodyOuter,
        colors: [
            rgba(190, 130, 76),
            rgba(138, 86, 46),
            rgba(94, 54, 26),
            rgba(62, 34, 16)
        ],
        locations: [0.0, 0.35, 0.78, 1.0],
        start: CGPoint(x: 42, y: -64), end: CGPoint(x: -42, y: 60)
    )

    ctx.saveGState()
    ctx.addPath(bodyOuter)
    ctx.clip()
    drawSoftDab(ctx, center: CGPoint(x: 36, y: -56), rx: 88, ry: 18, innerColor: rgba(252, 212, 152, 0.48))
    for g in 0..<28 {
        let gy = -60.0 + CGFloat(g) * 4.6
        let grain = CGMutablePath()
        grain.move(to: CGPoint(x: -102, y: gy))
        grain.addCurve(
            to: CGPoint(x: 102, y: gy + rng.range(-4, 4)),
            control1: CGPoint(x: -35, y: gy + sin(CGFloat(g) * 0.6) * 6),
            control2: CGPoint(x: 35, y: gy - cos(CGFloat(g) * 0.5) * 6)
        )
        ctx.addPath(grain)
        ctx.setStrokeColor(g % 2 == 0 ? rgba(50, 26, 10, 0.26) : rgba(218, 162, 104, 0.18))
        ctx.setLineWidth(rng.range(1.0, 2.2))
        ctx.strokePath()
    }
    ctx.restoreGState()

    let faceplate = CGPath(roundedRect: CGRect(x: -84, y: -48, width: 168, height: 94), cornerWidth: 18, cornerHeight: 18, transform: nil)
    fillLinearGradient(ctx, path: faceplate, colors: [rgba(66, 40, 20), rgba(96, 60, 32)], locations: [0, 1], start: CGPoint(x: 0, y: -48), end: CGPoint(x: 0, y: 46))

    let grilleRect = CGRect(x: -78, y: -42, width: 96, height: 82)
    let grille = CGPath(roundedRect: grilleRect, cornerWidth: 14, cornerHeight: 14, transform: nil)
    fillLinearGradient(
        ctx, path: grille,
        colors: [rgba(248, 238, 218), rgba(226, 210, 184), rgba(196, 176, 148)],
        locations: [0.0, 0.6, 1.0],
        start: CGPoint(x: -20, y: -42), end: CGPoint(x: -60, y: 40)
    )

    ctx.saveGState()
    ctx.addPath(grille)
    ctx.clip()
    drawSoftDab(ctx, center: CGPoint(x: -30, y: -1), rx: 32, ry: 32, innerColor: rgba(58, 42, 28, 0.44))
    for lx in stride(from: -78.0, through: 18.0, by: 4.5) {
        drawFiberStroke(ctx, from: CGPoint(x: lx, y: -42), control: CGPoint(x: lx, y: 0), to: CGPoint(x: lx, y: 40), width: 1.1, color: rgba(168, 146, 118, 0.36))
    }
    for ly in stride(from: -42.0, through: 40.0, by: 4.5) {
        drawFiberStroke(ctx, from: CGPoint(x: -78, y: ly), control: CGPoint(x: -30, y: ly), to: CGPoint(x: 18, y: ly), width: 1.1, color: rgba(255, 250, 238, 0.45))
    }
    ctx.restoreGState()

    let speakerRing = CGPath(ellipseIn: CGRect(x: -62, y: -33, width: 64, height: 64), transform: nil)
    ctx.saveGState()
    ctx.addPath(speakerRing)
    ctx.setStrokeColor(rgba(238, 200, 134, 0.90))
    ctx.setLineWidth(3.4)
    ctx.strokePath()
    ctx.restoreGState()

    let dialRect = CGRect(x: 26, y: -38, width: 48, height: 22)
    let dial = CGPath(roundedRect: dialRect, cornerWidth: 6, cornerHeight: 6, transform: nil)
    fillLinearGradient(ctx, path: dial, colors: [rgba(255, 246, 206), rgba(240, 208, 144)], locations: [0, 1], start: CGPoint(x: 50, y: -38), end: CGPoint(x: 50, y: -16))
    for tx in stride(from: 31.0, through: 69.0, by: 5.5) {
        drawFiberStroke(ctx, from: CGPoint(x: tx, y: -24), control: CGPoint(x: tx, y: -28), to: CGPoint(x: tx, y: -31), width: 1.1, color: rgba(92, 62, 34, 0.65))
    }
    drawFiberStroke(ctx, from: CGPoint(x: 54, y: -36), control: CGPoint(x: 54, y: -27), to: CGPoint(x: 54, y: -19), width: 1.9, color: rgba(218, 78, 52, 0.92))

    drawSoftDab(ctx, center: CGPoint(x: 34, y: -4), rx: 12, ry: 12, innerColor: rgba(146, 228, 152, 0.72))
    let gem = CGPath(ellipseIn: CGRect(x: 30, y: -8, width: 8, height: 8), transform: nil)
    fillLinearGradient(ctx, path: gem, colors: [rgba(222, 255, 216), rgba(92, 172, 98)], locations: [0, 1], start: CGPoint(x: 34, y: -8), end: CGPoint(x: 34, y: 0))

    for (kx, ky, r) in [(50.0 as CGFloat, 20.0 as CGFloat, 15.0 as CGFloat), (64.0, -4.0, 9.0)] {
        drawSoftDab(ctx, center: CGPoint(x: kx - 2, y: ky + 4), rx: r + 3, ry: r + 3, innerColor: rgba(28, 14, 6, 0.50))
        let knob = CGPath(ellipseIn: CGRect(x: kx - r, y: ky - r, width: r * 2, height: r * 2), transform: nil)
        fillLinearGradient(ctx, path: knob, colors: [rgba(255, 236, 186), rgba(208, 160, 88), rgba(138, 92, 42)], locations: [0, 0.55, 1], start: CGPoint(x: kx + r * 0.5, y: ky - r), end: CGPoint(x: kx - r * 0.5, y: ky + r))
        drawFiberStroke(ctx, from: CGPoint(x: kx, y: ky), control: CGPoint(x: kx + r * 0.35, y: ky - r * 0.35), to: CGPoint(x: kx + r * 0.65, y: ky - r * 0.65), width: 2.1, color: rgba(78, 48, 20, 0.88))
    }

    ctx.restoreGState()
    return ctx.makeImage()!
}

let outDir = "/Users/lobleu7/Downloads/EasyFreq-新版首页副本/轻松频率/Artwork/Skins"
try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

let skins: [(String, CGImage)] = [
    ("skin_sageHeadphones", renderSageHeadphones()),
    ("skin_forestScarf", renderForestScarf()),
    ("skin_rainBucketHat", renderRainBucketHat()),
    ("skin_daisyClip", renderDaisyClip()),
    ("skin_cloudSleepCap", renderCloudSleepCap()),
    ("skin_retroRadio", renderRetroRadio())
]

for (name, cg) in skins {
    let file = "\(outDir)/\(name).png"
    try savePNG(cg, to: file)
    print("Saved \(file)")
}

let cell = 512
let sheetW = cell * 3
let sheetH = cell * 2
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let sheetCtx = CGContext(
    data: nil, width: sheetW, height: sheetH,
    bitsPerComponent: 8, bytesPerRow: sheetW * 4, space: cs,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
)!
sheetCtx.interpolationQuality = .high
sheetCtx.setFillColor(rgba(224, 204, 174))
sheetCtx.fill(CGRect(x: 0, y: 0, width: sheetW, height: sheetH))

for (idx, (_, skinCG)) in skins.enumerated() {
    let col = idx % 3
    let row = 1 - (idx / 3)
    let rect = CGRect(x: col * cell + 12, y: row * cell + 12, width: cell - 24, height: cell - 24)
    sheetCtx.setFillColor(rgba(238, 224, 198))
    let card = CGPath(roundedRect: rect, cornerWidth: 24, cornerHeight: 24, transform: nil)
    sheetCtx.addPath(card)
    sheetCtx.fillPath()
    sheetCtx.draw(heroCG, in: rect)
    sheetCtx.draw(skinCG, in: rect)
}

try savePNG(sheetCtx.makeImage()!, to: "/Users/lobleu7/Downloads/EasyFreq-新版首页副本/preview_6_skins_sheet.png")
print("Updated preview_6_skins_sheet.png")
