/**
 * 写实天空背景的原生渲染（XComponent + EGL + OpenGL ES 3.0）。
 * 每个 XComponent 一个渲染线程：
 *   第一遍按自适应分辨率画天空渐变、日月星、卷云和光线步进的体积云；
 *   第二遍全分辨率做玻璃雨珠折射、雨丝、雪、雾景、闪电和文字保护。
 * ArkTS 通过 setScene(id, 天气, 当前小时, 日出, 日落, 风速) 设置场景，参数变化时颜色平滑过渡。
 * 着色器来自 design/sky-gl.html（tools/gen_shaders.py 生成 sky_shaders.h）。
 */
#include <napi/native_api.h>
#include <ace/xcomponent/native_interface_xcomponent.h>
#include <EGL/egl.h>
#include <GLES3/gl3.h>
#include <hilog/log.h>
#include <algorithm>
#include <array>
#include <atomic>
#include <chrono>
#include <cmath>
#include <map>
#include <mutex>
#include <random>
#include <string>
#include <thread>
#include <vector>
#include "sky_shaders.h"

#undef LOG_TAG
#define LOG_TAG "SkyGL"
#define LOGI(...) OH_LOG_Print(LOG_APP, LOG_INFO, 0xA0F0, LOG_TAG, __VA_ARGS__)
#define LOGE(...) OH_LOG_Print(LOG_APP, LOG_ERROR, 0xA0F0, LOG_TAG, __VA_ARGS__)

