#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

namespace {

struct RainLens {
    float2 q;
    float mask;
    float rim;
    float phase;
};

static inline float rainHash(float2 p) {
    float3 p3 = fract(float3(p.xyx) * float3(0.1031f, 0.1030f, 0.0973f));
    p3 += dot(p3, p3.yzx + 33.33f);
    return fract((p3.x + p3.y) * p3.z);
}

static inline RainLens rainShape(float2 delta, float2 axes, float seed) {
    float2 q = delta / axes;
    q.x += 0.065f * sin(q.y * 3.0f + seed * 6.0f);
    q.x *= 1.0f + 0.10f * clamp(-q.y, -1.0f, 1.0f);
    float radius = length(q);
    float edge = max(0.055f, 0.66f / min(axes.x, axes.y));
    return RainLens{q, 1.0f - smoothstep(1.0f - edge, 1.0f + edge, radius), radius, seed};
}

static inline RainLens rainPinned(float2 pos, float2 grid, float salt, float maxR) {
    float2 id = floor(pos / grid);
    float2 cell = fract(pos / grid) * grid;
    float a = rainHash(id + salt);
    float b = rainHash(id + salt + 11.4f);
    float r = 0.62f + pow(max(0.0f, a), 3.5f) * maxR;
    float2 center = mix(float2(maxR + 1.0f), grid - float2(maxR + 1.0f), float2(rainHash(id + salt + 27.0f), b));
    float2 d = cell - center;
    d.x += d.y * 0.16f * (a - 0.5f);
    return rainShape(d, float2(r, r * (0.81f + 0.70f * b)), a);
}

static inline RainLens rainRunner(
    float2 pos,
    float2 grid,
    float salt,
    float speed,
    float uTime,
    thread float &wake,
    thread float &threadMask
) {
    float column = floor(pos.x / grid.x);
    float offset = rainHash(float2(column, salt));
    float t = uTime * speed + offset * 29.0f;
    float travel = t + 0.51f * sin(t * 0.91f + offset * 5.0f) + 0.20f * sin(t * 2.43f + offset * 2.0f);
    float2 shifted = float2(pos.x, pos.y - travel * grid.y * 0.36f + offset * 785.0f);
    float2 id = floor(shifted / grid);
    float2 cell = fract(shifted / grid) * grid;
    float a = rainHash(id + salt);
    float b = rainHash(id + salt + 8.75f);
    float h = grid.y * 0.76f;
    float dy = cell.y - h;
    float centerX = (0.19f + 0.62f * a) * grid.x;
    float path = centerX + 3.0f * sin(pos.y * 0.037f + b * 11.0f) + 1.45f * sin(pos.y * 0.082f + offset * 5.0f);
    float dx = cell.x - path;
    float r = 2.0f + 3.9f * b;
    float behind = smoothstep(-h, -h * 0.61f, dy) * (1.0f - smoothstep(-r, r * 0.25f, dy));
    wake = behind * exp(-dx * dx / (r * r * 1.32f));
    threadMask = behind * exp(-dx * dx / (0.4f + 1.7f * b)) * (0.45f + 0.55f * cos(dy * 0.027f));
    RainLens head = rainShape(float2(dx, dy), float2(r, r * (1.26f + 0.68f * b)), a);

    float gap = 9.0f + 9.0f * a;
    float lane = floor(dy / gap);
    float particle = rainHash(float2(lane + id.y * 29.0f, column + salt));
    float beadR = (0.55f + particle * 1.7f) * behind;
    float2 bead = float2(dx + (particle - 0.5f) * 2.1f, (fract(dy / gap) - 0.45f) * gap);
    RainLens tail = rainShape(bead, float2(max(0.1f, beadR), max(0.1f, beadR * 1.25f)), particle);
    tail.mask *= behind * step(0.22f, particle);
    if (tail.mask > head.mask) return tail;
    return head;
}

static inline float rainAirborne(float2 pos, float2 cellSize, float speed, float salt, float uTime) {
    float2 k = float2(pos.x + pos.y * 0.182f, pos.y);
    float col = floor(k.x / cellSize.x);
    k.y += rainHash(float2(col, salt)) * 555.0f - uTime * speed;
    float2 id = floor(k / cellSize);
    float2 q = fract(k / cellSize) * cellSize;
    float v = rainHash(id + salt);
    float center = (0.1f + 0.8f * rainHash(id + salt + 4.0f)) * cellSize.x;
    float along = (q.y - cellSize.y * 0.5f) / (cellSize.y * (0.11f + 0.21f * v));
    return (1.0f - smoothstep(0.08f, 0.80f + v * 0.25f, abs(q.x - center)))
        * max(0.0f, 1.0f - along * along)
        * (0.19f + 0.81f * v);
}

static inline half4 sampleClamped(SwiftUI::Layer layer, float2 pt, float2 size) {
    float2 clamped = clamp(pt, float2(0.5f), max(float2(0.5f), size - 0.5f));
    return layer.sample(clamped);
}

} // namespace

