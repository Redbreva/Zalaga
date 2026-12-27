// What Zalaga looks like: its own Metal shaders (Shaders.swift), translated. BBCGameKit/Web/page/render.js has the rest.
export const bloom = { threshold: 0.9, knee: 0.5, gain: 0.85 };

export const backdrop = `
float starLayer(vec2 p, float density, float t, float streak) {
  vec2 cell = floor(p), f = fract(p);
  float h = hash21(cell);
  if (h > density) return 0.0;
  vec2 c = vec2(hash21(cell + 7.1), hash21(cell + 3.3)) * 0.8 + 0.1;
  vec2 d = f - c;
  d.y /= 1.0 + streak;
  float tw = 0.7 + 0.3 * sin(t * (1.5 + h * 5.0) + h * 40.0);
  return mstep(0.07, 0.0, length(d)) * tw * (0.6 + 1.6 * h / density);
}
// The 8-bit pictures: black, with two layers of coloured dots scrolling down.
vec3 dots(vec2 w, float t, float scroll, bool bbc) {
  vec3 col = vec3(0.0);
  for (int layer = 0; layer < 2; layer++) {
    bool far = layer == 0;
    float scale = bbc ? (far ? 11.0 : 16.0) : (far ? 10.0 : 14.0);
    vec2 sp = vec2(w.x + float(layer) * 23.0, w.y + scroll * (far ? 0.55 : 1.05)) / scale;
    vec2 cell = floor(sp), f = fract(sp);
    float h = hash21(cell + float(layer) * 41.0);
    if (h <= (bbc ? (far ? 0.9935 : 0.9955) : (far ? 0.989 : 0.992))) continue;
    float blink = sin(t * (2.5 + h * 6.0) + h * 50.0) > -0.3 ? 1.0 : 0.25;
    vec2 off = abs(f - 0.5);
    float size = bbc ? 0.14 : 0.22;
    if (off.x >= size || off.y >= size) continue;
    float hue = hash21(cell + 17.0);
    vec3 sc = bbc
      ? (hue < 0.18 ? vec3(1.0, 0.18, 0.16) : hue < 0.36 ? vec3(1.0, 0.94, 0.18) : hue < 0.54 ? vec3(0.15, 0.96, 1.0)
        : hue < 0.72 ? vec3(0.22, 0.48, 1.0) : hue < 0.86 ? vec3(1.0, 0.24, 0.94) : vec3(1.0))
      : (hue < 0.25 ? vec3(1.0, 0.3, 0.3) : hue < 0.5 ? vec3(0.3, 0.95, 1.0) : hue < 0.75 ? vec3(1.0, 0.9, 0.3) : vec3(1.0));
    col = max(col, sc * blink);
  }
  return col;
}
void main() {
  vec2 w = vec2(cam.x + (uv.x - 0.5) * cam.z, cam.y + (0.5 - uv.y) * cam.w), arena = level.xy;
  float t = params.x, scroll = params.y, warp = level.z;
  colour = vec4(0.0, 0.0, 0.0, 1.0);
  if (max(max(-w.x, w.x - arena.x), max(-w.y, w.y - arena.y)) > 0.0) return;
  if (planet.x > 0.5) { colour.rgb = dots(w, t, scroll, planet.y > 0.5); return; }

  vec3 col = mix(skyBottom.rgb, skyTop.rgb, clamp(w.y / arena.y, 0.0, 1.0));
  // Nebula clouds drifting slowly down, and dust lanes.
  vec2 np = vec2(w.x, w.y + scroll * 0.15) * 0.0025;
  col += rockA.rgb * smoothstep(0.45, 0.85, fbm(np + params.w)) * 0.55;
  col += rockB.rgb * smoothstep(0.55, 0.9, fbm(np * 1.9 + 11.0)) * 0.45;
  col *= 1.0 - 0.35 * smoothstep(0.6, 0.85, fbm(np * 3.0 + 4.0));

  // Three layers of stars, which stretch into streaks between stages.
  float streak = warp * 30.0;
  col += vec3(0.7, 0.8, 1.0) * starLayer(vec2(w.x, w.y + scroll * 0.25) / 26.0, 0.07, t, streak * 0.3) * 0.7;
  col += vec3(1.0, 0.95, 0.9) * starLayer(vec2(w.x + 13.0, w.y + scroll * 0.6) / 18.0, 0.06, t, streak * 0.6) * 1.1;
  col += vec3(0.9, 0.95, 1.0) * starLayer(vec2(w.x + 7.0, w.y + scroll * 1.2) / 12.0, 0.035, t, streak) * 1.8;

  // The edge of a gas giant at the bottom.
  vec2 centre = vec2(arena.x * 0.72, -1380.0 + 15.0 * sin(t * 0.05));
  float radius = 1520.0, pd = length(w - centre);
  if (pd < radius + 140.0) {
    vec2 q = (w - centre) / radius;
    float bands = fbm(vec2(q.x * 3.0 + t * 0.003, q.y * 18.0));
    vec3 base = mix(rockC.rgb * 0.4, rockC.rgb * 1.1, bands);
    vec3 normal = vec3(q, sqrt(max(0.0, 1.0 - dot(q, q))));
    float lit = clamp(dot(normal, normalize(vec3(0.5, 0.6, 0.4))), 0.0, 1.0);
    float mask = mstep(radius + 1.5, radius - 1.5, pd);
    col = mix(col, base * (0.05 + 0.9 * lit), mask);
    col += rockC.rgb * 0.35 * exp(-max(pd - radius, 0.0) / 50.0) * (1.0 - mask);
  }

  for (int i = 0; i < 6; i++) {
    vec4 lp = lightPos(i);
    if (lp.w <= 0.0) continue;
    float dist = length(lp.xy - w);
    if (dist > lp.z) continue;
    float att = 1.0 - dist / lp.z;
    col += lightCol(i).rgb * lp.w * att * att * 0.12;
  }
  colour.rgb = col;
}`;

export const composite = `void main() {
  vec3 more = drawn(bloom, uv).rgb * a.y + flash.rgb;
  if (int(a.x + 0.5) == 2) {          // BBC Micro
    colour = vec4(clamp(drawn(scene, uv).rgb + more, 0.0, 1.0) * a.w, 1.0);
    return;
  }
  vec2 dir = uv - 0.5;
  float ca = 0.0005 * dot(dir, dir) * 4.0;
  vec3 col = vec3(drawn(scene, uv - dir * ca).r, drawn(scene, uv).g, drawn(scene, uv + dir * ca).b) + more;
  col = aces(col * 1.05);
  col *= 1.0 - dot(dir, dir) * 0.55;
  col += (hash21(gl_FragCoord.xy + fract(a.z) * 91.0) - 0.5) * 0.018;
  colour = vec4(col * a.w, 1.0);
}`;
