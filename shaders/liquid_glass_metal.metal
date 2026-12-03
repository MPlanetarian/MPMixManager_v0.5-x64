#include <metal_stdlib>
using namespace metal;

struct GlassUniforms {
    float4 res;       // x: width, y: height, z: time, w: aspect
    float4 themeA;    // rgb: highlight, w: cursor_x
    float4 themeB;    // rgb: accent, w: cursor_y
    float4 themeC;    // rgb: reflection, w: opacity
    float4 bezel;     // x: margin, y: radius, z: premultiplied, w: close_btn
    float4 panel0;    // x, y, w, h
    float4 panel1;    // x, y, w, h
};

struct VertexInput {
    float2 position [[attribute(0)]];
    float2 uv [[attribute(1)]];
};

struct VertexOutput {
    float4 position [[position]];
    float2 uv;
};

// Simple pseudo-random hash for liquid caustics
inline float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

// Rounded-rectangle distance field
inline float sdRoundRect(float2 p, float2 b, float r) {
    float2 d = abs(p) - b + float2(r);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0)) - r;
}

vertex VertexOutput liquid_glass_vertex(
    uint vertexID [[vertex_id]],
    constant float2 *positions [[buffer(0)]],
    constant float2 *uvs [[buffer(1)]]
) {
    VertexOutput out;
    out.position = float4(positions[vertexID], 0.0, 1.0);
    out.uv = uvs[vertexID];
    return out;
}

