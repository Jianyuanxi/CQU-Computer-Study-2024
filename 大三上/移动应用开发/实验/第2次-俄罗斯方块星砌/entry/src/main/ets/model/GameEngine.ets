/**
 * 游戏引擎：纯逻辑层，不依赖任何 UI，便于单元测试与存档。
 * 负责棋盘、出块（7-bag）、移动旋转（含踢墙）、重力与锁定延迟、消行计分、关卡目标判定、技能“星爆”。
 * UI 层每帧调用 update(dt)，并通过 drainEvents() 取出事件来播放动画和震动。
 */
import { ActivePiece, ALL_PIECES, boxSize, Cell, CELL_CORE, CELL_GARBAGE, getCells, getKicks, PieceType } from './Piece';
import { GoalType, StageConfig } from './Stages';

/** 可见区域宽高；顶部额外 2 行隐藏缓冲区用于出块 */
export const BOARD_WIDTH: number = 10;
export const VISIBLE_HEIGHT: number = 20;
export const HIDDEN_ROWS: number = 2;
export const BOARD_HEIGHT: number = VISIBLE_HEIGHT + HIDDEN_ROWS;

/** 预览队列长度 */
export const QUEUE_SIZE: number = 3;
/** 锁定延迟（毫秒）与最多可重置次数 */
const LOCK_DELAY_MS: number = 500;
const MAX_LOCK_RESETS: number = 15;
/** 无尽模式每消多少行升一级 */
const LINES_PER_LEVEL: number = 10;
/** 技能能量上限，每消一行 +1 */
export const ENERGY_MAX: number = 8;

export enum GameStatus {
  PLAYING = 0,
  PAUSED = 1,
  WON = 2,
  LOST = 3
}

export enum EventKind {
  MOVE = 0,
  ROTATE = 1,
  LOCK = 2,
  HARD_DROP = 3,
  CLEAR = 4,
  LEVEL_UP = 5,
  HOLD = 6,
  SKILL = 7,
  WIN = 8,
  GAME_OVER = 9
}

/** 引擎事件，交给 UI 层做动画/音效/振动 */
export class GameEvent {
  kind: EventKind;
  /** 被消除的行号（棋盘坐标） */
  rows: number[] = [];
  /** 被消除行的格子值，用于生成对应颜色的粒子 */
  rowCells: number[][] = [];
  /** 本次得分 */
  points: number = 0;
  /** 连击数 */
  combo: number = 0;
  /** 硬降距离与落点格子（用于拖尾） */
  distance: number = 0;
  cells: Cell[] = [];

  constructor(kind: EventKind) {
    this.kind = kind;
  }
}

/** 存档快照（纯数据，可直接 JSON 序列化） */
export class GameSnapshot {
  board: number[] = [];
  curType: number = 0;
  curRot: number = 0;
  curX: number = 0;
  curY: number = 0;
  queue: number[] = [];
  bag: number[] = [];
  hold: number = 0;
  canHold: boolean = true;
  score: number = 0;
  lines: number = 0;
  level: number = 1;
  combo: number = -1;
  energy: number = 0;
  piecesUsed: number = 0;
  elapsedMs: number = 0;
  stageId: number = 0;
  seed: number = 0;
}

/** 可设定种子的伪随机数生成器（mulberry32），让测试可复现 */
export class Random {
  private state: number;

  constructor(seed: number) {
    this.state = seed >>> 0;
  }

  next(): number {
    this.state = (this.state + 0x6D2B79F5) >>> 0;
    let t: number = this.state;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  }

  nextInt(max: number): number {
    return Math.floor(this.next() * max);
  }

  getState(): number {
    return this.state;
  }
}

export class GameEngine {
  /** 棋盘，按行展开：index = y * BOARD_WIDTH + x */
  board: number[] = [];
  current: ActivePiece | null = null;
  queue: PieceType[] = [];
  hold: PieceType | null = null;
  canHold: boolean = true;
  score: number = 0;
  lines: number = 0;
  level: number = 1;
  /** -1 表示没有连击 */
  combo: number = -1;
  energy: number = 0;
  piecesUsed: number = 0;
  elapsedMs: number = 0;
  status: GameStatus = GameStatus.PLAYING;
  /** 当前关卡，null 表示无尽模式 */
  stage: StageConfig | null = null;

  private bag: PieceType[] = [];
  private rng: Random;
  private gravityAcc: number = 0;
  private lockTimer: number = 0;
  private lockResets: number = 0;
  private events: GameEvent[] = [];

