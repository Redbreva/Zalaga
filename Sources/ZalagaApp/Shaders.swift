// Metal shader source, compiled at launch.
let shaderSource = #"""
#include <metal_stdlib>
using namespace metal;

struct FSOut {
    float4 position [[position]];
    float2 uv;
};

vertex FSOut fullscreenVertex(uint vid [[vertex_id]]) {
    float2 p = float2((vid << 1) & 2, vid & 2);
    FSOut o;
    o.position = float4(p * 2.0 - 1.0, 0.0, 1.0);
    o.uv = float2(p.x, 1.0 - p.y);
    return o;
}

// ---------------------------------------------------------------- noise

float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float vnoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float a = hash21(i);
    float b = hash21(i + float2(1, 0));
    float c = hash21(i + float2(0, 1));
    float d = hash21(i + float2(1, 1));
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(float2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 5; i++) {
        v += a * vnoise(p);
        p = p * 2.03 + float2(17.1, 9.7);
        a *= 0.5;
    }
    return v;
}

float ridge(float2 p) {
    float n = vnoise(p) * 0.6 + vnoise(p * 2.1 + 3.7) * 0.4;
    return 1.0 - abs(n * 2.0 - 1.0);
}

// ---------------------------------------------------------------- space backdrop (vertical scroller)

struct TerrainU {
    float4 cam;        // xy centre, zw view size in world units
    float4 params;     // x time, y scroll offset, z world units per pixel, w seed
    float4 level;      // xy arena size, z warp (0...1), w alert (0...1)
    float4 rockA;      // nebula colour 1
    float4 rockB;      // nebula colour 2
    float4 rockC;      // planet colour
    float4 edge;       // arena frame colour
    float4 skyTop;
    float4 skyBottom;
    float4 cave;       // side panel colour
    float4 planet;
    float4 lightPos[6];
    float4 lightCol[6];
};

float starLayer(float2 p, float density, float t, float streak) {
    float2 cell = floor(p);
    float2 f = fract(p);
    float h = hash21(cell);
    if (h > density) { return 0.0; }
    float2 c = float2(hash21(cell + 7.1), hash21(cell + 3.3)) * 0.8 + 0.1;
    float2 d = f - c;
    d.y /= (1.0 + streak);
    float tw = 0.7 + 0.3 * sin(t * (1.5 + h * 5.0) + h * 40.0);
    return smoothstep(0.07, 0.0, length(d)) * tw * (0.6 + 1.6 * h / density);
}

