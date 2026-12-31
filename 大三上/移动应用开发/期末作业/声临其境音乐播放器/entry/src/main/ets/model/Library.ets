/**
 * 曲库：歌曲列表的读写、导入（复制进沙箱 → 读标签和封面 → 取主题色 → 后台分析节拍频谱 → 联网补全）。
 * 数据存在 <files>/library.json，封面存 <files>/covers，分析缓存存 <files>/cache。
 */
import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { media } from '@kit.MediaKit';
import { image } from '@kit.ImageKit';
import { i18n } from '@kit.LocalizationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Song, SongData } from './Song';
import { analyzeSong, AnalysisOut } from './Analysis';
import { Zh } from './Zh';

/** 导入进度：每一项是各阶段已完成的数量，界面据此显示进度条（bump 整体替换以触发刷新） */
export class ImportProgress {
  total: number = 0;
  copied: number = 0;
  analyzed: number = 0;
  online: number = 0;
  onlineTotal: number = 0;
}

/** 自建歌单：存进 playlists.json */
export interface PlaylistData {
  id: string;
  name: string;
  ids: string[];
  createdAt: number;
}

/**
 * 曲库单例：持有全部歌曲和歌单，负责持久化（library.json / playlists.json）、
 * 导入、标签与封面读取、后台节拍分析调度。
 */
@ObservedV2
export class Library {
  // 单例：播放器、卡片、界面共用同一份曲库
  private static inst: Library | undefined = undefined;

  static get(): Library {
    if (Library.inst === undefined) {
      Library.inst = new Library();
    }
    return Library.inst;
  }

  @Trace songs: Song[] = [];
  @Trace progress: ImportProgress = new ImportProgress();
  @Trace importing: boolean = false;
  @Trace version: number = 0;           // 曲库有变化就 +1，列表据此重建分组
  @Trace playlists: PlaylistData[] = [];  // 自建歌单（整体替换触发刷新）

  dir: string = '';
  cacheDir: string = '';
  coverDir: string = '';
  lrcDir: string = '';
  private ctx: common.UIAbilityContext | undefined = undefined;
  private translit: i18n.Transliterator | undefined = undefined;
  private saveTimer: number = -1;
  /** 某首歌分析完成的回调（播放服务据此加载频谱，避免互相 import） */
  onAnalyzed: (id: string) => void = (id: string) => {};

  /**
   * 初始化：建好沙箱目录，读取歌单和曲库 JSON，并做一次数据清洗
   * （去重、清掉早期内置示例曲、繁体转简体、修复乱码标签），最后恢复未完成的分析任务。
   * @param ctx 应用上下文，filesDir 是所有数据的根目录
   */
  async init(ctx: common.UIAbilityContext): Promise<void> {
    this.ctx = ctx;
    this.dir = ctx.filesDir;
    this.cacheDir = `${this.dir}/cache`;
    this.coverDir = `${this.dir}/covers`;
    this.lrcDir = `${this.dir}/lyrics`;
    for (const d of [`${this.dir}/music`, this.cacheDir, this.coverDir, this.lrcDir]) {
      if (!fs.accessSync(d)) {
        fs.mkdirSync(d);
      }
    }
    try {
      // Any-Latn 转写：用于把中文歌名转成拼音取首字母；设备不支持时退化为只认英文字母
      this.translit = i18n.Transliterator.getInstance('Any-Latn');
    } catch (e) {
      hilog.warn(0, 'Library', 'no transliterator');
    }
    const pl: string = `${this.dir}/playlists.json`;
    if (fs.accessSync(pl)) {
      this.playlists = JSON.parse(fs.readTextSync(pl)) as PlaylistData[];
    }
    const p: string = `${this.dir}/library.json`;
    if (fs.accessSync(p)) {
      // 文件可能被手动删掉，先过滤掉路径已不存在的条目
      const arr: SongData[] = JSON.parse(fs.readTextSync(p)) as SongData[];
      // 去重：同名同歌手且时长差不到 1.5 秒的视为同一首（以前重复导入留下的）
      const kept: SongData[] = [];
      for (const d of arr.filter((x: SongData): boolean => fs.accessSync(x.path))) {
        // 早期版本内置的示例曲（music/d1.mp3 … d6.m4a）一并清掉，曲库只留用户自己导入的歌
        if (kept.some((k: SongData): boolean => Library.same(k, d)) || /\/music\/d[1-6]\.(mp3|flac|m4a)$/.test(d.path)) {
          this.removeFile(d.path);
        } else {
          kept.push(d);
        }
      }
      let repaired: boolean = false;
      for (const d of kept) {   // 旧数据里的繁体歌名、歌手、专辑转简体；字节序读错的乱码修回来
        const t: string = Library.fixTag(d.title);
        if (t !== d.title) {
          repaired = true;
          d.onlineDone = false;   // 原来按乱码查不到，修好后重新补
        }
        d.title = Zh.simp(t);
        d.artist = Zh.simp(Library.fixTag(d.artist));
        d.album = Zh.simp(Library.fixTag(d.album));
      }
      this.songs = kept.map((d: SongData): Song => new Song(d));
      if (kept.length < arr.length || repaired) {
        this.save();
      }
      this.version++;
    }
    this.resumePending();
  }

