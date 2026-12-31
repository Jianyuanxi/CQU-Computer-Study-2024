/**
 * 播放服务：AVPlayer 播放 + AVSession 接入系统播控中心。
 * 播放时以 30Hz 按进度取预先分析好的频谱帧（帧间插值），推给原生渲染库 libvisual；
 * 节拍按「体感密度」筛选后在到点时触发冲击。界面只观察低频更新的 posMs，避免每帧重建界面。
 */
/**
 * @file Player.ets
 * 负责：全局唯一的播放器单例 Player（播放队列、循环模式、歌词、定时关闭、律动数据推送）。
 * 协作：Library（曲库与分析）、OnlineFill（联网补全）、Analysis（频谱缓存读取）、
 *       Stats（听歌统计）、CardSync（桌面卡片），并通过 libvisual.so 驱动 3D 场景。
 */
import { media } from '@kit.MediaKit';
import { avSession } from '@kit.AVSessionKit';
import { common, wantAgent, WantAgent } from '@kit.AbilityKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { image } from '@kit.ImageKit';
import visual from 'libvisual.so';
import { Song, hsv, hex } from './Song';
import { Library } from './Library';
import { OnlineFill } from './OnlineFill';
import { Zh } from './Zh';
import { LyricTex } from './LyricTex';
import { CardSync, CardState } from './CardSync';
import { SongSpectrum, loadSpectrum, groupValue } from './Analysis';
import { Stats } from './Stats';

/** 一行歌词：t 为开始时间（秒），text 为已转成简体的歌词文本 */
export class LyricLine {
  t: number = 0;
  text: string = '';
}

/** 循环模式：列表循环 / 单曲循环 / 随机播放 */
export enum LoopMode { LIST = 0, ONE = 1, SHUFFLE = 2 }

/**
 * 播放器单例。所有 @Trace 字段都是界面可观察的状态；
 * 高频数据（频谱、节拍）不进 @Trace，直接推给原生层，避免每帧重建界面。
 */
@ObservedV2
export class Player {
  // 单例：整个应用（含桌面卡片的 call 回调）共用同一个播放服务
  private static inst: Player | undefined = undefined;

  static get(): Player {
    if (Player.inst === undefined) {
      Player.inst = new Player();
    }
    return Player.inst;
  }

  @Trace current: Song | undefined = undefined;
  @Trace playing: boolean = false;
  @Trace posMs: number = 0;
  @Trace durMs: number = 0;
  @Trace mode: LoopMode = LoopMode.LIST;
  @Trace lyrics: LyricLine[] = [];
  @Trace lyricIdx: number = -1;
  @Trace beatCount: number = 0;       // 每次触发节拍 +1，外层界面据此做律动
  @Trace level: number = 0;           // 低音能量 0~1（4Hz 更新，给外层背景用）
  @Trace density: number = 1;         // 体感节拍：0 稀 1 中 2 密
  @Trace sleepAt: number = 0;         // 定时关闭时间戳，0 表示关
  @Trace visMode: number = 0;         // 播放页视觉：0 山海（地形）1 星渊（星球）2 霓裳（丝绸）3 浮影（封面粒子）

  @Trace queue: string[] = [];       // 当前播放队列（歌曲 id），来自开始播放时所在的列表
  @Trace queueName: string = '全部歌曲';
  private avp: media.AVPlayer | undefined = undefined;
  private session: avSession.AVSession | undefined = undefined;
  private spec: SongSpectrum | null = null;
  private beatStr: number[] = [];
  private nextBeat: number = 0;
  private timer: number = -1;
  private basePos: number = 0;        // AVPlayer 上报的进度（约 100ms 一次）
  private baseAt: number = 0;         // 上报时刻，用于插值出平滑进度
  private lastUi: number = 0;
  private lastTick: number = 0;       // 上一次 tick 的时刻，用来给听歌统计累计时长
  private ctx: common.UIAbilityContext | undefined = undefined;
  private agent: WantAgent | undefined = undefined;   // 点通知/播控卡片时回到应用
  private bgOn: boolean = false;                       // 后台播放长时任务是否已申请