fragment float4 terrainFragment(FSOut in [[stage_in]],
                                constant TerrainU& u [[buffer(0)]],
                                texture2d<float> sdfTex [[texture(0)]],
                                sampler s [[sampler(0)]]) {
    float2 w = float2(u.cam.x + (in.uv.x - 0.5) * u.cam.z, u.cam.y + (0.5 - in.uv.y) * u.cam.w);
    float t = u.params.x;
    float scroll = u.params.y;
    float warp = u.level.z;
    float2 arena = u.level.xy;

    float sy = clamp(w.y / arena.y, 0.0, 1.0);
    // 8-bit BBC Micro / Arcade CRT jet-black scrolling starfield & bordered arena
    if (u.planet.x > 0.5) {
        bool bbcMode = u.planet.y > 0.5;
        float outside = max(-w.x, w.x - arena.x);
        if (bbcMode) {
            if (outside > 0.0 || w.y < 34.0 || w.y > arena.y - 32.0) {
                return float4(0.0, 0.0, 0.0, 1.0);
            }
        } else {
            if (outside > 3.0) {
                return float4(0.0, 0.0, 0.0, 1.0);
            }
            if (outside >= 0.0) {
                float3 railCol = u.level.w > 0.05 && (int(floor(t * 10.0)) % 2 == 0)
                    ? float3(1.0, 0.35, 0.35)
                    : clamp(u.edge.rgb * 1.3, 0.0, 1.0);
                return float4(railCol, 1.0);
            }
        }
        float3 col = float3(0.0);
        // Two discrete scrolling 8-bit star layers (white, cyan, yellow, red, blue, magenta dots)
        for (int layer = 0; layer < 2; layer++) {
            float scale = bbcMode ? (layer == 0 ? 11.0 : 16.0) : (layer == 0 ? 10.0 : 14.0);
            float spd = layer == 0 ? 0.55 : 1.05;
            float2 sp = float2(w.x + float(layer) * 23.0, w.y + scroll * spd) / scale;
            float2 cell = floor(sp);
            float2 f = fract(sp);
            float h = hash21(cell + float(layer) * 41.0);
            float thresh = bbcMode ? (layer == 0 ? 0.9935 : 0.9955) : (layer == 0 ? 0.989 : 0.992);
            if (h > thresh) {
                float blink = sin(t * (2.5 + h * 6.0) + h * 50.0) > -0.3 ? 1.0 : 0.25;
                float2 off = abs(f - float2(0.5, 0.5));
                float dotHalf = bbcMode ? 0.14 : 0.22;
                if (off.x < dotHalf && off.y < dotHalf) {
                    float hue = hash21(cell + 17.0);
                    float3 sc = bbcMode
                        ? (hue < 0.18 ? float3(1.0, 0.18, 0.16)
                           : (hue < 0.36 ? float3(1.0, 0.94, 0.18)
                           : (hue < 0.54 ? float3(0.15, 0.96, 1.0)
                           : (hue < 0.72 ? float3(0.22, 0.48, 1.0)
                           : (hue < 0.86 ? float3(1.0, 0.24, 0.94) : float3(1.0, 1.0, 1.0))))))
                        : (hue < 0.25 ? float3(1.0, 0.3, 0.3)
                           : (hue < 0.5 ? float3(0.3, 0.95, 1.0)
                           : (hue < 0.75 ? float3(1.0, 0.9, 0.3) : float3(1.0, 1.0, 1.0))));
                    col = max(col, sc * blink);
                }
            }
        }
        return float4(col, 1.0);
    }
    float3 col = mix(u.skyBottom.rgb, u.skyTop.rgb, sy);

    // Nebula clouds drifting slowly downward
    float2 np = float2(w.x, w.y + scroll * 0.15) * 0.0025;
    float n1 = fbm(np + u.params.w);
    float n2 = fbm(np * 1.9 + 11.0);
    col += u.rockA.rgb * smoothstep(0.45, 0.85, n1) * 0.55;
    col += u.rockB.rgb * smoothstep(0.55, 0.9, n2) * 0.45;
    // Dust lanes
    col *= 1.0 - 0.35 * smoothstep(0.6, 0.85, fbm(np * 3.0 + 4.0));

    // Three star layers at different speeds; they stretch into streaks while warping between stages
    float streak = warp * 30.0;
    col += float3(0.7, 0.8, 1.0) * starLayer(float2(w.x, w.y + scroll * 0.25) / 26.0, 0.07, t, streak * 0.3) * 0.7;
    col += float3(1.0, 0.95, 0.9) * starLayer(float2(w.x + 13.0, w.y + scroll * 0.6) / 18.0, 0.06, t, streak * 0.6) * 1.1;
    col += float3(0.9, 0.95, 1.0) * starLayer(float2(w.x + 7.0, w.y + scroll * 1.2) / 12.0, 0.035, t, streak) * 1.8;

    // A gas giant's limb rising at the bottom of the 4:3 arena
    float2 pc = float2(arena.x * 0.72, -1380.0 + 15.0 * sin(t * 0.05));
    float pr = 1520.0;
    float pd = length(w - pc);
    if (pd < pr + 140.0) {
        float2 q = (w - pc) / pr;
        float bands = fbm(float2(q.x * 3.0 + t * 0.003, q.y * 18.0));
        float3 base = mix(u.rockC.rgb * 0.4, u.rockC.rgb * 1.1, bands);
        float3 nrm = float3(q, sqrt(max(0.0, 1.0 - dot(q, q))));
        float lit = clamp(dot(nrm, normalize(float3(0.5, 0.6, 0.4))), 0.0, 1.0);
        float mask = smoothstep(pr + 1.5, pr - 1.5, pd);
        col = mix(col, base * (0.05 + 0.9 * lit), mask);
        col += u.rockC.rgb * 0.35 * exp(-max(pd - pr, 0.0) / 50.0) * (1.0 - mask);
    }

    // Dynamic light from explosions and shots, as a faint glow on the dust
    for (int i = 0; i < 6; i++) {
        float4 lp = u.lightPos[i];
        if (lp.w <= 0.0) { continue; }
        float dist = length(lp.xy - w);
        if (dist > lp.z) { continue; }
        float att = 1.0 - dist / lp.z;
        col += u.lightCol[i].rgb * lp.w * att * att * 0.12;
    }

    // Side panels outside the arena, framed with a glowing rail
    float outside = max(-w.x, w.x - arena.x);
    if (outside > 0.0) {
        float3 panel = u.cave.rgb * (0.8 + 0.2 * fbm(w * 0.02));
        float2 g = fract(w / 40.0);
        panel += u.edge.rgb * 0.05 * (step(g.x, 0.03) + step(g.y, 0.03));
        col = mix(col * 0.25, panel, smoothstep(0.0, 6.0, outside));
    }
    float rail = exp(-abs(outside) / 2.0) * 1.4 + exp(-abs(outside) / 14.0) * 0.25;
    col += u.edge.rgb * rail * (1.0 + u.level.w * 2.0 * (0.5 + 0.5 * sin(t * 10.0)));
    return float4(col, 1.0);
}

