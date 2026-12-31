/** 格子状态 */
export enum CellState {
  HIDDEN = 0,
  REVEALED = 1,
  FLAGGED = 2
}

/** 提示高亮类型 */
export enum HintType {
  NONE = 0,
  SAFE = 1,
  MINE = 2
}

/**
 * 雷盘中的一个格子。
 * 使用 @ObservedV2 + @Trace，状态变化时只刷新这一格，大雷盘也不卡顿。
 */
@ObservedV2
export class Cell {
  readonly index: number;
  readonly row: number;
  readonly col: number;
  /** 是否是雷（布雷时写入，翻开前不展示） */
  isMine: boolean = false;
  /** 周围 8 格的雷数 */
  adjacent: number = 0;
  @Trace state: CellState = CellState.HIDDEN;
  /** 踩中的那颗雷 */
  @Trace exploded: boolean = false;
  /** 游戏失败时，插错旗的格子 */
  @Trace wrongFlag: boolean = false;
  @Trace hint: HintType = HintType.NONE;

  constructor(index: number, row: number, col: number) {
    this.index = index;
    this.row = row;
    this.col = col;
  }
}
