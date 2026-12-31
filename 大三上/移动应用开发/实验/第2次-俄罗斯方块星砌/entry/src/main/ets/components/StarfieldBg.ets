/**
 * 动态星空背景：深空渐变 + 闪烁的星星 + 偶尔划过的流星。
 * 静态层（渐变、星云、暗星）缓存成位图，displaySync 以约 24fps 只重画闪烁亮星和流星。
 */
import { displaySync } from '@kit.ArkGraphics2D';
import { BG_BOTTOM, BG_MID, BG_TOP } from '../common/Theme';

class Star {
  x: number;
  y: number;
  r: number;
  phase: number;
  speed: number;

  constructor(x: number, y: number, r: number, phase: number, speed: number) {
    this.x = x;
    this.y = y;
    this.r = r;
    this.phase = phase;
    this.speed = speed;
  }
}

class Meteor {
  x: number = 0;
  y: number = 0;
  life: number = 0;
}

@ComponentV2
export struct StarfieldBg {
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private stars: Star[] = [];
  private meteor: Meteor = new Meteor();
  private sync: displaySync.DisplaySync | undefined = undefined;
  private t: number = 0;
  private lastNs: number = 0;
  private staticLayer: ImageBitmap | undefined = undefined;
  /** false 时只画一帧静态星空（游戏页用，避免与棋盘动画叠加渲染负担） */
  @Param animated: boolean = true;

  aboutToDisappear(): void {
    if (this.sync !== undefined) {
      this.sync.stop();
      this.sync.off('frame');
      this.sync = undefined;
    }
  }

  private start(): void {
    const w: number = this.ctx.width;
    const h: number = this.ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    // 渐变、星云和大部分暗星画进一张静态位图，只做一次；
    // 每帧只贴这张图 + 少量闪烁的亮星 + 流星，软件渲染下也很轻
    this.staticLayer = this.buildBackground(w, h);
    this.stars = [];
    const count: number = Math.min(70, Math.floor(w * h / 9000));
    for (let i = 0; i < count; i++) {
      this.stars.push(new Star(Math.random() * w, Math.random() * h, 0.8 + Math.random() * 1.2,
        Math.random() * Math.PI * 2, 0.6 + Math.random() * 2));
    }
    this.draw(0);
    if (!this.animated) {
      return;
    }
    this.sync = displaySync.create();
    const range: ExpectedFrameRateRange = { expected: 24, min: 15, max: 30 };
    this.sync.setExpectedFrameRateRange(range);
    this.sync.on('frame', (info: displaySync.IntervalInfo) => {
      const dt: number = this.lastNs === 0 ? 0.04 : Math.min(0.1, (info.timestamp - this.lastNs) / 1e9);
      this.lastNs = info.timestamp;
      this.t += dt;
      this.draw(dt);
    });
    this.sync.start();
  }

  private buildBackground(w: number, h: number): ImageBitmap {
    const off: OffscreenCanvas = new OffscreenCanvas(w, h);
    const ctx: OffscreenCanvasRenderingContext2D = off.getContext('2d');
    const g: CanvasGradient = ctx.createLinearGradient(0, 0, 0, h);
    g.addColorStop(0, BG_TOP);
    g.addColorStop(0.55, BG_MID);
    g.addColorStop(1, BG_BOTTOM);
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, w, h);
    // 底部星云光晕
    const neb: CanvasGradient = ctx.createRadialGradient(w * 0.8, h * 0.85, 10, w * 0.8, h * 0.85, w * 0.9);
    neb.addColorStop(0, 'rgba(180,90,255,0.22)');
    neb.addColorStop(1, 'rgba(180,90,255,0)');
    ctx.fillStyle = neb;
    ctx.fillRect(0, 0, w, h);
    // 静态暗星
    const count: number = Math.floor(w * h / 3000);
    for (let i = 0; i < count; i++) {
      ctx.fillStyle = `rgba(230,240,255,${0.25 + Math.random() * 0.5})`;
      ctx.beginPath();
      ctx.arc(Math.random() * w, Math.random() * h, 0.3 + Math.random() * 1.0, 0, Math.PI * 2);
      ctx.fill();
    }
    return off.transferToImageBitmap();
  }

  private draw(dt: number): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const w: number = ctx.width;
    const h: number = ctx.height;
    if (this.staticLayer !== undefined) {
      ctx.drawImage(this.staticLayer, 0, 0, w, h);
    }

    this.stars.forEach((s: Star) => {
      const a: number = 0.35 + 0.65 * (0.5 + 0.5 * Math.sin(this.t * s.speed + s.phase));
      ctx.fillStyle = `rgba(230,240,255,${a})`;
      ctx.beginPath();
      ctx.arc(s.x, s.y, s.r, 0, Math.PI * 2);
      ctx.fill();
    });

    // 流星：随机出现，从右上划向左下
    if (this.meteor.life <= 0 && Math.random() < dt * 0.15) {
      this.meteor.x = w * (0.4 + Math.random() * 0.6);
      this.meteor.y = h * Math.random() * 0.4;
      this.meteor.life = 1;
    }
    if (this.meteor.life > 0) {
      const m: Meteor = this.meteor;
      m.life -= dt * 1.2;
      m.x -= 420 * dt;
      m.y += 260 * dt;
      const tail: CanvasGradient = ctx.createLinearGradient(m.x, m.y, m.x + 90, m.y - 56);
      tail.addColorStop(0, `rgba(255,255,255,${Math.max(0, m.life)})`);
      tail.addColorStop(1, 'rgba(255,255,255,0)');
      ctx.strokeStyle = tail;
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.moveTo(m.x, m.y);
      ctx.lineTo(m.x + 90, m.y - 56);
      ctx.stroke();
    }
  }

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height('100%')
      .onReady(() => {
        this.start();
      })
  }
}
