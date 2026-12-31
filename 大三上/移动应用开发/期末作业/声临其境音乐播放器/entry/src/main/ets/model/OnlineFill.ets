/**
 * 联网补全队列：缺歌词/封面/歌手的歌放进队列，后台逐首查。
 * - 歌词：LRCLIB（约每秒 1.5 次，429 时按 Retry-After 退避），选时长最接近的那版
 * - 歌手/专辑/封面：iTunes Search（约每分钟 20 次，华语按 hk → tw → cn → us 查，外文只查 us），
 *   查不到再用 Deezer 搜索（免注册，欧美独立音乐更全）；还不行就把歌名、歌手对调再查一遍（文件名常写反）
 * - 匹配：标题去掉版本说明后一致 + 歌手整名一致（拆成单个人名比）+ 时长接近，防止配到翻唱、加速版
 * - 正在播放的歌插队；同专辑封面只查一次
 */
import { http } from '@kit.NetworkKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Song, SongData } from './Song';
import { Library } from './Library';
import { Zh } from './Zh';

/** LRCLIB 搜索结果项（只列用到的字段）：syncedLyrics 是带时间轴的 LRC，plainLyrics 无时间轴不使用 */
interface LrcItem {
  trackName?: string;
  artistName?: string;
  albumName?: string;
  duration?: number;
  syncedLyrics?: string;
  plainLyrics?: string;
}

/** iTunes Search 结果项：artworkUrl100 是 100x100 缩略图地址，换尺寸后缀可得大图 */
interface ItunesItem {
  trackName?: string;
  artistName?: string;
  collectionName?: string;
  artworkUrl100?: string;
  releaseDate?: string;
  trackTimeMillis?: number;
}

interface ItunesResp {
  resultCount: number;
  results: ItunesItem[];
}

interface DeezerArtist {
  name?: string;
}

interface DeezerAlbum {
  title?: string;
  cover_xl?: string;
}

/** Deezer 搜索结果项；duration 单位是秒，与 iTunes 的毫秒不同，比较前要换算 */
interface DeezerItem {
  title?: string;
  duration?: number;   // 秒
  artist?: DeezerArtist;
  album?: DeezerAlbum;
}

interface DeezerResp {
  data?: DeezerItem[];
}

/** 在线查到的歌曲信息（iTunes / Deezer 统一成一种） */
class MetaHit {
  artist: string = '';
  album: string = '';
  year: string = '';
  cover: string = '';   // 大图地址
}

/** 一次 HTTP GET 的结果；code 为 -1 表示网络异常，retryAfter 是服务器要求的等待秒数 */
class HttpOut {
  code: number = 0;
  body: string = '';
  retryAfter: number = 0;
}

// 可 await 的延迟，用于限频等待
const sleep = (ms: number): Promise<void> => new Promise<void>((r: () => void) => setTimeout(r, ms));

/** 比对用：转简体、去掉空格标点、括号里的版本说明（Live、伴奏等） */
function norm(s: string): string {
  return Zh.simp(s).toLowerCase().replace(/[（(][^）)]*[）)]/g, '').replace(/[\s·'"’()（）\[\]【】\-_.,，。!！?？]/g, '');
}

/** 查询用：去掉括号里的版本说明（0.8x、Remix、Live…），否则搜索引擎找不到原曲 */
function cleanTitle(s: string): string {
  return s.replace(/\s*[（(\[【][^）)\]】]*[）)\]】]/g, '').trim() || s;
}

/** 歌手拆成单个人名（& 、 / feat 等分隔），整名相同才算同一人：避免「Matte」配到「Matteo Cole」 */
function artistTokens(s: string): string[] {
  const out: string[] = [];
  Zh.simp(s).toLowerCase()
    .split(/\s*(?:&|,|，|、|\/|_|;)\s*|\s+(?:x|feat\.?|ft\.?|with)\s+/)
    .map((t: string): string => norm(t))
    .filter((t: string): boolean => t.length > 0)
    .forEach((t: string) => {
      out.push(t);
      // 中英文艺名连写（「G.E.M. 邓紫棋」）：曲库可能只写其中一半（iTunes「鄧紫棋」、Deezer「G.E.M.」），两半各算一个名字
      const cjk: string = t.replace(/[^一-鿿]/g, '');
      const lat: string = t.replace(/[一-鿿]/g, '');
      if (cjk.length >= 2 && lat.length >= 2) {
        out.push(cjk, lat);
      }
    });
  return out;
}

