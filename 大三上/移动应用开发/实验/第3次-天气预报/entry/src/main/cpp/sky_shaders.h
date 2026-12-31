// 由 tools/gen_shaders.py 从 design/sky-gl.html 生成，不要手改
#pragma once

static const char *VS_SRC = R"GLSL(#version 300 es
in vec2 aPos; void main(){ gl_Position = vec4(aPos, 0.0, 1.0); }
)GLSL";

static const char *FS_SKY_SRC = R"GLSL(#version 300 es
precision highp float;
precision highp sampler3D;
uniform vec2 uRes;
uniform float uTime;
uniform vec3 uTop, uBot;           // 天空渐变：顶部、底部（sRGB，按天气 × 时段手调的调色板）
uniform vec3 uLit, uShd;           // 云的受光面、背光面颜色（同一色系）
uniform vec3 uGlow;                // 太阳光晕颜色（叠加）
uniform vec2 uSunUV, uMoonUV;      // 太阳、月亮在屏幕上的位置（0~1，可在屏幕外）
uniform float uSunA, uMoonA, uNight;
uniform vec3 uL;                   // 照亮云的光线方向
uniform float uCover, uThick, uDens, uStratus, uDark, uCirrus;
uniform float uPitch;
uniform vec2 uWindOff;
uniform float uFlash; uniform vec3 uFlashPos;
uniform sampler3D uNoise;
out vec4 fragColor;

const float PI = 3.14159265;
const float CB = 1500.0;            // 云底高度（米）

