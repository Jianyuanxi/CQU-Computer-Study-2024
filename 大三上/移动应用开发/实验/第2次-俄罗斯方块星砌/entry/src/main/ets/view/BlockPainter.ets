/**
 * 方块绘制：三套皮肤（霓虹 / 像素 / 糖果）+ 星核、碎石的特殊画法。
 * 所有绘制都在 Canvas 的 CanvasRenderingContext2D 上完成。
 */
import { CELL_CORE, CELL_GARBAGE } from '../model/Piece';
import { cellColor, shade, Skin, withAlpha } from '../common/Theme';

/** 圆角矩形路径 */
function roundRect(ctx: CanvasRenderer, x: number, y: number, w: number, h: number, r: number): void {
  const rr: number = Math.min(r, w / 2, h / 2);
  ctx.beginPath();
  ctx.moveTo(x + rr, y);
  ctx.lineTo(x + w - rr, y);
  ctx.arcTo(x + w, y, x + w, y + rr, rr);
  ctx.lineTo(x + w, y + h - rr);
  ctx.arcTo(x + w, y + h, x + w - rr, y + h, rr);
  ctx.lineTo(x + rr, y + h);
  ctx.arcTo(x, y + h, x, y + h - rr, rr);
  ctx.lineTo(x, y + rr);
  ctx.arcTo(x, y, x + rr, y, rr);
  ctx.closePath();
}

/** 五角星路径 */
function starPath(ctx: CanvasRenderer, cx: number, cy: number, outer: number, inner: number): void {
  ctx.beginPath();
  for (let i = 0; i < 10; i++) {
    const r: number = i % 2 === 0 ? outer : inner;
    const a: number = -Math.PI / 2 + i * Math.PI / 5;
    const px: number = cx + Math.cos(a) * r;
    const py: number = cy + Math.sin(a) * r;
    if (i === 0) {
      ctx.moveTo(px, py);
    } else {
      ctx.lineTo(px, py);
    }
  }
  ctx.closePath();
}

/**
 * 方块位图缓存。
 * shadowBlur、径向渐变在软件渲染（模拟器、低端机）上每帧重算代价很高，
 * 所以每种（皮肤, 格子值, 尺寸）只用离屏画布画一次，之后逐帧 drawImage 贴图。
 * 尺寸变化（旋转屏幕、窗口缩放）时自然生成新键；上限 160 张，超出清空重建。
 */
const spriteCache: Map<string, ImageBitmap> = new Map();
const STAR_KEY: number = -1;

/** 精灵四周留出的发光边距（相对格子边长） */
const GLOW_PAD: number = 0.5;

function buildSprite(v: number, skin: Skin, size: number): ImageBitmap {
  const pad: number = Math.ceil(size * GLOW_PAD);
  const full: number = size + pad * 2;
  const off: OffscreenCanvas = new OffscreenCanvas(full, full);
  const octx: OffscreenCanvasRenderingContext2D = off.getContext('2d');
  if (v === STAR_KEY) {
    // 星核里的金色星星，单独缓存以便按脉动缩放
    octx.shadowColor = '#FFE27A';
    octx.shadowBlur = size * 0.6;
    octx.fillStyle = '#FFE992';
    starPath(octx, full / 2, full / 2, size * 0.34, size * 0.15);
    octx.fill();
  } else if (v === CELL_GARBAGE || v === CELL_CORE) {
    drawStone(octx, pad, pad, size);
  } else if (skin === Skin.NEON) {
    drawNeon(octx, pad, pad, size, cellColor(v));
  } else if (skin === Skin.PIXEL) {
    drawPixel(octx, pad, pad, size, cellColor(v));
  } else {
    drawCandy(octx, pad, pad, size, cellColor(v));
  }
  return off.transferToImageBitmap();
}

function sprite(v: number, skin: Skin, size: number): ImageBitmap {
  const key: string = `${v === STAR_KEY || v >= CELL_GARBAGE ? 0 : skin}-${v}-${Math.round(size * 4)}`;
  let bmp: ImageBitmap | undefined = spriteCache.get(key);
  if (bmp === undefined) {
    if (spriteCache.size > 160) {
      spriteCache.forEach((b: ImageBitmap) => b.close());
      spriteCache.clear();
    }
    bmp = buildSprite(v, skin, size);
    spriteCache.set(key, bmp);
  }
  return bmp;
}

/**
 * 画一个格子。
 * @param v 格子值（1..7 方块，8 碎石，9 星核）
 * @param t 动画时间（秒），用于星核脉动
 */
export function drawBlock(ctx: CanvasRenderer, x: number, y: number, size: number, v: number,
  skin: Skin, alpha: number, t: number): void {
  if (v === 0) {
    return;
  }
  const pad: number = Math.ceil(size * GLOW_PAD);
  const full: number = size + pad * 2;
  const oldAlpha: number = ctx.globalAlpha;
  ctx.globalAlpha = oldAlpha * alpha;
  ctx.drawImage(sprite(v, skin, size), x - pad, y - pad, full, full);
  if (v === CELL_CORE) {
    const pulse: number = 0.75 + 0.25 * Math.sin(t * 4);
    const d: number = full * pulse;
    ctx.drawImage(sprite(STAR_KEY, skin, size), x + size / 2 - d / 2, y + size / 2 - d / 2, d, d);
  }
  ctx.globalAlpha = oldAlpha;
}