  /**
   * 初始化播放服务：创建 WantAgent（点播控卡片回到应用）并注册 AVSession，
   * 把系统播控的播放/暂停/上下首/拖动进度映射到本类的方法。
   * @param ctx EntryAbility 的 UIAbilityContext
   */
  async init(ctx: common.UIAbilityContext): Promise<void> {
    this.ctx = ctx;
    try {
      this.agent = await wantAgent.getWantAgent({
        wants: [{ bundleName: ctx.abilityInfo.bundleName, abilityName: ctx.abilityInfo.name }],
        actionType: wantAgent.OperationType.START_ABILITY,
        requestCode: 0,
        actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      });
    } catch (e) {
      hilog.warn(0, 'Player', 'wantAgent fail %{public}s', JSON.stringify(e));
    }
    try {
      this.session = await avSession.createAVSession(ctx, 'SoundScape', 'audio');
      if (this.agent !== undefined) {
        this.session.setLaunchAbility(this.agent);   // 状态栏播控胶囊、控制中心点进来回到应用
      }
      this.session.on('play', () => this.resume());
      this.session.on('pause', () => this.pause());
      this.session.on('playNext', () => this.next(1));
      this.session.on('playPrevious', () => this.next(-1));
      this.session.on('seek', (t: number) => this.seek(t));
      await this.session.activate();
    } catch (e) {
      hilog.warn(0, 'Player', 'avsession fail %{public}s', JSON.stringify(e));
    }
  }

  /** 播放某首；list 为这次的播放队列（从哪个列表点的就是哪个列表），name 是列表名，播放页的播放列表里显示 */
  /**
   * 开始播放一首歌（已在播同一首则只恢复播放）。
   * 流程：更新队列 -> 重置进度 -> 加载歌词/频谱/配色 -> 累计播放次数 -> 预加载 -> 打开 AVPlayer。
   * @param s 要播放的歌曲
   * @param list 本次播放队列，不传则沿用原队列
   * @param name 队列名称，显示在播放页的播放列表标题
   */
  async play(s: Song, list?: Song[], name?: string): Promise<void> {
    if (list !== undefined) {
      // 队列只存歌曲 id（而不是 Song 对象），曲库增删时不会留下悬空引用
      this.queue = list.map((x: Song): string => x.d.id);
      this.queueName = name ?? '全部歌曲';
    }
    // 点的是正在播的这首：不重新加载，只在暂停状态下恢复
    if (this.current?.d.id === s.d.id && this.avp !== undefined) {
      if (!this.playing) {
        this.resume();
      }
      return;
    }
    this.current = s;
    // 新开一段连续收听，30 秒计次从零开始
    Stats.get().newSession();
    this.posMs = 0;
    this.durMs = s.d.durMs;
    this.loadLyrics();
    this.loadSpec();
    this.applyPalette();
    s.update((d) => {
      d.plays++;
      d.lastPlay = Date.now();
    });
    Library.get().save();
    this.preload(s);
    this.pushCard();
    await this.openAvp(s.d.path);
    this.updateSession();
  }

