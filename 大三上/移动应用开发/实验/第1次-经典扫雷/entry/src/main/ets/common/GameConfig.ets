/** 游戏模式标识 */
export class ModeKey {
  static readonly BEGINNER: string = 'beginner';
  static readonly INTERMEDIATE: string = 'intermediate';
  static readonly EXPERT: string = 'expert';
  static readonly CUSTOM: string = 'custom';
  static readonly DAILY: string = 'daily';
}

/** 一局游戏的配置 */
export class GameConfig {
  mode: string = ModeKey.BEGINNER;
  label: string = '初级';
  rows: number = 9;
  cols: number = 9;
  mines: number = 10;
  noGuess: boolean = false;
  /** 随机种子，0 表示随机 */
  seed: number = 0;
}

/** 难度预设 */
export class DifficultyPreset {
  key: string;
  label: string;
  rows: number;
  cols: number;
  mines: number;
  icon: string;

  constructor(key: string, label: string, rows: number, cols: number, mines: number, icon: string) {
    this.key = key;
    this.label = label;
    this.rows = rows;
    this.cols = cols;
    this.mines = mines;
    this.icon = icon;
  }
}

/** 三档经典难度；高级为适配竖屏改为 30 行 × 16 列 */
export const PRESETS: DifficultyPreset[] = [
  new DifficultyPreset(ModeKey.BEGINNER, '初级', 9, 9, 10, '🌱'),
  new DifficultyPreset(ModeKey.INTERMEDIATE, '中级', 16, 16, 40, '⚡'),
  new DifficultyPreset(ModeKey.EXPERT, '高级', 30, 16, 99, '🔥')
];

/** 模式中文名 */
export function modeLabel(mode: string): string {
  switch (mode) {
    case ModeKey.BEGINNER:
      return '初级';
    case ModeKey.INTERMEDIATE:
      return '中级';
    case ModeKey.EXPERT:
      return '高级';
    case ModeKey.DAILY:
      return '每日挑战';
    default:
      return '自定义';
  }
}
