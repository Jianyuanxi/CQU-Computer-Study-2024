/**
 * 视觉特效：消行粒子、行闪光、硬降拖尾、飘字、屏幕震动。
 * 与引擎解耦：由 GamePage 根据引擎事件生成，每帧 update + draw。
 */
import { withAlpha } from '../common/Theme';

export class Particle {
  x: number;
  y: number;
  vx: number;
  vy: number;
  life: number;
  maxLife: number;
  size: number;
  color: string;

  constructor(x: number, y: number, vx: number, vy: number, life: number, size: number, color: string) {
    this.x = x;
    this.y = y;
    this.vx = vx;
    this.vy = vy;
    this.life = life;
    this.maxLife = life;
    this.size = size;
    this.color = color;
  }
}

/** 行闪光（单位：像素坐标） */
class RowFlash {
  y: number;
  h: number;
  life: number;

  constructor(y: number, h: number) {
    this.y = y;
    this.h = h;
    this.life = 0.28;
  }
}

/** 硬降拖尾 */
class Trail {
  x: number;
  y: number;
  w: number;
  h: number;
  color: string;
  life: number;

  constructor(x: number, y: number, w: number, h: number, color: string) {
    this.x = x;
    this.y = y;
    this.w = w;
    this.h = h;
    this.color = color;
    this.life = 0.25;
  }
}

/** 飘字 */
class FloatText {
  text: string;
  x: number;
  y: number;
  life: number;
  color: string;
  size: number;

  constructor(text: string, x: number, y: number, color: string, size: number) {
    this.text = text;
    this.x = x;
    this.y = y;
    this.life = 1.1;
    this.color = color;
    this.size = size;
  }
}

export class EffectLayer {
  private particles: Particle[] = [];
  private flashes: RowFlash[] = [];
  private trails: Trail[] = [];
  private texts: FloatText[] = [];
  private shakeMag: number = 0;
  shakeX: number = 0;
  shakeY: number = 0;

  /** 粒子上限，防止低端机掉帧 */
  private static readonly MAX_PARTICLES: number = 420;

  burst(x: number, y: number, color: string, count: number, power: number): void {
    for (let i = 0; i < count && this.particles.length < EffectLayer.MAX_PARTICLES; i++) {
      const a: number = Math.random() * Math.PI * 2;
      const sp: number = power * (0.4 + Math.random());
      this.particles.push(new Particle(x, y, Math.cos(a) * sp, Math.sin(a) * sp - power * 0.6,
        0.5 + Math.random() * 0.6, 1.5 + Math.random() * 3, color));
    }
  }

  flashRow(y: number, h: number): void {
    this.flashes.push(new RowFlash(y, h));
  }

  trail(x: number, y: number, w: number, h: number, color: string): void {
    this.trails.push(new Trail(x, y, w, h, color));
  }

  text(t: string, x: number, y: number, color: string, size: number): void {
    this.texts.push(new FloatText(t, x, y, color, size));
  }

  shake(mag: number): void {
    this.shakeMag = Math.max(this.shakeMag, mag);
  }

  /** dt 单位秒 */
  update(dt: number): void {
    const g: number = 900;
    this.particles = this.particles.filter((p: Particle) => {
      p.life -= dt;
      p.vy += g * dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      return p.life > 0;
    });
    this.flashes = this.flashes.filter((f: RowFlash) => {
      f.life -= dt;
      return f.life > 0;
    });
    this.trails = this.trails.filter((t: Trail) => {
      t.life -= dt;
      return t.life > 0;
    });
    this.texts = this.texts.filter((t: FloatText) => {
      t.life -= dt;
      t.y -= 40 * dt;
      return t.life > 0;
    });
    if (this.shakeMag > 0.2) {
      this.shakeX = (Math.random() * 2 - 1) * this.shakeMag;
      this.shakeY = (Math.random() * 2 - 1) * this.shakeMag;
      this.shakeMag *= Math.pow(0.02, dt);
    } else {
      this.shakeMag = 0;
      this.shakeX = 0;
      this.shakeY = 0;
    }
  }

  /** 在棋盘之下绘制（拖尾） */
  drawUnder(ctx: CanvasRenderer): void {
    this.trails.forEach((t: Trail) => {
      const a: number = t.life / 0.25;
      const g: CanvasGradient = ctx.createLinearGradient(0, t.y, 0, t.y + t.h);
      g.addColorStop(0, withAlpha(t.color, 0));
      g.addColorStop(1, withAlpha(t.color, 0.45 * a));
      ctx.fillStyle = g;
      ctx.fillRect(t.x, t.y, t.w, t.h);
    });
  }

  /** 在棋盘之上绘制（闪光、粒子、飘字） */
  drawOver(ctx: CanvasRenderer, boardW: number): void {
    this.flashes.forEach((f: RowFlash) => {
      const a: number = f.life / 0.28;
      ctx.fillStyle = `rgba(255,255,255,${0.75 * a})`;
      const grow: number = (1 - a) * f.h * 0.6;
      ctx.fillRect(0, f.y - grow / 2, boardW, f.h + grow);
    });
    this.particles.forEach((p: Particle) => {
      ctx.globalAlpha = Math.max(0, p.life / p.maxLife);
      ctx.fillStyle = p.color;
      ctx.fillRect(p.x - p.size / 2, p.y - p.size / 2, p.size, p.size);
    });
    ctx.globalAlpha = 1;
    this.texts.forEach((t: FloatText) => {
      const a: number = Math.min(1, t.life / 0.4);
      ctx.globalAlpha = a;
      ctx.font = `bold ${t.size}vp sans-serif`;
      ctx.textAlign = 'center';
      // 用深色描边代替 shadowBlur 发光：软件渲染下 shadowBlur 每帧代价很高
      ctx.lineWidth = 4;
      ctx.strokeStyle = 'rgba(6,10,30,0.85)';
      ctx.strokeText(t.text, t.x, t.y);
      ctx.fillStyle = t.color;
      ctx.fillText(t.text, t.x, t.y);
    });
    ctx.globalAlpha = 1;
  }

  clear(): void {
    this.particles = [];
    this.flashes = [];
    this.trails = [];
    this.texts = [];
    this.shakeMag = 0;
  }
}
