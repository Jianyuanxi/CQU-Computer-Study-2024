import { SeededRandom } from './SeededRandom';
import { MineSolver } from './MineSolver';

/** 雷盘生成结果 */
export class GeneratedBoard {
  mines: boolean[];
  /** 是否成功生成了“无猜”盘面 */
  noGuessOk: boolean;
  attempts: number;

  constructor(mines: boolean[], noGuessOk: boolean, attempts: number) {
    this.mines = mines;
    this.noGuessOk = noGuessOk;
    this.attempts = attempts;
  }
}

/**
 * 雷盘生成器。
 * 首次点击的格子及其周围 8 格不放雷，保证第一下一定能打开一片区域。
 * 无猜模式下反复生成，直到推理引擎能不靠猜测解开整盘。
 */
export class BoardGenerator {
  /** 无猜模式最多尝试的时间（毫秒），超时退回普通盘面 */
  static readonly NO_GUESS_TIME_LIMIT = 1500;

  static generate(rows: number, cols: number, mineCount: number, safeIndex: number, rng: SeededRandom,
    noGuess: boolean): GeneratedBoard {
    const neighbors = MineSolver.buildNeighbors(rows, cols);
    if (!noGuess) {
      return new GeneratedBoard(BoardGenerator.randomMines(rows, cols, mineCount, safeIndex, neighbors, rng), false, 1);
    }
    const start = Date.now();
    let attempts = 0;
    let last: boolean[] = [];
    while (attempts === 0 || Date.now() - start < BoardGenerator.NO_GUESS_TIME_LIMIT) {
      attempts++;
      last = BoardGenerator.randomMines(rows, cols, mineCount, safeIndex, neighbors, rng);
      if (BoardGenerator.isSolvable(neighbors, last, mineCount, safeIndex)) {
        return new GeneratedBoard(last, true, attempts);
      }
    }
    return new GeneratedBoard(last, false, attempts);
  }

  /** 随机布雷（部分 Fisher-Yates 洗牌） */
  static randomMines(rows: number, cols: number, mineCount: number, safeIndex: number, neighbors: number[][],
    rng: SeededRandom): boolean[] {
    const total = rows * cols;
    const excluded = new Set<number>([safeIndex]);
    // 格子足够多时，首击格周围 8 格也不放雷
    if (total - mineCount >= neighbors[safeIndex].length + 1) {
      neighbors[safeIndex].forEach((n: number) => excluded.add(n));
    }
    const candidates: number[] = [];
    for (let i = 0; i < total; i++) {
      if (!excluded.has(i)) {
        candidates.push(i);
      }
    }
    const mines: boolean[] = new Array<boolean>(total).fill(false);
    const count = Math.min(mineCount, candidates.length);
    for (let k = 0; k < count; k++) {
      const j = k + rng.nextInt(candidates.length - k);
      const tmp = candidates[k];
      candidates[k] = candidates[j];
      candidates[j] = tmp;
      mines[candidates[k]] = true;
    }
    return mines;
  }

  /** 计算每格周围雷数 */
  static countNumbers(neighbors: number[][], mines: boolean[]): number[] {
    return neighbors.map((list: number[]) => list.filter((n: number) => mines[n]).length);
  }

  /** 模拟玩家只用逻辑推理能否解开整盘 */
  static isSolvable(neighbors: number[][], mines: boolean[], mineCount: number, start: number): boolean {
    const total = mines.length;
    const numbers = BoardGenerator.countNumbers(neighbors, mines);
    const revealed: boolean[] = new Array<boolean>(total).fill(false);
    const knownMine: boolean[] = new Array<boolean>(total).fill(false);
    let revealedCount = 0;

    const flood = (from: number) => {
      const queue: number[] = [from];
      while (queue.length > 0) {
        const cur = queue.pop() as number;
        if (revealed[cur] || mines[cur]) {
          continue;
        }
        revealed[cur] = true;
        revealedCount++;
        if (numbers[cur] === 0) {
          neighbors[cur].forEach((n: number) => {
            if (!revealed[n]) {
              queue.push(n);
            }
          });
        }
      }
    };

    flood(start);
    const safeTotal = total - mineCount;
    while (revealedCount < safeTotal) {
      const list = MineSolver.deduce(neighbors, revealed, numbers, knownMine, mineCount);
      if (list.length === 0) {
        return false;
      }
      for (const d of list) {
        if (d.isMine) {
          knownMine[d.index] = true;
        } else if (!revealed[d.index]) {
          flood(d.index);
        }
      }
    }
    return true;
  }
}