  /**
   * 新建 AVPlayer 并打开文件。AVPlayer 是状态机：initialized -> prepare -> prepared -> play。
   * 回调里统一判断 p !== this.avp，防止快速切歌时旧实例的事件污染新歌的状态。
   * @param path 沙箱内音频文件绝对路径
   */
  private async openAvp(path: string): Promise<void> {
    if (this.avp !== undefined) {
      // 先把 this.avp 置空再异步释放：释放期间旧实例的回调会因 p !== this.avp 被忽略
      const old: media.AVPlayer = this.avp;
      this.avp = undefined;
      await old.release();
    }
    const p: media.AVPlayer = await media.createAVPlayer();
    this.avp = p;
    p.on('stateChange', (st: string) => {
      if (p !== this.avp) {
        return;
      }
      if (st === 'initialized') {
        p.prepare();
      } else if (st === 'prepared') {
        // 准备好后读出真实时长（以播放器为准，标签里的时长可能不准）并自动开始
        this.durMs = p.duration;
        p.play();
      } else if (st === 'playing') {
        this.playing = true;
        this.startTick();
        this.updateSession();
        // 真正出声后才申请后台长时任务（系统要求申请时应用在前台且有声音）
        this.keepAlive();
        this.pushCard();
      } else if (st === 'paused' || st === 'stopped') {
        this.playing = false;
        this.updateSession();
        this.pushCard();
      } else if (st === 'completed') {
        this.playing = false;
        // 播完：单曲循环回到开头重播，其他模式自动切下一首
        if (this.mode === LoopMode.ONE) {
          p.seek(0);
          p.play();
        } else {
          this.next(1);
        }
      }
    });
    // AVPlayer 约 100ms 才上报一次进度，记下上报时刻，tick 里据此插值出平滑进度
    p.on('timeUpdate', (t: number) => {
      if (p === this.avp) {
        this.basePos = t;
        this.baseAt = Date.now();
      }
    });
    p.on('error', (e: Error) => hilog.error(0, 'Player', 'avplayer %{public}s', e.message));
    const f: fs.File = fs.openSync(path, fs.OpenMode.READ_ONLY);
    this.basePos = 0;
    this.baseAt = Date.now();
    this.nextBeat = 0;
    // 用文件描述符播放沙箱内的文件；fdSrc 赋值会触发状态机进入 initialized
    p.fdSrc = { fd: f.fd, offset: 0, length: fs.statSync(path).size };
  }

  /** 播放 / 暂停切换 */
  toggle(): void {
    if (this.playing) {
      this.pause();
    } else {
      this.resume();
    }
  }

  pause(): void {
    this.avp?.pause();
  }

  resume(): void {
    if (this.avp === undefined && this.current !== undefined) {
      this.play(this.current);   // 启动后恢复的歌还没加载过：走完整播放流程（歌词、频谱、配色、预加载）
      return;
    }
    this.avp?.play();
  }

  /** 跳转到 ms 毫秒；同时重置进度基准并让节拍指针跳到新位置，避免拖动后补触发一堆旧节拍 */
  seek(ms: number): void {
    this.avp?.seek(ms, media.SeekMode.SEEK_CLOSEST);
    this.basePos = ms;
    this.baseAt = Date.now();
    this.posMs = ms;
    this.resyncBeat(ms / 1000);
  }

  /**
   * 切歌。
   * @param dir 1 下一首，-1 上一首；随机模式用预先抽好的 shuffleNext，没有就现抽
   */
  next(dir: number): void {
    const lib: Library = Library.get();
    if (this.queue.length === 0) {
      // 队列为空（比如卡片先于界面启动）时兜底成全部歌曲
      this.queue = lib.songs.map((x: Song): string => x.d.id);
      this.queueName = '全部歌曲';
    }
    if (this.queue.length === 0) {
      return;
    }
    // 当前歌在队列中的位置；不在队列里时为 -1，+dir 后会落到队首/队尾
    let i: number = this.current ? this.queue.indexOf(this.current.d.id) : -1;
    if (this.mode === LoopMode.SHUFFLE) {
      // 随机模式的下一首在上一首开始时就抽好并预加载了，这里直接用
      const pre: number = dir > 0 && this.shuffleNext ? this.queue.indexOf(this.shuffleNext) : -1;
      i = pre >= 0 ? pre : Math.floor(Math.random() * this.queue.length);
      this.shuffleNext = '';
    } else {
      i = (i + dir + this.queue.length) % this.queue.length;
    }
    const s: Song | undefined = lib.find(this.queue[i]);
    if (s !== undefined) {
      this.play(s);
    }
  }

