/**
 * 扫雷逻辑推理引擎。
 * 只根据“已翻开的数字”推理，不偷看雷的真实位置，用于：
 *  1. 智能提示：找出一个可以确定安全 / 确定是雷的格子，并给出推理理由；
 *  2. 无猜模式：生成雷盘后模拟求解，保证整盘无需猜测即可解开。
 */

/** 推理规则类型 */
export enum DeduceRule {
  /** 单格推理：数字周围未知格全是雷 / 全安全 */
  SINGLE = 0,
  /** 子集推理：两个数字的未知格集合互为子集，做差得出结论 */
  SUBSET = 1,
  /** 全局推理：剩余未知格数量与剩余雷数的关系 */
  GLOBAL = 2
}

/** 一条推理结论 */
export class Deduction {
  index: number;
  isMine: boolean;
  rule: DeduceRule;
  /** 依据的数字格下标（全局推理时为 -1） */
  source: number;
  /** 子集推理时的另一个数字格下标 */
  partner: number;

  constructor(index: number, isMine: boolean, rule: DeduceRule, source: number, partner: number) {
    this.index = index;
    this.isMine = isMine;
    this.rule = rule;
    this.source = source;
    this.partner = partner;
  }
}

/** 一个数字格产生的约束：cells 中恰好有 need 个雷 */
class Constraint {
  cells: number[];
  need: number;
  source: number;

  constructor(cells: number[], need: number, source: number) {
    this.cells = cells;
    this.need = need;
    this.source = source;
  }
}

export class MineSolver {
  /** 预计算每个格子的相邻格下标 */
  static buildNeighbors(rows: number, cols: number): number[][] {
    const table: number[][] = [];
    for (let r = 0; r < rows; r++) {
      for (let c = 0; c < cols; c++) {
        const list: number[] = [];
        for (let dr = -1; dr <= 1; dr++) {
          for (let dc = -1; dc <= 1; dc++) {
            if (dr === 0 && dc === 0) {
              continue;
            }
            const nr = r + dr;
            const nc = c + dc;
            if (nr >= 0 && nr < rows && nc >= 0 && nc < cols) {
              list.push(nr * cols + nc);
            }
          }
        }
        table.push(list);
      }
    }
    return table;
  }

  /**
   * 对当前局面做一轮推理，返回所有能确定的格子。
   * @param neighbors 相邻表
   * @param revealed 每格是否已翻开
   * @param numbers 每格的数字（仅已翻开格有意义）
   * @param knownMine 已推理确定为雷的格子
   * @param totalMines 雷总数，传 -1 表示不使用全局推理
   */
  static deduce(neighbors: number[][], revealed: boolean[], numbers: number[], knownMine: boolean[],
    totalMines: number): Deduction[] {
    const total = revealed.length;
    const constraints: Constraint[] = [];
    for (let i = 0; i < total; i++) {
      if (!revealed[i]) {
        continue;
      }
      const unknown: number[] = [];
      let need = numbers[i];
      for (const n of neighbors[i]) {
        if (knownMine[n]) {
          need--;
        } else if (!revealed[n]) {
          unknown.push(n);
        }
      }
      if (unknown.length > 0) {
        constraints.push(new Constraint(unknown, need, i));
      }
    }

    const result: Deduction[] = [];
    const decided = new Set<number>();
    const add = (d: Deduction) => {
      if (!decided.has(d.index)) {
        decided.add(d.index);
        result.push(d);
      }
    };

    // 1. 单格推理
    for (const con of constraints) {
      if (con.need === 0) {
        con.cells.forEach((cell: number) => {
          add(new Deduction(cell, false, DeduceRule.SINGLE, con.source, -1));
        });
      } else if (con.need === con.cells.length) {
        con.cells.forEach((cell: number) => {
          add(new Deduction(cell, true, DeduceRule.SINGLE, con.source, -1));
        });
      }
    }
    if (result.length > 0) {
      return result;
    }

    // 2. 子集推理：A 的未知格 ⊂ B 的未知格，则 B−A 中恰有 B.need−A.need 个雷
    const cellToCons = new Map<number, number[]>();
    constraints.forEach((con: Constraint, ci: number) => {
      con.cells.forEach((cell: number) => {
        const list = cellToCons.get(cell);
        if (list === undefined) {
          cellToCons.set(cell, [ci]);
        } else {
          list.push(ci);
        }
      });
    });
    for (let ai = 0; ai < constraints.length; ai++) {
      const a = constraints[ai];
      const checked = new Set<number>();
      for (const cell of a.cells) {
        const related = cellToCons.get(cell) ?? [];
        for (const bi of related) {
          if (bi === ai || checked.has(bi)) {
            continue;
          }
          checked.add(bi);
          const b = constraints[bi];
          if (a.cells.length >= b.cells.length) {
            continue;
          }
          const bSet = new Set<number>(b.cells);
          if (!a.cells.every((x: number) => bSet.has(x))) {
            continue;
          }
          const aSet = new Set<number>(a.cells);
          const diff = b.cells.filter((x: number) => !aSet.has(x));
          const diffNeed = b.need - a.need;
          if (diffNeed === 0) {
            diff.forEach((x: number) => {
          add(new Deduction(x, false, DeduceRule.SUBSET, b.source, a.source));
        });
          } else if (diffNeed === diff.length) {
            diff.forEach((x: number) => {
          add(new Deduction(x, true, DeduceRule.SUBSET, b.source, a.source));
        });
          }
        }
      }
    }
    if (result.length > 0 || totalMines < 0) {
      return result;
    }

    // 3. 全局推理：剩余雷数为 0 则全安全；未知格数等于剩余雷数则全是雷
    let knownCount = 0;
    const unknownAll: number[] = [];
    for (let i = 0; i < total; i++) {
      if (knownMine[i]) {
        knownCount++;
      } else if (!revealed[i]) {
        unknownAll.push(i);
      }
    }
    const left = totalMines - knownCount;
    if (unknownAll.length > 0 && (left === 0 || left === unknownAll.length)) {
      unknownAll.forEach((x: number) => {
          add(new Deduction(x, left > 0, DeduceRule.GLOBAL, -1, -1));
        });
    }
    return result;
  }
}