  constructor(seed: number, stage: StageConfig | null) {
    this.rng = new Random(seed);
    this.stage = stage;
    this.reset();
  }

  /** 重新开始当前模式 */
  reset(): void {
    this.board = new Array<number>(BOARD_WIDTH * BOARD_HEIGHT).fill(0);
    this.queue = [];
    this.bag = [];
    this.hold = null;
    this.canHold = true;
    this.score = 0;
    this.lines = 0;
    this.combo = -1;
    this.energy = 0;
    this.piecesUsed = 0;
    this.elapsedMs = 0;
    this.events = [];
    this.status = GameStatus.PLAYING;
    this.level = this.stage !== null ? this.stage.speedLevel : 1;
    if (this.stage !== null) {
      this.fillGarbage(this.stage.garbageRows, this.stage.coreCount);
    }
    while (this.queue.length < QUEUE_SIZE) {
      this.queue.push(this.drawFromBag());
    }
    this.spawn();
  }

  // ---------------- 查询 ----------------

  getCell(x: number, y: number): number {
    return this.board[y * BOARD_WIDTH + x];
  }

  /** 当前重力间隔（毫秒/格），等级越高越快 */
  gravityInterval(): number {
    return Math.max(50, 800 * Math.pow(0.82, this.level - 1));
  }

  /** 棋盘上剩余的星核数 */
  coresLeft(): number {
    let n: number = 0;
    for (let i = 0; i < this.board.length; i++) {
      if (this.board[i] === CELL_CORE) {
        n++;
      }
    }
    return n;
  }

  /** 落点虚影：当前方块直接落下后的位置 */
  ghost(): ActivePiece | null {
    if (this.current === null) {
      return null;
    }
    const g: ActivePiece = this.current.clone();
    while (this.fits(g.type, g.rotation, g.x, g.y + 1)) {
      g.y++;
    }
    return g;
  }

  /** 关卡剩余时间（秒），非限时关返回 -1 */
  timeLeft(): number {
    if (this.stage === null || this.stage.goal !== GoalType.TIMED_LINES) {
      return -1;
    }
    return Math.max(0, this.stage.timeLimit - this.elapsedMs / 1000);
  }

  /** 关卡剩余方块数，非限块关返回 -1 */
  piecesLeft(): number {
    if (this.stage === null || this.stage.goal !== GoalType.LIMITED_PIECES) {
      return -1;
    }
    return Math.max(0, this.stage.pieceLimit - this.piecesUsed);
  }

  /** 目标进度 0..1 */
  goalProgress(): number {
    if (this.stage === null) {
      return (this.lines % LINES_PER_LEVEL) / LINES_PER_LEVEL;
    }
    if (this.stage.goal === GoalType.CORES) {
      const total: number = Math.max(1, this.stage.coreCount);
      return (total - this.coresLeft()) / total;
    }
    return Math.min(1, this.lines / this.stage.targetLines);
  }

  /** 取出并清空事件队列 */
  drainEvents(): GameEvent[] {
    const out: GameEvent[] = this.events;
    this.events = [];
    return out;
  }

  // ---------------- 每帧推进 ----------------

  update(dtMs: number): void {
    if (this.status !== GameStatus.PLAYING || this.current === null) {
      return;
    }
    this.elapsedMs += dtMs;
    if (this.timeLeft() === 0) {
      this.finish(false);
      return;
    }
    const grounded: boolean = !this.fits(this.current.type, this.current.rotation, this.current.x, this.current.y + 1);
    if (grounded) {
      this.lockTimer += dtMs;
      if (this.lockTimer >= LOCK_DELAY_MS) {
        this.lockPiece();
      }
      return;
    }
    this.gravityAcc += dtMs;
    const interval: number = this.gravityInterval();
    while (this.gravityAcc >= interval && this.current !== null) {
      this.gravityAcc -= interval;
      if (!this.tryMove(0, 1)) {
        this.gravityAcc = 0;
        break;
      }
    }
  }

  // ---------------- 玩家操作 ----------------

  moveLeft(): boolean {
    return this.playerMove(-1);
  }

  moveRight(): boolean {
    return this.playerMove(1);
  }

  /** 软降一格，得 1 分 */
  softDrop(): boolean {
    if (!this.canAct()) {
      return false;
    }
    if (this.tryMove(0, 1)) {
      this.score += 1;
      this.gravityAcc = 0;
      return true;
    }
    return false;
  }

