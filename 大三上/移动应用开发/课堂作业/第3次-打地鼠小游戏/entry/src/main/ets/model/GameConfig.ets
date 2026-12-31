/**
 * 游戏配置：难度与关卡参数表
 */

/** 难度 */
export enum Difficulty {
  EASY = 0,
  NORMAL = 1,
  HARD = 2
}

/** 难度参数：对关卡参数做整体缩放 */
export interface DifficultyConfig {
  id: Difficulty;
  name: string;
  lives: number;        // 初始生命值
  stayFactor: number;   // 地鼠停留时间倍率（越小越难）
  spawnFactor: number;  // 出洞间隔倍率（越小越难）
}

export const DIFFICULTIES: DifficultyConfig[] = [
  { id: Difficulty.EASY, name: '简单', lives: 5, stayFactor: 1.3, spawnFactor: 1.2 },
  { id: Difficulty.NORMAL, name: '普通', lives: 3, stayFactor: 1.0, spawnFactor: 1.0 },
  { id: Difficulty.HARD, name: '困难', lives: 2, stayFactor: 0.75, spawnFactor: 0.8 }
];

/** 关卡参数：分数达到 minScore 即进入该关 */
export interface LevelConfig {
  level: number;
  minScore: number;
  grid: number;          // 洞口边长（grid × grid）
  spawnInterval: number; // 出洞间隔 ms
  stayTime: number;      // 地鼠停留 ms
  maxActive: number;     // 同时在洞外的最大数量
  goldenRate: number;    // 金色地鼠概率
  helmetRate: number;    // 头盔地鼠概率
  bombRate: number;      // 炸弹概率
}

export const LEVELS: LevelConfig[] = [
  { level: 1, minScore: 0, grid: 3, spawnInterval: 900, stayTime: 1400, maxActive: 1,
    goldenRate: 0.08, helmetRate: 0, bombRate: 0 },
  { level: 2, minScore: 100, grid: 3, spawnInterval: 800, stayTime: 1200, maxActive: 2,
    goldenRate: 0.10, helmetRate: 0.10, bombRate: 0.08 },
  { level: 3, minScore: 250, grid: 4, spawnInterval: 700, stayTime: 1100, maxActive: 2,
    goldenRate: 0.10, helmetRate: 0.15, bombRate: 0.10 },
  { level: 4, minScore: 450, grid: 4, spawnInterval: 600, stayTime: 950, maxActive: 3,
    goldenRate: 0.12, helmetRate: 0.18, bombRate: 0.12 },
  { level: 5, minScore: 700, grid: 4, spawnInterval: 500, stayTime: 850, maxActive: 3,
    goldenRate: 0.12, helmetRate: 0.20, bombRate: 0.15 },
  { level: 6, minScore: 1000, grid: 5, spawnInterval: 420, stayTime: 750, maxActive: 4,
    goldenRate: 0.15, helmetRate: 0.20, bombRate: 0.18 }
];

/** 单局总时长 ms */
export const GAME_DURATION: number = 60000;
/** 升级奖励时间 ms */
export const LEVEL_UP_BONUS: number = 5000;
/** 金色地鼠奖励时间 ms */
export const GOLDEN_BONUS: number = 3000;

/** 根据分数查关卡 */
export function levelForScore(score: number): LevelConfig {
  let result: LevelConfig = LEVELS[0];
  for (const cfg of LEVELS) {
    if (score >= cfg.minScore) {
      result = cfg;
    }
  }
  return result;
}
