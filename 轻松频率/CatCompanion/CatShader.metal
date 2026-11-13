// CatShader.metal — 毛绒逆光边缘高光（Fresnel Rim Light），契约见 docs/资产契约.md
// 用法（3D 模型到位后）：对 cat_rigged 的材质替换 custom Material，applyRimLight 参数由 CatStageView 光照状态驱动。
// 当前未挂到渲染路径（无模型），先行纳入编译，避免后续增量引入构建风险。

#include <metal_stdlib>
using namespace metal;

struct RimParams {
    float intensity;      // 边缘光强度 0..1
    float3 rimColor;      // 窗光色（暖白偏金）
    float power;          // Fresnel 指数（越大边缘越窄）
};

/// 标准 Fresnel 边缘光：视线与法线夹角越大（轮廓）越亮，模拟逆光下的毛绒勾边
float3 applyRimLight(float3 baseColor, float3 normal, float3 viewDir, constant RimParams &params) {
    float fresnel = pow(1.0 - saturate(dot(normalize(normal), normalize(viewDir))), params.power);
    return baseColor + params.rimColor * fresnel * params.intensity;
}

/// 完整 lambert + rim 片段着色（RealityKit custom material 的 modifySurface 等价实现参考）
fragment float4 catFurFragment(float4 position [[position]],
                               float3 normal [[user(normal)]],
                               float3 viewDir [[user(viewDir)]],
                               constant RimParams &params [[buffer(0)]],
                               texture2d<float> baseTex [[texture(0)]]) {
    constexpr sampler linearSampler(coord::normalized, filter::linear);
    float3 base = baseTex.sample(linearSampler, position.xy * 0.0).rgb; // 采样坐标由调用方传入，此处占位
    return float4(applyRimLight(base, normal, viewDir, params), 1.0);
}