  /** 硬降：直接落到底并锁定，每格 2 分 */
  hardDrop(): void {
    if (!this.canAct() || this.current === null) {
      return;
    }
    let dist: number = 0;
    while (this.tryMove(0, 1)) {
      dist++;
    }
    this.score += dist * 2;
    const ev: GameEvent = new GameEvent(EventKind.HARD_DROP);
    ev.distance = dist;
    ev.cells = this.current.absoluteCells();
    this.events.push(ev);
    this.lockPiece();
  }

  /** 旋转，dir = 1 顺时针，-1 逆时针 */
  rotate(dir: number): boolean {
    if (!this.canAct() || this.current === null) {
      return false;
    }
    const p: ActivePiece = this.current;
    const to: number = (p.rotation + dir + 4) % 4;
    const kicks: Cell[] = getKicks(p.type, p.rotation, dir);
    for (let i = 0; i < kicks.length; i++) {
      const nx: number = p.x + kicks[i].x;
      const ny: number = p.y + kicks[i].y;
      if (this.fits(p.type, to, nx, ny)) {
        p.x = nx;
        p.y = ny;
        p.rotation = to;
        this.onPieceMovedOnGround();
        this.events.push(new GameEvent(EventKind.ROTATE));
        return true;
      }
    }
    return false;
  }

  /** 暂存：每块只能暂存一次 */
  holdPiece(): boolean {
    if (!this.canAct() || this.current === null || !this.canHold) {
      return false;
    }
    const curType: PieceType = this.current.type;
    if (this.hold === null) {
      this.hold = curType;
      this.spawn();
    } else {
      const swap: PieceType = this.hold;
      this.hold = curType;
      this.spawnType(swap);
    }
    this.canHold = false;
    this.events.push(new GameEvent(EventKind.HOLD));
    return true;
  }

  /** 技能“星爆”：能量满时消除最底部两行，不计连击 */
  useSkill(): boolean {
    if (!this.canAct() || this.energy < ENERGY_MAX) {
      return false;
    }
    this.energy = 0;
    const rows: number[] = [BOARD_HEIGHT - 2, BOARD_HEIGHT - 1];
    const ev: GameEvent = new GameEvent(EventKind.SKILL);
    ev.rows = rows;
    ev.rowCells = rows.map((y: number) => this.board.slice(y * BOARD_WIDTH, (y + 1) * BOARD_WIDTH));
    this.removeRows(rows);
    // 技能消除的行也算入目标行数，奖励固定分
    this.lines += 2;
    ev.points = 200 * this.level;
    this.score += ev.points;
    this.events.push(ev);
    // 消除后当前方块可能悬空，没有影响；若重叠（极少）则上移
    while (this.current !== null && !this.fits(this.current.type, this.current.rotation, this.current.x, this.current.y)) {
      this.current.y--;
    }
    this.checkGoal();
    return true;
  }

  pause(): void {
    if (this.status === GameStatus.PLAYING) {
      this.status = GameStatus.PAUSED;
    }
  }

  resume(): void {
    if (this.status === GameStatus.PAUSED) {
      this.status = GameStatus.PLAYING;
    }
  }

  // ---------------- 存档 ----------------

  snapshot(): GameSnapshot {
    const s: GameSnapshot = new GameSnapshot();
    s.board = this.board.slice();
    if (this.current !== null) {
      s.curType = this.current.type;
      s.curRot = this.current.rotation;
      s.curX = this.current.x;
      s.curY = this.current.y;
    }
    s.queue = this.queue.map((t: PieceType) => t as number);
    s.bag = this.bag.map((t: PieceType) => t as number);
    s.hold = this.hold === null ? 0 : this.hold as number;
    s.canHold = this.canHold;
    s.score = this.score;
    s.lines = this.lines;
    s.level = this.level;
    s.combo = this.combo;
    s.energy = this.energy;
    s.piecesUsed = this.piecesUsed;
    s.elapsedMs = this.elapsedMs;
    s.stageId = this.stage === null ? 0 : this.stage.id;
    s.seed = this.rng.getState();
    return s;
  }

