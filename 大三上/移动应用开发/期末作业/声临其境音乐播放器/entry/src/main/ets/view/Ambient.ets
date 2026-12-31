/**
 * 外层页面的背景律动：点阵 + 节拍涟漪 + 漂浮光点。
 * 性能：静态点阵只画一次（底层 Canvas）；动态层每帧只画涟漪环附近的点和 36 颗光点；
 * 只在播放且页面可见时以 30fps 刷新，暂停后停止计时器，不空耗。
 */
import { Player } from '../model/Player';

// 漂浮光点：位置、上升速度 vy（vp/s）、半径 r、闪烁相位 ph
class Mote {
  x: number = 0;
  y: number = 0;
  vy: number = 0;
  r: number = 1;
  ph: number = 0;
}

// 节拍涟漪：t0 触发时刻（毫秒时间戳），amp 强度（目前恒为 1，预留）
class Ripple {
  t0: number = 0;
  amp: number = 1;
}

/** 列表滚动期间暂停背景动态层：画布在界面线程上绘制，和滚动抢帧会掉帧 */
export class AmbientCtl {
  static scrolling: boolean = false;
}

// 点阵间距（vp）：涟漪、点阵绘制和遍历范围都按它换算
const GAP: number = 18;

@ComponentV2
export struct Ambient {
  @Param accent: string = '#E3A35C';
  @Param originX: number = 40;      // 涟漪发出的位置（迷你播放条上的小唱片）
  @Param originY: number = 700;
  @Param active: boolean = true;     // 页面可见
  @Param playing: boolean = false;
  // 画布宽高（vp），onSizeChange 里更新；尺寸变化时静态点阵要重画
  @Local w: number = 0;
  // 底层 Canvas 是否已就绪（onReady 之后才能绘制）
  private baseReady: boolean = false;
  @Local h: number = 0;
  // base = 静态点阵层（只画一次）；dyn = 动态层（涟漪、光点，定时重绘）。true 开启抗锯齿
  private base: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private dyn: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private motes: Mote[] = [];
  // 同时存在的涟漪，最多保留 3 个
  private ripples: Ripple[] = [];
  private timer: number = -1;
  // 上一次见到的节拍计数；与 Player.beatCount 不同就说明来了新节拍
  private lastBeat: number = 0;

  @Monitor('active', 'playing')
  /** 页面回到前台：恢复动画 */
  onActive(): void {
    this.sync();
  }

  /** 组件销毁：停掉定时器 */
  aboutToDisappear(): void {
    clearInterval(this.timer);
  }

  /** 页面可见就跑：播放时 30fps（光点 + 节拍涟漪），暂停时降到 20fps 只留光点慢漂；不可见时停 */
  private interval: number = 0;

  /** 按播放状态和可见性决定动画帧率：播放 30fps、暂停 20fps、页面不可见时停掉 */
  sync(): void {
    // 帧间隔（毫秒）：不可见/无尺寸 0 = 停；播放 33（约 30fps）；暂停 50（20fps，只留光点慢漂）
    const want: number = !this.active || this.w <= 0 ? 0 : (this.playing ? 33 : 50);
    // 间隔没变就不重建定时器
    if (want === this.interval) {
      return;
    }
    clearInterval(this.timer);
    this.timer = -1;
    this.interval = want;
    if (want > 0) {
      this.timer = setInterval(() => this.frame(), want);
    }
  }

  /** 静态点阵层：只在尺寸或主题色变化时画一次 */
  private drawBase(): void {
    const c: CanvasRenderingContext2D = this.base;
    c.clearRect(0, 0, this.w, this.h);
    // 暖白色、10% 透明度的小点，铺满整个屏幕作底纹
    c.fillStyle = 'rgba(243,236,224,0.10)';
    for (let y = GAP / 2; y < this.h; y += GAP) {
      for (let x = GAP / 2; x < this.w; x += GAP) {
        // 1.4×1.4 的小方点，以格子中心为中心
        c.fillRect(x - 0.7, y - 0.7, 1.4, 1.4);
      }
    }
    this.motes = [];
    // 随机生成 44 颗光点（位置、速度 4~14、半径 1~3.4、相位 0~2π）
    for (let i = 0; i < 44; i++) {
      const m: Mote = new Mote();
      m.x = Math.random() * this.w;
      m.y = Math.random() * this.h;
      m.vy = 4 + Math.random() * 10;
      m.r = 1 + Math.random() * 2.4;
      m.ph = Math.random() * 6.28;
      this.motes.push(m);
    }
    this.drawMotes(0, 0.4);
  }