/** 歌手是否匹配：本地歌手未知则不限制；否则整名相同或任一单个人名相同 */
function sameArtist(local: string, remote: string): boolean {
  if (!local) {
    return true;
  }
  const b: string[] = artistTokens(remote);
  return norm(local) === norm(remote) || artistTokens(local).some((t: string): boolean => b.includes(t));
}

/** LRCLIB 有些条目把歌手写进标题（「EKKSTACY - i walk…」），比对前去掉这个前缀 */
function trackOf(name: string, artist: string): string {
  const i: number = name.indexOf(' - ');
  if (i > 0 && sameArtist(artist, name.substring(0, i))) {
    return name.substring(i + 3);
  }
  return name;
}

/** 时长是否接近：知道歌手时放宽到 10 秒（同一专辑的封面即可），不知道歌手时要 4 秒内 */
function durOk(remoteMs: number, localMs: number, artistKnown: boolean): boolean {
  if (remoteMs <= 0 || localMs <= 0) {
    return true;
  }
  return Math.abs(remoteMs - localMs) <= (artistKnown ? 10000 : 4000);
}

/** 是否现场版、伴奏版（本地文件不是这类版本时，避免选到它的歌词） */
function isLive(s: string): boolean {
  return /live|演唱会|演唱會|concert|伴奏|instrumental|remix|dj/i.test(s);
}

/** 繁体字占比，用来在同样合适的几版歌词里优先选简体 */
function tradRatio(s: string): number {
  const sample: string = s.substring(0, 400);
  const simp: string = Zh.simp(sample);
  let diff: number = 0;
  for (let i = 0; i < Math.min(sample.length, simp.length); i++) {
    if (sample.charAt(i) !== simp.charAt(i)) {
      diff++;
    }
  }
  return diff / Math.max(1, sample.length);
}

/** 换了匹配规则就加一，旧规则补过的歌重新补 */
export const FILL_VER: number = 3;

/**
 * 联网补全单例：维护后台队列和「优先通道」，查询歌词、封面、歌手、专辑、年份。
 * pending / busyId 是可观察状态，供界面显示补全进度。
 */
@ObservedV2
export class OnlineFill {
  // 单例：整个应用共用一个队列，才能统一限频
  private static inst: OnlineFill | undefined = undefined;

  static get(): OnlineFill {
    if (OnlineFill.inst === undefined) {
      OnlineFill.inst = new OnlineFill();
    }
    return OnlineFill.inst;
  }

  @Trace pending: number = 0;
  @Trace busyId: string = '';
  enabled: boolean = true;
  private queue: string[] = [];
  private running: boolean = false;
  // 上一次请求 LRCLIB / iTunes 的时间戳，用于计算限频需要再等多久
  private lastLrc: number = 0;
  private lastItunes: number = 0;
  private albumCover: Map<string, string> = new Map<string, string>();
  private prio: Set<string> = new Set<string>();   // 正在优先补全的歌（正在播放、即将播放）

  /**
   * 把缺东西的歌放进后台队列；retry=true（手动点「联网补全」）时以前没补上的也再查一次。
   * 顺序：最近放过、放得多的在前（最可能马上要听），其次新导入的。
   */
  enqueueMissing(retry: boolean = false): void {
    const todo: Song[] = Library.get().songs.filter((s: Song): boolean =>
      (retry || !s.d.onlineDone) && (!s.d.lyric || !s.d.cover || s.d.artist === '未知歌手'));
    todo.sort((a: Song, b: Song): number => (b.d.lastPlay - a.d.lastPlay) || (b.d.plays - a.d.plays) || (b.d.addedAt - a.d.addedAt));
    for (const s of todo) {
      this.push(s.d.id, false);
    }
  }

  /**
   * now=true：正在播放 / 下一首，立刻单独开查，不排队；后台队列在它查完前让路。
   * now=false：放进后台队列尾部。
   */
  push(id: string, now: boolean): Promise<void> {
    if (now) {
      const i: number = this.queue.indexOf(id);
      if (i >= 0) {
        this.queue.splice(i, 1);
        this.pending = this.queue.length;
      }
      return this.fillNow(id);
    }
    if (!this.queue.includes(id) && !this.prio.has(id)) {
      this.queue.push(id);
      this.pending = this.queue.length;
      this.run();
    }
    return Promise.resolve();
  }