// ---------------------------------------------------------------- sprites

struct SpriteInst {
    float4 posSize;   // centre xy, size zw
    float4 uv;        // u0 vTop u1 vBottom
    float4 color;     // premultiplied; alpha 0 = additive
    float4 extra;     // x rotation
};

struct SpriteU {
    float4 xform;     // xy camera, zw scale to NDC
};

struct SVOut {
    float4 position [[position]];
    float2 uv;
    float4 color;
};

vertex SVOut spriteVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                          const device SpriteInst* inst [[buffer(0)]],
                          constant SpriteU& u [[buffer(1)]]) {
    SpriteInst s = inst[iid];
    float2 corner = float2(vid & 1, vid >> 1);
    float2 local = (corner - 0.5) * s.posSize.zw;
    float c = cos(s.extra.x), sn = sin(s.extra.x);
    float2 p = float2(local.x * c - local.y * sn, local.x * sn + local.y * c) + s.posSize.xy;
    SVOut o;
    o.position = float4((p.x - u.xform.x) * u.xform.z, (p.y - u.xform.y) * u.xform.w, 0.0, 1.0);
    o.uv = float2(mix(s.uv.x, s.uv.z, corner.x), mix(s.uv.w, s.uv.y, corner.y));
    o.color = s.color;
    return o;
}

fragment float4 spriteFragment(SVOut in [[stage_in]], texture2d<float> tex [[texture(0)]], sampler s [[sampler(0)]]) {
    return tex.sample(s, in.uv) * in.color;
}

// ---------------------------------------------------------------- bloom

fragment float4 bloomPrefilter(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]],
                               sampler s [[sampler(0)]], constant float4& p [[buffer(0)]]) {
    float2 t = p.zw;
    float3 c = src.sample(s, in.uv + t * float2(-0.5, -0.5)).rgb
             + src.sample(s, in.uv + t * float2(0.5, -0.5)).rgb
             + src.sample(s, in.uv + t * float2(-0.5, 0.5)).rgb
             + src.sample(s, in.uv + t * float2(0.5, 0.5)).rgb;
    c *= 0.25;
    float br = max(c.r, max(c.g, c.b));
    float knee = p.y;
    float soft = clamp(br - p.x + knee, 0.0, 2.0 * knee);
    soft = soft * soft / (4.0 * knee + 1e-4);
    float contrib = max(soft, br - p.x) / max(br, 1e-4);
    return float4(min(c * contrib, float3(60.0)), 1.0);
}