  /** 从快照恢复，恢复后处于暂停状态，等玩家点继续 */
  restore(s: GameSnapshot): void {
    this.rng = new Random(s.seed);
    this.board = s.board.slice();
    this.current = s.curType > 0 ? new ActivePiece(s.curType as PieceType, s.curRot, s.curX, s.curY) : null;
    this.queue = s.queue.map((t: number) => t as PieceType);
    this.bag = s.bag.map((t: number) => t as PieceType);
    this.hold = s.hold > 0 ? s.hold as PieceType : null;
    this.canHold = s.canHold;
    this.score = s.score;
    this.lines = s.lines;
    this.level = s.level;
    this.combo = s.combo;
    this.energy = s.energy;
    this.piecesUsed = s.piecesUsed;
    this.elapsedMs = s.elapsedMs;
    this.events = [];
    this.status = GameStatus.PAUSED;
  }

  // ---------------- 内部实现 ----------------

  private canAct(): boolean {
    return this.status === GameStatus.PLAYING && this.current !== null;
  }

  /** 判断方块放在 (x, y) 是否合法 */
  fits(type: PieceType, rotation: number, x: number, y: number): boolean {
    const cells: Cell[] = getCells(type, rotation);
    for (let i = 0; i < cells.length; i++) {
      const cx: number = cells[i].x + x;
      const cy: number = cells[i].y + y;
      if (cx < 0 || cx >= BOARD_WIDTH || cy >= BOARD_HEIGHT) {
        return false;
      }
      if (cy >= 0 && this.board[cy * BOARD_WIDTH + cx] !== 0) {
        return false;
      }
    }
    return true;
  }

  private tryMove(dx: number, dy: number): boolean {
    if (this.current === null) {
      return false;
    }
    const p: ActivePiece = this.current;
    if (this.fits(p.type, p.rotation, p.x + dx, p.y + dy)) {
      p.x += dx;
      p.y += dy;
      if (dy > 0) {
        // 下落了一格，重置锁定计时
        this.lockTimer = 0;
      }
      return true;
    }
    return false;
  }

  private playerMove(dx: number): boolean {
    if (!this.canAct()) {
      return false;
    }
    if (this.tryMove(dx, 0)) {
      this.onPieceMovedOnGround();
      this.events.push(new GameEvent(EventKind.MOVE));
      return true;
    }
    return false;
  }

  /** 着地后移动/旋转可以重置锁定计时，但有次数上限，防止无限拖延 */
  private onPieceMovedOnGround(): void {
    if (this.current === null) {
      return;
    }
    const grounded: boolean = !this.fits(this.current.type, this.current.rotation, this.current.x, this.current.y + 1);
    if (grounded && this.lockResets < MAX_LOCK_RESETS) {
      this.lockTimer = 0;
      this.lockResets++;
    }
  }

  /** 7-bag：每 7 块里 7 种各出现一次，避免长时间不来长条 */
  private drawFromBag(): PieceType {
    if (this.bag.length === 0) {
      const b: PieceType[] = ALL_PIECES.slice();
      for (let i = b.length - 1; i > 0; i--) {
        const j: number = this.rng.nextInt(i + 1);
        const t: PieceType = b[i];
        b[i] = b[j];
        b[j] = t;
      }
      this.bag = b;
    }
    return this.bag.shift() as PieceType;
  }

  private spawn(): void {
    const next: PieceType = this.queue.shift() as PieceType;
    this.queue.push(this.drawFromBag());
    this.spawnType(next);
  }

  /** 在顶部居中生成方块；放不下即游戏结束 */
  private spawnType(type: PieceType): void {
    const n: number = boxSize(type);
    const x: number = Math.floor((BOARD_WIDTH - n) / 2);
    // I 的形状在包围盒第 1 行，其余在第 0 行，统一让方块出现在隐藏区底部
    const y: number = type === PieceType.I ? HIDDEN_ROWS - 2 : HIDDEN_ROWS - 1;
    this.current = new ActivePiece(type, 0, x, y);
    this.gravityAcc = 0;
    this.lockTimer = 0;
    this.lockResets = 0;
    if (!this.fits(type, 0, x, y)) {
      this.finish(false);
    }
  }

