/**
 * 歌曲分析：在 taskpool 后台线程里调用原生 libanalyzer.so 解码 + FFT，
 * 结果（48 频带 × 30fps 频谱、节拍时间）写进沙箱缓存，播放时直接读，不再重复分析。
 */
import { taskpool } from '@kit.ArkTS';
import { fileIo as fs } from '@kit.CoreFileKit';
import analyzer, { AnalyzeResult } from 'libanalyzer.so';
import { AnalysisOut } from './AnalysisOut';

export { AnalysisOut };

/** 在后台线程执行：分析一首歌，频谱存 <cache>/<id>.spec，节拍存 <cache>/<id>.beats */
@Concurrent
function analyzeTask(path: string, cacheDir: string, id: string): AnalysisOut {
  const out: AnalysisOut = new AnalysisOut();
  const t0: number = Date.now();
  const f: fs.File = fs.openSync(path, fs.OpenMode.READ_ONLY);
  const len: number = fs.statSync(path).size;
  // 调原生分析：传文件描述符、偏移、长度，返回频谱字节流、节拍时间数组、频带数、时长
  const r: AnalyzeResult = analyzer.analyze(f.fd, 0, len);
  fs.closeSync(f);
  if (r.error) {
    out.error = r.error;
    return out;
  }
  // 频谱是帧优先的一维数组：每帧 r.bands 个字节（0~255）
  const spec: Uint8Array = new Uint8Array(r.spectrum);
  // 缓存两个文件：.spec 二进制频谱、.beats 节拍时间的 JSON，播放时直接读取
  const sf: fs.File = fs.openSync(`${cacheDir}/${id}.spec`, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
  fs.writeSync(sf.fd, r.spectrum);
  fs.closeSync(sf);
  const bf: fs.File = fs.openSync(`${cacheDir}/${id}.beats`, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
  fs.writeSync(bf.fd, JSON.stringify(r.beats));
  fs.closeSync(bf);
  // 律动指纹：整首歌切成 14 段，每段的平均能量，按最大值归一化
  // 帧数 = 总字节数 / 每帧频带数
  const frames: number = Math.floor(spec.length / r.bands);
  const seg: number[] = [];
  for (let s = 0; s < 14; s++) {
    // 第 s 段的帧范围 [a, b)，至少含 1 帧
    const a: number = Math.floor(frames * s / 14), b: number = Math.max(a + 1, Math.floor(frames * (s + 1) / 14));
    let sum: number = 0;
    for (let i = a * r.bands; i < b * r.bands && i < spec.length; i++) {
      sum += spec[i];
    }
    // 该段所有频带所有帧的平均能量
    seg.push(sum / ((b - a) * r.bands));
  }
  // 按最大段归一化到 0~1，保留两位小数存进 SongData.finger（歌单「节拍相近」推荐用）
  const mx: number = Math.max(1, ...seg);
  out.finger = seg.map((v: number): number => Math.round(v / mx * 100) / 100);
  // BPM：梳状匹配。取 4 秒内所有节拍对的间隔，看哪个拍长能让这些间隔最接近整数倍
  // （只看相邻间隔时，漏拍、反拍军鼓都会把结果带偏）
  const B: number[] = r.beats;
  let bestBpm: number = 0;
  let bestScore: number = 0;
  // 在 70~180 BPM 范围内以 0.5 为步长逐个试探，得分最高者即为速度
  for (let bpm = 70; bpm <= 180; bpm += 0.5) {
    // P 为该 BPM 对应的一拍时长（秒）
    const P: number = 60 / bpm;
    let score: number = 0;
    for (let i = 0; i < B.length; i++) {
      // 只看 4 秒内的节拍对，既覆盖漏拍又限制计算量
      for (let j = i + 1; j < B.length && B[j] - B[i] < 4; j++) {
        // q：两个节拍的间隔相当于几拍；越接近整数说明越符合这个拍长
        const q: number = (B[j] - B[i]) / P;
        const n: number = Math.round(q);
        if (n >= 1) {
          const dev: number = q - n;
          score += Math.exp(-dev * dev * 60) / Math.sqrt(n);   // 越接近整数倍、倍数越小，得分越高
        }
      }
    }
    if (score > bestScore) {
      bestScore = score;
      bestBpm = bpm;
    }
  }
  out.bpm = Math.round(bestBpm);
  out.durMs = r.durationMs;
  out.ok = true;
  out.ms = Date.now() - t0;
  return out;
}

/** 把分析任务丢进 taskpool（后台线程），避免卡住界面；返回 AnalysisOut（含 ok/bpm/finger/error） */
export async function analyzeSong(path: string, cacheDir: string, id: string): Promise<AnalysisOut> {
  const task: taskpool.Task = new taskpool.Task(analyzeTask, path, cacheDir, id);
  return await taskpool.execute(task) as AnalysisOut;
}

/** 播放时用：读缓存的频谱和节拍 */
export class SongSpectrum {
  spec: Uint8Array = new Uint8Array(0);
  beats: number[] = [];
  bands: number = 48;
  fps: number = 30;
  groupMax: number[] = [1, 1, 1, 1, 1, 1, 1, 1];
  /** 每段的「底」（15 分位）：减掉它再归一化，安静处和响亮处拉开差距（响的段落低频常常顶满） */
  groupMin: number[] = [0, 0, 0, 0, 0, 0, 0, 0];
  /** 整首歌的响度系数：平均能量低的抒情歌整体起伏小（约 0.7），响的电子/摇滚接近 1 */
  loud: number = 1;
  /** 段落能量（每帧一个，约 4 秒滑动平均 ÷ 90 分位）：主歌约 0.5～0.8，副歌、高潮约 1 */
  env: Float32Array = new Float32Array(0);
}

// 48 个对数频带（40Hz~16kHz）分到 8 段：20-60 / 60-250 / 250-500 / 500-2k / 2k-4k / 4k-6k / 6k-12k / 12k+
export const GROUPS: number[][] = [[0, 3], [3, 15], [15, 20], [20, 32], [32, 37], [37, 40], [40, 46], [46, 48]];

/**
 * 读取缓存并计算播放所需的统计量（每段满格/底、整首响度、段落能量）。
 * @returns 缓存不存在（还没分析完）返回 null
 */
export function loadSpectrum(cacheDir: string, id: string): SongSpectrum | null {
  const sp: SongSpectrum = new SongSpectrum();
  try {
    const p: string = `${cacheDir}/${id}.spec`;
    const size: number = fs.statSync(p).size;
    const buf: ArrayBuffer = new ArrayBuffer(size);
    const f: fs.File = fs.openSync(p, fs.OpenMode.READ_ONLY);
    fs.readSync(f.fd, buf);
    fs.closeSync(f);
    sp.spec = new Uint8Array(buf);
    sp.beats = JSON.parse(fs.readTextSync(`${cacheDir}/${id}.beats`)) as number[];
  } catch (e) {
    return null;
  }
  // 每段取整首歌的 98 分位当作满格、15 分位当作底
  const frames: number = Math.floor(sp.spec.length / sp.bands);
  for (let g = 0; g < 8; g++) {
    const vals: number[] = [];
    for (let f = 0; f < frames; f += 2) {
      vals.push(groupValue(sp, f, g));
    }
    vals.sort((a: number, b: number): number => a - b);
    // 满格取 98 分位而非最大值：忽略极少数尖峰；至少 8，防止安静歌曲被放大成噪声
    sp.groupMax[g] = Math.max(8, vals[Math.floor(vals.length * 0.98)] ?? 1);
    // 底取 15 分位，且至少比满格低 8，保证后面除数不为 0
    sp.groupMin[g] = Math.min(sp.groupMax[g] - 8, vals[Math.floor(vals.length * 0.15)] ?? 0);
  }
  // 整体能量曲线：每帧 48 个频带的平均值
  const tot: Float32Array = new Float32Array(frames);
  let sum: number = 0;
  for (let f = 0; f < frames; f++) {
    let s: number = 0;
    for (let i = 0; i < sp.bands; i++) {
      s += sp.spec[f * sp.bands + i];
    }
    tot[f] = s / sp.bands;
    sum += tot[f];
  }
  // 响度系数：实测平均能量 130（安静）～175（响亮），映射到 0.7～1.05
  const mean: number = frames > 0 ? sum / frames : 150;
  // 线性映射：平均能量 130 -> 0.7，175 -> 1.05，并夹在 [0.7, 1.05]
  sp.loud = Math.min(1.05, Math.max(0.7, 0.7 + (mean - 130) / 45 * 0.35));
  // 段落能量：120 帧（4 秒）滑动平均，再除以 90 分位
  // 滑动窗口 120 帧 = 4 秒（30fps）
  const W: number = 120;
  const env: Float32Array = new Float32Array(frames);
  let acc: number = 0;
  for (let f = 0; f < frames + W / 2; f++) {
    if (f < frames) {
      acc += tot[f];
    }
    if (f - W >= 0) {
      acc -= tot[f - W];
    }
    const c: number = f - W / 2;
    if (c >= 0 && c < frames) {
      // 窗口居中：第 c 帧的值是以它为中心的平均（开头窗口不满时除以实际帧数）
      env[c] = acc / Math.min(W, f + 1);
    }
  }
  const sorted: number[] = Array.from(env).filter((_v: number, i: number): boolean => i % 4 === 0);
  sorted.sort((a: number, b: number): number => a - b);
  // 用 90 分位做基准（隔 4 帧抽样加速），使高潮段约等于 1，主歌 0.5~0.8
  const p90: number = Math.max(1, sorted[Math.floor(sorted.length * 0.9)] ?? 1);
  for (let f = 0; f < frames; f++) {
    // 限幅 [0.35, 1.15]：再安静的段落也保留起伏，再响的也不爆表
    env[f] = Math.min(1.15, Math.max(0.35, env[f] / p90));
  }
  sp.env = env;
  return sp;
}

/** 取第 frame 帧第 g 段（对应 GROUPS 的频带范围）的平均能量 */
export function groupValue(sp: SongSpectrum, frame: number, g: number): number {
  const a: number = GROUPS[g][0], b: number = GROUPS[g][1];
  let s: number = 0;
  for (let i = a; i < b; i++) {
    s += sp.spec[frame * sp.bands + i];
  }
  return s / (b - a);
}
