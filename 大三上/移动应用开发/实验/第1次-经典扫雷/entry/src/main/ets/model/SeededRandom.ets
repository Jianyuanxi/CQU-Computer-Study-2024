/**
 * 可设种子的伪随机数生成器（mulberry32 算法）。
 * 相同种子得到相同序列，用于“每日挑战”让所有玩家拿到同一张雷盘。
 */
export class SeededRandom {
  private state: number;

  constructor(seed: number) {
    this.state = seed >>> 0;
    if (this.state === 0) {
      this.state = 0x9E3779B9;
    }
  }

  /** 用当前时间和系统随机数生成一个随机种子 */
  static fromTime(): SeededRandom {
    const seed = (Date.now() ^ Math.floor(Math.random() * 0xFFFFFFFF)) >>> 0;
    return new SeededRandom(seed);
  }

  /** 返回 [0, 1) 区间的浮点数 */
  next(): number {
    this.state = (this.state + 0x6D2B79F5) >>> 0;
    let t = this.state;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  }

  /** 返回 [0, n) 区间的整数 */
  nextInt(n: number): number {
    return Math.floor(this.next() * n);
  }
}