  private lockPiece(): void {
    if (this.current === null) {
      return;
    }
    const cells: Cell[] = this.current.absoluteCells();
    let above: boolean = true;
    for (let i = 0; i < cells.length; i++) {
      const c: Cell = cells[i];
      if (c.y >= 0) {
        this.board[c.y * BOARD_WIDTH + c.x] = this.current.type;
      }
      if (c.y >= HIDDEN_ROWS) {
        above = false;
      }
    }
    this.piecesUsed++;
    const lockEv: GameEvent = new GameEvent(EventKind.LOCK);
    lockEv.cells = cells;
    this.events.push(lockEv);
    this.current = null;
    // 整块都锁在隐藏区：顶出，游戏结束
    if (above) {
      this.finish(false);
      return;
    }
    this.clearLines();
    if (this.status !== GameStatus.PLAYING) {
      return;
    }
    if (this.checkGoal()) {
      return;
    }
    if (this.piecesLeft() === 0) {
      this.finish(false);
      return;
    }
    this.canHold = true;
    this.spawn();
  }

  private clearLines(): void {
    const full: number[] = [];
    for (let y = 0; y < BOARD_HEIGHT; y++) {
      let ok: boolean = true;
      for (let x = 0; x < BOARD_WIDTH; x++) {
        if (this.board[y * BOARD_WIDTH + x] === 0) {
          ok = false;
          break;
        }
      }
      if (ok) {
        full.push(y);
      }
    }
    if (full.length === 0) {
      this.combo = -1;
      return;
    }
    const ev: GameEvent = new GameEvent(EventKind.CLEAR);
    ev.rows = full;
    ev.rowCells = full.map((y: number) => this.board.slice(y * BOARD_WIDTH, (y + 1) * BOARD_WIDTH));
    this.removeRows(full);

    this.combo++;
    const base: number[] = [0, 100, 300, 500, 800];
    let points: number = base[Math.min(4, full.length)] * this.level;
    if (this.combo > 0) {
      points += 50 * this.combo * this.level;
    }
    // 全清奖励
    if (this.board.every((v: number) => v === 0)) {
      points += 2000 * this.level;
    }
    this.score += points;
    this.lines += full.length;
    this.energy = Math.min(ENERGY_MAX, this.energy + full.length);
    ev.points = points;
    ev.combo = this.combo;
    this.events.push(ev);

    // 无尽模式按行数升级
    if (this.stage === null) {
      const newLevel: number = Math.floor(this.lines / LINES_PER_LEVEL) + 1;
      if (newLevel > this.level) {
        this.level = newLevel;
        this.events.push(new GameEvent(EventKind.LEVEL_UP));
      }
    }
  }

  /** 删除指定行，上方整体下移 */
  private removeRows(rows: number[]): void {
    const keep: number[] = [];
    for (let y = 0; y < BOARD_HEIGHT; y++) {
      if (rows.indexOf(y) < 0) {
        for (let x = 0; x < BOARD_WIDTH; x++) {
          keep.push(this.board[y * BOARD_WIDTH + x]);
        }
      }
    }
    const empty: number[] = new Array<number>(rows.length * BOARD_WIDTH).fill(0);
    this.board = empty.concat(keep);
  }

  /** 检查关卡目标，达成返回 true */
  private checkGoal(): boolean {
    if (this.stage === null) {
      return false;
    }
    let done: boolean = false;
    if (this.stage.goal === GoalType.CORES) {
      done = this.coresLeft() === 0;
    } else {
      done = this.lines >= this.stage.targetLines;
    }
    if (done) {
      this.finish(true);
    }
    return done;
  }

  private finish(won: boolean): void {
    this.status = won ? GameStatus.WON : GameStatus.LOST;
    this.events.push(new GameEvent(won ? EventKind.WIN : EventKind.GAME_OVER));
  }

  /** 关卡开局预埋碎石：每行随机留一个空洞，星核随机散布在碎石中 */
  private fillGarbage(rows: number, cores: number): void {
    const positions: number[] = [];
    for (let r = 0; r < rows; r++) {
      const y: number = BOARD_HEIGHT - 1 - r;
      const hole: number = this.rng.nextInt(BOARD_WIDTH);
      for (let x = 0; x < BOARD_WIDTH; x++) {
        if (x !== hole) {
          this.board[y * BOARD_WIDTH + x] = CELL_GARBAGE;
          positions.push(y * BOARD_WIDTH + x);
        }
      }
    }
    for (let i = 0; i < cores && positions.length > 0; i++) {
      const k: number = this.rng.nextInt(positions.length);
      this.board[positions[k]] = CELL_CORE;
      positions.splice(k, 1);
    }
  }
}

/** 根据得分计算关卡星级（未通关为 0） */
export function starsFor(stage: StageConfig, score: number): number {
  if (score >= stage.star3) {
    return 3;
  }
  if (score >= stage.star2) {
    return 2;
  }
  return 1;
}
