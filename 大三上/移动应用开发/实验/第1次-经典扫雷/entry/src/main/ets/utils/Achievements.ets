/** 成就定义 */
export class Achievement {
  id: string;
  name: string;
  desc: string;
  icon: string;

  constructor(id: string, name: string, desc: string, icon: string) {
    this.id = id;
    this.name = name;
    this.desc = desc;
    this.icon = icon;
  }
}

export const ACHIEVEMENTS: Achievement[] = [
  new Achievement('first_win', '初出茅庐', '第一次扫雷成功', '🎉'),
  new Achievement('speed_beginner', '闪电手', '30 秒内通关初级', '⚡'),
  new Achievement('speed_mid', '疾风', '150 秒内通关中级', '🌪️'),
  new Achievement('expert_win', '高手', '通关高级', '🔥'),
  new Achievement('pure_logic', '纯逻辑', '不用提示通关高级', '🧠'),
  new Achievement('streak5', '连胜达人', '连续赢 5 局', '🏆'),
  new Achievement('daily', '每日打卡', '完成一次每日挑战', '📅'),
  new Achievement('no_guess', '无猜大师', '无猜模式下通关中级或高级', '🎯'),
  new Achievement('played20', '身经百战', '累计游戏 20 局', '🎖️')
];

export function findAchievement(id: string): Achievement | undefined {
  return ACHIEVEMENTS.find((a: Achievement) => a.id === id);
}
