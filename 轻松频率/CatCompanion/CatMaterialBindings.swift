import Foundation
import RealityKit
import Metal

// MARK: - 风格化猫材质绑定（对应 CatShader.metal，契约见 docs/资产契约.md）
// 用法：模型到位后 StylizedCatMaterial.apply(to: catEntity) 替换全部材质，
// 之后每帧（或位置变化时）调 updateLightingForPosition(cat.position) 联动房间光影。

enum StylizedCatMaterial {
    /// 阳光光束多边形（房间中部的斜射光斑，单位坐标；调透视时与 RoomDebugGrid 对照微调）
    static let sunbeamPolygon: [SIMD2<Float>] = [
        [0.30, 0.55], [0.58, 0.52], [0.66, 0.80], [0.34, 0.84]
    ]

    private(set) static var sunlightBoost: Float = 0.6

    /// 世界坐标(x,z) → 单位坐标（与 RoomNavigation.worldX/worldZ 互逆）
    static func unitX(_ wx: Float) -> Float { (wx + 2) / 4 }
    static func unitY(_ wz: Float) -> Float { (wz + 1.2) / 3 }

    /// 递归把实体所有 LitMaterial 换成自定义表面着色材质（保留原 BaseColor 贴图）
    static func apply(to entity: Entity) {
        guard let device = MTLCreateSystemDefaultDevice(),
              let library = device.makeDefaultLibrary() else { return }
        apply(to: entity, device: device, library: library)
    }

    private static func apply(to entity: Entity, device: MTLDevice, library: MTLLibrary) {
        guard entity.name != "cat_contact_shadow" else { return }
        if var model = entity.components[ModelComponent.self] {
            model.materials = model.materials.map { original in
                guard let shader = try? CustomMaterial.SurfaceShader(named: "catSurfaceShader", in: library),
                      var custom = try? CustomMaterial(from: original, surfaceShader: shader)
                else { return original }
                custom.custom.value = SIMD4(sunlightBoost, 0, 0, 0)
                return custom
            }
            entity.components.set(model)
        }
        for child in entity.children { apply(to: child, device: device, library: library) }
    }

    /// 阳光区域联动：走入光束多边形平滑提亮，进入右侧阴影区平滑降低
    /// - Parameter position: 猫的世界坐标（SIMD3，y 忽略）
    static func updateLightingForPosition(_ position: SIMD3<Float>) {
        let p = SIMD2<Float>(unitX(position.x), unitY(position.z))
        let inSun = pointInPolygon(p, sunbeamPolygon)
        let target: Float = inSun ? 1.2 : 0.2
        // 平滑插值（每调用收敛 12%，连续调用即得渐变；也防单次跳变）
        sunlightBoost += (target - sunlightBoost) * 0.12
        applyBoost()
    }

    private static func applyBoost() {
        // 已应用材质的实体由 CatAvatar3DView 持有；此处广播参数
        NotificationCenter.default.post(
            name: .init("cat.sunlightBoost"), object: nil,
            userInfo: ["boost": sunlightBoost])
    }

    static func pointInPolygon(_ p: SIMD2<Float>, _ poly: [SIMD2<Float>]) -> Bool {
        var inside = false
        var j = poly.count - 1
        for i in 0..<poly.count {
            let a = poly[i], b = poly[j]
            if (a.y > p.y) != (b.y > p.y) &&
               p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }
            j = i
        }
        return inside
    }
}
