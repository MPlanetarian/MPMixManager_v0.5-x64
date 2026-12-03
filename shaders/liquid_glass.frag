#version 450

// Still water held in clear glass. The colour of the player's theme sits in
// the water and does not move. The rim is a slope, so the same edge throws
// a broad reflection and smaller ones. Darker glass panels sit where the
// player draws its boxed panels. KWin fades the whole pane; brighter pixels
// read as the lit slope, darker pixels as the shaded panels.
layout(location = 0) in vec2 vUv;
layout(location = 0) out vec4 outColor;

layout(set = 0, binding = 0) uniform GlassUBO {
    vec4 res;     // width, height, slider opacity (0..1), aspect
    vec4 themeA;  // highlight rgb, mouse x
    vec4 themeB;  // accent rgb, mouse y
    vec4 themeC;  // second reflection rgb, opacity hint
    vec4 bezel;   // margin px, corner radius, premul (1/0), close-button flag
    vec4 panel0;  // x, y, width, height in framebuffer pixels
    vec4 panel1;
} u;

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash(i);
    float b = hash(i + vec2(1.0, 0.0));
    float c = hash(i + vec2(0.0, 1.0));
    float d = hash(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        v += a * noise(p);
        p = p * 2.03 + vec2(1.7, 9.2);
        a *= 0.5;
    }
    return v;
}

