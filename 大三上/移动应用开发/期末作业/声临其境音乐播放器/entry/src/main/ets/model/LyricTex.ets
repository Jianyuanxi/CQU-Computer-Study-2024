/**
 * 场景歌词蒙版：把「上一句 / 当前句 / 下一句」画进一张离屏画布，取透明度通道交给原生层。
 * 原生层把它贴在 3D 场景上方，当前句逐字点亮、带泛光和流动光点（只在换句时生成一次）。
 * 当前句大号粗体居中；上下两句小一号、亮度减半（亮度直接写进蒙版）。
 */
import { LengthMetricsUnit } from '@kit.ArkUI';
import visual from 'libvisual.so';

// 离屏画布尺寸（px）：宽 1024 足够放下一行大字，高 360 容纳上/当前/下三行
const W: number = 1024;
const H: number = 360;
const BIG: number = 100;   // 12-10 用户嫌歌词小：78 → 100
// 当前句 100px、上下句 50px（半大小）
const SMALL: number = 50;

/** 歌词蒙版生成器：静态方法，Player 换句时调用 */
export class LyricTex {
  // 画布必须按 px 建：默认单位是 vp，取出的像素会按屏幕密度放大、和 W×H 对不上
  private static ctx: OffscreenCanvasRenderingContext2D | undefined = undefined;

  /** 发送三行歌词；cur 为空字符串时隐藏 */
  /** 发送三行歌词；cur 为空字符串时隐藏 */
  static send(prev: string, cur: string, next: string): void {
    if (!cur) {
      // 传空缓冲表示不显示歌词
      visual.setLyric(new ArrayBuffer(0), 0, 0, [0, 1, 0, 1]);
      return;
    }
    if (LyricTex.ctx === undefined) {
      // 懒创建画布并复用，避免每次换句都分配
      LyricTex.ctx = new OffscreenCanvasRenderingContext2D(W, H, new RenderingContextSettings(true), LengthMetricsUnit.PX);
    }
    const ctx: OffscreenCanvasRenderingContext2D = LyricTex.ctx;
    ctx.clearRect(0, 0, W, H);
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillStyle = '#FFFFFF';

    // 当前句：太长就缩字号，保证一行放得下
    let size: number = BIG;
    ctx.font = `bold ${size}px sans-serif`;
    let w: number = ctx.measureText(cur).width;
    // 超宽按比例缩小字号，左右各留 20px
    if (w > W - 40) {
      size = Math.floor(size * (W - 40) / w);
      ctx.font = `bold ${size}px sans-serif`;
      w = ctx.measureText(cur).width;
    }
    const cy: number = H / 2;
    ctx.globalAlpha = 1;
    ctx.fillText(cur, W / 2, cy);

    // 上下两句：小一号、半透明
    ctx.font = `${SMALL}px sans-serif`;
    // 上下句亮度写进蒙版（alpha 0.5），原生层不用再区分
    ctx.globalAlpha = 0.5;
    if (prev) {
      ctx.fillText(LyricTex.fit(ctx, prev), W / 2, cy - size * 0.5 - 60);
    }
    if (next) {
      ctx.fillText(LyricTex.fit(ctx, next), W / 2, cy + size * 0.5 + 60);
    }
    ctx.globalAlpha = 1;

    // 只取 alpha 通道（文字是白色，亮度信息都在透明度里），数据量缩小到 1/4
    const px: Uint8ClampedArray = ctx.getImageData(0, 0, W, H).data;
    const a: Uint8Array = new Uint8Array(W * H);
    for (let i = 0; i < W * H; i++) {
      a[i] = px[i * 4 + 3];
    }
    // 当前句文字在蒙版里的横向范围 u0~u1、纵向范围 v0~v1（0~1 纹理坐标），原生层据此做逐字点亮
    const u0: number = (W - w) / 2 / W, u1: number = (W + w) / 2 / W;
    const v0: number = (cy - size * 0.62) / H, v1: number = (cy + size * 0.62) / H;
    visual.setLyric(a.buffer, W, H, [u0, u1, v0, v1]);
  }

  /** 上下句太长时截断加省略号 */
  /** 上下句太长时按画布宽度截断并加省略号 */
  private static fit(ctx: OffscreenCanvasRenderingContext2D, s: string): string {
    if (ctx.measureText(s).width <= W - 60) {
      return s;
    }
    let t: string = s;
    while (t.length > 1 && ctx.measureText(t + '…').width > W - 60) {
      t = t.substring(0, t.length - 1);
    }
    return t + '…';
  }
}
