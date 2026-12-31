// 声临其境 · 音频分析原生库 libanalyzer.so
// 用 AVSource/AVDemuxer 解封装 + AudioCodec 同步模式解码，拿到 PCM 原始数据，
// 再做 FFT 得到逐帧频谱（供律动可视化），并用频谱通量检测节拍（供将来自动谱面）。
#include <napi/native_api.h>
#include <hilog/log.h>
#include <multimedia/player_framework/native_avsource.h>
#include <multimedia/player_framework/native_avdemuxer.h>
#include <multimedia/player_framework/native_avcodec_audiocodec.h>
#include <multimedia/player_framework/native_avcodec_base.h>
#include <multimedia/player_framework/native_avformat.h>
#include <multimedia/player_framework/native_avbuffer.h>
#include <chrono>
#include <cmath>
#include <complex>
#include <cstring>
#include <string>
#include <vector>

#undef LOG_TAG
#define LOG_TAG "SLQJ_ANALYZER"
// 日志宏：统一 tag，domain 0xA0A0；{public} 让字符串参数在 hilog 里不被隐藏
#define LOGI(...) OH_LOG_Print(LOG_APP, LOG_INFO, 0xA0A0, LOG_TAG, __VA_ARGS__)
#define LOGE(...) OH_LOG_Print(LOG_APP, LOG_ERROR, 0xA0A0, LOG_TAG, __VA_ARGS__)