  /** 从文件选择器拿到的 uri：复制进沙箱再导入 */
  async importUris(uris: string[]): Promise<void> {
    const paths: string[] = [];
    this.importing = true;
    const pg: ImportProgress = new ImportProgress();
    pg.total = uris.length;
    this.progress = pg;
    for (const u of uris) {
      try {
        const name: string = decodeURIComponent(u.substring(u.lastIndexOf('/') + 1));
        const src: fs.File = fs.openSync(u, fs.OpenMode.READ_ONLY);
        // 曲库里已有同名、同大小的文件：是同一首，不再复制（全选整个文件夹重新导入时省掉大量拷贝）
        const size: number = fs.statSync(src.fd).size;
        if (this.songs.some((s: Song): boolean => Library.fileKey(s.d.path) === name &&
          fs.accessSync(s.d.path) && fs.statSync(s.d.path).size === size)) {
          fs.closeSync(src);
          this.bump((p: ImportProgress) => p.copied++);
          continue;
        }
        // 保留原文件名，这样一起选上的同名 .lrc 能对上；重名才加时间戳
        let dst: string = `${this.dir}/music/${name}`;
        if (fs.accessSync(dst)) {
          dst = `${this.dir}/music/${Date.now()}_${name}`;
        }
        fs.copyFileSync(src.fd, dst);
        fs.closeSync(src);
        paths.push(dst);
        this.bump((p: ImportProgress) => p.copied++);
      } catch (e) {
        hilog.error(0, 'Library', 'copy fail %{public}s', JSON.stringify(e));
      }
    }
    await this.addFiles(paths);
  }

  /**
   * 是否同一首歌：时长相差不到 1.5 秒，并且标题、歌手相同，或原文件名相同。
   * 联网补全会改掉「未知歌手」、写反的歌名，同一个文件再导入时标签就对不上了，所以还要比文件名。
   */
  static same(a: SongData, b: SongData): boolean {
    if (Math.abs(a.durMs - b.durMs) >= 1500) {
      return false;
    }
    return (a.title === b.title && a.artist === b.artist) || Library.fileKey(a.path) === Library.fileKey(b.path);
  }

  /**
   * 修标签文字：有些 UTF-16 标签被按错字节序解码，每个字的两个字节对调（「Hello」变成「￾䠀攀氀氀漀」，
   * 开头的 U+FFFE 是对调后的 BOM）。认出来就逐字换回，再去掉 BOM 和空字符。
   */
  static fixTag(v: string): string {
    let s: string = v;
    const swapped: boolean = s.charCodeAt(0) === 0xFFFE ||
      (s.length > 1 && Array.from(s).every((ch: string): boolean => {
        const c: number = ch.charCodeAt(0);
        return c >= 0x2000 && (c & 0xFF) === 0;   // 高字节是 ASCII、低字节是 0
      }));
    if (swapped) {
      let o: string = '';
      for (let i = 0; i < s.length; i++) {
        const c: number = s.charCodeAt(i);
        o += String.fromCharCode(((c & 0xFF) << 8) | (c >> 8));
      }
      s = o;
    }
    return s.replace(/[﻿￾\u0000]/g, '').trim();
  }