/// Renders three parallax rain planes outside the window plus pinned and running refracting droplets on the glass.
[[stitchable]] half4 rainWindow(
    float2 position,
    SwiftUI::Layer layer,
    float2 size,
    float time,
    float intensity,
    float warmth
) {
    half4 sharpSample = sampleClamped(layer, position, size);
    float3 sharp = float3(sharpSample.rgb);
    bool isCompact = size.x < 220.0f;

    float3 base = sharp;
    if (!isCompact) {
        float3 b0 = float3(sampleClamped(layer, position + float2(-0.85f, -0.85f), size).rgb);
        float3 b1 = float3(sampleClamped(layer, position + float2( 0.85f, -0.85f), size).rgb);
        float3 b2 = float3(sampleClamped(layer, position + float2(-0.85f,  0.85f), size).rgb);
        float3 b3 = float3(sampleClamped(layer, position + float2( 0.85f,  0.85f), size).rgb);
        float3 soft = (b0 + b1 + b2 + b3) * 0.25f;
        base = mix(soft, sharp, 0.62f);
    }

    float coordScale = isCompact ? 1.95f : 1.45f;
    float2 p = position * coordScale;

    float rain = rainAirborne(p, float2(6.0f, 36.0f), 323.0f, 12.0f, time) * 0.075f
        + rainAirborne(p + 31.0f, float2(12.0f, 60.0f), 482.0f, 42.0f, time) * 0.12f
        + rainAirborne(p + 68.0f, float2(24.0f, 94.0f), 656.0f, 71.0f, time) * 0.11f;
    rain *= clamp(intensity, 0.35f, 1.2f);

    float2 normPos = position / max(size, float2(1.0f));
    float light = 0.56f
        + 0.36f * exp(-length((normPos - float2(0.55f, 0.56f)) / float2(0.42f, 0.28f)))
        + 0.18f * smoothstep(0.45f, 0.88f, normPos.y);
    float3 rainTint = mix(float3(0.74f, 0.82f, 0.88f), float3(0.88f, 0.82f, 0.80f), clamp(warmth, 0.0f, 1.0f));
    base += rain * light * rainTint;

    float wake1 = 0.0f, thread1 = 0.0f, wake2 = 0.0f, thread2 = 0.0f;
    RainLens moving = rainRunner(p, float2(110.0f, 247.0f), 79.0f, 0.35f, time, wake1, thread1);
    RainLens other = rainRunner(p + float2(43.0f, 31.0f), float2(163.0f, 334.0f), 102.0f, 0.218f, time, wake2, thread2);

    RainLens lens = rainPinned(p + 7.5f, float2(37.0f, 31.0f), 35.0f, 3.92f);
    if (!isCompact) {
        RainLens fine = rainPinned(p, float2(13.0f, 12.0f), 17.0f, 1.53f);
        if (fine.mask > lens.mask) {
            lens = fine;
        }
    }
    lens.mask *= 1.0f - max(wake1, wake2);
    if (moving.mask > lens.mask) lens = moving;
    if (other.mask > lens.mask) lens = other;

    float threadMask = max(thread1, thread2);
    if (threadMask > 0.001f) {
        float3 clearBehind = float3(sampleClamped(layer, position + float2(1.8f, 0.6f), size).rgb) * 1.05f;
        base = mix(base, clearBehind, threadMask * 0.52f);
    }

    if (lens.mask > 0.001f) {
        float2 q = lens.q;
        float radius = min(1.0f, lens.rim);
        float2 refractDelta = clamp(
            -q * float2(26.0f, 32.0f) * (0.72f + 0.58f * radius),
            float2(-38.0f, -46.0f),
            float2(38.0f, 46.0f)
        );
        float3 refracted = float3(sampleClamped(layer, position + refractDelta, size).rgb);

        float topRim = pow(max(0.0f, 1.0f - abs(radius - 0.77f) * 4.8f), 1.5f)
            * smoothstep(0.08f, 1.0f, -q.y + 0.26f * q.x);
        float lowRim = pow(max(0.0f, 1.0f - abs(radius - 0.82f) * 6.0f), 1.5f)
            * smoothstep(0.05f, 0.95f, q.y - 0.27f * q.x);
        float2 specVec = (q - float2(-0.29f, -0.49f)) * float2(1.1f, 1.65f);
        float reflection = exp(-dot(specVec, specVec) * 26.0f);

        float3 glass = mix(base, refracted, 0.72f) * (0.98f - 0.42f * pow(max(0.0f, radius), 2.1f));
        float3 topColor = mix(float3(0.29f, 0.33f, 0.33f), float3(0.33f, 0.31f, 0.30f), warmth);
        float3 lowColor = mix(float3(0.32f, 0.33f, 0.29f), float3(0.34f, 0.31f, 0.28f), warmth);
        float3 specColor = mix(float3(0.42f, 0.46f, 0.44f), float3(0.46f, 0.44f, 0.41f), warmth);
        glass += topColor * topRim + lowColor * lowRim + specColor * reflection;
        base = mix(base, glass, lens.mask * 0.91f);
    }

    return half4(half3(saturate(base) * float(sharpSample.a)), sharpSample.a);
}