namespace {
constexpr int FFT_SIZE = 1024;   // 每帧 FFT 点数
constexpr int BANDS = 48;        // 输出频带数（对数分布）
constexpr int FPS = 30;          // 频谱帧率，和界面刷新对齐

// 一次分析的全部中间/最终结果，Decode 填 PCM，Analyze 填 spectrum 和 beats
struct Result {
    std::string error;
    int sampleRate = 0;
    int channels = 0;
    int64_t durationUs = 0;
    std::string mime;
    double decodeMs = 0;
    std::vector<float> mono;       // 下混后的单声道 PCM
    std::vector<uint8_t> spectrum; // frames × BANDS，0~255
    std::vector<double> beats;     // 节拍时间（秒）
};

// 迭代式基 2 FFT
void Fft(std::vector<std::complex<float>> &a)
{
    // 迭代式基 2 FFT：先做位反转重排，再逐级做蝶形运算；要求长度是 2 的幂
    const size_t n = a.size();
    // 位反转置换：j 是 i 的位反转下标，只在 i<j 时交换，避免换两次
    for (size_t i = 1, j = 0; i < n; ++i) {
        size_t bit = n >> 1;
        for (; j & bit; bit >>= 1) {
            j ^= bit;
        }
        j ^= bit;
        if (i < j) {
            std::swap(a[i], a[j]);
        }
    }
    for (size_t len = 2; len <= n; len <<= 1) {
        // 当前级的旋转因子步长：-2π/len（正变换取负号）
        const float ang = -2.0f * static_cast<float>(M_PI) / static_cast<float>(len);
        const std::complex<float> wl(std::cos(ang), std::sin(ang));
        for (size_t i = 0; i < n; i += len) {
            std::complex<float> w(1.0f, 0.0f);
            for (size_t k = 0; k < len / 2; ++k) {
                const std::complex<float> u = a[i + k];
                // 蝶形：上半 = u+v，下半 = u-v，其中 v 乘以旋转因子 w
                const std::complex<float> v = a[i + k + len / 2] * w;
                a[i + k] = u + v;
                a[i + k + len / 2] = u - v;
                w *= wl;
            }
        }
    }
}

// 解码整首歌为单声道 float PCM
void Decode(int fd, int64_t offset, int64_t length, Result &r)
{
    auto t0 = std::chrono::steady_clock::now();
    // 用文件描述符创建解封装源，不必把整个文件读进内存
    OH_AVSource *source = OH_AVSource_CreateWithFD(fd, offset, length);
    if (source == nullptr) {
        r.error = "AVSource 创建失败";
        return;
    }
    OH_AVDemuxer *demuxer = OH_AVDemuxer_CreateWithSource(source);
    OH_AVFormat *srcFmt = OH_AVSource_GetSourceFormat(source);
    int32_t trackCount = 0;
    OH_AVFormat_GetIntValue(srcFmt, OH_MD_KEY_TRACK_COUNT, &trackCount);
    // 容器给出的总时长（微秒），后面转毫秒回传给 ArkTS
    OH_AVFormat_GetLongValue(srcFmt, OH_MD_KEY_DURATION, &r.durationUs);
    OH_AVFormat_Destroy(srcFmt);

    // 找第一条音轨
    int audioTrack = -1;
    OH_AVFormat *trackFmt = nullptr;
    for (int i = 0; i < trackCount; ++i) {
        OH_AVFormat *f = OH_AVSource_GetTrackFormat(source, i);
        int32_t type = -1;
        OH_AVFormat_GetIntValue(f, OH_MD_KEY_TRACK_TYPE, &type);
        if (type == MEDIA_TYPE_AUD) {
            audioTrack = i;
            trackFmt = f;
            break;
        }
        OH_AVFormat_Destroy(f);
    }
    if (audioTrack < 0) {
        r.error = "没有音轨";
        OH_AVDemuxer_Destroy(demuxer);
        OH_AVSource_Destroy(source);
        return;
    }
    const char *mime = nullptr;
    OH_AVFormat_GetStringValue(trackFmt, OH_MD_KEY_CODEC_MIME, &mime);
    r.mime = mime ? mime : "";
    OH_AVFormat_GetIntValue(trackFmt, OH_MD_KEY_AUD_SAMPLE_RATE, &r.sampleRate);
    OH_AVFormat_GetIntValue(trackFmt, OH_MD_KEY_AUD_CHANNEL_COUNT, &r.channels);
    OH_AVDemuxer_SelectTrackByID(demuxer, audioTrack);

    // WAV 等未压缩 PCM：不需要解码器，直接读解封装出的样本（按 S16LE 处理）
    if (r.mime == "audio/raw") {
        OH_AVFormat_Destroy(trackFmt);
        const int ch = r.channels > 0 ? r.channels : 2;
        // 1MB 的样本缓冲，反复读取复用
        OH_AVBuffer *buf = OH_AVBuffer_Create(1 << 20);
        while (true) {
            if (OH_AVDemuxer_ReadSampleBuffer(demuxer, audioTrack, buf) != AV_ERR_OK) {
                break;
            }
            OH_AVCodecBufferAttr attr;
            OH_AVBuffer_GetBufferAttr(buf, &attr);
            if (attr.flags & AVCODEC_BUFFER_FLAGS_EOS) {
                break;
            }
            // 按 S16LE 解释：每个采样点 2 字节，各声道交错存放
            const int16_t *pcm = reinterpret_cast<const int16_t *>(OH_AVBuffer_GetAddr(buf) + attr.offset);
            const int n = attr.size / 2 / ch;
            for (int i = 0; i < n; ++i) {
                float s = 0;
                for (int c = 0; c < ch; ++c) {
                    s += pcm[i * ch + c];
                }
                // 各声道求平均（下混成单声道）并除以 32768 归一化到 -1~1
                r.mono.push_back(s / (32768.0f * ch));
            }
        }
        OH_AVBuffer_Destroy(buf);
        OH_AVDemuxer_Destroy(demuxer);
        OH_AVSource_Destroy(source);
        r.decodeMs = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count();
        return;
    }

    // 按音轨的 mime 创建解码器（false 表示解码而非编码）；没有对应解码器就报错退出
    OH_AVCodec *codec = OH_AudioCodec_CreateByMime(r.mime.c_str(), false);
    if (codec == nullptr) {
        r.error = "不支持的编码 " + r.mime;
        OH_AVFormat_Destroy(trackFmt);
        OH_AVDemuxer_Destroy(demuxer);
        OH_AVSource_Destroy(source);
        return;
    }
    // 同步模式 + 输出 S16LE
    OH_AVFormat_SetIntValue(trackFmt, OH_MD_KEY_ENABLE_SYNC_MODE, 1);
    // 要求解码器输出 16 位小端 PCM，便于统一处理
    OH_AVFormat_SetIntValue(trackFmt, OH_MD_KEY_AUDIO_SAMPLE_FORMAT, SAMPLE_S16LE);
    OH_AVErrCode ret = OH_AudioCodec_Configure(codec, trackFmt);
    OH_AVFormat_Destroy(trackFmt);
    if (ret == AV_ERR_OK) {
        ret = OH_AudioCodec_Prepare(codec);
    }
    if (ret == AV_ERR_OK) {
        ret = OH_AudioCodec_Start(codec);
    }
    if (ret != AV_ERR_OK) {
        r.error = "解码器启动失败 " + std::to_string(ret);
    } else {
        const int ch = r.channels > 0 ? r.channels : 2;
        bool inputEos = false;
        bool outputEos = false;
        int idle = 0;
        // 同步模式的「喂一块、取一块」循环；idle 计数防止解码器不再出数据时死等
        while (!outputEos && idle < 200) {
            uint32_t idx = 0;
            // 取空闲输入缓冲（最多等 10ms）->从解封装器读一包压缩数据 -> 送入解码器
            if (!inputEos && OH_AudioCodec_QueryInputBuffer(codec, &idx, 10000) == AV_ERR_OK) {
                OH_AVBuffer *in = OH_AudioCodec_GetInputBuffer(codec, idx);
                OH_AVDemuxer_ReadSampleBuffer(demuxer, audioTrack, in);
                OH_AVCodecBufferAttr attr;
                OH_AVBuffer_GetBufferAttr(in, &attr);
                if (attr.flags & AVCODEC_BUFFER_FLAGS_EOS) {
                    inputEos = true;
                }
                OH_AudioCodec_PushInputBuffer(codec, idx);
            }
            // 输入结束后才阻塞等输出（20ms），否则不等，让输入尽快继续
            OH_AVErrCode q = OH_AudioCodec_QueryOutputBuffer(codec, &idx, inputEos ? 20000 : 0);
            if (q == AV_ERR_OK) {
                idle = 0;
                OH_AVBuffer *out = OH_AudioCodec_GetOutputBuffer(codec, idx);
                if (out != nullptr) {
                    OH_AVCodecBufferAttr attr;
                    OH_AVBuffer_GetBufferAttr(out, &attr);
                    const int16_t *pcm = reinterpret_cast<const int16_t *>(OH_AVBuffer_GetAddr(out) + attr.offset);
                    const int n = attr.size / 2 / ch;
                    for (int i = 0; i < n; ++i) {
                        float s = 0;
                        for (int c = 0; c < ch; ++c) {
                            s += pcm[i * ch + c];
                        }
                        r.mono.push_back(s / (32768.0f * ch));
                    }
                    if (attr.flags & AVCODEC_BUFFER_FLAGS_EOS) {
                        outputEos = true;
                    }
                }
                OH_AudioCodec_FreeOutputBuffer(codec, idx);
            } else if (inputEos) {
                ++idle; // 输入结束后等不到输出就逐步退出，防止死循环
            }
        }
        OH_AudioCodec_Stop(codec);
    }
    OH_AudioCodec_Destroy(codec);
    OH_AVDemuxer_Destroy(demuxer);
    OH_AVSource_Destroy(source);
    r.decodeMs = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count();
}

// 逐帧 FFT → 对数频带 → 0~255；同时用低频段频谱通量找节拍
// 参数：r.mono 已填好；产出 r.spectrum（帧×频带的 0~255 能量）与 r.beats
void Analyze(Result &r)
{
    if (r.mono.empty() || r.sampleRate <= 0) {
        return;
    }
    // hop：每帧前进的采样点数（采样率/30），所以一秒产出 30 帧频谱
    const int hop = r.sampleRate / FPS;
    const int frames = static_cast<int>(r.mono.size()) / hop;
    std::vector<float> window(FFT_SIZE);
    for (int i = 0; i < FFT_SIZE; ++i) {
        // 汉宁窗：削弱帧边缘，减少频谱泄漏
        window[i] = 0.5f - 0.5f * std::cos(2.0f * static_cast<float>(M_PI) * i / (FFT_SIZE - 1));
    }
    // 频带边界：40Hz ~ 16kHz 对数分布
    std::vector<int> edge(BANDS + 1);
    for (int b = 0; b <= BANDS; ++b) {
        // 对数频带边界：从 40Hz 到 16kHz 等比分成 48 段（贴近人耳对音高的感受）
        const double hz = 40.0 * std::pow(16000.0 / 40.0, static_cast<double>(b) / BANDS);
        // 把频率换算成 FFT 下标 hz*N/fs，并夹在 [1, N/2-1] 内
        edge[b] = std::max(1, std::min(FFT_SIZE / 2 - 1, static_cast<int>(hz * FFT_SIZE / r.sampleRate)));
    }
    r.spectrum.assign(static_cast<size_t>(frames) * BANDS, 0);
    // flux：每帧低频频谱通量（只统计能量上升部分），鼓点会让它出现尖峰
    std::vector<float> flux(frames, 0.0f);
    std::vector<float> prevLow(8, 0.0f);
    std::vector<std::complex<float>> buf(FFT_SIZE);
    for (int f = 0; f < frames; ++f) {
        const int start = f * hop;
        for (int i = 0; i < FFT_SIZE; ++i) {
            const int k = start + i;
            // 取一个窗长的采样加窗，超出末尾补 0
            buf[i] = std::complex<float>(k < static_cast<int>(r.mono.size()) ? r.mono[k] * window[i] : 0.0f, 0.0f);
        }
        Fft(buf);
        for (int b = 0; b < BANDS; ++b) {
            float sum = 0;
            int cnt = 0;
            for (int k = edge[b]; k <= std::max(edge[b], edge[b + 1] - 1); ++k) {
                sum += std::abs(buf[k]);
                ++cnt;
            }
            // 频带内平均幅度转分贝
            const float db = 20.0f * std::log10(sum / cnt + 1e-6f); // 约 -60 ~ +30 dB
            // 把约 -40~+30dB 线性映射到 0~1，再存成一个字节
            const float v = std::min(1.0f, std::max(0.0f, (db + 40.0f) / 70.0f));
            r.spectrum[static_cast<size_t>(f) * BANDS + b] = static_cast<uint8_t>(v * 255);
            if (b < 8) { // 低频 8 个频带的正向变化量作为鼓点强度
                const float m = sum / cnt;
                // 只累加比上一帧增大的部分（半波整流），突出鼓的起音瞬间
                flux[f] += std::max(0.0f, m - prevLow[b]);
                prevLow[b] = m;
            }
        }
    }
    // 自适应阈值 + 最小间隔 0.25 秒挑节拍
    // 局部均值窗口：前后各 15 帧（共 1 秒）
    const int win = FPS / 2;
    double lastBeat = -1;
    for (int f = 1; f < frames - 1; ++f) {
        float mean = 0;
        int cnt = 0;
        for (int k = std::max(0, f - win); k < std::min(frames, f + win); ++k) {
            mean += flux[k];
            ++cnt;
        }
        mean /= cnt;
        const double t = static_cast<double>(f) / FPS;
        // 成为节拍的条件：高于局部均值 1.6 倍、是局部峰值、且距上一拍超过 0.25 秒（限制最高 240BPM）
        if (flux[f] > mean * 1.6f && flux[f] >= flux[f - 1] && flux[f] >= flux[f + 1] && t - lastBeat > 0.25) {
            r.beats.push_back(t);
            lastBeat = t;
        }
    }
}

// 在 obj 上设置数字属性的小工具
void SetNum(napi_env env, napi_value obj, const char *k, double v)
{
    napi_value n;
    napi_create_double(env, v, &n);
    napi_set_named_property(env, obj, k, n);
}

// analyze(fd, offset, length): AnalyzeResult
// N-API 入口：analyze(fd, offset, length)，同步执行，由 ArkTS 在 taskpool 线程里调用
napi_value AnalyzeFile(napi_env env, napi_callback_info info)
{
    size_t argc = 3;
    napi_value args[3];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    int32_t fd = -1;
    int64_t off = 0;
    int64_t len = 0;
    napi_get_value_int32(env, args[0], &fd);
    napi_get_value_int64(env, args[1], &off);
    napi_get_value_int64(env, args[2], &len);

    Result r;
    Decode(fd, off, len, r);
    auto t1 = std::chrono::steady_clock::now();
    Analyze(r);
    const double analyzeMs = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t1).count();
    LOGI("mime=%{public}s sr=%{public}d ch=%{public}d samples=%{public}zu decode=%{public}.0fms analyze=%{public}.0fms beats=%{public}zu",
         r.mime.c_str(), r.sampleRate, r.channels, r.mono.size(), r.decodeMs, analyzeMs, r.beats.size());