  /** 原文件名：去掉目录和重名时加的「时间戳_」前缀 */
  private static fileKey(path: string): string {
    return path.substring(path.lastIndexOf('/') + 1).replace(/^\d{13}_/, '');
  }

  /** 删除文件，失败（文件已不在）忽略 */
  private removeFile(path: string): void {
    try {
      fs.unlinkSync(path);
    } catch (e) {
      // 文件已不在就算了
    }
  }

  /** 复制一份进度、让回调修改后整体替换：ImportProgress 不是 @Trace 对象，只有换引用界面才会刷新 */
  private bump(fn: (p: ImportProgress) => void): void {
    const p: ImportProgress = new ImportProgress();
    p.total = this.progress.total;
    p.copied = this.progress.copied;
    p.analyzed = this.progress.analyzed;
    p.online = this.progress.online;
    p.onlineTotal = this.progress.onlineTotal;
    fn(p);
    this.progress = p;
  }

  /**
   * 导入流程第一步只读标签和封面（很快，读完就能播放），节拍分析在后台排队做。
   */
  private async addFiles(all: string[]): Promise<void> {
    // 先复制完所有文件（含 .lrc）再读标签，.lrc 本身不进曲库
    const paths: string[] = all.filter((p: string): boolean => !p.toLowerCase().endsWith('.lrc'));
    this.importing = true;
    if (this.progress.total < paths.length) {
      this.bump((p: ImportProgress) => {
        p.total = paths.length;
        p.copied = paths.length;
      });
    }
    const added: Song[] = [];
    for (const path of paths) {
      const d: SongData = await this.readMeta(path);
      // 曲库里已有同一首就跳过，并删掉刚复制进来的副本
      const dup: boolean = this.songs.some((s: Song): boolean => Library.same(s.d, d)) ||
        added.some((s: Song): boolean => Library.same(s.d, d));
      if (dup) {
        this.removeFile(path);
        continue;
      }
      added.push(new Song(d));
    }
    this.songs = this.songs.concat(added);
    this.version++;
    this.save();
    for (const s of added) {
      await this.analyze(s);
      this.bump((p: ImportProgress) => p.analyzed++);
    }
    this.importing = false;
  }

  /** 启动后补做上次没分析完的歌；延迟 800ms，先让首页画出来，不和界面抢 CPU */
  private resumePending(): void {
    const todo: Song[] = this.songs.filter((s: Song): boolean => !s.d.analyzed);
    if (todo.length === 0) {
      return;
    }
    setTimeout(async () => {
      for (const s of todo) {
        await this.analyze(s);
      }
    }, 800);
  }

  // 正在分析的任务表：键是歌曲 id，用来让同一首的并发请求共用一次分析
  private analyzing: Map<string, Promise<void>> = new Map<string, Promise<void>>();

  /**
   * 分析一首（同一首正在分析就复用那次，不重复解码）。后台按顺序分析的同时，
   * 播放器可以直接调用它让正在播放 / 下一首插队——taskpool 是多线程，两首可同时跑。
   */
  analyze(s: Song): Promise<void> {
    if (s.d.analyzed) {
      return Promise.resolve();
    }
    const running: Promise<void> | undefined = this.analyzing.get(s.d.id);
    if (running !== undefined) {
      return running;
    }
    const p: Promise<void> = this.doAnalyze(s).finally(() => this.analyzing.delete(s.d.id));
    this.analyzing.set(s.d.id, p);
    return p;
  }