namespace {

/* ===================== 场景参数（ArkTS 设置） ===================== */
struct Scene {
    int weather = 1;       // 0 晴 1 多云 2 阴 3 雨 4 雷雨 5 雪 6 雾
    float hour = 12.0f;    // 当前时刻（小时，含小数）
    float sunrise = 6.88f;
    float sunset = 17.38f;
    float wind = 10.0f;    // km/h
};
std::mutex g_sceneMu;
std::map<std::string, Scene> g_scenes;

/* ===================== 天气预设与调色板（与样张一致） ===================== */
struct Preset { float cirrus, cover, thick, dens, stratus, dark, rain, snow, fog, storm; };
const Preset PRESETS[7] = {
    {0.8f, 0.34f, 1300, 1.0f, 0.0f, 0.0f, 0, 0, 0, 0},       // 晴
    {0.3f, 0.5f, 2000, 1.0f, 0.1f, 0.0f, 0, 0, 0, 0},        // 多云
    {0, 0.93f, 2400, 1.2f, 0.75f, 0.3f, 0, 0, 0, 0},         // 阴
    {0, 1.0f, 3000, 1.5f, 0.8f, 0.8f, 0.85f, 0, 0.15f, 0},   // 雨
    {0, 1.0f, 4800, 2.0f, 0.35f, 1.0f, 1.0f, 0, 0.1f, 1},    // 雷雨
    {0, 0.96f, 2400, 1.1f, 0.85f, 0.3f, 0, 1, 0.2f, 0},      // 雪
    {0, 0.75f, 1400, 0.9f, 1.0f, 0.2f, 0, 0, 1.0f, 0},       // 雾
};
constexpr int NP = 10;  // Preset 的字段数

struct V3 { float r, g, b; };
using Pal = std::array<V3, 5>;  // 天空顶、天空底、云受光、云背光、太阳光晕

V3 hx(uint32_t c) { return {((c >> 16) & 255) / 255.0f, ((c >> 8) & 255) / 255.0f, (c & 255) / 255.0f}; }
Pal P(uint32_t a, uint32_t b, uint32_t c, uint32_t d, uint32_t e) { return {hx(a), hx(b), hx(c), hx(d), hx(e)}; }
struct WPal { float gold; Pal day; Pal night; };
const WPal PAL[7] = {
    {1.0f, P(0x2f66ad, 0x7fa9d8, 0xf7f9fc, 0xa9bdd6, 0xb9c3cc), P(0x0b1230, 0x26305a, 0x5d6789, 0x1d2441, 0)},
    {0.85f, P(0x4f79ad, 0x9cb5d4, 0xfdfdfe, 0xb4c0d1, 0xa3acb4), P(0x10162e, 0x2a3150, 0x4f5874, 0x1c2136, 0)},
    {0.3f, P(0x8a95a2, 0xb6bdc6, 0xe0e4e9, 0x99a3af, 0x2a2c2e), P(0x181b25, 0x2c303c, 0x424754, 0x20232c, 0)},
    {0.2f, P(0x4a5563, 0x6f7a87, 0x97a0ab, 0x4a5460, 0), P(0x10141b, 0x222731, 0x363c48, 0x161a21, 0)},
    {0.1f, P(0x2b313d, 0x454c5a, 0x6c7381, 0x262b35, 0), P(0x12151d, 0x252a35, 0x3c424f, 0x171a22, 0)},
    {0.3f, P(0x8796a8, 0xc2cbd6, 0xeef1f5, 0x9ba7b6, 0x3a3d40), P(0x1c2333, 0x3a4357, 0x5a6378, 0x262d3e, 0)},
    {0.4f, P(0xa2a9b1, 0xc9ced2, 0xd8dce0, 0xaab1b8, 0x4a4a48), P(0x252931, 0x3b4048, 0x4b5059, 0x2c3038, 0)},
};
const Pal GOLD_DAWN = P(0x3a5a90, 0xefb994, 0xffe4c8, 0x8b88aa, 0xffc58e);
const Pal GOLD_DUSK = P(0x2a4170, 0xec9671, 0xffc29c, 0x6f6692, 0xff9c5e);

float clampf(float x, float a, float b) { return x < a ? a : (x > b ? b : x); }
float sstep(float a, float b, float x) { float t = clampf((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); }
V3 mix3(V3 a, V3 b, float t) { return {a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t}; }
Pal mixPal(const Pal &a, const Pal &b, float t)
{
    Pal o;
    for (int i = 0; i < 5; i++) o[i] = mix3(a[i], b[i], t);
    return o;
}
constexpr float D2R = 3.14159265f / 180.0f;
void dirFrom(float az, float el, float *o)
{
    o[0] = std::sin(az * D2R) * std::cos(el * D2R);
    o[1] = std::sin(el * D2R);
    o[2] = std::cos(az * D2R) * std::cos(el * D2R);
}

/* ===================== 3D 噪声贴图（可平铺），与样张 makeNoise 相同 ===================== */
std::vector<uint8_t> makeNoise(int N)
{
    uint32_t s = 12345;
    auto rnd = [&s]() { s = s * 1664525u + 1013904223u; return s / 4294967296.0f; };
    auto lattice = [&](int P) { std::vector<float> a(P * P * P); for (auto &v : a) v = rnd(); return a; };
    auto points = [&](int P) { std::vector<float> a(P * P * P * 3); for (auto &v : a) v = rnd(); return a; };
    auto wrap = [](int i, int P) { return ((i % P) + P) % P; };
    auto fade = [](float t) { return t * t * (3 - 2 * t); };
    auto vnoise = [&](const std::vector<float> &L, int P, float x, float y, float z) {
        int xi = (int)std::floor(x), yi = (int)std::floor(y), zi = (int)std::floor(z);
        float fx = fade(x - xi), fy = fade(y - yi), fz = fade(z - zi);
        auto g = [&](int i, int j, int k) { return L[(wrap(i, P) * P + wrap(j, P)) * P + wrap(k, P)]; };
        auto l = [](float a, float b, float t) { return a + (b - a) * t; };
        return l(l(l(g(xi, yi, zi), g(xi + 1, yi, zi), fx), l(g(xi, yi + 1, zi), g(xi + 1, yi + 1, zi), fx), fy),
                 l(l(g(xi, yi, zi + 1), g(xi + 1, yi, zi + 1), fx), l(g(xi, yi + 1, zi + 1), g(xi + 1, yi + 1, zi + 1), fx), fy), fz);
    };
    auto worley = [&](const std::vector<float> &W, int P, float x, float y, float z) {
        int xi = (int)std::floor(x), yi = (int)std::floor(y), zi = (int)std::floor(z);
        float best = 9;
        for (int i = -1; i <= 1; i++) for (int j = -1; j <= 1; j++) for (int k = -1; k <= 1; k++) {
            int cx = xi + i, cy = yi + j, cz = zi + k;
            int idx = ((wrap(cx, P) * P + wrap(cy, P)) * P + wrap(cz, P)) * 3;
            float dx = cx + W[idx] - x, dy = cy + W[idx + 1] - y, dz = cz + W[idx + 2] - z;
            float d = dx * dx + dy * dy + dz * dz;
            if (d < best) best = d;
        }
        return std::sqrt(best);
    };
    const int PS[4] = {4, 8, 16, 32};
    std::vector<float> V[4];
    for (int i = 0; i < 4; i++) V[i] = lattice(PS[i]);
    auto W1 = points(4), W2 = points(8), W3 = points(16), W4 = points(32);
    std::vector<uint8_t> data(N * N * N * 4);
    auto b8 = [](float v) { return (uint8_t)std::lround(clampf(v, 0, 1) * 255); };
    for (int z = 0; z < N; z++) for (int y = 0; y < N; y++) for (int x = 0; x < N; x++) {
        float u = (float)x / N, v = (float)y / N, w = (float)z / N;
        float f = 0, a = 0.5f, tot = 0;
        for (int i = 0; i < 4; i++) { f += vnoise(V[i], PS[i], u * PS[i], v * PS[i], w * PS[i]) * a; tot += a; a *= 0.5f; }
        f /= tot;
        float w3 = worley(W3, 16, u * 16, v * 16, w * 16);
        float wf = 1 - (worley(W1, 4, u * 4, v * 4, w * 4) * 0.625f + worley(W2, 8, u * 8, v * 8, w * 8) * 0.25f + w3 * 0.125f);
        float wh = 1 - (w3 * 0.6f + worley(W4, 32, u * 32, v * 32, w * 32) * 0.4f);
        float pw = clampf(wf + (f - 0.5f) * 0.9f, 0, 1);
        int i4 = ((z * N + y) * N + x) * 4;
        data[i4] = b8(f * 1.2f - 0.1f);
        data[i4 + 1] = b8(pw);
        data[i4 + 2] = b8(wh);
        data[i4 + 3] = 255;
    }
    return data;
}

/* ===================== GL 工具 ===================== */
GLuint compile(GLenum type, const char *src)
{
    GLuint s = glCreateShader(type);
    glShaderSource(s, 1, &src, nullptr);
    glCompileShader(s);
    GLint ok = 0;
    glGetShaderiv(s, GL_COMPILE_STATUS, &ok);
    if (!ok) {
        char log[1024];
        glGetShaderInfoLog(s, sizeof(log), nullptr, log);
        LOGE("着色器编译失败: %{public}s", log);
    }
    return s;
}
GLuint program(const char *fs)
{
    GLuint p = glCreateProgram();
    glAttachShader(p, compile(GL_VERTEX_SHADER, VS_SRC));
    glAttachShader(p, compile(GL_FRAGMENT_SHADER, fs));
    glBindAttribLocation(p, 0, "aPos");
    glLinkProgram(p);
    GLint ok = 0;
    glGetProgramiv(p, GL_LINK_STATUS, &ok);
    if (!ok) {
        char log[1024];
        glGetProgramInfoLog(p, sizeof(log), nullptr, log);
        LOGE("着色器链接失败: %{public}s", log);
    }
    return p;
}

/* ===================== 渲染器：一个 XComponent 一个 ===================== */
class Renderer {
public:
    Renderer(std::string id, void *win) : id_(std::move(id)), win_(win) {}
    void start() { running_ = true; th_ = std::thread(&Renderer::loop, this); }
    void stop()
    {
        running_ = false;
        if (th_.joinable()) th_.join();
    }

private:
    std::string id_;
    void *win_;
    std::atomic<bool> running_{false};
    std::thread th_;
    EGLDisplay dpy_ = EGL_NO_DISPLAY;
    EGLSurface surf_ = EGL_NO_SURFACE;
    EGLContext ctx_ = EGL_NO_CONTEXT;
    GLuint skyProg_ = 0, postProg_ = 0, vbo_ = 0, vao_ = 0, noise_ = 0, skyTex_ = 0, fbo_ = 0;
    int skyW_ = 0, skyH_ = 0;
    float scale_ = 0.36f;  // 第一遍分辨率占屏幕物理像素的比例，按帧耗时自适应

    // 平滑过渡中的当前值
    float cur_[NP] = {};
    Pal curPal_{};
    bool inited_ = false;
    float windX_ = 0, windZ_ = 0;
    // 闪电
    std::mt19937 rng_{20241212};
    float nextBolt_ = 2, boltAge_ = 9, boltX_ = 0.5f, boltSeed_ = 0, boltEnd_ = 0.4f;
    float flashPos_[3] = {0, 3000, 8000};

    bool initEGL()
    {
        dpy_ = eglGetDisplay(EGL_DEFAULT_DISPLAY);
        if (dpy_ == EGL_NO_DISPLAY || !eglInitialize(dpy_, nullptr, nullptr)) return false;
        const EGLint attr[] = {EGL_SURFACE_TYPE, EGL_WINDOW_BIT, EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8,
                               EGL_ALPHA_SIZE, 8, EGL_RENDERABLE_TYPE, 0x0040 /* EGL_OPENGL_ES3_BIT */, EGL_NONE};
        EGLConfig cfg;
        EGLint n = 0;
        if (!eglChooseConfig(dpy_, attr, &cfg, 1, &n) || n == 0) return false;
        surf_ = eglCreateWindowSurface(dpy_, cfg, reinterpret_cast<EGLNativeWindowType>(win_), nullptr);
        const EGLint cattr[] = {EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE};
        ctx_ = eglCreateContext(dpy_, cfg, EGL_NO_CONTEXT, cattr);
        if (surf_ == EGL_NO_SURFACE || ctx_ == EGL_NO_CONTEXT) return false;
        if (!eglMakeCurrent(dpy_, surf_, surf_, ctx_)) return false;
        eglSwapInterval(dpy_, 1);
        return true;
    }
    void initGL()
    {
        skyProg_ = program(FS_SKY_SRC);
        postProg_ = program(FS_POST_SRC);
        const float tri[] = {-1, -1, 3, -1, -1, 3};
        glGenVertexArrays(1, &vao_);
        glBindVertexArray(vao_);
        glGenBuffers(1, &vbo_);
        glBindBuffer(GL_ARRAY_BUFFER, vbo_);
        glBufferData(GL_ARRAY_BUFFER, sizeof(tri), tri, GL_STATIC_DRAW);
        glEnableVertexAttribArray(0);
        glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 0, nullptr);
        const int NS = 64;
        auto data = makeNoise(NS);
        glGenTextures(1, &noise_);
        glBindTexture(GL_TEXTURE_3D, noise_);
        glTexImage3D(GL_TEXTURE_3D, 0, GL_RGBA8, NS, NS, NS, 0, GL_RGBA, GL_UNSIGNED_BYTE, data.data());
        glTexParameteri(GL_TEXTURE_3D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_3D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_3D, GL_TEXTURE_WRAP_S, GL_REPEAT);
        glTexParameteri(GL_TEXTURE_3D, GL_TEXTURE_WRAP_T, GL_REPEAT);
        glTexParameteri(GL_TEXTURE_3D, GL_TEXTURE_WRAP_R, GL_REPEAT);
        glGenTextures(1, &skyTex_);
        glGenFramebuffers(1, &fbo_);
    }
    void ensureSkyTarget(int w, int h)
    {
        int sw = std::max(64, (int)(w * scale_)), sh = std::max(64, (int)(h * scale_));
        if (sw == skyW_ && sh == skyH_) return;
        skyW_ = sw;
        skyH_ = sh;
        // 单层纹理（模糊在后期着色器里多点采样完成，不用 mipmap）
        glDeleteTextures(1, &skyTex_);
        glGenTextures(1, &skyTex_);
        glBindTexture(GL_TEXTURE_2D, skyTex_);
        glTexStorage2D(GL_TEXTURE_2D, 1, GL_RGBA8, sw, sh);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
        glBindFramebuffer(GL_FRAMEBUFFER, fbo_);
        glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, skyTex_, 0);
    }
    Scene scene()
    {
        std::lock_guard<std::mutex> lk(g_sceneMu);
        auto it = g_scenes.find(id_);
        return it == g_scenes.end() ? Scene{} : it->second;
    }
    static GLint U(GLuint p, const char *n) { return glGetUniformLocation(p, n); }

