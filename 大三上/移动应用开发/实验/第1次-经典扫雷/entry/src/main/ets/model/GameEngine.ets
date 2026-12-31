import { Cell, CellState, HintType } from './Cell';
import { MineSolver, Deduction, DeduceRule } from './MineSolver';

/** 游戏状态 */
export enum GameStatus {
  READY = 0,
  PLAYING = 1,
  WON = 2,
  LOST = 3
}

/** 一次操作的结果 */
export enum ActionResult {
  NOTHING = 0,
  CHANGED = 1,
  EXPLODED = 2,
  WON = 3
}

/** 提示结果：目标格 + 推理理由 */
export class HintResult {
  index: number;
  isMine: boolean;
  reason: string;

  constructor(index: number, isMine: boolean, reason: string) {
    this.index = index;
    this.isMine = isMine;
    this.reason = reason;
  }
}

/**
 * 扫雷核心引擎：管理雷盘数据与规则（翻开、插旗、快速翻开、胜负判定）。
 * 不依赖任何 UI，便于单独测试。
 */
@ObservedV2
export class GameEngine {
  readonly rows: number;
  readonly cols: number;
  readonly mineCount: number;
  readonly cells: Cell[] = [];
  readonly neighbors: number[][];
  @Trace status: GameStatus = GameStatus.READY;
  @Trace flagCount: number = 0;
  revealedCount: number = 0;
  minesPlaced: boolean = false;
  private hintIndex: number = -1;

  constructor(rows: number, cols: number, mineCount: number) {
    this.rows = rows;
    this.cols = cols;
    this.mineCount = mineCount;
    for (let r = 0; r < rows; r++) {
      for (let c = 0; c < cols; c++) {
        this.cells.push(new Cell(r * cols + c, r, c));
      }
    }
    this.neighbors = MineSolver.buildNeighbors(rows, cols);
  }

  /** 剩余雷数 = 总雷数 − 已插旗数 */
  get remainingMines(): number {
    return this.mineCount - this.flagCount;
  }

  get safeTotal(): number {
    return this.rows * this.cols - this.mineCount;
  }

  get isOver(): boolean {
    return this.status === GameStatus.WON || this.status === GameStatus.LOST;
  }

  /** 按给定布局布雷并计算数字 */
  layMines(mines: boolean[]): void {
    this.cells.forEach((cell: Cell, i: number) => {
      cell.isMine = mines[i];
    });
    this.cells.forEach((cell: Cell, i: number) => {
      cell.adjacent = this.neighbors[i].filter((n: number) => this.cells[n].isMine).length;
    });
    this.minesPlaced = true;
  }

  /** 翻开一个格子 */
  reveal(index: number): ActionResult {
    const cell = this.cells[index];
    if (this.isOver || cell.state !== CellState.HIDDEN) {
      return ActionResult.NOTHING;
    }
    this.status = GameStatus.PLAYING;
    this.clearHint();
    if (cell.isMine) {
      this.lose(index);
      return ActionResult.EXPLODED;
    }
    this.flood(index);
    return this.checkWin() ? ActionResult.WON : ActionResult.CHANGED;
  }

  /** 插旗 / 取消插旗 */
  toggleFlag(index: number): ActionResult {
    const cell = this.cells[index];
    if (this.isOver || cell.state === CellState.REVEALED) {
      return ActionResult.NOTHING;
    }
    if (cell.state === CellState.FLAGGED) {
      cell.state = CellState.HIDDEN;
      this.flagCount--;
    } else {
      cell.state = CellState.FLAGGED;
      this.flagCount++;
    }
    this.clearHint();
    return ActionResult.CHANGED;
  }

  /** 快速翻开：点已翻开的数字，周围旗数等于数字时翻开其余邻格 */
  chord(index: number): ActionResult {
    const cell = this.cells[index];
    if (this.isOver || cell.state !== CellState.REVEALED || cell.adjacent === 0) {
      return ActionResult.NOTHING;
    }
    const around = this.neighbors[index];
    const flags = around.filter((n: number) => this.cells[n].state === CellState.FLAGGED).length;
    if (flags !== cell.adjacent) {
      return ActionResult.NOTHING;
    }
    let changed = false;
    for (const n of around) {
      const target = this.cells[n];
      if (target.state !== CellState.HIDDEN) {
        continue;
      }
      if (target.isMine) {
        this.lose(n);
        return ActionResult.EXPLODED;
      }
      this.flood(n);
      changed = true;
    }
    if (!changed) {
      return ActionResult.NOTHING;
    }
    this.clearHint();
    return this.checkWin() ? ActionResult.WON : ActionResult.CHANGED;
  }