  /** 真正执行分析（taskpool 后台线程），成功后写回 bpm、律动指纹并通知播放服务加载频谱 */
  private async doAnalyze(s: Song): Promise<void> {
    try {
      const r: AnalysisOut = await analyzeSong(s.d.path, this.cacheDir, s.d.id);
      if (r.ok) {
        s.update((d: SongData) => {
          d.analyzed = true;
          d.bpm = r.bpm;
          d.finger = r.finger;
          if (d.durMs <= 0) {
            d.durMs = r.durMs;
          }
        });
        hilog.info(0, 'Library', 'analyzed %{public}s in %{public}d ms, bpm %{public}d', s.d.title, r.ms, r.bpm);
        this.onAnalyzed(s.d.id);
      } else {
        hilog.warn(0, 'Library', 'analyze fail %{public}s', r.error);
      }
    } catch (e) {
      hilog.error(0, 'Library', 'analyze task error %{public}s', JSON.stringify(e));
    }
    this.save();
  }

  /** 读文件自带标签（歌名、歌手、专辑、时长）和内嵌封面 */
  private async readMeta(path: string): Promise<SongData> {
    const id: string = `${Date.now().toString(36)}${Math.floor(Math.random() * 1e6).toString(36)}`;
    // 从文件名猜歌名歌手：去掉扩展名、重名时间戳前缀、开头的曲序号，再按「歌手 - 歌名」拆开
    let base: string = path.substring(path.lastIndexOf('/') + 1).replace(/\.[^.]+$/, '').replace(/^\d{10,}_/, '');
    base = base.replace(/^\s*\d{1,3}[\s.\-_、]+/, '');
    const parts: string[] = base.split(/\s+-\s+|\s*-\s*/);
    const d: SongData = {
      id: id, title: parts.length > 1 ? parts.slice(1).join('-') : base, artist: parts.length > 1 ? parts[0] : '未知歌手',
      album: '', year: '', path: path, cover: '', lyric: '', durMs: 0, initial: '#', hue: 168, sat: 0.5, coverOk: false,
      bpm: 0, finger: [], analyzed: false, onlineDone: false, addedAt: Date.now(), plays: 0, lastPlay: 0, fav: false
    };
    let f: fs.File | undefined = undefined;
    try {
      f = fs.openSync(path, fs.OpenMode.READ_ONLY);
      const ex: media.AVMetadataExtractor = await media.createAVMetadataExtractor();
      ex.fdSrc = { fd: f.fd, offset: 0, length: fs.statSync(path).size };
      const m: media.AVMetadata = await ex.fetchMetadata();
      // ID3 UTF-16 标签会带 BOM，不去掉的话同一歌手会被当成两个
      // 标签清洗：修字节序乱码 -> 去 BOM -> 转简体
      const clean = (v: string | undefined): string => Zh.simp(Library.fixTag(v ?? ''));
      m.title = clean(m.title);
      m.artist = clean(m.artist);
      m.album = clean(m.album);
      if (m.title) {
        d.title = m.title;
      }
      if (m.artist) {
        d.artist = m.artist;
      }
      if (m.album) {
        d.album = m.album;
      }
      if (m.duration) {
        d.durMs = Number(m.duration);
      }
      try {
        const pm: image.PixelMap = await ex.fetchAlbumCover();
        await this.saveCover(d, pm);
      } catch (e) {
        hilog.info(0, 'Library', 'no embedded cover: %{public}s', d.title);
      }
      await ex.release();
    } catch (e) {
      hilog.warn(0, 'Library', 'meta fail %{public}s', JSON.stringify(e));
    } finally {
      if (f !== undefined) {
        fs.closeSync(f);
      }
    }
    // 同名 .lrc 优先（不联网）
    const lrcPath: string = path.replace(/\.[^./]+$/, '.lrc');
    if (fs.accessSync(lrcPath)) {
      d.lyric = lrcPath;
    }
    d.initial = this.initialOf(d.title);
    if (!d.cover) {
      d.hue = hashHue(d.title + d.artist);
    }
    return d;
  }

