/**
 * 游戏引擎：与界面无关的纯逻辑，界面只负责调用 tick / whack 并显示状态
 */
import {
  Difficulty, DifficultyConfig, DIFFICULTIES, GAME_DURATION, GOLDEN_BONUS,
  LEVEL_UP_BONUS, LevelConfig, levelForScore
} from './GameConfig';

/** 洞里冒出来的东西 */
export enum MoleKind {
  NORMAL = 0,  // 普通地鼠 +10
  GOLDEN = 1,  // 金色地鼠 +30，并加时 3 秒
  HELMET = 2,  // 头盔地鼠，要打两下，+20
  BOMB = 3     // 炸弹，打到扣命扣分
}

/** 洞口状态 */
export enum HoleStatus {
  EMPTY = 0,
  UP = 1,
  HIT = 2
}

/** 单个洞口 */
@ObservedV2
export class Hole {
  id: number;
  @Trace status: HoleStatus = HoleStatus.EMPTY;
  @Trace kind: MoleKind = MoleKind.NORMAL;
  @Trace hp: number = 1;
  @Trace popText: string = '';   // 击中后飘出的分数文字
  hideAt: number = 0;            // 游戏时钟到这个时刻缩回洞里
  clearAt: number = 0;           // 被击中后清空的时刻

  constructor(id: number) {
    this.id = id;
  }

  reset(): void {
    this.status = HoleStatus.EMPTY;
    this.hp = 1;
    this.popText = '';
  }
}

/** 一次敲击的结果，供界面做反馈 */
export interface WhackResult {
  gained: number;
  kind: MoleKind | null;   // null 表示敲空
}

const HIT_SHOW_TIME: number = 350;
const BANNER_TIME: number = 1500;

@ObservedV2
export class GameEngine {
  @Trace holes: Hole[] = [];
  @Trace score: number = 0;
  @Trace level: number = 1;
  @Trace grid: number = 3;
  @Trace lives: number = 3;
  @Trace maxLives: number = 3;
  @Trace timeLeft: number = GAME_DURATION;
  @Trace combo: number = 0;
  @Trace maxCombo: number = 0;
  @Trace hits: number = 0;
  @Trace misses: number = 0;
  @Trace escaped: number = 0;
  @Trace paused: boolean = false;
  @Trace over: boolean = false;
  @Trace banner: string = '';

  difficulty: DifficultyConfig = DIFFICULTIES[Difficulty.NORMAL];
  private clock: number = 0;
  private nextSpawnAt: number = 0;
  private bannerUntil: number = 0;
  private rand: () => number;

  constructor(rand: () => number = Math.random) {
    this.rand = rand;
  }

  /** 开新局 */
  start(difficulty: Difficulty): void {
    this.difficulty = DIFFICULTIES[difficulty];
    this.score = 0;
    this.level = 1;
    this.lives = this.difficulty.lives;
    this.maxLives = this.difficulty.lives;
    this.timeLeft = GAME_DURATION;
    this.combo = 0;
    this.maxCombo = 0;
    this.hits = 0;
    this.misses = 0;
    this.escaped = 0;
    this.paused = false;
    this.over = false;
    this.clock = 0;
    this.nextSpawnAt = 600;
    this.showBanner('第 1 关');
    this.buildHoles(levelForScore(0).grid);
  }

  pause(): void {
    if (!this.over) {
      this.paused = true;
    }
  }

  resume(): void {
    this.paused = false;
  }

  /** 当前倍率：每连击 5 次 +0.5，最高 3 倍 */
  get multiplier(): number {
    return 1 + Math.min(4, Math.floor(this.combo / 5)) * 0.5;
  }

  get accuracy(): number {
    const total = this.hits + this.misses;
    return total === 0 ? 0 : Math.round(this.hits * 100 / total);
  }

  private get config(): LevelConfig {
    return levelForScore(this.score);
  }