  /** 用推理引擎找出一个可确定的格子作为提示 */
  findHint(): HintResult | undefined {
    const revealed = this.cells.map((c: Cell) => c.state === CellState.REVEALED);
    const numbers = this.cells.map((c: Cell) => c.state === CellState.REVEALED ? c.adjacent : 0);
    const knownMine: boolean[] = new Array<boolean>(this.cells.length).fill(false);
    let mineCandidate: Deduction | undefined = undefined;
    // 多轮推理：先把能确定的雷记下，再继续推理，优先返回安全格
    for (let round = 0; round < 20; round++) {
      const list = MineSolver.deduce(this.neighbors, revealed, numbers, knownMine, this.mineCount);
      if (list.length === 0) {
        break;
      }
      const safe = list.find((d: Deduction) => !d.isMine);
      if (safe !== undefined) {
        return this.makeHint(safe);
      }
      for (const d of list) {
        knownMine[d.index] = true;
        if (mineCandidate === undefined && this.cells[d.index].state !== CellState.FLAGGED) {
          mineCandidate = d;
        }
      }
    }
    return mineCandidate === undefined ? undefined : this.makeHint(mineCandidate);
  }

  /** 高亮提示格 */
  showHint(hint: HintResult): void {
    this.clearHint();
    this.hintIndex = hint.index;
    this.cells[hint.index].hint = hint.isMine ? HintType.MINE : HintType.SAFE;
  }

  clearHint(): void {
    if (this.hintIndex >= 0) {
      this.cells[this.hintIndex].hint = HintType.NONE;
      this.hintIndex = -1;
    }
  }

  private makeHint(d: Deduction): HintResult {
    const verdict = d.isMine ? '一定是雷，可以插旗' : '一定安全，可以翻开';
    const target = `第${this.cells[d.index].row + 1}行第${this.cells[d.index].col + 1}列`;
    let reason = '';
    if (d.rule === DeduceRule.SINGLE) {
      const s = this.cells[d.source];
      reason = d.isMine ?
        `(${s.row + 1},${s.col + 1}) 的「${s.adjacent}」周围未翻开的格子数正好等于剩余雷数` :
        `(${s.row + 1},${s.col + 1}) 的「${s.adjacent}」周围的雷已全部确定`;
    } else if (d.rule === DeduceRule.SUBSET) {
      const s = this.cells[d.source];
      const p = this.cells[d.partner];
      reason = `对比 (${p.row + 1},${p.col + 1}) 的「${p.adjacent}」与 (${s.row + 1},${s.col + 1}) 的「${s.adjacent}」，前者的未知格是后者的子集`;
    } else {
      reason = '根据剩余雷数与剩余未知格数量';
    }
    return new HintResult(d.index, d.isMine, `${reason}，所以${target}${verdict}`);
  }

  /** 广度优先展开空白区域 */
  private flood(start: number): void {
    const queue: number[] = [start];
    while (queue.length > 0) {
      const index = queue.shift() as number;
      const cell = this.cells[index];
      if (cell.state !== CellState.HIDDEN || cell.isMine) {
        continue;
      }
      cell.state = CellState.REVEALED;
      this.revealedCount++;
      if (cell.adjacent === 0) {
        for (const n of this.neighbors[index]) {
          if (this.cells[n].state === CellState.HIDDEN) {
            queue.push(n);
          }
        }
      }
    }
  }

  /** 所有非雷格都翻开即胜利，剩余的雷自动插旗 */
  private checkWin(): boolean {
    if (this.revealedCount < this.safeTotal) {
      return false;
    }
    this.status = GameStatus.WON;
    this.cells.forEach((cell: Cell) => {
      if (cell.isMine && cell.state !== CellState.FLAGGED) {
        cell.state = CellState.FLAGGED;
      }
    });
    this.flagCount = this.mineCount;
    return true;
  }

  /** 踩雷：显示所有未标记的雷，标出插错的旗 */
  private lose(index: number): void {
    this.status = GameStatus.LOST;
    this.clearHint();
    this.cells[index].exploded = true;
    this.cells.forEach((cell: Cell) => {
      if (cell.isMine && cell.state !== CellState.FLAGGED) {
        cell.state = CellState.REVEALED;
      } else if (!cell.isMine && cell.state === CellState.FLAGGED) {
        cell.wrongFlag = true;
      }
    });
  }
}