    void frame(float dt, float time)
    {
        Scene sc = scene();
        int w = clampf((float)sc.weather, 0, 6);
        const float *tgt = reinterpret_cast<const float *>(&PRESETS[w]);
        float k = 1 - std::exp(-dt * 1.5f);
        if (!inited_) { for (int i = 0; i < NP; i++) cur_[i] = tgt[i]; }
        else { for (int i = 0; i < NP; i++) cur_[i] += (tgt[i] - cur_[i]) * k; }
        const Preset &c = *reinterpret_cast<const Preset *>(cur_);

        // 太阳高度与屏幕位置（上午左上角、下午右上角，正午移出顶边）
        float t = (sc.hour - sc.sunrise) / std::max(1.0f, sc.sunset - sc.sunrise);
        float s = std::sin(3.14159265f * t);
        float elev = s >= 0 ? 62 * std::pow(s, 0.6f) : 30 * s;
        float ss = sstep(0.42f, 0.58f, t);
        float suv[2] = {0.03f + 0.94f * ss, 0.95f + 0.4f * (1 - std::fabs(2 * ss - 1))};
        // 调色板：昼夜插值，再混入晨昏色
        float dn = sstep(-6, 4, elev);
        Pal tp = mixPal(PAL[w].night, PAL[w].day, dn);
        float gw = std::exp(-std::pow((elev - 1) / 16, 2.0f)) * PAL[w].gold;
        tp = mixPal(tp, sc.hour < 12 ? GOLD_DAWN : GOLD_DUSK, gw * 0.95f);
        curPal_ = inited_ ? mixPal(curPal_, tp, k) : tp;
        inited_ = true;

        float night = 1 - dn;
        float sunA = dn * (1 - 0.9f * sstep(0.7f, 1.0f, c.cover));
        float moonA = sstep(0.5f, 1, night) * (1 - 0.95f * sstep(0.75f, 1.0f, c.cover));
        float L[3];
        if (dn > 0.5f) dirFrom((suv[0] - 0.5f) * 110, clampf(elev, 8, 60), L);
        else dirFrom(25, 40, L);
        windX_ += dt * (4 + sc.wind * 1.2f) * 6;
        windZ_ += dt * (2 + sc.wind * 0.4f) * 3;

        // 闪电：随机触发，闪两三下
        std::uniform_real_distribution<float> U01(0, 1);
        if (c.storm > 0.5f) {
            nextBolt_ -= dt;
            if (nextBolt_ <= 0) {
                nextBolt_ = 3 + U01(rng_) * 6;
                boltAge_ = 0;
                boltX_ = 0.15f + U01(rng_) * 0.7f;
                boltSeed_ = U01(rng_) * 100;
                boltEnd_ = 0.3f + U01(rng_) * 0.25f;
                flashPos_[0] = (boltX_ - 0.5f) * 9000;
                flashPos_[1] = 2500 + U01(rng_) * 1500;
                flashPos_[2] = 7000 + U01(rng_) * 3000;
            }
        }
        boltAge_ += dt;
        auto env = [](float a) { return a < 0.06f ? 1.0f : a < 0.12f ? 0.25f : a < 0.22f ? 0.9f : std::max(0.0f, 1 - (a - 0.22f) * 4); };
        float bolt = boltAge_ < 0.5f ? env(boltAge_) : 0;
        float flash = boltAge_ < 0.6f ? env(boltAge_) * 0.9f : 0;

        EGLint W = 0, H = 0;
        eglQuerySurface(dpy_, surf_, EGL_WIDTH, &W);
        eglQuerySurface(dpy_, surf_, EGL_HEIGHT, &H);
        if (W <= 0 || H <= 0) return;
        ensureSkyTarget(W, H);

        // 第一遍：天空 + 云（低分辨率）
        glBindFramebuffer(GL_FRAMEBUFFER, fbo_);
        glViewport(0, 0, skyW_, skyH_);
        GLuint p = skyProg_;
        glUseProgram(p);
        glActiveTexture(GL_TEXTURE0);
        glBindTexture(GL_TEXTURE_3D, noise_);
        glUniform1i(U(p, "uNoise"), 0);
        glUniform2f(U(p, "uRes"), (float)skyW_, (float)skyH_);
        glUniform1f(U(p, "uTime"), time);
        glUniform3fv(U(p, "uTop"), 1, &curPal_[0].r);
        glUniform3fv(U(p, "uBot"), 1, &curPal_[1].r);
        glUniform3fv(U(p, "uLit"), 1, &curPal_[2].r);
        glUniform3fv(U(p, "uShd"), 1, &curPal_[3].r);
        glUniform3fv(U(p, "uGlow"), 1, &curPal_[4].r);
        glUniform2fv(U(p, "uSunUV"), 1, suv);
        glUniform2f(U(p, "uMoonUV"), 0.84f, 0.82f);  // 右上角顶栏按钮下方
        glUniform1f(U(p, "uSunA"), sunA);
        glUniform1f(U(p, "uMoonA"), moonA);
        glUniform1f(U(p, "uNight"), night);
        glUniform3fv(U(p, "uL"), 1, L);
        glUniform1f(U(p, "uCover"), c.cover);
        glUniform1f(U(p, "uThick"), c.thick);
        glUniform1f(U(p, "uDens"), c.dens);
        glUniform1f(U(p, "uStratus"), c.stratus);
        glUniform1f(U(p, "uDark"), c.dark);
        glUniform1f(U(p, "uCirrus"), c.cirrus);
        glUniform1f(U(p, "uPitch"), 48 * D2R);
        glUniform2f(U(p, "uWindOff"), windX_, windZ_);
        glUniform1f(U(p, "uFlash"), flash * c.storm);
        glUniform3fv(U(p, "uFlashPos"), 1, flashPos_);
        glDrawArrays(GL_TRIANGLES, 0, 3);

        // 第二遍：全分辨率后期
        glBindFramebuffer(GL_FRAMEBUFFER, 0);
        glViewport(0, 0, W, H);
        p = postProg_;
        glUseProgram(p);
        glActiveTexture(GL_TEXTURE0);
        glBindTexture(GL_TEXTURE_2D, skyTex_);
        glUniform1i(U(p, "uSky"), 0);
        glUniform2f(U(p, "uRes"), (float)W, (float)H);
        glUniform1f(U(p, "uTime"), time);
        glUniform1f(U(p, "uRain"), c.rain);
        glUniform1f(U(p, "uSnow"), c.snow);
        glUniform1f(U(p, "uFog"), c.fog);
        glUniform1f(U(p, "uWind"), sc.wind);
        glUniform1f(U(p, "uFlash"), flash * c.storm * 0.5f);
        glUniform1f(U(p, "uScroll"), 0);
        glUniform1f(U(p, "uNight"), night);
        V3 fc = mix3(curPal_[1], curPal_[2], 0.35f);
        glUniform3f(U(p, "uFogCol"), fc.r, fc.g, fc.b);
        glUniform1f(U(p, "uBolt"), bolt * c.storm);
        glUniform1f(U(p, "uBoltX"), boltX_);
        glUniform1f(U(p, "uBoltSeed"), boltSeed_);
        glUniform1f(U(p, "uBoltEnd"), boltEnd_);
        glDrawArrays(GL_TRIANGLES, 0, 3);
    }