  // 随机模式下预先抽好的下一首，既用于预加载，也保证「预加载的就是实际播放的」
  private shuffleNext: string = '';   // 随机模式下预先抽好的下一首
  /** 接下来会放的那首（单曲循环没有下一首） */
  private upcoming(): Song | undefined {
    const cur: Song | undefined = this.current;
    if (cur === undefined || this.queue.length < 2 || this.mode === LoopMode.ONE) {
      return undefined;
    }
    if (this.mode === LoopMode.SHUFFLE) {
      while (!this.shuffleNext || this.shuffleNext === cur.d.id) {
        this.shuffleNext = this.queue[Math.floor(Math.random() * this.queue.length)];
      }
      return Library.get().find(this.shuffleNext);
    }
    const i: number = this.queue.indexOf(cur.d.id);
    return Library.get().find(this.queue[(i + 1) % this.queue.length]);
  }

  /**
   * 提前加载：正在播放的歌立刻插队做节拍分析和联网补全（两件事同时做），
   * 做完马上给下一首也做好，切到下一首时歌词、封面、律动都已就绪。
   */
  private async preload(s: Song): Promise<void> {
    const lib: Library = Library.get();
    // 需要联网补全：没查过，且缺歌词、缺封面或歌手未知
    const need = (x: Song): boolean => !x.d.onlineDone && (!x.d.lyric || !x.d.cover || x.d.artist === '未知歌手');
    // 本地节拍分析和联网补全互不依赖，并行做；分析会复用正在进行的同一首任务
    await Promise.all([lib.analyze(s), need(s) ? OnlineFill.get().push(s.d.id, true) : Promise.resolve()]);
    const n: Song | undefined = this.upcoming();
    if (n === undefined || n.d.id === s.d.id || this.current?.d.id !== s.d.id) {
      return;   // 没有下一首，或者用户已经切走了（新的那首会自己预加载）
    }
    lib.analyze(n);
    if (need(n)) {
      OnlineFill.get().push(n.d.id, true);
    }
  }

  /**
   * 申请后台播放长时任务：切到后台、锁屏后继续放。只申请一次，应用退出时系统自动回收。
   * 必须在前台、正在出声时申请，所以放在 AVPlayer 进入 playing 状态时。
   */
  private keepAlive(): void {
    if (this.bgOn || this.ctx === undefined || this.agent === undefined) {
      return;
    }
    this.bgOn = true;
    backgroundTaskManager.startBackgroundRunning(this.ctx, backgroundTaskManager.BackgroundMode.AUDIO_PLAYBACK, this.agent)
      .then(() => hilog.info(0, 'Player', 'background running on'))
      .catch((e: Error) => {
        this.bgOn = false;
        hilog.warn(0, 'Player', 'background running fail %{public}s', JSON.stringify(e));
      });
  }

  /** 把当前歌曲和播放状态推给桌面卡片 */
  private pushCard(): void {
    const s: Song | undefined = this.current;
    const st: CardState = new CardState();
    if (s !== undefined) {
      st.title = s.d.title;
      st.artist = s.d.artist;
      st.playing = this.playing;
      st.cover = s.d.cover;
      // 卡片的封面通过 formImages 传，key 只保留字母数字，避免特殊字符
      st.coverKey = `c${s.d.id.replace(/[^A-Za-z0-9]/g, '')}`;
      // 卡片强调色 / 深底色都取自歌曲主题色相，保持和应用内一致
      st.accent = hex(hsv(s.d.hue, Math.min(0.75, Math.max(0.45, s.d.sat)), 0.98));
      st.deep = hex(hsv(s.d.hue, 0.6, 0.26));
    }
    CardSync.push(st);
  }