fragment float4 bloomDown(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]],
                          sampler s [[sampler(0)]], constant float4& p [[buffer(0)]]) {
    float2 t = p.zw;
    float3 a = src.sample(s, in.uv + t * float2(-1, -1)).rgb;
    float3 b = src.sample(s, in.uv + t * float2(1, -1)).rgb;
    float3 c = src.sample(s, in.uv + t * float2(-1, 1)).rgb;
    float3 d = src.sample(s, in.uv + t * float2(1, 1)).rgb;
    float3 e = src.sample(s, in.uv).rgb;
    return float4((a + b + c + d) * 0.125 + e * 0.5, 1.0);
}

fragment float4 bloomUp(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]],
                        sampler s [[sampler(0)]], constant float4& p [[buffer(0)]]) {
    float2 t = p.zw * p.x;
    float3 c = src.sample(s, in.uv).rgb * 4.0;
    c += (src.sample(s, in.uv + t * float2(-1, 0)).rgb + src.sample(s, in.uv + t * float2(1, 0)).rgb
        + src.sample(s, in.uv + t * float2(0, -1)).rgb + src.sample(s, in.uv + t * float2(0, 1)).rgb) * 2.0;
    c += src.sample(s, in.uv + t * float2(-1, -1)).rgb + src.sample(s, in.uv + t * float2(1, -1)).rgb
       + src.sample(s, in.uv + t * float2(-1, 1)).rgb + src.sample(s, in.uv + t * float2(1, 1)).rgb;
    return float4(c / 16.0 * p.y, 1.0);
}

// ---------------------------------------------------------------- composite

struct CompU {
    float4 a;      // x mode, y bloom strength, z time, w fade (0 = black)
    float4 res;    // xy output pixels, zw unused
    float4 flash;  // rgb flash colour * amount
    float4 shake;  // xy uv offset
};

float3 aces(float3 x) {
    const float a = 2.51, b = 0.03, c = 2.43, d = 0.59, e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}

fragment float4 compositeFragment(FSOut in [[stage_in]],
                                  texture2d<float> scene [[texture(0)]],
                                  texture2d<float> bloom [[texture(1)]],
                                  sampler s [[sampler(0)]],
                                  constant CompU& u [[buffer(0)]]) {
    int mode = int(u.a.x + 0.5);
    float2 uv = in.uv;
    float2 res = u.res.xy;
    float t = u.a.z;

    if (mode == 1) {
        // Arcade CRT: barrel curve
        float2 cc = uv * 2.0 - 1.0;
        cc *= 1.0 + dot(cc, cc) * float2(0.035, 0.05);
        uv = cc * 0.5 + 0.5;
        if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) { return float4(0, 0, 0, 1); }
    }

    float2 suv = uv;
    float3 col;
    if (mode == 0) {
        float2 dir = (uv - 0.5);
        float ca = 0.0005 * dot(dir, dir) * 4.0;
        col.r = scene.sample(s, uv - dir * ca).r;
        col.g = scene.sample(s, uv).g;
        col.b = scene.sample(s, uv + dir * ca).b;
    } else {
        col = scene.sample(s, suv).rgb;
    }
    float3 bl = bloom.sample(s, suv).rgb;
    col += bl * u.a.y;
    col += u.flash.rgb;

    if (mode == 2) {
        col = clamp(col, 0.0, 1.0) * u.a.w;
        return float4(col, 1.0);
    }

    col = aces(col * 1.05);
    // Vignette
    float2 v = uv - 0.5;
    col *= 1.0 - dot(v, v) * (mode == 1 ? 0.9 : 0.55);

    if (mode == 1) {
        float line = sin(uv.y * res.y * 3.14159 / 3.0) * 0.5 + 0.5;
        col *= 0.72 + 0.28 * line;
        int m = int(floor(in.position.x)) % 3;
        float3 mask = m == 0 ? float3(1.0, 0.82, 0.82) : (m == 1 ? float3(0.82, 1.0, 0.82) : float3(0.82, 0.82, 1.0));
        col *= mask * 1.12;
    } else {
        // Fine film grain
        float gr = hash21(in.position.xy + fract(t) * 91.0) - 0.5;
        col += gr * 0.018;
    }
    col *= u.a.w;
    return float4(col, 1.0);
}
"""#