float sdRoundRect(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

float panelMask(vec2 frag, vec4 r) {
    if (r.z < 4.0 || r.w < 4.0) {
        return 0.0;
    }
    vec2 halfSize = 0.5 * r.zw;
    float rad = clamp(min(halfSize.x, halfSize.y) * 0.18, 8.0, 22.0);
    float d = sdRoundRect(frag - (r.xy + halfSize), halfSize, rad);
    float body = 1.0 - smoothstep(-0.5, 1.5, d);
    return body;
}

void main() {
    vec2 frag = vUv * u.res.xy;
    vec2 center = 0.5 * u.res.xy;
    vec2 p = frag - center;
    float rad = u.bezel.y;

    vec2 halfSize = center - vec2(1.0);
    float outer = sdRoundRect(p, halfSize, rad);
    if (outer > 0.6) {
        outColor = vec4(0.0);
        return;
    }

    vec3 hi = u.themeA.rgb;
    vec3 accent = u.themeB.rgb;
    vec3 refl = u.themeC.rgb;
    vec3 theme = mix(hi, accent, 0.42);
    theme = mix(theme, refl, 0.20);

    // Frozen water. The pattern is tied to the glass, not to time.
    vec2 uv = frag / u.res.xy;
    float n = fbm(uv * 4.6);
    float n2 = fbm(uv * 9.5 + vec2(3.1, 8.4));
    float caust = smoothstep(0.58, 0.86, n);
    float caustFine = smoothstep(0.74, 0.92, n2);

    // Retro Linux Memories' highlight is the flat charcoal #2d2d2d. That
    // theme paints an opaque dark-grey field. Every other theme stays on
    // the pale still-water field.
    float darkGlass = 1.0 - step(0.02, length(hi - vec3(0.1765)));
    // Aqua gel #1A64C4. Golden Gate window: pinstripe, toolbar, traffic lights.
    float goldenGate = 1.0 - step(0.02, length(hi - vec3(0.1020, 0.3922, 0.7686)));
    float title = panelMask(frag, u.panel0);
    float library = panelMask(frag, u.panel1);
    float panel = max(title, library);

    vec3 water = vec3(0.76, 0.80, 0.87);
    water = mix(water, theme, 0.22);
    water += theme * (caust * 0.16 + caustFine * 0.08);
    water += vec3(0.95, 0.97, 1.0) * caustFine * 0.04;
    vec3 panelCol = mix(vec3(0.34, 0.36, 0.44), theme, 0.34);
    water = mix(water, panelCol, panel * 0.82);

    vec3 field = vec3(0.1765, 0.1765, 0.1765);
    vec3 panelChar = vec3(0.208, 0.208, 0.208);
    vec3 darkWater = mix(field, accent, 0.05);
    darkWater = mix(darkWater, panelChar, panel * 0.72);
    water = mix(water, darkWater, darkGlass);
    if (goldenGate > 0.5) {
        float stripe = sin(frag.y * 0.85 + (n - 0.5) * 1.6);
        stripe = smoothstep(-0.2, 0.9, stripe);
        vec3 pin = vec3(0.8941, 0.9333, 0.9725);
        vec3 pinDeep = vec3(0.7608, 0.8627, 0.9647);
        vec3 macWater = mix(pin, pinDeep, stripe * 0.62);
        float grain = hash(floor(frag * 0.5));
        macWater += (grain - 0.5) * 0.018;
        macWater += vec3(0.62, 0.82, 1.0) * caustFine * 0.08;
        macWater += vec3(1.0) * caust * 0.035;
        vec3 macPanel = mix(vec3(0.8471, 0.9020, 0.9569), hi, 0.12);
        macWater = mix(macWater, macPanel, panel * 0.62);
        water = macWater;
    }
    float panelLip = 0.0;
    if (u.panel0.z > 4.0) {
        vec2 h0 = 0.5 * u.panel0.zw;
        float d0 = sdRoundRect(frag - (u.panel0.xy + h0), h0, 14.0);
        panelLip = max(panelLip, exp(-pow((abs(d0) - 1.5) / 2.2, 2.0)));
    }
    if (u.panel1.z > 4.0) {
        vec2 h1 = 0.5 * u.panel1.zw;
        float d1 = sdRoundRect(frag - (u.panel1.xy + h1), h1, 16.0);
        panelLip = max(panelLip, exp(-pow((abs(d1) - 1.5) / 2.4, 2.0)));
    }
    water += mix(vec3(1.0), theme, 0.45) * panelLip * 0.22 * mix(1.0, 0.35, darkGlass);

    // Sloped outer edge. Distance across the bevel changes what it reflects.
    // Clear liquid glass effect: smooth specular reflections with no frosty snow stipple or speckles.
    float edge = max(-outer, 0.0);
    float bz = max(u.bezel.x, 2.0);
    float large = exp(-pow((edge - bz * 0.5) / max(bz * 0.45, 1.0), 2.0));
    float shoulder = exp(-pow((edge - bz * 0.85) / max(bz * 0.35, 0.8), 2.0));
    float hair = 1.0 - smoothstep(0.15, min(1.2, bz * 0.35), edge);

    vec3 col = water;
    vec3 rimHi = mix(vec3(1.0), vec3(0.35, 0.38, 0.42), darkGlass);
    col = mix(col, mix(rimHi, theme, 0.28), large * mix(0.80, 0.28, darkGlass));
    col = mix(col, mix(theme, rimHi, 0.25), shoulder * mix(0.55, 0.22, darkGlass));
    col = mix(col, rimHi, hair * mix(1.0, 0.22, darkGlass));

    vec2 m = vec2(u.themeA.w, u.themeB.w);
    vec2 lp = (m - uv) * vec2(max(u.res.w, 0.5), 1.0);
    float spec = pow(max(0.0, 1.0 - length(lp) * 1.8), 8.0);
    col += vec3(1.0) * spec * 0.28 * large * mix(1.0, 0.25, darkGlass);

    if (goldenGate > 0.5) {
        float sheen = 1.0 - smoothstep(16.0, 48.0, frag.y);
        col = mix(col, vec3(0.9725, 0.9882, 1.0), sheen * 0.40);
        float rule = exp(-pow((frag.y - 42.0) / 0.85, 2.0));
        col = mix(col, vec3(0.5451, 0.6353, 0.7451), rule * 0.50);
        col = mix(col, vec3(0.6200, 0.7000, 0.7800), large * 0.58);
        col = mix(col, vec3(0.9300, 0.9600, 0.9900), hair * 0.72);
        float lampR = max(5.5, u.res.y * 0.0085);
        float lampGap = lampR * 2.65;
        vec2 lamp0 = vec2(max(18.0, u.bezel.y * 0.38), max(15.0, lampR + 7.0));
        vec2 catch = vec2(-lampR * 0.28, -lampR * 0.32);
        vec2 c0 = lamp0;
        vec2 c1 = lamp0 + vec2(lampGap, 0.0);
        vec2 c2 = lamp0 + vec2(lampGap * 2.0, 0.0);
        float d0 = length(frag - c0);
        float d1 = length(frag - c1);
        float d2 = length(frag - c2);
        float disc0 = smoothstep(lampR + 0.7, lampR - 1.2, d0);
        float disc1 = smoothstep(lampR + 0.7, lampR - 1.2, d1);
        float disc2 = smoothstep(lampR + 0.7, lampR - 1.2, d2);
        vec3 gel0 = mix(vec3(0.70, 0.26, 0.24), vec3(1.0), smoothstep(lampR * 0.85, 0.0, length((frag - c0) - catch)) * 0.65);
        vec3 gel1 = mix(vec3(0.72, 0.53, 0.13), vec3(1.0), smoothstep(lampR * 0.85, 0.0, length((frag - c1) - catch)) * 0.65);
        vec3 gel2 = mix(vec3(0.11, 0.55, 0.18), vec3(1.0), smoothstep(lampR * 0.85, 0.0, length((frag - c2) - catch)) * 0.65);
        col = mix(col, gel0, disc0);
        col = mix(col, gel1, disc1);
        col = mix(col, gel2, disc2);
    }

    if (u.bezel.w > 0.5) {
        float margin = max(u.bezel.x, 8.0);
        vec2 cpos = vec2(u.res.x - margin * 0.72, margin * 0.62);
        float cd = length(frag - cpos);
        float cr = margin * 0.30;
        float disc = smoothstep(cr + 0.8, cr - 1.2, cd);
        vec3 discCol = mix(vec3(0.98, 0.985, 1.0), theme, 0.06);
        col = mix(col, discCol, disc);
        float ring = (1.0 - smoothstep(0.15, 1.6, abs(cd - (cr - 1.0)))) * disc;
        col = mix(col, vec3(1.0), ring);
        float xmark = min(
            smoothstep(4.2, 1.3, abs((frag.x - cpos.x) - (frag.y - cpos.y))),
            smoothstep(4.2, 1.3, abs((frag.x - cpos.x) + (frag.y - cpos.y)))
        );
        xmark *= smoothstep(cr * 0.58, cr * 0.20, cd);
        col = mix(col, vec3(0.02, 0.02, 0.025), xmark);
    }

    float alpha = 0.50 * (1.0 - panel * 0.25);
    alpha = mix(alpha, mix(0.96, 0.98, panel), darkGlass);
    if (u.themeC.w > 0.0) {
        alpha *= u.themeC.w;
    }
    float voidOut = 1.0 - step(0.001, dot(theme, vec3(0.299, 0.587, 0.114)));
    col = mix(col, vec3(0.0), voidOut);
    alpha = mix(alpha, 1.0, voidOut);
    float rim = smoothstep(0.8, -0.4, outer);
    alpha *= rim;
    // res.z is the transparency bar. Its right end is zero transparency,
    // so the glass closes across the last part of the bar.
    float requested = clamp(u.res.z, 0.0, 1.0);
    float solid = smoothstep(0.84, 1.0, requested);
    alpha = mix(alpha, rim, solid);
    vec3 rgb = clamp(col, 0.0, 1.0);
    if (u.bezel.z > 0.5) {
        outColor = vec4(rgb * alpha, alpha);
    } else {
        outColor = vec4(rgb, 1.0);
    }
}