    void loop()
    {
        if (!initEGL()) {
            LOGE("EGL 初始化失败 0x%{public}x", eglGetError());
            return;
        }
        initGL();
        LOGI("渲染线程启动 %{public}s GL=%{public}s", id_.c_str(), (const char *)glGetString(GL_RENDERER));
        using clk = std::chrono::steady_clock;
        auto t0 = clk::now(), last = t0, statT = t0;
        int frames = 0;
        float busy = 0;
        while (running_) {
            auto now = clk::now();
            float dt = std::min(0.05f, std::chrono::duration<float>(now - last).count());
            last = now;
            frame(dt, std::chrono::duration<float>(now - t0).count());
            glFinish();
            busy += std::chrono::duration<float>(clk::now() - now).count();
            eglSwapBuffers(dpy_, surf_);
            frames++;
            float span = std::chrono::duration<float>(clk::now() - statT).count();
            if (span > 2.0f) {
                float ms = busy / frames * 1000;
                LOGI("帧率 %{public}.1f，GPU 每帧 %{public}.1f ms，精度 %{public}.2f，云层分辨率 %{public}dx%{public}d",
                     frames / span, ms, scale_, skyW_, skyH_);
                // 自适应精度：太慢就降分辨率，余量大就升，上限 0.5
                if (ms > 22 && scale_ > 0.2f) scale_ *= 0.85f;
                else if (ms < 12 && scale_ < 0.5f) scale_ = std::min(0.5f, scale_ * 1.1f);
                frames = 0;
                busy = 0;
                statT = clk::now();
            }
        }
        glDeleteProgram(skyProg_);
        glDeleteProgram(postProg_);
        eglMakeCurrent(dpy_, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
        eglDestroyContext(dpy_, ctx_);
        eglDestroySurface(dpy_, surf_);
        LOGI("渲染线程结束 %{public}s", id_.c_str());
    }
};

std::mutex g_rMu;
std::map<std::string, Renderer *> g_renderers;

std::string idOf(OH_NativeXComponent *c)
{
    char buf[OH_XCOMPONENT_ID_LEN_MAX + 1] = {};
    uint64_t len = OH_XCOMPONENT_ID_LEN_MAX + 1;
    OH_NativeXComponent_GetXComponentId(c, buf, &len);
    return std::string(buf);
}
void OnCreated(OH_NativeXComponent *c, void *window)
{
    std::string id = idOf(c);
    std::lock_guard<std::mutex> lk(g_rMu);
    auto it = g_renderers.find(id);
    if (it != g_renderers.end()) { it->second->stop(); delete it->second; }
    auto *r = new Renderer(id, window);
    g_renderers[id] = r;
    r->start();
}
void OnChanged(OH_NativeXComponent *, void *) {}  // 尺寸每帧从 EGL 查询
void OnDestroyed(OH_NativeXComponent *c, void *)
{
    std::string id = idOf(c);
    std::lock_guard<std::mutex> lk(g_rMu);
    auto it = g_renderers.find(id);
    if (it != g_renderers.end()) {
        it->second->stop();
        delete it->second;
        g_renderers.erase(it);
    }
}
void OnTouch(OH_NativeXComponent *, void *) {}

/** setScene(id: string, weather: number, hour: number, sunrise: number, sunset: number, wind: number) */
napi_value SetScene(napi_env env, napi_callback_info info)
{
    size_t argc = 6;
    napi_value args[6] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    if (argc < 6) return nullptr;
    char id[OH_XCOMPONENT_ID_LEN_MAX + 1] = {};
    size_t idLen = 0;
    napi_get_value_string_utf8(env, args[0], id, sizeof(id), &idLen);
    double v[5] = {0};
    for (int i = 0; i < 5; i++) napi_get_value_double(env, args[i + 1], &v[i]);
    Scene s;
    s.weather = (int)v[0];
    s.hour = (float)v[1];
    s.sunrise = (float)v[2];
    s.sunset = (float)v[3];
    s.wind = (float)v[4];
    std::lock_guard<std::mutex> lk(g_sceneMu);
    g_scenes[id] = s;
    return nullptr;
}

}  // namespace

