/**
 * 关卡与故事数据：「星砌」——星陨之夜，夜空的星图碎裂成了方块。
 * 玩家扮演“砌星者”，每完成一关就点亮一段星座连线。
 * 共 3 章，每章 4 关，每章修复一个星座。
 */

/** 关卡目标类型 */
export enum GoalType {
  /** 消除指定行数 */
  LINES = 0,
  /** 消除所有星核 */
  CORES = 1,
  /** 限时内消除指定行数 */
  TIMED_LINES = 2,
  /** 在指定方块数内消除指定行数 */
  LIMITED_PIECES = 3
}

/** 星座中的一颗星（坐标归一化到 0..1） */
export class StarPoint {
  x: number;
  y: number;

  constructor(x: number, y: number) {
    this.x = x;
    this.y = y;
  }
}

/** 星座：若干星 + 连线，连线按关卡分段点亮 */
export class Constellation {
  name: string;
  stars: StarPoint[];
  /** 每条连线是一对星的下标 */
  links: number[][];
  /** 第 i 关点亮的连线下标列表 */
  segments: number[][];

  constructor(name: string, stars: StarPoint[], links: number[][], segments: number[][]) {
    this.name = name;
    this.stars = stars;
    this.links = links;
    this.segments = segments;
  }
}

/** 单个关卡配置 */
export class StageConfig {
  id: number;
  chapter: number;
  title: string;
  story: string;
  goal: GoalType;
  /** 目标行数（LINES / TIMED_LINES / LIMITED_PIECES 使用） */
  targetLines: number;
  /** 时间上限（秒），TIMED_LINES 使用 */
  timeLimit: number;
  /** 方块数上限，LIMITED_PIECES 使用 */
  pieceLimit: number;
  /** 预埋碎石行数 */
  garbageRows: number;
  /** 预埋星核数量 */
  coreCount: number;
  /** 下落速度等级 */
  speedLevel: number;
  /** 二星、三星分数线 */
  star2: number;
  star3: number;

  constructor(id: number, chapter: number, title: string, story: string, goal: GoalType,
    targetLines: number, timeLimit: number, pieceLimit: number, garbageRows: number, coreCount: number,
    speedLevel: number, star2: number, star3: number) {
    this.id = id;
    this.chapter = chapter;
    this.title = title;
    this.story = story;
    this.goal = goal;
    this.targetLines = targetLines;
    this.timeLimit = timeLimit;
    this.pieceLimit = pieceLimit;
    this.garbageRows = garbageRows;
    this.coreCount = coreCount;
    this.speedLevel = speedLevel;
    this.star2 = star2;
    this.star3 = star3;
  }

  /** 目标的一句话描述 */
  goalText(): string {
    switch (this.goal) {
      case GoalType.LINES:
        return `消除 ${this.targetLines} 行`;
      case GoalType.CORES:
        return `击碎全部 ${this.coreCount} 颗星核`;
      case GoalType.TIMED_LINES:
        return `${this.timeLimit} 秒内消除 ${this.targetLines} 行`;
      case GoalType.LIMITED_PIECES:
        return `${this.pieceLimit} 块以内消除 ${this.targetLines} 行`;
      default:
        return '';
    }
  }
}

