/**
 * 星座视图：画出一章的星座，已点亮的连线发光，新点亮的一段播放“描线”动画。
 * 用在关卡选择页与通关结算页。
 */
import { Constellation, StarPoint } from '../model/Stages';
import { fillStar } from '../view/BlockPainter';

@ComponentV2
export struct ConstellationView {
  @Param constellation: Constellation | undefined = undefined;
  /** 已点亮的分段数（0..4） */
  @Param litSegments: number = 0;
  /** 是否为最后一段播放描线动画 */
  @Param animateLast: boolean = false;
  @Param heightValue: number = 140;
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private ready: boolean = false;
  private progress: number = 1;
  private timer: number = -1;

  @Monitor('litSegments', 'constellation')
  onChange(): void {
    this.startAnim();
  }

  aboutToDisappear(): void {
    if (this.timer >= 0) {
      clearInterval(this.timer);
    }
  }

  private startAnim(): void {
    if (!this.ready) {
      return;
    }
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
    if (!this.animateLast || this.litSegments === 0) {
      this.progress = 1;
      this.paint();
      return;
    }
    this.progress = 0;
    this.timer = setInterval(() => {
      this.progress = Math.min(1, this.progress + 0.03);
      this.paint();
      if (this.progress >= 1) {
        clearInterval(this.timer);
        this.timer = -1;
      }
    }, 16);
  }

  private paint(): void {
    const c: Constellation | undefined = this.constellation;
    if (!this.ready || c === undefined) {
      return;
    }
    const ctx: CanvasRenderingContext2D = this.ctx;
    const w: number = ctx.width;
    const h: number = ctx.height;
    const pad: number = 16;
    ctx.clearRect(0, 0, w, h);
    const px = (p: StarPoint): number => pad + p.x * (w - 2 * pad);
    const py = (p: StarPoint): number => pad + p.y * (h - 2 * pad);

    // 收集点亮的连线及其所在分段
    const litLinks: Map<number, number> = new Map<number, number>();
    for (let s = 0; s < Math.min(this.litSegments, c.segments.length); s++) {
      c.segments[s].forEach((li: number) => {
        litLinks.set(li, s);
      });
    }
    const litStars: Set<number> = new Set<number>();

    c.links.forEach((link: number[], li: number) => {
      const a: StarPoint = c.stars[link[0]];
      const b: StarPoint = c.stars[link[1]];
      const seg: number | undefined = litLinks.get(li);
      if (seg === undefined) {
        ctx.strokeStyle = 'rgba(160,170,220,0.22)';
        ctx.lineWidth = 1;
        ctx.setLineDash([4, 4]);
        ctx.beginPath();
        ctx.moveTo(px(a), py(a));
        ctx.lineTo(px(b), py(b));
        ctx.stroke();
        ctx.setLineDash([]);
        return;
      }
      const isNew: boolean = this.animateLast && seg === this.litSegments - 1;
      const t: number = isNew ? this.progress : 1;
      // 宽而淡的线叠窄而亮的线做辉光，不用 shadowBlur（软件渲染下很慢）
      const ex: number = px(a) + (px(b) - px(a)) * t;
      const ey: number = py(a) + (py(b) - py(a)) * t;
      ctx.lineCap = 'round';
      ctx.strokeStyle = 'rgba(127,231,255,0.22)';
      ctx.lineWidth = 8;
      ctx.beginPath();
      ctx.moveTo(px(a), py(a));
      ctx.lineTo(ex, ey);
      ctx.stroke();
      ctx.strokeStyle = '#9FEFFF';
      ctx.lineWidth = 2.2;
      ctx.beginPath();
      ctx.moveTo(px(a), py(a));
      ctx.lineTo(ex, ey);
      ctx.stroke();
      litStars.add(link[0]);
      if (t >= 1) {
        litStars.add(link[1]);
      }
    });

    c.stars.forEach((p: StarPoint, i: number) => {
      const lit: boolean = litStars.has(i);
      if (lit) {
        ctx.fillStyle = 'rgba(255,226,122,0.25)';
        ctx.beginPath();
        ctx.arc(px(p), py(p), 12, 0, Math.PI * 2);
        ctx.fill();
      }
      ctx.fillStyle = lit ? '#FFF1A8' : 'rgba(200,210,255,0.35)';
      fillStar(ctx, px(p), py(p), lit ? 7 : 4);
    });
  }

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height(this.heightValue)
      .onReady(() => {
        this.ready = true;
        this.startAnim();
      })
  }
}