  /**
   * 启动时恢复上次听的那首（只选中、不自动出声）：迷你条、桌面卡片、播放页直接显示它，
   * 点播放就从头接着放。曲库从没播过歌时什么也不做。
   */
  restoreLast(): void {
    if (this.current !== undefined) {
      return;
    }
    let last: Song | undefined = undefined;
    for (const s of Library.get().songs) {
      if (s.d.lastPlay > 0 && (last === undefined || s.d.lastPlay > last.d.lastPlay)) {
        last = s;
      }
    }
    if (last === undefined) {
      return;
    }
    this.current = last;
    this.durMs = last.d.durMs;
    this.queue = Library.get().songs.map((x: Song): string => x.d.id);
    this.queueName = '全部歌曲';
    // 这里还在 onCreate 阶段、窗口没建好：不碰原生绘制层（配色、歌词贴图），只刷新卡片；
    // 歌词、频谱、配色等点播放时由 play() 加载
    this.pushCard();
  }

  /** 桌面卡片按钮：toggle / prev / next；还没选过歌时播放曲库第一首 */
  cardCommand(m: string): void {
    if (m === 'prev' || m === 'next') {
      this.next(m === 'next' ? 1 : -1);
      return;
    }
    if (this.current === undefined) {
      const first: Song | undefined = Library.get().songs[0];
      if (first !== undefined) {
        this.play(first, Library.get().songs, '全部歌曲');
      }
      return;
    }
    this.toggle();
  }

  /** 依次切换 列表循环 -> 单曲循环 -> 随机，返回新模式 */
  cycleMode(): LoopMode {
    this.mode = (this.mode + 1) % 3;
    return this.mode;
  }

  // ---------- 律动数据 ----------
  /**
   * 读取当前歌的频谱缓存并重算节拍强度，同时按 BPM 设置画面流动速度。
   * 检测出的 BPM 有时是真实值的一半或两倍，所以先折叠到 70~140 再换算倍率。
   */
  private loadSpec(): void {
    const s: Song | undefined = this.current;
    this.spec = s ? loadSpectrum(Library.get().cacheDir, s.d.id) : null;
    this.computeBeatStrength();
    // 画面流动和自转速度跟着 BPM：先折到 70～140（检测有时会测成一半或两倍），100 BPM 为 1 倍
    let bpm: number = s?.d.bpm ?? 100;
    if (bpm <= 0) {
      bpm = 100;
    }
    while (bpm > 140) {
      bpm /= 2;
    }
    while (bpm < 70) {
      bpm *= 2;
    }
    visual.setTempo(Math.min(1.35, Math.max(0.75, bpm / 100)));
  }

  /** 联网补全完成后：正在播放的歌重新加载歌词、主题色和封面 */
  refreshIf(id: string): void {
    if (this.current?.d.id === id) {
      this.loadLyrics();
      this.updateLyricIdx(this.curPos() / 1000);
      this.applyPalette();
      this.updateSession();
      this.pushCard();   // 联网补到封面后卡片也换上
    }
  }

  /** 分析完成后（导入时边播边分析）重新加载频谱 */
  reloadSpecIf(id: string): void {
    if (this.current?.d.id === id && this.spec === null) {
      this.loadSpec();
      this.resyncBeat(this.curPos() / 1000);
    }
  }

  /** 每个节拍的强度：节拍处低音能量相对整首歌的位置，用于按密度筛选 */
  private computeBeatStrength(): void {
    this.beatStr = [];
    const sp: SongSpectrum | null = this.spec;
    if (sp === null) {
      return;
    }
    const frames: number = Math.floor(sp.spec.length / sp.bands);
    for (let i = 0; i < sp.beats.length; i++) {
      const f: number = Math.min(frames - 1, Math.round(sp.beats[i] * sp.fps));
      const v: number = (groupValue(sp, f, 0) / sp.groupMax[0] * 0.6 + groupValue(sp, f, 1) / sp.groupMax[1] * 0.4);
      this.beatStr.push(Math.min(1, v));
    }
  }

  /** 把 nextBeat 指针对齐到 sec 秒之后的第一个节拍（开始播放或拖动进度后调用） */
  private resyncBeat(sec: number): void {
    const b: number[] = this.spec?.beats ?? [];
    let i: number = 0;
    while (i < b.length && b[i] < sec) {
      i++;
    }
    this.nextBeat = i;
  }