    napi_value obj;
    napi_create_object(env, &obj);
    napi_value s;
    napi_create_string_utf8(env, r.error.c_str(), NAPI_AUTO_LENGTH, &s);
    napi_set_named_property(env, obj, "error", s);
    napi_create_string_utf8(env, r.mime.c_str(), NAPI_AUTO_LENGTH, &s);
    napi_set_named_property(env, obj, "mime", s);
    SetNum(env, obj, "sampleRate", r.sampleRate);
    SetNum(env, obj, "channels", r.channels);
    SetNum(env, obj, "durationMs", static_cast<double>(r.durationUs) / 1000.0);
    SetNum(env, obj, "samples", static_cast<double>(r.mono.size()));
    SetNum(env, obj, "decodeMs", r.decodeMs);
    SetNum(env, obj, "analyzeMs", analyzeMs);
    SetNum(env, obj, "bands", BANDS);
    SetNum(env, obj, "fps", FPS);

    void *data = nullptr;
    napi_value ab;
    // 频谱以 ArrayBuffer 回传（比数字数组快得多，也省内存）
    napi_create_arraybuffer(env, r.spectrum.size(), &data, &ab);
    if (!r.spectrum.empty()) {
        std::memcpy(data, r.spectrum.data(), r.spectrum.size());
    }
    napi_set_named_property(env, obj, "spectrum", ab);

    napi_value beats;
    // 节拍时间数组（秒）
    napi_create_array_with_length(env, r.beats.size(), &beats);
    for (size_t i = 0; i < r.beats.size(); ++i) {
        napi_value b;
        napi_create_double(env, r.beats[i], &b);
        napi_set_element(env, beats, static_cast<uint32_t>(i), b);
    }
    napi_set_named_property(env, obj, "beats", beats);
    return obj;
}
} // namespace

EXTERN_C_START
static napi_value Init(napi_env env, napi_value exports)
{
    napi_property_descriptor desc[] = {
        {"analyze", nullptr, AnalyzeFile, nullptr, nullptr, nullptr, napi_default, nullptr},
    };
    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    return exports;
}
EXTERN_C_END

// 模块描述：modname 要与 ArkTS 里 import 的 libanalyzer.so 对应
static napi_module g_module = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "analyzer",
    .nm_priv = nullptr,
    .reserved = {0},
};

// so 加载时自动注册模块
extern "C" __attribute__((constructor)) void RegisterAnalyzer(void)
{
    napi_module_register(&g_module);
}
