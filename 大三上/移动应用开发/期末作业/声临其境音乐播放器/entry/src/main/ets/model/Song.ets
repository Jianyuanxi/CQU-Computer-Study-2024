/**
 * 歌曲数据模型。
 * SongData 是存进 library.json 的纯数据；Song 是界面观察用的 V2 可观察对象（联网补全后标题、封面会变）。
 */
/** 持久化到 library.json 的歌曲数据；所有路径都是应用沙箱内的绝对路径 */
export interface SongData {
  id: string;
  title: string;
  artist: string;
  album: string;
  year: string;
  path: string;        // 沙箱里音频文件的绝对路径
  cover: string;       // 沙箱里封面 png 路径，空串表示没有
  lyric: string;       // 沙箱里 lrc 路径，空串表示没有
  durMs: number;
  initial: string;     // 拼音首字母 A~Z，其他为 #
  hue: number;         // 封面主题色色相 0~360
  sat: number;         // 主题色饱和度 0~1
  coverOk: boolean;    // 封面够亮，能铺进画面
  bpm: number;
  finger: number[];    // 律动指纹：14 段平均能量 0~1
  analyzed: boolean;
  onlineDone: boolean; // 已联网补全过（成功或确认查不到），不再重复查
  addedAt: number;
  plays: number;
  lastPlay: number;
  fav: boolean;
}

/**
 * 界面观察用的歌曲对象。d 整体替换才会触发刷新（@Trace 只追踪引用变化），
 * 所以修改字段统一走 update()。
 */
@ObservedV2
export class Song {
  @Trace d: SongData;

  constructor(d: SongData) {
    this.d = d;
  }

  /** 改了字段后整体替换，触发界面刷新 */
  update(fn: (d: SongData) => void): void {
    const c: SongData = Song.clone(this.d);
    fn(c);
    this.d = c;
  }

  /** 深拷贝一份 SongData（finger 数组也复制，避免新旧对象共享同一数组） */
  static clone(d: SongData): SongData {
    const c: SongData = {
      id: d.id, title: d.title, artist: d.artist, album: d.album, year: d.year, path: d.path, cover: d.cover,
      lyric: d.lyric, durMs: d.durMs, initial: d.initial, hue: d.hue, sat: d.sat, coverOk: d.coverOk, bpm: d.bpm,
      finger: d.finger.slice(), analyzed: d.analyzed, onlineDone: d.onlineDone, addedAt: d.addedAt, plays: d.plays,
      lastPlay: d.lastPlay, fav: d.fav
    };
    return c;
  }
}

/** 主题色：HSV 转 0~1 的 RGB */
export function hsv(h: number, s: number, v: number): number[] {
  const f = (n: number): number => {
    // 标准 HSV->RGB 公式：f(n) 求某一通道，k 是色相所在的 60 度扇区位置，n=5/3/1 分别对应 R/G/B
    const k: number = (n + h / 60) % 6;
    return v - v * s * Math.max(0, Math.min(k, 4 - k, 1));
  };
  return [f(5), f(3), f(1)];
}

/** 0~1 RGB 转 #RRGGBB */
export function hex(c: number[], alpha?: number): string {
  const h = (v: number): string => Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16).padStart(2, '0');
  const a: string = alpha === undefined ? '' : h(alpha);
  return `#${a}${h(c[0])}${h(c[1])}${h(c[2])}`;
}

/** #RRGGBB 加透明度 → #AARRGGBB（ArkUI 的 8 位色值透明度在前，拼在末尾会变成别的颜色） */
export function withA(c: string, alpha: number): string {
  const rgb: string = c.length === 9 ? c.substring(3) : c.substring(1);
  return `#${Math.round(Math.max(0, Math.min(1, alpha)) * 255).toString(16).padStart(2, '0')}${rgb}`;
}

/** 界面强调色：在深色底上调到够亮、不刺眼 */
export function accentOf(hue: number, sat: number, alpha?: number): string {
  return hex(hsv(hue, Math.min(0.62, Math.max(0.32, sat * 0.8)), 0.96), alpha);
}

/** 毫秒转 m:ss 文本，负数按 0 处理 */
export function fmtTime(ms: number): string {
  const s: number = Math.max(0, Math.floor(ms / 1000));
  return `${Math.floor(s / 60)}:${(s % 60).toString().padStart(2, '0')}`;
}