  /** 当前播放位置（毫秒）：播放中用上报进度加本地时钟插值，暂停时直接取上报值 */
  private curPos(): number {
    return this.playing ? this.basePos + (Date.now() - this.baseAt) : this.basePos;
  }

  /** 启动 30Hz 的节拍/频谱循环（33ms 一次）；已启动则忽略 */
  private startTick(): void {
    if (this.timer >= 0) {
      return;
    }
    this.timer = setInterval(() => this.tick(), 33);
  }

  /**
   * 每帧（约 30Hz）执行：累计听歌时长、检查定时关闭、
   * 取当前时刻的频谱帧做帧间线性插值并推给原生层、到点触发节拍、低频更新界面状态。
   * 暂停后会清掉定时器并把频段归零。
   */
  private tick(): void {
    const now: number = Date.now();
    if (!this.playing) {
      visual.setBands([0, 0, 0, 0, 0, 0, 0, 0], false);
      clearInterval(this.timer);
      this.timer = -1;
      this.lastTick = 0;
      Stats.get().save();   // 暂停时把统计写盘
      return;
    }
    if (this.current !== undefined && this.lastTick > 0) {
      Stats.get().add(this.current.d.id, now - this.lastTick, this.durMs);
    }
    this.lastTick = now;
    if (this.sleepAt > 0 && now >= this.sleepAt) {
      this.sleepAt = 0;
      this.pause();
      return;
    }
    const pos: number = this.curPos();
    const sec: number = pos / 1000;
    const sp: SongSpectrum | null = this.spec;
    const bands: number[] = [0, 0, 0, 0, 0, 0, 0, 0];
    if (sp !== null) {
      const frames: number = Math.floor(sp.spec.length / sp.bands);
      const fx: number = Math.min(frames - 1.001, Math.max(0, sec * sp.fps));
      const f0: number = Math.floor(fx), k: number = fx - f0;
      // 每首歌各自的律动：减掉这首歌的「底」再归一化（拉开安静和响亮），
      // 乘段落能量（主歌收着、副歌放开）和整首响度（抒情歌整体柔、电子摇滚整体猛）
      const env: number = sp.env.length > 0 ? sp.env[Math.min(sp.env.length - 1, f0)] : 1;
      // secK：段落能量 env 压缩到 0.4~1 再乘整首响度；env^1.4 让安静段落更收敛
      const secK: number = (0.4 + 0.6 * Math.pow(env, 1.4)) * sp.loud;
      for (let g = 0; g < 8; g++) {
        // 相邻两帧线性插值，使 30Hz 刷新的画面不出现阶梯感
        const v: number = groupValue(sp, f0, g) * (1 - k) + groupValue(sp, f0 + 1, g) * k;
        const n: number = (v - sp.groupMin[g]) / Math.max(8, sp.groupMax[g] - sp.groupMin[g]);
        // 留 30% 底座：只减底会让很多帧降到 0，地形整片压平看不见
        bands[g] = Math.min(1.2, (0.3 + 0.7 * Math.min(1.1, Math.max(0, n))) * secK);
      }
      // 节拍到点：按密度筛选（稀：只取强拍；中：中等以上；密：全部）
      // 节拍筛选阈值：稀只要强拍，中要中等以上，密几乎全要
      const th: number = [0.72, 0.5, 0.2][this.density];
      // 补触发已到点（含提前 20ms）的节拍；超过 150ms 的旧节拍（如卡顿后）直接丢弃，不补放
      while (this.nextBeat < sp.beats.length && sp.beats[this.nextBeat] <= sec + 0.02) {
        const st: number = this.beatStr[this.nextBeat] ?? 0.5;
        if (sec - sp.beats[this.nextBeat] < 0.15 && st >= th) {
          // 强弱拍拉开：弱拍只是轻轻一下，重拍明显；副歌里的拍子比主歌更重
          visual.beat(Math.min(1, (0.12 + Math.pow(st, 1.6) * 0.95) * (0.55 + 0.45 * env) * sp.loud));
          this.beatCount++;
        }
        this.nextBeat++;
      }
    }
    visual.setBands(bands, true);
    // 逐字点亮的进度随帧更新（原生层按它染亮当前句）
    visual.setLyricProgress(this.lyricProgress(sec));
    // 界面只需要 4Hz 的进度和歌词
    // 节流到 4Hz：@Trace 字段每次变化都会触发界面刷新，进度条/歌词不需要更高频率
    if (now - this.lastUi > 250) {
      this.lastUi = now;
      this.posMs = pos;
      // level 给外层背景做呼吸：取最低两个频段的平均
      this.level = Math.min(1, bands[0] * 0.5 + bands[1] * 0.5);
      this.updateLyricIdx(sec);
    }
  }

