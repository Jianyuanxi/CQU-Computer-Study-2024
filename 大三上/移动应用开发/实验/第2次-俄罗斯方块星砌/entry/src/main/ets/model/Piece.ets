/**
 * 方块定义：7 种星块的形状、旋转状态与踢墙表。
 * 坐标系：x 向右，y 向下；每种方块在 n×n 的包围盒内定义初始形状，旋转由矩阵变换得到。
 */

/** 方块类型，数值同时作为棋盘格子的取值（0 表示空格） */
export enum PieceType {
  I = 1,
  O = 2,
  T = 3,
  S = 4,
  Z = 5,
  J = 6,
  L = 7
}

/** 预埋的普通碎石格 */
export const CELL_GARBAGE: number = 8;
/** 预埋的“星核”格，关卡目标之一是把它们全部消除 */
export const CELL_CORE: number = 9;

/** 所有可抽取的方块类型 */
export const ALL_PIECES: PieceType[] = [
  PieceType.I, PieceType.O, PieceType.T, PieceType.S, PieceType.Z, PieceType.J, PieceType.L
];

/** 一个格子坐标 */
export class Cell {
  x: number;
  y: number;

  constructor(x: number, y: number) {
    this.x = x;
    this.y = y;
  }
}

/** 踢墙偏移 */
class Kick {
  dx: number;
  dy: number;

  constructor(dx: number, dy: number) {
    this.dx = dx;
    this.dy = dy;
  }
}

/** 初始形状（字符串矩阵，'#' 表示有块），便于直观阅读 */
const BASE_SHAPES: Map<PieceType, string[]> = new Map<PieceType, string[]>([
  [PieceType.I, ['....', '####', '....', '....']],
  [PieceType.O, ['##', '##']],
  [PieceType.T, ['.#.', '###', '...']],
  [PieceType.S, ['.##', '##.', '...']],
  [PieceType.Z, ['##.', '.##', '...']],
  [PieceType.J, ['#..', '###', '...']],
  [PieceType.L, ['..#', '###', '...']]
]);

/** 预计算的旋转表：type -> 4 个旋转状态 -> 格子列表 */
const ROTATIONS: Map<PieceType, Cell[][]> = buildRotations();

function parseShape(rows: string[]): Cell[] {
  const cells: Cell[] = [];
  for (let y = 0; y < rows.length; y++) {
    for (let x = 0; x < rows[y].length; x++) {
      if (rows[y].charAt(x) === '#') {
        cells.push(new Cell(x, y));
      }
    }
  }
  return cells;
}

/** 在 n×n 包围盒内顺时针旋转 90°：(x, y) -> (n-1-y, x) */
function rotateCW(cells: Cell[], n: number): Cell[] {
  return cells.map((c: Cell) => new Cell(n - 1 - c.y, c.x));
}

function buildRotations(): Map<PieceType, Cell[][]> {
  const result: Map<PieceType, Cell[][]> = new Map<PieceType, Cell[][]>();
  ALL_PIECES.forEach((type: PieceType) => {
    const rows: string[] = BASE_SHAPES.get(type) as string[];
    const n: number = rows.length;
    const states: Cell[][] = [];
    let cur: Cell[] = parseShape(rows);
    for (let r = 0; r < 4; r++) {
      states.push(cur);
      cur = rotateCW(cur, n);
    }
    result.set(type, states);
  });
  return result;
}

/** 取得某方块在某旋转状态下的格子（相对包围盒左上角） */
export function getCells(type: PieceType, rotation: number): Cell[] {
  const states: Cell[][] = ROTATIONS.get(type) as Cell[][];
  return states[((rotation % 4) + 4) % 4];
}

/** 包围盒边长 */
export function boxSize(type: PieceType): number {
  return (BASE_SHAPES.get(type) as string[]).length;
}

/*
 * 踢墙表（旋转受阻时依次尝试的偏移）。
 * 这里 y 向下为正，所以“向上踢”写作负数。
 * 索引为起始旋转状态 from（0..3），顺时针旋转使用 CW 表，逆时针取反方向的表并取负。
 */
const KICKS_JLSTZ_CW: Kick[][] = [
  [new Kick(0, 0), new Kick(-1, 0), new Kick(-1, -1), new Kick(0, 2), new Kick(-1, 2)],
  [new Kick(0, 0), new Kick(1, 0), new Kick(1, 1), new Kick(0, -2), new Kick(1, -2)],
  [new Kick(0, 0), new Kick(1, 0), new Kick(1, -1), new Kick(0, 2), new Kick(1, 2)],
  [new Kick(0, 0), new Kick(-1, 0), new Kick(-1, 1), new Kick(0, -2), new Kick(-1, -2)]
];

const KICKS_I_CW: Kick[][] = [
  [new Kick(0, 0), new Kick(-2, 0), new Kick(1, 0), new Kick(-2, 1), new Kick(1, -2)],
  [new Kick(0, 0), new Kick(-1, 0), new Kick(2, 0), new Kick(-1, -2), new Kick(2, 1)],
  [new Kick(0, 0), new Kick(2, 0), new Kick(-1, 0), new Kick(2, -1), new Kick(-1, 2)],
  [new Kick(0, 0), new Kick(1, 0), new Kick(-2, 0), new Kick(1, 2), new Kick(-2, -1)]
];

/**
 * 返回从 from 状态按 dir（+1 顺时针，-1 逆时针）旋转时要尝试的偏移列表。
 * 逆时针 from->to 等于顺时针 to->from 的反向偏移。
 */
export function getKicks(type: PieceType, from: number, dir: number): Cell[] {
  if (type === PieceType.O) {
    return [new Cell(0, 0)];
  }
  const table: Kick[][] = type === PieceType.I ? KICKS_I_CW : KICKS_JLSTZ_CW;
  const f: number = ((from % 4) + 4) % 4;
  if (dir > 0) {
    return table[f].map((k: Kick) => new Cell(k.dx, k.dy));
  }
  const to: number = (f + 3) % 4;
  return table[to].map((k: Kick) => new Cell(-k.dx, -k.dy));
}

/** 正在下落的方块 */
export class ActivePiece {
  type: PieceType;
  rotation: number;
  x: number;
  y: number;

  constructor(type: PieceType, rotation: number, x: number, y: number) {
    this.type = type;
    this.rotation = rotation;
    this.x = x;
    this.y = y;
  }

  /** 当前方块占据的棋盘绝对坐标 */
  absoluteCells(): Cell[] {
    return getCells(this.type, this.rotation).map((c: Cell) => new Cell(c.x + this.x, c.y + this.y));
  }

  clone(): ActivePiece {
    return new ActivePiece(this.type, this.rotation, this.x, this.y);
  }
}