fragment float4 liquid_glass_fragment(
    VertexOutput in [[stage_in]],
    constant GlassUniforms &u [[buffer(0)]]
) {
    float2 frag = in.position.xy;
    float2 uv = frag / max(u.res.xy, float2(1.0, 1.0));
    float2 halfRes = u.res.xy * 0.5;
    float r = max(u.bezel.y, 16.0);
    float outer = sdRoundRect(frag - halfRes, halfRes, r);

    // Inner panel boxes
    float p0 = sdRoundRect((frag - (u.panel0.xy + u.panel0.zw * 0.5)), u.panel0.zw * 0.5, 12.0);
    float p1 = sdRoundRect((frag - (u.panel1.xy + u.panel1.zw * 0.5)), u.panel1.zw * 0.5, 12.0);
    float panelDist = min(p0, p1);
    float panel = 1.0 - smoothstep(-2.0, 0.5, panelDist);
    float panelLip = smoothstep(1.5, -0.5, abs(panelDist) - 0.7);

    // Bezel slopes and light-catching rims
    // Clear liquid glass effect: smooth specular reflections with no frosty snow stipple or speckles.
    float edge = max(-outer, 0.0);
    float bz = max(u.bezel.x, 2.0);
    float large = exp(-pow((edge - bz * 0.5) / max(bz * 0.45, 1.0), 2.0));
    float shoulder = exp(-pow((edge - bz * 0.85) / max(bz * 0.35, 0.8), 2.0));
    float hair = 1.0 - smoothstep(0.15, min(1.2, bz * 0.35), edge);

    // Refractive theme mixing (Highlight, Accent, Reflection)
    float3 hi = u.themeA.rgb;
    float3 accent = u.themeB.rgb;
    float3 refl = u.themeC.rgb;
    float3 theme = mix(hi, accent, 0.42);
    theme = mix(theme, refl, 0.20);

    // Retro Linux Memories' highlight is the flat charcoal #2d2d2d.
    float darkGlass = 1.0 - step(0.02, length(hi - float3(0.1765)));
    // Aqua gel #1A64C4. Golden Gate window: pinstripe, toolbar, traffic lights.
    float goldenGate = 1.0 - step(0.02, length(hi - float3(0.1020, 0.3922, 0.7686)));

    // Caustics & still water body
    float caust = hash21(floor(frag * 0.12) + u.res.z * 0.05);
    float caustFine = hash21(floor(frag * 0.24) - u.res.z * 0.08);
    float3 water = float3(0.92, 0.94, 0.98);
    water = mix(water, theme, 0.22);
    water += theme * (caust * 0.16 + caustFine * 0.08);

    // Panel well shading
    float3 panelCol = mix(float3(0.34, 0.36, 0.44), theme, 0.34);
    water = mix(water, panelCol, panel * 0.45);
    float3 darkWater = mix(float3(0.1765), accent, 0.05);
    water = mix(water, darkWater, darkGlass);
    if (goldenGate > 0.5) {
        float stripe = sin(frag.y * 0.85 + (caust - 0.5) * 1.6);
        stripe = smoothstep(-0.2, 0.9, stripe);
        float3 pin = float3(0.8941, 0.9333, 0.9725);
        float3 pinDeep = float3(0.7608, 0.8627, 0.9647);
        float3 macWater = mix(pin, pinDeep, stripe * 0.62);
        float grain = hash21(floor(frag * 0.5));
        macWater += (grain - 0.5) * 0.018;
        macWater += float3(0.62, 0.82, 1.0) * caustFine * 0.08;
        float3 macPanel = mix(float3(0.8471, 0.9020, 0.9569), hi, 0.12);
        macWater = mix(macWater, macPanel, panel * 0.62);
        water = macWater;
    }
    water += mix(float3(1.0), theme, 0.45) * panelLip * 0.22 * mix(1.0, 0.35, darkGlass);

    // Outer rim refraction & sloped glass highlights
    float3 col = water;
    float3 rimHi = mix(float3(1.0), float3(0.35, 0.38, 0.42), darkGlass);
    col = mix(col, mix(rimHi, theme, 0.28), large * mix(0.80, 0.28, darkGlass));
    col = mix(col, mix(theme, rimHi, 0.25), shoulder * mix(0.55, 0.22, darkGlass));
    col = mix(col, rimHi, hair * mix(1.0, 0.22, darkGlass));

    // Specular highlight from mouse cursor position
    float2 m = float2(u.themeA.w, u.themeB.w);
    float2 lp = (m - uv) * float2(max(u.res.w, 0.5), 1.0);
    float spec = pow(max(0.0, 1.0 - length(lp) * 1.8), 8.0);
    col += float3(1.0) * spec * 0.28 * large * mix(1.0, 0.25, darkGlass);

    if (goldenGate > 0.5) {
        float sheen = 1.0 - smoothstep(16.0, 48.0, frag.y);
        col = mix(col, float3(0.9725, 0.9882, 1.0), sheen * 0.40);
        float rule = exp(-pow((frag.y - 42.0) / 0.85, 2.0));
        col = mix(col, float3(0.5451, 0.6353, 0.7451), rule * 0.50);
        col = mix(col, float3(0.6200, 0.7000, 0.7800), large * 0.58);
        col = mix(col, float3(0.9300, 0.9600, 0.9900), hair * 0.72);
        float lampR = max(5.5, u.res.y * 0.0085);
        float lampGap = lampR * 2.65;
        float2 lamp0 = float2(max(18.0, u.bezel.y * 0.38), max(15.0, lampR + 7.0));
        float2 catch = float2(-lampR * 0.28, -lampR * 0.32);
        float2 c0 = lamp0;
        float2 c1 = lamp0 + float2(lampGap, 0.0);
        float2 c2 = lamp0 + float2(lampGap * 2.0, 0.0);
        float d0 = length(frag - c0);
        float d1 = length(frag - c1);
        float d2 = length(frag - c2);
        float disc0 = smoothstep(lampR + 0.7, lampR - 1.2, d0);
        float disc1 = smoothstep(lampR + 0.7, lampR - 1.2, d1);
        float disc2 = smoothstep(lampR + 0.7, lampR - 1.2, d2);
        float3 gel0 = mix(float3(0.70, 0.26, 0.24), float3(1.0), smoothstep(lampR * 0.85, 0.0, length((frag - c0) - catch)) * 0.65);
        float3 gel1 = mix(float3(0.72, 0.53, 0.13), float3(1.0), smoothstep(lampR * 0.85, 0.0, length((frag - c1) - catch)) * 0.65);
        float3 gel2 = mix(float3(0.11, 0.55, 0.18), float3(1.0), smoothstep(lampR * 0.85, 0.0, length((frag - c2) - catch)) * 0.65);
        col = mix(col, gel0, disc0);
        col = mix(col, gel1, disc1);
        col = mix(col, gel2, disc2);
    }

    // Close button badge (top right)
    if (u.bezel.w > 0.5) {
        float margin = max(u.bezel.x, 8.0);
        float2 cpos = float2(u.res.x - margin * 0.72, margin * 0.62);
        float cd = length(frag - cpos);
        float cr = margin * 0.30;
        float disc = smoothstep(cr + 0.8, cr - 1.2, cd);
        float3 discCol = mix(float3(0.98, 0.985, 1.0), theme, 0.06);
        col = mix(col, discCol, disc);
        float ring = (1.0 - smoothstep(0.15, 1.6, abs(cd - (cr - 1.0)))) * disc;
        col = mix(col, float3(1.0), ring);
        float xmark = min(
            smoothstep(4.2, 1.3, abs((frag.x - cpos.x) - (frag.y - cpos.y))),
            smoothstep(4.2, 1.3, abs((frag.x - cpos.x) + (frag.y - cpos.y)))
        );
        xmark *= smoothstep(cr * 0.58, cr * 0.20, cd);
        col = mix(col, float3(0.02, 0.02, 0.025), xmark);
    }

    // Alpha with 10% core transparency reduction and dynamic breathing modulation
    float alpha = 0.50 * (1.0 - panel * 0.25);
    alpha = mix(alpha, 0.97, darkGlass);
    float voidOut = 1.0 - step(0.001, dot(theme, float3(0.299, 0.587, 0.114)));
    col = mix(col, float3(0.0), voidOut);
    if (u.themeC.w > 0.0) {
        alpha *= u.themeC.w;
    }
    alpha = mix(alpha, 1.0, voidOut);
    alpha *= smoothstep(0.8, -0.4, outer);

    float3 rgb = clamp(col, 0.0, 1.0);
    if (u.bezel.z > 0.5) {
        return float4(rgb * alpha, alpha);
    } else {
        return float4(rgb, 1.0);
    }
}