  /** 按歌曲封面的主题色生成三色调色板（亮核心色 / 偏暖色 / 暗底色）交给原生层，并推封面像素 */
  applyPalette(): void {
    const s: Song | undefined = this.current;
    if (s === undefined) {
      return;
    }
    // 三种颜色：core 主色（亮、饱和）、warm 色相偏移 35 度的辅色、base 近黑的底色
    const core: number[] = hsv(s.d.hue, Math.min(0.9, Math.max(0.82, s.d.sat)), 1);
    const warm: number[] = hsv((s.d.hue + 35) % 360, 0.7, 1);
    const base: number[] = hsv(s.d.hue, 0.55, 0.10);
    visual.setPalette(core.concat(warm, base));
    this.pushCover(s);
  }

  /** 切换播放页视觉：0 地形 1 星球 2 丝绸 3 封面粒子 */
  setVisMode(m: number): void {
    this.visMode = m;
    visual.setMode(m);
  }

  /** 把封面解码成 96×96 RGBA 交给原生层，「封面粒子」视觉用 */
  private async pushCover(s: Song): Promise<void> {
    if (!s.d.cover) {
      visual.setCover(new ArrayBuffer(0));
      return;
    }
    try {
      // 封面缩到 96x96 的 RGBA，数据量小又够做粒子取色
      const src: image.ImageSource = image.createImageSource(s.d.cover);
      const pm: image.PixelMap = await src.createPixelMap({
        desiredSize: { width: 96, height: 96 }, desiredPixelFormat: image.PixelMapFormat.RGBA_8888
      });
      const buf: ArrayBuffer = new ArrayBuffer(96 * 96 * 4);
      await pm.readPixelsToBuffer(buf);
      pm.release();
      src.release();
      // 解码是异步的：回来时若已经切歌，就丢弃这张封面，避免新歌显示旧封面
      if (this.current === s) {
        visual.setCover(buf);
      }
    } catch (e) {
      visual.setCover(new ArrayBuffer(0));
    }
  }