  /** 优先通道：不进队列，直接查；用 prio 集合防止同一首被重复触发，也让后台队列在此期间让路 */
  private async fillNow(id: string): Promise<void> {
    const s: Song | undefined = Library.get().find(id);
    if (s === undefined || this.prio.has(id) || !this.enabled) {
      return;
    }
    this.prio.add(id);
    const t0: number = Date.now();
    try {
      await this.fillOne(s, true);
    } catch (e) {
      hilog.warn(0, 'Online', 'fill fail %{public}s', JSON.stringify(e));
    }
    this.prio.delete(id);
    hilog.info(0, 'Online', 'prio fill %{public}s %{public}d ms', s.d.title, Date.now() - t0);
    Library.get().save();
  }

  /** 后台请求前调用：有优先补全在跑就先等它 */
  private async yieldToPrio(): Promise<void> {
    while (this.prio.size > 0) {
      await sleep(150);
    }
  }

  /**
   * 后台队列消费循环：一次只处理一首，每首之间先检查是否有优先补全在跑。
   * running 标志防止重复启动多个循环。
   */
  private async run(): Promise<void> {
    if (this.running || !this.enabled) {
      return;
    }
    this.running = true;
    while (this.queue.length > 0) {
      await this.yieldToPrio();
      const id: string | undefined = this.queue.shift();
      this.pending = this.queue.length;
      const s: Song | undefined = id !== undefined ? Library.get().find(id) : undefined;
      if (s === undefined || id === undefined || this.prio.has(id)) {
        continue;
      }
      // 排队期间可能已被优先通道补好，跳过
      if (s.d.onlineDone && s.d.lyric && s.d.cover) {
        continue;   // 优先通道已经补好了
      }
      this.busyId = id;
      try {
        await this.fillOne(s, false);
      } catch (e) {
        hilog.warn(0, 'Online', 'fill fail %{public}s', JSON.stringify(e));
      }
      Library.get().save();
    }
    this.busyId = '';
    this.running = false;
  }

  /** 歌手已知时歌词和封面同时查；不知道歌手就先查歌词（拿到歌手）再查封面 */
  private async fillOne(s: Song, prio: boolean): Promise<void> {
    if (s.d.artist !== '未知歌手') {
      await Promise.all([this.lyricStep(s, prio), this.metaStep(s, prio)]);
    } else {
      await this.lyricStep(s, prio);
      await this.metaStep(s, prio);
    }
    s.update((d: SongData) => {
      d.onlineDone = true;
    });
    this.onFilled?.(s.d.id);
  }

