/** 玩家等级信息 */
export class LevelInfo {
  index: number = 0;
  name: string = '';
  icon: string = '';
  exp: number = 0;
  /** 本级起始经验 */
  levelStart: number = 0;
  /** 下一级所需经验，满级为 -1 */
  nextExp: number = -1;
  /** 本级进度 0~1 */
  progress: number = 1;
}

/** 等级规则：按累计经验值划分 6 个等级 */
export class LevelUtil {
  static readonly THRESHOLDS: number[] = [0, 50, 200, 500, 1200, 3000];
  static readonly NAMES: string[] = ['新手', '学徒', '熟练', '专家', '大师', '扫雷之神'];
  static readonly ICONS: string[] = ['🌱', '🔰', '⭐', '🏅', '👑', '🔥'];

  static of(exp: number): LevelInfo {
    const info = new LevelInfo();
    let idx = 0;
    for (let i = 0; i < LevelUtil.THRESHOLDS.length; i++) {
      if (exp >= LevelUtil.THRESHOLDS[i]) {
        idx = i;
      }
    }
    info.index = idx;
    info.name = LevelUtil.NAMES[idx];
    info.icon = LevelUtil.ICONS[idx];
    info.exp = exp;
    info.levelStart = LevelUtil.THRESHOLDS[idx];
    if (idx < LevelUtil.THRESHOLDS.length - 1) {
      info.nextExp = LevelUtil.THRESHOLDS[idx + 1];
      info.progress = (exp - info.levelStart) / (info.nextExp - info.levelStart);
    }
    return info;
  }

  /**
   * 计算一局胜利获得的经验：难度基础分 + 速度奖励 − 提示扣分。
   * 失败固定得 1 点参与经验。
   */
  static calcExp(mode: string, rows: number, cols: number, mines: number, ms: number, hintsUsed: number): number {
    let base = 0;
    let par = 0;
    switch (mode) {
      case 'beginner':
        base = 10;
        par = 60;
        break;
      case 'intermediate':
        base = 30;
        par = 240;
        break;
      case 'expert':
        base = 80;
        par = 600;
        break;
      case 'daily':
        base = 50;
        par = 240;
        break;
      default:
        base = Math.min(100, Math.max(5, Math.round(mines * mines / (rows * cols))));
        par = Math.max(30, mines * 6);
        break;
    }
    const sec = ms / 1000;
    const speedBonus = Math.round(base * Math.max(0, (par - sec) / par));
    const penalty = hintsUsed * Math.round(base * 0.15);
    return Math.max(1, base + speedBonus - penalty);
  }
}