EXTERN_C_START
static napi_value Init(napi_env env, napi_value exports)
{
    napi_property_descriptor desc[] = {
        {"setScene", nullptr, SetScene, nullptr, nullptr, nullptr, napi_default, nullptr},
    };
    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    // 作为 XComponent 的 libraryname 加载时，注册 Surface 生命周期回调
    napi_value obj = nullptr;
    if (napi_get_named_property(env, exports, OH_NATIVE_XCOMPONENT_OBJ, &obj) == napi_ok && obj != nullptr) {
        OH_NativeXComponent *nc = nullptr;
        if (napi_unwrap(env, obj, reinterpret_cast<void **>(&nc)) == napi_ok && nc != nullptr) {
            static OH_NativeXComponent_Callback cb;
            cb.OnSurfaceCreated = OnCreated;
            cb.OnSurfaceChanged = OnChanged;
            cb.OnSurfaceDestroyed = OnDestroyed;
            cb.DispatchTouchEvent = OnTouch;
            OH_NativeXComponent_RegisterCallback(nc, &cb);
        }
    }
    return exports;
}
EXTERN_C_END

static napi_module g_skyModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "sky",
    .nm_priv = nullptr,
    .reserved = {0},
};

extern "C" __attribute__((constructor)) void RegisterSkyModule(void) { napi_module_register(&g_skyModule); }