  /** 封面存成 png，并按「色相投票」取主题色 */
  async saveCover(d: SongData, pm: image.PixelMap): Promise<void> {
    const info: image.ImageInfo = await pm.getImageInfo();
    const side: number = Math.min(info.size.width, info.size.height);
    // 大图先缩小，避免内嵌的超大封面占用磁盘和内存
    if (side > 600) {
      await pm.scale(600 / side, 600 / side);
    }
    const packer: image.ImagePacker = image.createImagePacker();
    const data: ArrayBuffer = await packer.packToData(pm, { format: 'image/png', quality: 90 });
    await packer.release();
    const p: string = `${this.coverDir}/${d.id}_${Date.now()}.png`;
    const f: fs.File = fs.openSync(p, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    fs.writeSync(f.fd, data);
    fs.closeSync(f);
    d.cover = p;
    // 缩到 24×24 取色
    const sInfo: image.ImageInfo = await pm.getImageInfo();
    await pm.scale(24 / sInfo.size.width, 24 / sInfo.size.height);
    const small: image.ImageInfo = await pm.getImageInfo();
    const buf: ArrayBuffer = new ArrayBuffer(pm.getPixelBytesNumber());
    await pm.readPixelsToBuffer(buf);
    const theme: number[] = paletteOf(new Uint8Array(buf), small.size.width * small.size.height, small.pixelFormat);
    d.hue = theme[0];
    d.sat = theme[1];
    d.coverOk = theme[2] > 0.5;
    await pm.release();
  }

  /** 取标题首字母作为索引：英文直接大写，中文转拼音取首字母，其他归入 # */
  initialOf(title: string): string {
    const c: string = title.trim().charAt(0);
    if (/[A-Za-z]/.test(c)) {
      return c.toUpperCase();
    }
    if (this.translit !== undefined) {
      // normalize('NFD') 把带声调的拼音拆成「字母 + 声调符号」，再删掉声调符号（U+0300~U+036F）
      const py: string = this.translit.transform(c).normalize('NFD').replace(/[̀-ͯ]/g, '');
      const k: string = py.charAt(0).toUpperCase();
      if (/[A-Z]/.test(k)) {
        return k;
      }
    }
    return '#';
  }

  /** 防抖保存 */
  save(): void {
    clearTimeout(this.saveTimer);
    // 防抖：300ms 内连续多次保存（如批量补全）只写一次盘
    this.saveTimer = setTimeout(() => {
      const arr: SongData[] = this.songs.map((s: Song): SongData => s.d);
      const f: fs.File = fs.openSync(`${this.dir}/library.json`, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      fs.writeSync(f.fd, JSON.stringify(arr));
      fs.closeSync(f);
    }, 300);
  }

  /** 按 id 查歌曲，找不到返回 undefined */
  find(id: string): Song | undefined {
    return this.songs.find((s: Song): boolean => s.d.id === id);
  }

  // ---------- 自建歌单 ----------
  /** 新建歌单并立即持久化 */
  createPlaylist(name: string): PlaylistData {
    const p: PlaylistData = { id: `pl${Date.now()}`, name: name, ids: [], createdAt: Date.now() };
    this.playlists = this.playlists.concat([p]);
    this.savePlaylists();
    return p;
  }

  /** 删除歌单（只删歌单记录，不影响歌曲本身） */
  deletePlaylist(id: string): void {
    this.playlists = this.playlists.filter((p: PlaylistData): boolean => p.id !== id);
    this.savePlaylists();
  }

  /** 歌曲在歌单里就移除，不在就加入；返回操作后是否在歌单里 */
  toggleInPlaylist(plId: string, songId: string): boolean {
    let inside: boolean = false;
    this.playlists = this.playlists.map((p: PlaylistData): PlaylistData => {
      if (p.id !== plId) {
        return p;
      }
      inside = !p.ids.includes(songId);
      const ids: string[] = inside ? p.ids.concat([songId]) : p.ids.filter((x: string): boolean => x !== songId);
      const n: PlaylistData = { id: p.id, name: p.name, ids: ids, createdAt: p.createdAt };
      return n;
    });
    this.savePlaylists();
    return inside;
  }

  /** 歌单里的歌曲对象列表；已从曲库删掉的 id 自动跳过 */
  playlistSongs(p: PlaylistData): Song[] {
    const out: Song[] = [];
    for (const id of p.ids) {
      const s: Song | undefined = this.find(id);
      if (s !== undefined) {
        out.push(s);
      }
    }
    return out;
  }

  /** 歌单保存：数据量小，直接整体覆盖写 */
  private savePlaylists(): void {
    const f: fs.File = fs.openSync(`${this.dir}/playlists.json`, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    fs.writeSync(f.fd, JSON.stringify(this.playlists));
    fs.closeSync(f);
  }
}

/** 没有封面时用「歌名+歌手」哈希出一个稳定色相，保证同一首歌每次主题色相同 */
export function hashHue(s: string): number {
  let h: number = 7;
  for (let i = 0; i < s.length; i++) {
    h = (h * 31 + s.charCodeAt(i)) % 360;
  }
  return h;
}

/**
 * 主题色：按色相分 36 格，每个像素按「饱和度 × 亮度²」投票，取票最多的色相区。
 * 返回 [色相, 饱和度, 封面是否够亮(1/0)]
 */
export function paletteOf(px: Uint8Array, n: number, fmt: image.PixelMapFormat): number[] {
  // 像素格式可能是 BGRA 或 RGBA，R/B 通道位置对调
  const bgra: boolean = fmt === image.PixelMapFormat.BGRA_8888;
  const bins: number[] = new Array<number>(36).fill(0);
  const sats: number[] = new Array<number>(36).fill(0);
  const lums: number[] = [];
  let tot: number = 0;
  for (let i = 0; i < n; i++) {
    const r: number = px[i * 4 + (bgra ? 2 : 0)] / 255, g: number = px[i * 4 + 1] / 255, b: number = px[i * 4 + (bgra ? 0 : 2)] / 255;
    const mx: number = Math.max(r, g, b), mn: number = Math.min(r, g, b), dd: number = mx - mn;
    lums.push(r * 0.3 + g * 0.59 + b * 0.11);
    const s: number = mx > 0 ? dd / mx : 0;
    if (s < 0.15 || mx < 0.12) {
      continue;
    }
    let h: number = mx === r ? ((g - b) / dd) % 6 : mx === g ? (b - r) / dd + 2 : (r - g) / dd + 4;
    h *= 60;
    if (h < 0) {
      h += 360;
    }
    // 投票权重 = 饱和度 × 亮度²：鲜艳且明亮的面积更能代表封面「主色」，灰暗背景几乎不投票
    const w: number = s * mx * mx;
    // 色相每 10 度一格，共 36 格
    const k: number = Math.floor(h / 10) % 36;
    bins[k] += w;
    sats[k] += s * w;
    tot += w;
  }
  // 取亮度第 85 百分位判断封面是否够亮（能否直接铺进画面）
  lums.sort((a: number, b: number): number => a - b);
  const bright: number = lums[Math.floor(lums.length * 0.85)] > 0.22 ? 1 : 0;
  if (tot / Math.max(1, n) < 0.015) {
    // 几乎没有彩色像素（黑白灰封面）时，退回默认青绿色
    return [168, 0.5, bright];   // 黑白灰封面：用青绿色
  }
  let best: number = 0;
  let bestV: number = -1;
  for (let i = 0; i < 36; i++) {
    // 平滑：当前格 50% + 左右相邻格各 25%，避免主色被切成两半时票数分散
    const v: number = bins[i] * 0.5 + (bins[(i + 35) % 36] + bins[(i + 1) % 36]) * 0.25;
    if (v > bestV) {
      bestV = v;
      best = i;
    }
  }
  return [best * 10 + 5, bins[best] > 0 ? sats[best] / bins[best] : 0.5, bright];
}