float hash12(vec2 p){ vec3 p3 = fract(vec3(p.xyx) * .1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float remap(float v, float a, float b, float c, float d){ return c + (v - a) / (b - a) * (d - c); }
float hg(float c, float g){ float g2 = g * g; return (1.0 - g2) / (4.0 * PI * pow(1.0 + g2 - 2.0 * g * c, 1.5)); }

// 云密度：Perlin-Worley 底形 × 高度剖面，再用细节噪声侵蚀边缘
float cloudDensity(vec3 p, bool detail){
  vec3 q = vec3(p.x + uWindOff.x, p.y, p.z + uWindOff.y) / 5200.0;
  vec4 n = texture(uNoise, q);
  float base = n.r * 0.55 + n.g * 0.45;
  float lowF = texture(uNoise, q * 0.31 + 0.17).g;
  float h = clamp((p.y - CB - (lowF - 0.5) * uThick * 0.5 * uStratus) / uThick, 0.0, 1.0);
  float cumulus = smoothstep(0.0, 0.12, h) * smoothstep(1.0, 0.45, h);
  float stratus = smoothstep(0.0, 0.06, h) * smoothstep(1.0, 0.75, h);
  float d = remap(base * mix(cumulus, stratus, uStratus), 1.0 - uCover, 1.0, 0.0, 1.0);
  if (d <= 0.0) return 0.0;
  if (detail){
    float e = texture(uNoise, q * 2.7 + vec3(0.0, uTime * 0.003, 0.0)).b;
    d = remap(d, e * 0.3 * (1.0 - h * 0.5), 1.0, 0.0, 1.0);
  }
  return clamp(d, 0.0, 1.0) * uDens;
}
float lightMarch(vec3 p, vec3 L){
  float sum = 0.0, st = uThick * 0.09;
  for (int i = 0; i < 6; i++){ p += L * st; st *= 1.35; sum += cloudDensity(p, i < 2) * st; }
  return sum;
}

void main(){
  vec2 sc = gl_FragCoord.xy / uRes;
  float asp = uRes.x / uRes.y;
  vec2 uv = (gl_FragCoord.xy - 0.5 * uRes) / uRes.y;
  float tf = 0.7673;                                  // 竖直视角 75°，相机仰视，画面里没有地平线
  vec3 rd = normalize(vec3(uv.x * 2.0 * tf, uv.y * 2.0 * tf, 1.0));
  float cp = cos(uPitch), sp = sin(uPitch);
  rd = vec3(rd.x, rd.y * cp + rd.z * sp, -rd.y * sp + rd.z * cp);

  /* 天空：上深下浅的干净渐变 */
  float g = smoothstep(-0.15, 1.05, sc.y);
  vec3 base = mix(uBot, uTop, g);
  vec3 sky = base;

  /* 太阳：角落里的大片柔光 + 淡淡的光芒，本体常在画面边缘外 */
  vec2 sp2 = vec2((uSunUV.x - 0.5) * asp, uSunUV.y - 0.5);
  float d = length(uv - sp2);
  float ang = atan(uv.y - sp2.y, uv.x - sp2.x);
  float rays = 0.5 + 0.5 * sin(ang * 11.0 + sin(ang * 4.0 + uTime * 0.06) * 2.5);
  rays *= 0.5 + 0.5 * sin(ang * 23.0 - uTime * 0.04);
  vec3 glow = uGlow * (0.50 * exp(-d * 2.4) + 0.45 * exp(-d * 8.0) + rays * 0.12 * exp(-d * 2.0)) * uSunA;
  sky += glow;
  sky += mix(vec3(1.0, 0.99, 0.96), clamp(uGlow / max(uGlow.r, 0.01), 0.0, 1.0), 0.7) * smoothstep(0.06, 0.04, d) * uSunA;

  /* 星星（夜里，随仰角移动） */
  if (uNight > 0.01){
    vec2 st = rd.xz / (rd.y + 1.0) * 260.0;
    vec2 id = floor(st), f = fract(st) - 0.5;
    float h = hash12(id);
    if (h > 0.982){
      float tw = 0.55 + 0.45 * sin(uTime * (1.2 + h * 4.0) + h * 60.0);
      sky += vec3(0.92, 0.95, 1.0) * smoothstep(0.25, 0.0, length(f)) * (h - 0.982) * 90.0 * tw * uNight;
    }
  }
  /* 月亮：右上角，带月海纹理和一圈柔光 */
  if (uMoonA > 0.01){
    vec2 mp = vec2((uMoonUV.x - 0.5) * asp, uMoonUV.y - 0.5);
    vec2 lp = (uv - mp) / 0.032;
    float r2 = dot(lp, lp), r = sqrt(r2);
    float maria = texture(uNoise, vec3(lp * 0.16 + 0.3, 0.5)).g;
    float alb = mix(0.78, 1.0, smoothstep(0.35, 0.62, maria));
    float limb = sqrt(max(1.0 - r2, 0.0));
    sky = mix(sky, vec3(0.97, 0.96, 0.92) * alb * (0.82 + 0.18 * limb), smoothstep(1.0, 0.94, r) * uMoonA);
    sky += vec3(0.55, 0.62, 0.8) * (exp(-r * 0.9) * 0.16 + exp(-r * 0.25) * 0.05) * uMoonA * step(1.0, r);
  }

  /* 高空卷云：被风拉长的细丝 */
  if (uCirrus > 0.01 && rd.y > 0.05){
    vec2 cpz = rd.xz / rd.y;
    vec3 q = vec3(cpz.x * 0.22 + uWindOff.x * 0.00002, 0.37, cpz.y * 0.07 + uWindOff.y * 0.00001);
    float n = texture(uNoise, q).r * 0.7 + texture(uNoise, q * 3.1).r * 0.3;
    float c = smoothstep(0.52, 0.85, n) * uCirrus * smoothstep(0.05, 0.3, rd.y);
    sky = mix(sky, uLit, c * 0.5);
  }

  /* 体积云 */
  vec3 col = sky;
  float T = 1.0;
  if (rd.y > 0.02){
    float t0 = CB / rd.y, t1 = min((CB + uThick) / rd.y, 60000.0);
    if (t0 < 60000.0){
      const int N = 56;
      float dt = (t1 - t0) / float(N);
      float t = t0 + dt * fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
      float cosA = dot(rd, uL);
      float phase = 0.55 + 2.2 * hg(cosA, 0.6);       // 朝着太阳看时云边发亮（银边）
      float sig = 0.045 * (1.0 + uDark * 1.6);
      vec3 acc = vec3(0.0);
      for (int i = 0; i < N; i++){
        if (T < 0.02) break;
        vec3 p = rd * t;
        float dn = cloudDensity(p, true);
        if (dn > 0.001){
          float h = clamp((p.y - CB) / uThick, 0.0, 1.0);
          float od = lightMarch(p, uL);
          float beer = max(exp(-od * sig * 0.9), exp(-od * sig * 0.2) * 0.35 * (1.0 - 0.6 * uDark));
          float light = beer * phase * (1.0 - 0.45 * uDark);
          vec3 b = mix(uShd * 0.84, uShd * 1.1, h) * mix(1.08, 0.92, clamp(dn / uDens, 0.0, 1.0));
          vec3 c = b + (uLit - b) * min(light, 1.0) + uLit * max(light - 1.0, 0.0) * 0.3;
          // 阴雨天的云底：一垄一垄深浅起伏，避免仰视时一整片平灰
          vec2 bq = (p.xz + uWindOff) / vec2(7000.0, 3200.0);     // 顺风拉长的大块云垄
          float bill = texture(uNoise, vec3(bq, 0.21)).g * 0.7 + texture(uNoise, vec3(bq * 2.1, 0.63)).g * 0.3;
          c *= mix(1.0, mix(0.84, 1.1, smoothstep(0.3, 0.75, bill)), uStratus * smoothstep(0.7, 0.95, uCover));
          if (uFlash > 0.0) c += vec3(0.75, 0.8, 1.0) * uFlash * 1.6 * exp(-length(p - uFlashPos) / 1800.0);
          c = mix(c, base, (1.0 - exp(-t / 22000.0)) * 0.75);   // 远处的云淡进天色
          float Ts = exp(-dn * sig * dt);
          acc += T * c * (1.0 - Ts);
          T *= Ts;
        }
        t += dt;
      }
      col = sky * T + acc;
      col += glow * 0.25 * (1.0 - T);                  // 太阳附近的云被光晕透亮
    }
  }
  // 超亮部分：先按最大通道等比压回，再按超出量向白色过渡（像相机过曝发白）；不逐通道截断，避免亮云边出彩边
  col = max(col, 0.0);
  float mx = max(col.r, max(col.g, col.b));
  if (mx > 1.0){ col /= mx; col = mix(col, vec3(1.0), clamp((mx - 1.0) * 0.8, 0.0, 1.0)); }
  fragColor = vec4(col, 1.0);
}
)GLSL";

static const char *FS_POST_SRC = R"GLSL(#version 300 es
precision highp float;
uniform sampler2D uSky;
uniform vec2 uRes;
uniform float uTime, uRain, uSnow, uFog, uWind, uFlash, uScroll, uNight;
uniform vec3 uFogCol;
uniform float uBolt, uBoltX, uBoltSeed, uBoltEnd;
out vec4 fragColor;

float hash11(float p){ p = fract(p * .1031); p *= p + 33.33; p *= p + p; return fract(p); }
float hash12(vec2 p){ vec3 p3 = fract(vec3(p.xyx) * .1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
vec3 hash32(vec2 p){ vec3 p3 = fract(vec3(p.xyx) * vec3(.1031, .1030, .0973)); p3 += dot(p3, p3.yxz + 33.33); return fract((p3.xxy + p3.yzz) * p3.zyx); }
float vnoise(vec2 p){ vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash12(i), hash12(i + vec2(1, 0)), f.x), mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), f.x), f.y); }
float n1(float x){ float i = floor(x), f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(hash11(i), hash11(i + 1.0), f) * 2.0 - 1.0; }