  // ---------- 歌词 ----------
  /** 读取当前歌的 .lrc，解析成按时间排序的歌词行；一行可有多个时间标签（重复句） */
  loadLyrics(): void {
    const s: Song | undefined = this.current;
    const lines: LyricLine[] = [];
    if (s !== undefined && s.d.lyric && fs.accessSync(s.d.lyric)) {
      const txt: string = Zh.simp(fs.readTextSync(s.d.lyric));   // 本地 .lrc、内嵌歌词也统一显示简体
      for (const raw of txt.split(/\r?\n/)) {
        // 一行可带多个时间标签，如 [00:10.00][01:20.00]歌词；tags 取出全部再逐个展开
        const tags: RegExpMatchArray | null = raw.match(/\[(\d+):(\d+(?:\.\d+)?)\]/g);
        // 去掉行时间标签，以及增强版 LRC 的逐字时间标签「<00:05.490>」
        const text: string = raw.replace(/\[[^\]]*\]/g, '').replace(/<\d+:\d+(?:\.\d+)?>/g, '').trim();
        if (tags === null || !text) {
          continue;
        }
        for (const tg of tags) {
          const m: RegExpMatchArray | null = tg.match(/\[(\d+):(\d+(?:\.\d+)?)\]/);
          if (m !== null) {
            const l: LyricLine = new LyricLine();
            l.t = Number(m[1]) * 60 + Number(m[2]);
            l.text = text;
            lines.push(l);
          }
        }
      }
      // 多标签展开后顺序会乱，统一按时间排
      lines.sort((a: LyricLine, b: LyricLine): number => a.t - b.t);
    }
    this.lyrics = lines;
    this.lyricIdx = -1;
    this.pushLyric();
  }

  /** 根据当前秒数找到应高亮的歌词行（提前 0.15 秒切换，抵消渲染延迟）；变化时才推给原生层 */
  private updateLyricIdx(sec: number): void {
    const L: LyricLine[] = this.lyrics;
    let i: number = -1;
    for (let k = 0; k < L.length; k++) {
      // 歌词有序，遇到第一个未到的就可以停
      if (L[k].t <= sec + 0.15) {
        i = k;
      } else {
        break;
      }
    }
    if (i !== this.lyricIdx) {
      this.lyricIdx = i;
      this.pushLyric();
    }
  }

  /** 把当前句及前后两句交给原生层画进场景；还没开唱或没有歌词时显示「歌名 - 歌手」 */
  pushLyric(): void {
    const L: LyricLine[] = this.lyrics;
    const i: number = this.lyricIdx;
    const s: Song | undefined = this.current;
    if (s === undefined) {
      LyricTex.send('', '', '');
      return;
    }
    if (i < 0 || L.length === 0) {
      // 前奏阶段：当前句位置显示「歌名 - 歌手」，下一行预告第一句歌词
      LyricTex.send('', `${s.d.title} - ${s.d.artist}`, L.length > 0 ? L[0].text : '');
      visual.setLyricProgress(1);
      return;
    }
    LyricTex.send(i > 0 ? L[i - 1].text : '', L[i].text, i + 1 < L.length ? L[i + 1].text : '');
  }

  /** 当前句的演唱进度（下一句开始前唱完；最后一句按 6 秒算） */
  private lyricProgress(sec: number): number {
    const L: LyricLine[] = this.lyrics;
    const i: number = this.lyricIdx;
    if (i < 0 || i >= L.length) {
      return 1;
    }
    const end: number = i + 1 < L.length ? L[i + 1].t : L[i].t + 6;
    // 留 15% 尾巴：一句话通常在下一句开始前就唱完了
    return Math.min(1, Math.max(0, (sec - L[i].t) / Math.max(0.3, (end - L[i].t) * 0.85)));
  }

  // ---------- 播控中心 ----------
  /** 把元数据和播放状态同步给 AVSession，系统播控中心/状态栏胶囊据此显示 */
  private updateSession(): void {
    const s: Song | undefined = this.current;
    if (this.session === undefined || s === undefined) {
      return;
    }
    const meta: avSession.AVMetadata = {
      assetId: s.d.id, title: s.d.title, artist: s.d.artist, album: s.d.album, duration: this.durMs
    };
    if (s.d.cover) {
      // 播控中心的封面用 file:// 路径
      meta.mediaImage = `file://${s.d.cover}`;
    }
    this.session.setAVMetadata(meta).catch((e: Error) => hilog.warn(0, 'Player', 'meta %{public}s', e.message));
    this.session.setAVPlaybackState({
      state: this.playing ? avSession.PlaybackState.PLAYBACK_STATE_PLAY : avSession.PlaybackState.PLAYBACK_STATE_PAUSE,
      position: { elapsedTime: this.curPos(), updateTime: Date.now() }
    }).catch((e: Error) => hilog.warn(0, 'Player', 'state %{public}s', e.message));
  }
}