  /** 推进 dt 毫秒 */
  tick(dt: number): void {
    if (this.paused || this.over) {
      return;
    }
    this.clock += dt;
    this.timeLeft = Math.max(0, this.timeLeft - dt);
    if (this.banner !== '' && this.clock >= this.bannerUntil) {
      this.banner = '';
    }

    const cfg = this.config;
    let active = 0;
    for (const hole of this.holes) {
      if (hole.status === HoleStatus.UP && this.clock >= hole.hideAt) {
        // 没打到就缩回去：普通类地鼠逃走会断连击，炸弹缩回无惩罚
        if (hole.kind !== MoleKind.BOMB) {
          this.escaped++;
          this.combo = 0;
        }
        hole.reset();
      } else if (hole.status === HoleStatus.HIT && this.clock >= hole.clearAt) {
        hole.reset();
      }
      if (hole.status !== HoleStatus.EMPTY) {
        active++;
      }
    }

    if (this.clock >= this.nextSpawnAt) {
      if (active < cfg.maxActive) {
        this.spawn(cfg);
      }
      // 间隔加 ±20% 随机抖动，避免节奏太机械
      const jitter = 0.8 + this.rand() * 0.4;
      this.nextSpawnAt = this.clock + cfg.spawnInterval * this.difficulty.spawnFactor * jitter;
    }

    if (this.timeLeft <= 0) {
      this.over = true;
    }
  }

  /** 敲第 index 个洞 */
  whack(index: number): WhackResult {
    const hole = this.holes[index];
    if (this.paused || this.over || hole === undefined || hole.status !== HoleStatus.UP) {
      if (!this.paused && !this.over) {
        this.misses++;
        this.combo = 0;
      }
      return { gained: 0, kind: null };
    }

    const kind = hole.kind;
    if (kind === MoleKind.BOMB) {
      this.lives--;
      this.combo = 0;
      this.score = Math.max(0, this.score - 20);
      this.markHit(hole, '-20');
      if (this.lives <= 0) {
        this.over = true;
      }
      return { gained: -20, kind: kind };
    }

    if (kind === MoleKind.HELMET && hole.hp > 1) {
      // 第一下只敲掉头盔，并稍微延长停留时间
      hole.hp--;
      hole.hideAt += 300;
      return { gained: 0, kind: kind };
    }

    const base = kind === MoleKind.GOLDEN ? 30 : (kind === MoleKind.HELMET ? 20 : 10);
    this.combo++;
    this.maxCombo = Math.max(this.maxCombo, this.combo);
    this.hits++;
    const gained = Math.round(base * this.multiplier);
    if (kind === MoleKind.GOLDEN) {
      this.timeLeft += GOLDEN_BONUS;
    }
    this.markHit(hole, `+${gained}`);
    this.addScore(gained);
    return { gained: gained, kind: kind };
  }

  private markHit(hole: Hole, text: string): void {
    hole.status = HoleStatus.HIT;
    hole.popText = text;
    hole.clearAt = this.clock + HIT_SHOW_TIME;
  }

  private addScore(gained: number): void {
    const before = this.level;
    this.score += gained;
    const cfg = this.config;
    if (cfg.level > before) {
      this.level = cfg.level;
      this.timeLeft += LEVEL_UP_BONUS;
      this.showBanner(`第 ${cfg.level} 关  时间 +${LEVEL_UP_BONUS / 1000}s`);
      if (cfg.grid !== this.grid) {
        this.buildHoles(cfg.grid);
      }
    }
  }

  private showBanner(text: string): void {
    this.banner = text;
    this.bannerUntil = this.clock + BANNER_TIME;
  }

  private buildHoles(grid: number): void {
    const list: Hole[] = [];
    for (let i = 0; i < grid * grid; i++) {
      list.push(new Hole(i));
    }
    this.grid = grid;
    this.holes = list;
  }

  private spawn(cfg: LevelConfig): void {
    const empty: Hole[] = this.holes.filter((h: Hole) => h.status === HoleStatus.EMPTY);
    if (empty.length === 0) {
      return;
    }
    const hole = empty[Math.floor(this.rand() * empty.length)];
    const r = this.rand();
    let kind = MoleKind.NORMAL;
    if (r < cfg.bombRate) {
      kind = MoleKind.BOMB;
    } else if (r < cfg.bombRate + cfg.goldenRate) {
      kind = MoleKind.GOLDEN;
    } else if (r < cfg.bombRate + cfg.goldenRate + cfg.helmetRate) {
      kind = MoleKind.HELMET;
    }
    hole.kind = kind;
    hole.hp = kind === MoleKind.HELMET ? 2 : 1;
    hole.popText = '';
    hole.status = HoleStatus.UP;
    // 金色地鼠停留更短，制造“抢分”的紧张感
    const stay = cfg.stayTime * this.difficulty.stayFactor * (kind === MoleKind.GOLDEN ? 0.7 : 1);
    hole.hideAt = this.clock + stay;
  }
}