/* 玻璃上静止的小水珠：随机出现、慢慢蒸发 */
vec3 staticDrops(vec2 p, float scale, float t){
  vec2 g = p * scale, id = floor(g), f = fract(g) - 0.5;
  vec3 h = hash32(id);
  vec2 c = (h.xy - 0.5) * 0.6;
  float life = fract(t * 0.04 + h.z * 7.0);
  float r = max((0.1 + 0.25 * h.x) * smoothstep(0.0, 0.05, life) * smoothstep(1.0, 0.6, life), 1e-4);
  float d = length(f - c);
  float m = smoothstep(r, r * 0.75, d) * step(0.45, h.z);
  return vec3((f - c) / max(r, 1e-3) * m, m);
}
/* 沿玻璃滑落的大水珠，后面拖着一串小水珠 */
vec4 slideDrops(vec2 p, float w, float t, float seed){
  float col = floor(p.x / w);
  float h = hash11(col * 7.31 + seed), h2 = hash11(col * 3.17 + seed * 2.0);
  float lx = p.x - (col + 0.5) * w;
  float ph = t * (0.05 + 0.08 * h) + h2 * 10.0;
  float fy = fract(ph);
  fy = fy + 0.035 * sin(fy * 38.0 + h * 6.0);               // 一顿一顿往下走
  float yd = 0.65 - fy * 1.5;
  float cx = (h - 0.5) * w * 0.45 + sin(p.y * 22.0 + h * 6.28) * w * 0.07;
  float r = w * (0.11 + 0.08 * h2);
  vec2 dv = vec2(lx - cx, (p.y - yd) * 0.75);
  float m = smoothstep(r, r * 0.7, length(dv)) * step(0.35, h2);
  vec2 nrm = dv / r * m;
  // 拖尾
  float sp = 0.022, ty = p.y - yd;
  float k = floor(ty / sp);
  vec2 tl = vec2(lx - cx, (fract(ty / sp) - 0.5) * sp);
  float tr = max(r * 0.28 * (1.0 - clamp(ty / 0.3, 0.0, 1.0)), 1e-4);   // 不能为 0：smoothstep 两端相等会得 NaN
  float tm = smoothstep(tr, tr * 0.5, length(tl)) * step(0.0, ty) * step(0.35, h2) * step(0.45, hash11(k + col * 13.0 + seed));
  nrm += tl / max(tr, 1e-3) * tm;
  float trail = step(0.0, ty) * smoothstep(0.32, 0.0, ty) * smoothstep(r * 1.2, 0.0, abs(lx - cx)) * step(0.35, h2);
  return vec4(nrm, max(m, tm), trail);
}
/* 空中的雨丝 */
float rainLayer(vec2 p, float scale, float speed, float slant, float len, float seed){
  p.x += p.y * slant;
  vec2 q = p * vec2(scale, scale * 0.12);
  float col = floor(q.x);
  float h = hash11(col + seed);
  float x = fract(q.x) - 0.5 - (h - 0.5) * 0.6;
  float y = fract(q.y + uTime * speed * (0.85 + 0.3 * h) + h * 9.0);
  return smoothstep(0.06, 0.0, abs(x)) * smoothstep(0.0, 0.05, y) * smoothstep(len, len * 0.3, y) * step(0.25, h);
}
/* 雪片 */
float snowLayer(vec2 p, float scale, float speed, float size, float blur, float seed){
  p.y += uTime * speed;
  p.x += uTime * uWind * 0.0025 + sin(p.y * 2.3 + seed) * 0.04;
  vec2 g = p * scale, id = floor(g), f = fract(g) - 0.5;
  vec3 h = hash32(id + seed);
  vec2 c = (h.xy - 0.5) * 0.7 + vec2(sin(uTime * (0.8 + h.z) + h.x * 6.28) * 0.18, 0.0);
  float r = size * (0.5 + 0.5 * h.z);
  return smoothstep(r, r * blur, length(f - c)) * step(0.35, h.z);
}
/* 闪电主干：沿 y 用多频噪声偏移 */
float boltDist(vec2 uv, float x0, float seed){
  float x = x0 + n1(uv.y * 4.0 + seed) * 0.09 + n1(uv.y * 14.0 + seed * 3.0) * 0.025 + n1(uv.y * 45.0 + seed) * 0.006;
  return abs(uv.x - x);
}


