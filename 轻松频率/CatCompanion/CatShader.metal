// CatShader.metal — 3D 奶猫风格化表面着色器（CustomMaterial Surface Shader）
// 目标：融入暖调插画风房间，消除 3D 塑料感。
// 注意：本机缺 MetalToolchain，文件暂不编入 Xcode Target；在有 Xcode Metal 组件的机器上
// 将 CatShader.metal 加入 Target 即可随默认 Metal Library 编译，函数名 catSurfaceShader。

#include <RealityKit/RealityKit.h>
using namespace realitykit;

/// sunlightBoost 经 material.custom.value.x 传入（Swift: StylizedCatMaterial），范围 0.2 ~ 1.2
[[visible]] void catSurfaceShader(surface_parameters params)
{
    surface_data_t surface = params.surface();

    // 1) 保留原手绘纹理：base_color() 已含贴图采样与 tint，直接在其上加成
    half3 base = surface.base_color();

    // 2) 哑光手绘质感：极低高光 + 高粗糙度（覆盖材质原值）
    surface.set_specular(half(0.02));
    surface.set_roughness(half(0.88));

    // 3) Fresnel 边缘高光：暖白微金，只在轮廓出现，模拟逆光绒毛
    float boost = surface.custom_parameter().x;            // sunlightBoost
    float3 V = surface.view_direction();                   // 视线方向
    float3 N = surface.normal();                           // 法线
    float fresnel = pow(1.0 - saturate(dot(normalize(N), normalize(V))), 3.0);
    half3 rimColor = half3(1.0, 0.96, 0.88);               // 暖白微金
    half3 rim = rimColor * half(fresnel * 0.55 * boost);   // boost 越高轮廓光越亮
    surface.set_base_color(saturate(base + rim));

    // 4) 阳光联动：走入光区整体微暖暖化（与房间光色温一致）
    half warmth = half(0.03 * boost);
    surface.set_base_color(half3(surface.base_color().r + warmth,
                                 surface.base_color().g + warmth * half(0.7),
                                 surface.base_color().b));
}