  /** ① 歌词（顺便拿歌手、专辑兜底） */
  private async lyricStep(s: Song, prio: boolean): Promise<void> {
    let artist: string = s.d.artist === '未知歌手' ? '' : s.d.artist;
    let album: string = s.d.album;
    if (!s.d.lyric) {
      // 先用「歌名 歌手」搜；LRCLIB 是全文检索，能容忍一定的不精确
      let items: LrcItem[] = await this.lrclib(`${cleanTitle(s.d.title)} ${artist}`.trim(), prio);
      if (artist && !items.some((it: LrcItem): boolean => norm(trackOf(it.trackName ?? '', artist)) === norm(s.d.title))) {
        // 文件名把歌名和歌手写反时（「Daylight - Seredris」），对调再查
        items = items.concat(await this.lrclib(`${artist} ${cleanTitle(s.d.title)}`, prio));
      }
      // 本地时长（秒），用于挑选最匹配的那一版歌词
      const dur: number = s.d.durMs / 1000;
      const wantLive: boolean = isLive(s.d.title) || isLive(s.d.album) || isLive(s.d.path);
      let best: LrcItem | undefined = undefined;
      let bestScore: number = 1e9;
      // 只要带时间轴的；标题去掉版本说明后必须完全一致，时长差 3 秒以内（不同版本前奏长短不同，时间轴会整体错开）
      for (const it of items) {
        const tn: string = norm(trackOf(it.trackName ?? '', it.artistName ?? ''));
        // 对调的情况：本地「歌名」其实是歌手
        const swapped: boolean = !!artist && tn === norm(artist) && sameArtist(s.d.title, it.artistName ?? '');
        if (!it.syncedLyrics || (tn !== norm(s.d.title) && !swapped)) {
          continue;
        }
        const dd: number = Math.abs((it.duration ?? 0) - dur);
        if (dd > 3) {
          continue;
        }
        const artOk: boolean = swapped || sameArtist(artist, it.artistName ?? '');
        const live: boolean = isLive(`${it.trackName ?? ''} ${it.albumName ?? ''}`);
        const albumOk: boolean = !!album && norm(it.albumName ?? '') === norm(album);
        // 综合评分，越小越好：时长差 + 歌手不符惩罚 20 + 版本类型（现场/录音室）不一致惩罚 8
        // + 专辑相同奖励 1 + 繁体占比（同样合适时优先简体）
        const score: number = dd + (artOk ? 0 : 20) + (live !== wantLive ? 8 : 0) + (albumOk ? -1 : 0) +
          tradRatio(it.syncedLyrics) * 3;
        if (score < bestScore) {
          bestScore = score;
          best = it;
        }
      }
      // 评分阈值 15：宁可不补也不配错歌词
      if (best !== undefined && bestScore < 15) {
        const p: string = `${Library.get().lrcDir}/${s.d.id}.lrc`;
        const f: fs.File = fs.openSync(p, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
        fs.writeSync(f.fd, Zh.simp(best.syncedLyrics ?? ''));
        fs.closeSync(f);
        if (!artist && best.artistName) {
          artist = Zh.simp(best.artistName);
        }
        if (!album && best.albumName) {
          album = Zh.simp(best.albumName);
        }
        s.update((d: SongData) => {
          d.lyric = p;
          d.artist = artist || d.artist;
          d.album = album || d.album;
        });
      }
    }
  }

  /** ② 封面、专辑、年份 */
  private async metaStep(s: Song, prio: boolean): Promise<void> {
    const artist: string = s.d.artist === '未知歌手' ? '' : s.d.artist;
    const album: string = s.d.album;
    if (!s.d.cover || !s.d.album || s.d.artist === '未知歌手') {
      // 同专辑封面缓存：同一张专辑的歌只下载一次封面
      const key: string = norm(`${artist}|${album}`);
      const cached: string | undefined = album ? this.albumCover.get(key) : undefined;
      let hit: MetaHit | undefined = undefined;
      let swapped: boolean = false;
      if (cached === undefined) {
        const versioned: boolean = cleanTitle(s.d.title) !== s.d.title.trim();
        const wantLive: boolean = isLive(s.d.title) || isLive(s.d.album);
        hit = await this.findMeta(cleanTitle(s.d.title), artist, s.d.durMs, versioned, wantLive, prio);
        if (hit === undefined && artist) {
          hit = await this.findMeta(cleanTitle(artist), s.d.title, s.d.durMs, versioned, wantLive, prio);   // 歌名歌手写反
          swapped = hit !== undefined;
        }
      }
      if (hit !== undefined) {
        const h: MetaHit = hit;
        s.update((d: SongData) => {
          if (swapped) {   // 文件标签把歌名和歌手写反了，按查到的结果换回来
            const t: string = d.title;
            d.title = d.artist;
            d.artist = h.artist ? Zh.simp(h.artist) : t;
          }
          if (d.artist === '未知歌手' && h.artist) {
            d.artist = Zh.simp(h.artist);
          }
          if (!d.album && h.album) {
            d.album = Zh.simp(h.album);
          }
          if (!d.year && h.year) {
            d.year = h.year;
          }
        });
        if (!s.d.cover && h.cover) {
          await this.downloadCover(s, h.cover);
          // 封面下载完成后，用最终的歌手|专辑作键记下，同专辑后面的歌直接复用
          this.albumCover.set(norm(`${s.d.artist}|${s.d.album}`), s.d.cover);
        }
      } else if (cached !== undefined && !s.d.cover) {
        s.update((d: SongData) => {
          d.cover = cached;
        });
      }
    }
  }

  /** 先 iTunes（华语查 hk/tw/cn/us，外文只查 us），再 Deezer；标题、歌手、时长都对上才算 */
  /**
   * versioned：本地是 Remix / Live / 倍速等版本。这时查询虽然去掉了版本说明，
   * 但时长必须 4 秒内、并优先同类版本，不会给 Remix 配上原版单曲的封面。
   */
  private async findMeta(title: string, artist: string, durMs: number, versioned: boolean, wantLive: boolean,
    prio: boolean): Promise<MetaHit | undefined> {
    // loose：本地歌手已知且不是特殊版本时，时长容差放宽到 10 秒；否则收紧到 4 秒
    const loose: boolean = !!artist && !versioned;
    // Deezer 不限频，和 iTunes 同时发出去；iTunes 命中优先（华语歌名、年份更准），没命中再用 Deezer 的结果
    const dz: Promise<MetaHit | undefined> = this.deezerHit(title, artist, durMs, loose);
    const it: MetaHit | undefined = await this.itunesHit(title, artist, durMs, loose, wantLive, prio);
    return it ?? await dz;
  }

  /** 在 iTunes 各地区商店里查：华语歌按 hk -> tw -> cn -> us 依次试（cn 区查不到部分歌手），外文只查 us */
  private async itunesHit(title: string, artist: string, durMs: number, loose: boolean, wantLive: boolean,
    prio: boolean): Promise<MetaHit | undefined> {
    const cjk: boolean = /[一-鿿]/.test(title + artist);
    for (const cc of cjk ? ['hk', 'tw', 'cn', 'us'] : ['us']) {
      const ok: ItunesItem[] = (await this.itunes(`${title} ${artist}`.trim(), cc, prio)).filter((it: ItunesItem): boolean =>
        norm(it.trackName ?? '') === norm(title) && sameArtist(artist, it.artistName ?? '') &&
        durOk(it.trackTimeMillis ?? 0, durMs, loose))
        // 时长最接近的排前面：同名歌常有重录版、电影版，时长差几百毫秒以内基本就是本地这一版
        .sort((a: ItunesItem, b: ItunesItem): number =>
          Math.abs((a.trackTimeMillis ?? 0) - durMs) - Math.abs((b.trackTimeMillis ?? 0) - durMs));
      // 同样合适的里优先和本地同类的版本（本地是现场版就选现场版，否则选录音室版）
      const it: ItunesItem | undefined =
        ok.find((x: ItunesItem): boolean => isLive(`${x.trackName ?? ''} ${x.collectionName ?? ''}`) === wantLive) ?? ok[0];
      if (it !== undefined) {
        const h: MetaHit = new MetaHit();
        h.artist = it.artistName ?? '';
        h.album = it.collectionName ?? '';
        h.year = (it.releaseDate ?? '').substring(0, 4);
        h.cover = (it.artworkUrl100 ?? '').replace('100x100bb', '600x600bb');
        return h;
      }
    }
    return undefined;
  }

  /** Deezer 查询（免注册、不限频）：欧美独立音乐更全，作为 iTunes 查不到时的补充 */
  private async deezerHit(title: string, artist: string, durMs: number, loose: boolean): Promise<MetaHit | undefined> {
    const r: HttpOut = await this.getText(`https://api.deezer.com/search?q=${encodeURIComponent(`${title} ${artist}`.trim())}&limit=10`);
    if (r.code === 200) {
      const items: DeezerItem[] = (JSON.parse(r.body) as DeezerResp).data ?? [];
      const it: DeezerItem | undefined = items.filter((x: DeezerItem): boolean =>
        norm(x.title ?? '') === norm(title) && sameArtist(artist, x.artist?.name ?? '') &&
        durOk((x.duration ?? 0) * 1000, durMs, loose))
        .sort((a: DeezerItem, b: DeezerItem): number =>
          Math.abs((a.duration ?? 0) * 1000 - durMs) - Math.abs((b.duration ?? 0) * 1000 - durMs))[0];
      if (it !== undefined) {
        const h: MetaHit = new MetaHit();
        h.artist = it.artist?.name ?? '';
        h.album = it.album?.title ?? '';
        h.cover = it.album?.cover_xl ?? '';
        return h;
      }
    }
    return undefined;
  }

  /** 某首补全完成（播放器据此重新加载歌词和主题色） */
  onFilled?: (id: string) => void;

  /** 匹配规则升级后：清掉旧规则联网下载的歌词，全部重新补一遍 */
  /**
   * 匹配规则升级时的迁移：
   * fromVer 为 2 时只重新排队没补全的；更早的版本则清掉联网下载的歌词，全部重新补。
   */
  upgrade(fromVer: number): void {
    if (fromVer >= FILL_VER) {
      return;
    }
    if (fromVer >= 2) {
      // 3 版只是查得更全：已补上的歌词不动，没补全的重新排队
      for (const s of Library.get().songs) {
        if (s.d.onlineDone && (!s.d.lyric || !s.d.cover)) {
          s.update((d: SongData) => {
            d.onlineDone = false;
          });
        }
      }
      Library.get().save();
      return;
    }
    const lrcDir: string = Library.get().lrcDir;
    for (const s of Library.get().songs) {
      if (!s.d.onlineDone) {
        continue;
      }
      const online: boolean = s.d.lyric.startsWith(lrcDir);
      if (online) {
        try {
          fs.unlinkSync(s.d.lyric);
        } catch (e) {
          // 已不在
        }
      }
      s.update((d: SongData) => {
        d.onlineDone = false;
        if (online) {
          d.lyric = '';
        }
      });
    }
    Library.get().save();
  }

  /** 下载封面并交给曲库保存（顺带计算主题色），完成后写回歌曲数据；请求对象无论成败都要销毁 */
  private async downloadCover(s: Song, url: string): Promise<void> {
    const req: http.HttpRequest = http.createHttp();
    try {
      const r: http.HttpResponse = await req.request(url, { expectDataType: http.HttpDataType.ARRAY_BUFFER, readTimeout: 15000 });
      if (r.responseCode === 200) {
        const src: image.ImageSource = image.createImageSource(r.result as ArrayBuffer);
        const pm: image.PixelMap = await src.createPixelMap();
        const d: SongData = Song.clone(s.d);
        await Library.get().saveCover(d, pm);
        await src.release();
        s.update((x: SongData) => {
          x.cover = d.cover;
          x.hue = d.hue;
          x.sat = d.sat;
          x.coverOk = d.coverOk;
        });
      }
    } finally {
      req.destroy();
    }
  }

  /**
   * 查 LRCLIB。限频：两次请求至少间隔 700ms（约 1.5 次/秒）；
   * 优先通道不排队让路，后台请求先等优先通道。
   */
  private async lrclib(q: string, prio: boolean): Promise<LrcItem[]> {
    if (!prio) {
      await this.yieldToPrio();
    }
    // 距离上次请求还没到 700ms 就补足等待
    const wait: number = 700 - (Date.now() - this.lastLrc);
    if (wait > 0) {
      await sleep(wait);
    }
    this.lastLrc = Date.now();
    const r: HttpOut = await this.getText(`https://lrclib.net/api/search?q=${encodeURIComponent(q)}`);
    if (r.code === 200) {
      return JSON.parse(r.body) as LrcItem[];
    }
    return [];
  }

  /** iTunes 官方约每分钟 20 次：后台每 3 秒一次；优先补全偶尔连发几次，间隔 1 秒 */
  private async itunes(q: string, cc: string, prio: boolean): Promise<ItunesItem[]> {
    if (!prio) {
      await this.yieldToPrio();
    }
    // 后台 3 秒一次（约 20 次/分钟的官方限额），优先通道放宽到 1 秒
    const wait: number = (prio ? 1000 : 3000) - (Date.now() - this.lastItunes);
    if (wait > 0) {
      await sleep(wait);
    }
    this.lastItunes = Date.now();
    const r: HttpOut = await this.getText(
      `https://itunes.apple.com/search?term=${encodeURIComponent(q)}&entity=song&limit=8&country=${cc}`);
    if (r.code === 200) {
      return (JSON.parse(r.body) as ItunesResp).results ?? [];
    }
    return [];
  }

  /** GET 文本；429/403 按 Retry-After 退避后最多重试 3 次 */
  private async getText(url: string): Promise<HttpOut> {
    for (let attempt = 0; attempt < 4; attempt++) {
      const req: http.HttpRequest = http.createHttp();
      const out: HttpOut = new HttpOut();
      try {
        const r: http.HttpResponse = await req.request(url, {
          header: { 'User-Agent': 'SoundScape/1.0' }, readTimeout: 12000, connectTimeout: 8000
        });
        out.code = r.responseCode;
        out.body = typeof r.result === 'string' ? r.result as string : '';
        const hdr: Record<string, string> = (r.header ?? {}) as Record<string, string>;
        out.retryAfter = Number(hdr['retry-after'] ?? hdr['Retry-After'] ?? 0);
      } catch (e) {
        out.code = -1;
      } finally {
        req.destroy();
      }
      if (out.code !== 429 && out.code !== 403) {
        return out;
      }
      // 退避时间 = Retry-After × 第几次重试，至少 1 秒
      await sleep(Math.max(1, out.retryAfter) * 1000 * (attempt + 1));
    }
    return new HttpOut();
  }
}