vec3 blurSky(vec2 uv, float lod){
  vec3 c = texture(uSky, uv).rgb;
  if (lod < 0.05) return c;
  vec2 r = exp2(lod) * 0.8 / vec2(textureSize(uSky, 0));
  vec3 acc = c; float wsum = 1.0;
  for (int i = 0; i < 8; i++){
    float a = float(i) * 0.7854;
    vec2 d = vec2(cos(a), sin(a));
    acc += texture(uSky, uv + d * r).rgb * 0.8;
    acc += texture(uSky, uv + vec2(d.x - d.y, d.x + d.y) * 0.3536 * r).rgb;
    wsum += 1.8;
  }
  return acc / wsum;
}

void main(){
  vec2 uv = gl_FragCoord.xy / uRes;
  float asp = uRes.x / uRes.y;
  vec2 p = vec2((uv.x - 0.5) * asp, uv.y - 0.5);

  vec2 nrm = vec2(0.0); float m = 0.0, trail = 0.0;
  if (uRain > 0.01){
    vec3 s1 = staticDrops(p, 34.0, uTime);
    vec3 s2 = staticDrops(p + 7.3, 18.0, uTime * 0.7);
    vec4 d1 = slideDrops(p, 0.07, uTime, 1.0);
    vec4 d2 = slideDrops(p + vec2(0.031, 0.0), 0.11, uTime * 0.8, 5.0);
    trail = max(d1.w, d2.w);
    float keep = 1.0 - trail;                              // 滑过的地方把小水珠带走
    nrm = (s1.xy * keep + s2.xy * keep * 1.4 + d1.xy + d2.xy * 1.3) * uRain;
    m = clamp((s1.z + s2.z) * keep + d1.z + d2.z, 0.0, 1.0) * uRain;
  }
  // 下雨时玻璃起雾：背景模糊，水珠里是清晰倒影；水珠滑过留下清晰的一道
  float blur = uRain * 3.2 * (1.0 - m) * (1.0 - trail * 0.8) + uFog * 2.5;
  vec3 col = blurSky(uv - nrm * 0.035, blur).rgb;
  if (m > 0.0){
    float l = length(nrm / max(uRain, 0.01));
    col *= 1.0 - 0.28 * smoothstep(0.5, 1.0, l) * m;      // 水珠边缘暗环
    vec3 n3 = normalize(vec3(nrm, 0.5));
    float spec = pow(max(dot(n3, normalize(vec3(-0.35, 0.6, 0.7))), 0.0), 24.0);
    col += spec * 0.45 * m;
  }

  // 雨丝（三层远近）
  if (uRain > 0.01){
    float sl = 0.08 + uWind * 0.006;
    float r = rainLayer(p, 90.0, 1.6, sl, 0.35, 1.0) * 0.18
            + rainLayer(p + 3.1, 55.0, 2.3, sl * 1.1, 0.45, 2.0) * 0.28
            + rainLayer(p + 7.7, 28.0, 3.4, sl * 1.2, 0.55, 3.0) * 0.32;
    float lum = dot(col, vec3(0.3, 0.55, 0.15));
    col += vec3(0.78, 0.83, 0.9) * r * uRain * (0.45 + 0.8 * lum);
  }
  // 雪（远小近大，最近一层是失焦的光斑）
  if (uSnow > 0.01){
    float s = snowLayer(p, 26.0, 0.05, 0.12, 0.2, 1.0) * 0.55
            + snowLayer(p + 2.7, 14.0, 0.08, 0.16, 0.3, 2.0) * 0.8
            + snowLayer(p + 5.1, 6.0, 0.13, 0.22, 0.0, 3.0) * 0.55;
    col = mix(col, vec3(0.96, 0.97, 1.0), clamp(s, 0.0, 1.0) * uSnow);
  }
  // 雾：透雾的白太阳 + 远近三层楼群树影越远越淡 + 横向流动的雾带
  if (uFog > 0.01){
    float day = 1.0 - uNight;
    float ys = uScroll * 0.25;                               // 页面上滚时远景往下沉
    // 透过雾看太阳：一个边缘清楚的白色圆盘，没有光芒（右上角，不压正文）
    vec2 sc = vec2(0.30 * asp, 0.36);
    float ds = length(p - sc);
    col = mix(col, min(uFogCol * 1.12 + 0.1, vec3(1.0)), smoothstep(0.042, 0.038, ds) * 0.8 * day * uFog);
    col += vec3(1.0, 0.98, 0.92) * exp(-ds * 8.0) * 0.12 * day * uFog;
    float xs = uv.x * asp;
    for (int i = 0; i < 3; i++){
      float fi = float(i);
      float x = xs * (6.0 + fi * 2.5) + fi * 17.3;
      float id = floor(x), fx = fract(x);
      float hb = hash11(id + fi * 31.0);
      float isB = step(0.4, hash11(id * 1.7 + fi * 5.0));
      float bh = (0.035 + 0.11 * hb * hb) * (1.0 + fi * 0.3);                  // 楼高
      bh += step(0.85, hb) * step(abs(fx - 0.5), 0.06) * 0.04;                   // 少数楼顶有天线
      float th = 0.03 + 0.03 * vnoise(vec2(xs * 30.0 + fi * 9.0, fi)) + 0.012 * vnoise(vec2(xs * 90.0, fi));   // 树冠
      float gap = step(0.08, fx) * step(fx, 0.92);
      float h = mix(th, bh, isB * gap);
      h = max(h, th * 0.7);
      float yb = 0.25 - fi * 0.065 - ys;                      // 远层在上，近层在下
      float mask = smoothstep(yb + h + 0.002, yb + h - 0.002, uv.y);
      float k = 0.10 + fi * 0.12;                            // 越近越清楚
      vec3 lc = mix(uFogCol, uFogCol * 0.42, k);
      // 夜里：楼里零星的灯，被雾晕开
      if (uNight > 0.01 && isB * gap > 0.5){
        vec2 wg = vec2(fx * 5.0, (uv.y - yb) * 90.0);
        float on = step(0.72, hash12(floor(wg) + id * 7.0 + fi));
        float win = on * step(0.25, fract(wg.x)) * step(0.3, fract(wg.y)) * step(uv.y, yb + h - 0.01);
        lc += vec3(1.0, 0.78, 0.45) * win * 0.35 * k * uNight;
      }
      col = mix(col, lc, mask * uFog);
      col = mix(col, uFogCol, 0.3 * uFog * smoothstep(yb + 0.06, yb - 0.08, uv.y));   // 每层下半截再罩一层雾
    }
    // 夜里近处的路灯：暖色光晕
    if (uNight > 0.01){
      float lx = fract(xs * 2.2 + 0.3) - 0.5;
      vec2 ld = vec2(lx / 2.2, uv.y - (0.20 - ys));
      float dl = length(ld);
      col += vec3(1.0, 0.75, 0.42) * (exp(-dl * 90.0) * 0.6 + exp(-dl * 14.0) * 0.12) * uNight * uFog;
    }
    float tt = uTime * (0.02 + uWind * 0.0008);
    float w = vnoise(vec2(p.x * 2.0 + tt * 3.0, p.y * 6.0)) * 0.55
            + vnoise(vec2(p.x * 4.5 + tt * 5.0, p.y * 14.0)) * 0.3
            + vnoise(vec2(p.x * 10.0 - tt * 4.0, p.y * 28.0)) * 0.15;
    float a = uFog * clamp(0.18 + 0.4 * smoothstep(0.8, 0.0, uv.y) + (w - 0.5) * 1.1, 0.0, 0.9);
    col = mix(col, uFogCol, a);
  }
  // 闪电
  if (uBolt > 0.0 && uv.y > uBoltEnd){
    vec2 q = vec2(uv.x * asp, uv.y);
    float d = boltDist(q, uBoltX * asp, uBoltSeed);
    float yb = mix(1.0, uBoltEnd, 0.45);
    float d2 = uv.y < yb ? abs(q.x - (uBoltX * asp + n1(yb * 4.0 + uBoltSeed) * 0.09 + n1(yb * 14.0 + uBoltSeed * 3.0) * 0.025) - (yb - uv.y) * 0.5 - n1(uv.y * 30.0 + uBoltSeed * 5.0) * 0.015) : 1.0;
    float fade = smoothstep(uBoltEnd, uBoltEnd + 0.05, uv.y);
    float g = (0.0009 / (d + 0.0009) + 0.25 * 0.0005 / (d2 + 0.0005)) * fade;
    col += vec3(0.85, 0.88, 1.0) * g * uBolt * 1.4 + vec3(0.4, 0.45, 0.8) * exp(-d * 40.0) * uBolt * 0.25;
  }
  col += vec3(0.55, 0.6, 0.78) * uFlash * (0.25 + 0.6 * uv.y);

  // 文字保护：城市、温度那块背后极淡的压暗；底部也略暗，玻璃卡片更清楚
  float hero = exp(-pow((uv.y - 0.78) / 0.15, 2.0)) * exp(-pow((uv.x - 0.5) / 0.55, 2.0));
  col *= 1.0 - 0.16 * hero * (1.0 - uScroll);
  col *= 1.0 - 0.18 * smoothstep(0.5, 0.0, uv.y);
  col += (hash12(gl_FragCoord.xy + fract(uTime) * 100.0) - 0.5) / 255.0;   // 抖动，去色带
  fragColor = vec4(col, 1.0);
}
)GLSL";