/** 霓虹：半透明填充 + 发光描边 + 内部高光线 */
function drawNeon(ctx: CanvasRenderer, x: number, y: number, s: number, color: string): void {
  const p: number = s * 0.08;
  ctx.shadowColor = color;
  ctx.shadowBlur = s * 0.45;
  ctx.fillStyle = withAlpha(color, 0.22);
  roundRect(ctx, x + p, y + p, s - 2 * p, s - 2 * p, s * 0.18);
  ctx.fill();
  ctx.lineWidth = Math.max(1.5, s * 0.08);
  ctx.strokeStyle = color;
  ctx.stroke();
  ctx.shadowBlur = 0;
  ctx.strokeStyle = withAlpha('#FFFFFF', 0.55);
  ctx.lineWidth = Math.max(1, s * 0.04);
  ctx.beginPath();
  ctx.moveTo(x + s * 0.28, y + s * 0.26);
  ctx.lineTo(x + s * 0.55, y + s * 0.26);
  ctx.stroke();
}

/** 像素：纯色 + 亮边暗边斜面 + 中心小方块 */
function drawPixel(ctx: CanvasRenderer, x: number, y: number, s: number, color: string): void {
  const b: number = Math.max(2, Math.floor(s * 0.16));
  ctx.fillStyle = color;
  ctx.fillRect(x, y, s, s);
  ctx.fillStyle = shade(color, 0.45);
  ctx.fillRect(x, y, s, b);
  ctx.fillRect(x, y, b, s);
  ctx.fillStyle = shade(color, -0.4);
  ctx.fillRect(x, y + s - b, s, b);
  ctx.fillRect(x + s - b, y, b, s);
  ctx.fillStyle = shade(color, 0.25);
  ctx.fillRect(x + s * 0.38, y + s * 0.38, s * 0.24, s * 0.24);
  ctx.strokeStyle = 'rgba(0,0,0,0.35)';
  ctx.lineWidth = 1;
  ctx.strokeRect(x + 0.5, y + 0.5, s - 1, s - 1);
}

/** 糖果：圆角 + 径向渐变 + 光泽高光 */
function drawCandy(ctx: CanvasRenderer, x: number, y: number, s: number, color: string): void {
  const p: number = s * 0.05;
  const g: CanvasGradient = ctx.createRadialGradient(x + s * 0.35, y + s * 0.3, s * 0.05, x + s * 0.5, y + s * 0.5, s * 0.75);
  g.addColorStop(0, shade(color, 0.55));
  g.addColorStop(0.6, color);
  g.addColorStop(1, shade(color, -0.35));
  ctx.fillStyle = g;
  roundRect(ctx, x + p, y + p, s - 2 * p, s - 2 * p, s * 0.32);
  ctx.fill();
  ctx.fillStyle = 'rgba(255,255,255,0.55)';
  ctx.beginPath();
  ctx.ellipse(x + s * 0.38, y + s * 0.27, s * 0.2, s * 0.09, -0.4, 0, Math.PI * 2);
  ctx.fill();
}

/** 碎石：暗灰色岩块 + 裂纹 */
function drawStone(ctx: CanvasRenderer, x: number, y: number, s: number): void {
  const p: number = s * 0.06;
  ctx.fillStyle = '#3B4062';
  roundRect(ctx, x + p, y + p, s - 2 * p, s - 2 * p, s * 0.12);
  ctx.fill();
  ctx.strokeStyle = 'rgba(160,170,220,0.35)';
  ctx.lineWidth = Math.max(1, s * 0.05);
  ctx.beginPath();
  ctx.moveTo(x + s * 0.25, y + s * 0.3);
  ctx.lineTo(x + s * 0.5, y + s * 0.5);
  ctx.lineTo(x + s * 0.42, y + s * 0.75);
  ctx.moveTo(x + s * 0.5, y + s * 0.5);
  ctx.lineTo(x + s * 0.78, y + s * 0.42);
  ctx.stroke();
}

/** 落点虚影：只画描边 */
export function drawGhost(ctx: CanvasRenderer, x: number, y: number, s: number, v: number): void {
  const p: number = s * 0.12;
  ctx.save();
  ctx.strokeStyle = withAlpha(cellColor(v), 0.55);
  ctx.lineWidth = Math.max(1, s * 0.06);
  ctx.setLineDash([s * 0.18, s * 0.12]);
  roundRect(ctx, x + p, y + p, s - 2 * p, s - 2 * p, s * 0.16);
  ctx.stroke();
  ctx.restore();
}

/** 导出五角星路径给星座/结算界面使用 */
export function fillStar(ctx: CanvasRenderer, cx: number, cy: number, r: number): void {
  starPath(ctx, cx, cy, r, r * 0.45);
  ctx.fill();
}