/** 三章的星座 */
export const CONSTELLATIONS: Constellation[] = [
  // 第一章：北斗七星
  new Constellation('北斗', [
    new StarPoint(0.08, 0.30), new StarPoint(0.24, 0.26), new StarPoint(0.38, 0.34), new StarPoint(0.52, 0.42),
    new StarPoint(0.58, 0.66), new StarPoint(0.86, 0.70), new StarPoint(0.90, 0.44)
  ], [[0, 1], [1, 2], [2, 3], [3, 4], [4, 5], [5, 6], [6, 3]], [[0, 1], [2], [3, 4], [5, 6]]),
  // 第二章：猎户
  new Constellation('猎户', [
    new StarPoint(0.25, 0.12), new StarPoint(0.75, 0.16), new StarPoint(0.40, 0.48), new StarPoint(0.50, 0.50),
    new StarPoint(0.60, 0.52), new StarPoint(0.22, 0.88), new StarPoint(0.80, 0.86), new StarPoint(0.50, 0.05)
  ], [[7, 0], [7, 1], [0, 2], [1, 4], [2, 3], [3, 4], [2, 5], [4, 6]], [[0, 1], [2, 3], [4, 5], [6, 7]]),
  // 第三章：天鹅
  new Constellation('天鹅', [
    new StarPoint(0.50, 0.06), new StarPoint(0.50, 0.30), new StarPoint(0.50, 0.55), new StarPoint(0.50, 0.92),
    new StarPoint(0.15, 0.36), new StarPoint(0.85, 0.36), new StarPoint(0.04, 0.52), new StarPoint(0.96, 0.52)
  ], [[0, 1], [1, 2], [2, 3], [1, 4], [1, 5], [4, 6], [5, 7]], [[0], [1, 2], [3, 4], [5, 6]])
];

/** 12 个关卡 */
export const STAGES: StageConfig[] = [
  new StageConfig(1, 0, '初见星尘', '星陨之夜，北斗碎落人间。先熟悉手感，把星尘砌成整行。',
    GoalType.LINES, 5, 0, 0, 0, 0, 1, 1500, 3000),
  new StageConfig(2, 0, '天枢', '天枢星埋在碎石里，击碎那些发光的星核把它找回来。',
    GoalType.CORES, 0, 0, 0, 4, 4, 1, 1200, 2500),
  new StageConfig(3, 0, '斗柄', '斗柄指向的方向开始坠落得更快了，抓紧时间。',
    GoalType.TIMED_LINES, 10, 120, 0, 0, 0, 3, 3000, 5000),
  new StageConfig(4, 0, '摇光', '最后一颗星只给你有限的星块，每一块都要精打细算。',
    GoalType.LIMITED_PIECES, 8, 0, 40, 2, 0, 3, 3000, 5500),
  new StageConfig(5, 1, '猎户之肩', '猎户的双肩沉在深空，越往下碎石越多。',
    GoalType.CORES, 0, 0, 0, 6, 6, 3, 2500, 4500),
  new StageConfig(6, 1, '腰带三星', '三颗腰带星需要连续的整齐排列，试着一次消多行。',
    GoalType.LINES, 15, 0, 0, 0, 0, 5, 5000, 8000),
  new StageConfig(7, 1, '参宿四', '红超巨星正在膨胀，留给你的时间不多。',
    GoalType.TIMED_LINES, 12, 100, 0, 3, 0, 5, 4500, 7500),
  new StageConfig(8, 1, '猎户之剑', '剑锋上嵌满了星核，碎石层也更厚了。',
    GoalType.CORES, 0, 0, 0, 7, 8, 5, 4000, 7000),
  new StageConfig(9, 2, '天鹅之喙', '天鹅从银河边飞来，速度明显快了。',
    GoalType.LINES, 20, 0, 0, 0, 0, 7, 7000, 11000),
  new StageConfig(10, 2, '天津四', '天津四深埋在碎石之下，星核遍布。',
    GoalType.CORES, 0, 0, 0, 8, 10, 7, 6000, 10000),
  new StageConfig(11, 2, '双翼', '展开双翼需要在有限的星块里完成。',
    GoalType.LIMITED_PIECES, 14, 0, 60, 3, 0, 8, 7000, 11000),
  new StageConfig(12, 2, '银河彼岸', '最后的考验：在倒计时内修复整片星空。',
    GoalType.TIMED_LINES, 20, 150, 0, 4, 0, 9, 9000, 14000)
];

/** 每章关卡数 */
export const STAGES_PER_CHAPTER: number = 4;

/** 按 id 查找关卡 */
export function findStage(id: number): StageConfig | undefined {
  return STAGES.find((s: StageConfig) => s.id === id);
}