  /** 动态层每帧：粒子漂移、节拍涟漪 */
  private frame(): void {
    if (AmbientCtl.scrolling) {
      return;   // 滚动时保持上一帧，停下后接着动
    }
    const p: Player = Player.get();
    const now: number = Date.now();
    // 暂停：只画慢速漂浮的光点（speed 0.4）
    if (!p.playing) {
      this.dyn.clearRect(0, 0, this.w, this.h);
      this.drawMotes(0, 0.4);
      return;
    }
    // 来了新节拍：加一个涟漪，超过 3 个就丢掉最老的
    if (p.beatCount !== this.lastBeat) {
      this.lastBeat = p.beatCount;
      const r: Ripple = new Ripple();
      r.t0 = now;
      r.amp = 1;
      this.ripples.push(r);
      if (this.ripples.length > 3) {
        this.ripples.shift();
      }
    }
    const c: CanvasRenderingContext2D = this.dyn;
    c.clearRect(0, 0, this.w, this.h);
    // 涟漪：只遍历环带附近的点
    c.fillStyle = this.accent;
    for (const rp of this.ripples) {
      const age: number = (now - rp.t0) / 1000;
      // 超过 2.6 秒的涟漪已完全消失，跳过
      if (age > 2.6) {
        continue;
      }
      // rad 涟漪当前半径（每秒扩散 260vp）、band 环带半宽 26、fade 随时间线性变淡（2.6 秒消失）
      const rad: number = age * 260, band: number = 26, fade: number = 1 - age / 2.6;
      // 只遍历环带外接矩形内的格子，而不是全屏几千个点，省下大量计算
      const x0: number = Math.max(0, Math.floor((this.originX - rad - band) / GAP));
      const x1: number = Math.min(Math.ceil(this.w / GAP), Math.ceil((this.originX + rad + band) / GAP));
      const y0: number = Math.max(0, Math.floor((this.originY - rad - band) / GAP));
      const y1: number = Math.min(Math.ceil(this.h / GAP), Math.ceil((this.originY + rad + band) / GAP));
      for (let gy = y0; gy < y1; gy++) {
        const y: number = gy * GAP + GAP / 2, dy: number = y - this.originY;
        for (let gx = x0; gx < x1; gx++) {
          const x: number = gx * GAP + GAP / 2, dx: number = x - this.originX;
          // d：这个点到环线的距离（点到原点的距离 - 当前半径）
          const d: number = Math.abs(Math.sqrt(dx * dx + dy * dy) - rad);
          if (d < band) {
            // k：越靠近环线、越新的涟漪越亮（0~1）；亮度和点的大小都跟着 k 走
            const k: number = (1 - d / band) * fade;
            c.globalAlpha = k * 0.85;
            const s: number = 1.4 + k * 2.2;
            c.fillRect(x - s / 2, y - s / 2, s, s);
          }
        }
      }
    }
    c.globalAlpha = 1;
    // 光点速度和大小随当前响度（level 0~1）加成
    this.drawMotes(p.level, 1);
  }

  /** 漂浮光点：亮芯 + 淡光晕两层圆；speed 暂停时 0.4、播放时 1 */
  private drawMotes(level: number, speed: number): void {
    const c: CanvasRenderingContext2D = this.dyn;
    const t: number = Date.now() / 1000;
    const dt: number = this.interval > 0 ? this.interval / 1000 : 0.033;
    c.fillStyle = this.accent;
    for (const m of this.motes) {
      // 上升：速度 × 帧间隔 × 速度档 ×（1 + 2 倍响度）；越响飘得越快
      m.y -= m.vy * dt * speed * (1 + level * 2);
      // 飘出屏幕顶部就从底部随机位置重新出现
      if (m.y < -8) {
        m.y = this.h + 8;
        m.x = Math.random() * this.w;
      }
      // 水平方向 ±8vp 缓慢摇摆，每颗相位不同
      const x: number = m.x + Math.sin(t * 0.5 + m.ph) * 8;
      // 闪烁系数 0.1~1
      const tw: number = 0.55 + 0.45 * Math.sin(t * 1.3 + m.ph);
      const r: number = m.r * (1 + level * 0.7);
      // 先画外层大光晕（半径 2.8 倍、透明度很低），再画亮芯
      c.globalAlpha = 0.045 * tw * (0.7 + level);
      c.beginPath();
      c.arc(x, m.y, r * 2.8, 0, 6.283);
      c.fill();
      c.globalAlpha = 0.5 * tw * (0.7 + level * 0.6);
      c.beginPath();
      c.arc(x, m.y, r, 0, 6.283);
      c.fill();
    }
    c.globalAlpha = 1;
  }

  build() {
    Stack() {
      // 底层：静态点阵，画布就绪后若尺寸已知则立即绘制
      Canvas(this.base).width('100%').height('100%')
        .onReady(() => {
          this.baseReady = true;
          if (this.w > 0) {
            this.drawBase();
          }
        })
      // 上层：动态层，就绪后按状态启动定时器
      Canvas(this.dyn).width('100%').height('100%')
        .onReady(() => this.sync())
    }
    .width('100%').height('100%')
    .hitTestBehavior(HitTestMode.Transparent)
    // 尺寸变化（首次布局、旋转）：记下宽高，重画点阵，并按新状态重启定时器
    .onSizeChange((o: SizeOptions, n: SizeOptions) => {
      this.w = n.width as number;
      this.h = n.height as number;
      if (this.baseReady) {
        this.drawBase();
      }
      this.sync();
    })
  }
}
