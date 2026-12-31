import { GameConfig, ModeKey } from '../common/GameConfig';
import { GameEngine, ActionResult, GameStatus, HintResult } from '../model/GameEngine';
import { CellState } from '../model/Cell';
import { BoardGenerator, GeneratedBoard } from '../model/BoardGenerator';
import { SeededRandom } from '../model/SeededRandom';
import { StatsStore, GameOutcome, GameResult } from '../utils/StatsStore';
import { Feedback } from '../utils/Feedback';

/** 每局可用提示次数 */
export const MAX_HINTS = 3;

/**
 * 游戏页的视图模型：连接 UI 与引擎，负责计时、提示、结算。
 */
@ObservedV2
export class GameViewModel {
  config: GameConfig;
  @Trace engine: GameEngine;
  @Trace elapsedMs: number = 0;
  /** 插旗模式：开启后单击即插旗 */
  @Trace flagMode: boolean = false;
  @Trace hintsLeft: number = MAX_HINTS;
  /** 顶部提示条文字 */
  @Trace tip: string = '';
  @Trace result: GameResult | undefined = undefined;
  @Trace showResult: boolean = false;
  /** 每开一局 +1，用作格子列表的 key，保证重开时重建 */
  @Trace gameId: number = 0;

  private timerId: number = -1;
  private segmentStart: number = 0;
  private accumulated: number = 0;
  private timerStarted: boolean = false;
  private paused: boolean = false;
  private hintsUsed: number = 0;
  private resultTimer: number = -1;

  constructor(config: GameConfig) {
    this.config = config;
    this.engine = new GameEngine(config.rows, config.cols, config.mines);
    this.prepare();
  }

  get isOver(): boolean {
    return this.engine.isOver;
  }

  /** 笑脸按钮表情 */
  get face(): string {
    if (this.engine.status === GameStatus.WON) {
      return '😎';
    }
    if (this.engine.status === GameStatus.LOST) {
      return '😵';
    }
    return '🙂';
  }

  /** 重新开一局（同一配置） */
  newGame(): void {
    this.stopTimer();
    clearTimeout(this.resultTimer);
    this.engine = new GameEngine(this.config.rows, this.config.cols, this.config.mines);
    this.elapsedMs = 0;
    this.accumulated = 0;
    this.timerStarted = false;
    this.hintsLeft = MAX_HINTS;
    this.hintsUsed = 0;
    this.result = undefined;
    this.showResult = false;
    this.flagMode = false;
    this.gameId++;
    this.prepare();
  }

  /** 每日挑战：用日期种子预先生成雷盘并翻开起始格，所有人盘面相同 */
  private prepare(): void {
    if (this.config.mode === ModeKey.DAILY) {
      const rng = new SeededRandom(this.config.seed);
      const total = this.config.rows * this.config.cols;
      const start = rng.nextInt(total);
      const board = BoardGenerator.generate(this.config.rows, this.config.cols, this.config.mines, start, rng, true);
      this.engine.layMines(board.mines);
      this.engine.reveal(start);
      this.tip = '今日盘面所有人相同，已为你翻开起点，计时从第一次操作开始';
    } else {
      this.tip = this.config.noGuess ? '无猜模式：整盘可纯逻辑解开，首次点击必定安全' : '首次点击必定安全，长按格子插旗';
    }
  }

  /** 单击格子 */
  onCellTap(index: number): void {
    if (this.isOver) {
      return;
    }
    const cell = this.engine.cells[index];
    if (cell.state === CellState.REVEALED) {
      this.apply(this.engine.chord(index));
      return;
    }
    if (this.flagMode) {
      this.toggleFlag(index);
      return;
    }
    if (cell.state === CellState.FLAGGED) {
      return;
    }
    if (!this.engine.minesPlaced) {
      this.placeMines(index);
    }
    this.apply(this.engine.reveal(index));
  }

  /** 长按格子：插旗；对已翻开数字则快速翻开 */
  onCellLongPress(index: number): void {
    if (this.isOver) {
      return;
    }
    const cell = this.engine.cells[index];
    if (cell.state === CellState.REVEALED) {
      this.apply(this.engine.chord(index));
    } else {
      this.toggleFlag(index);
    }
  }

  toggleFlagMode(): void {
    this.flagMode = !this.flagMode;
  }

  /** 智能提示：调用推理引擎，高亮一个可确定的格子 */
  useHint(): string {
    if (this.isOver) {
      return '本局已结束';
    }
    if (!this.engine.minesPlaced) {
      return '还没开始哦，首次点击必定安全，随便点一格吧';
    }
    if (this.hintsLeft <= 0) {
      return '本局提示次数已用完';
    }
    const hint: HintResult | undefined = this.engine.findHint();
    if (hint === undefined) {
      return '当前局面无法靠逻辑确定任何格子，只能猜一下了（不消耗提示）';
    }
    this.engine.showHint(hint);
    this.hintsLeft--;
    this.hintsUsed++;
    this.tip = `💡 ${hint.reason}`;
    this.startTimer();
    return '';
  }

  /** 页面隐藏 / 应用切后台时暂停计时 */
  pause(): void {
    if (this.timerId >= 0) {
      this.accumulated += Date.now() - this.segmentStart;
      clearInterval(this.timerId);
      this.timerId = -1;
      this.paused = true;
    }
  }

  resume(): void {
    if (this.paused && !this.isOver) {
      this.paused = false;
      this.segmentStart = Date.now();
      this.timerId = setInterval(() => this.tick(), 200);
    }
  }

  dispose(): void {
    this.stopTimer();
    clearTimeout(this.resultTimer);
  }

  closeResult(): void {
    this.showResult = false;
  }

  openResult(): void {
    if (this.result !== undefined) {
      this.showResult = true;
    }
  }

  private toggleFlag(index: number): void {
    if (this.engine.toggleFlag(index) === ActionResult.CHANGED) {
      Feedback.flag();
      this.startTimer();
    }
  }

  private placeMines(safeIndex: number): void {
    const board: GeneratedBoard = BoardGenerator.generate(this.config.rows, this.config.cols, this.config.mines,
      safeIndex, SeededRandom.fromTime(), this.config.noGuess);
    this.engine.layMines(board.mines);
    if (this.config.noGuess && !board.noGuessOk) {
      this.tip = '该参数下未找到无猜盘面，本局为普通盘面';
    }
  }

  private apply(res: ActionResult): void {
    if (res === ActionResult.NOTHING) {
      return;
    }
    this.startTimer();
    if (res === ActionResult.CHANGED) {
      Feedback.tap();
    } else if (res === ActionResult.EXPLODED) {
      Feedback.explode();
      this.finish(false);
    } else if (res === ActionResult.WON) {
      Feedback.win();
      this.finish(true);
    }
  }

  private finish(won: boolean): void {
    this.stopTimer();
    const outcome = new GameOutcome();
    outcome.mode = this.config.mode;
    outcome.label = this.config.label;
    outcome.won = won;
    outcome.ms = Math.max(this.elapsedMs, 100);
    outcome.hintsUsed = this.hintsUsed;
    outcome.noGuess = this.config.noGuess;
    outcome.rows = this.config.rows;
    outcome.cols = this.config.cols;
    outcome.mines = this.config.mines;
    this.result = StatsStore.instance.recordGame(outcome);
    this.tip = won ? '🎉 扫雷成功！所有地雷已被标记' : '💥 踩到地雷了！红色为引爆点，❌ 为插错的旗';
    // 失败时先让玩家看一眼雷的分布，再弹出结算
    this.resultTimer = setTimeout(() => {
      this.showResult = true;
    }, won ? 500 : 1200);
  }

  private startTimer(): void {
    if (this.timerStarted || this.isOver) {
      return;
    }
    this.timerStarted = true;
    this.segmentStart = Date.now();
    this.timerId = setInterval(() => this.tick(), 200);
  }

  private tick(): void {
    this.elapsedMs = this.accumulated + Date.now() - this.segmentStart;
  }

  private stopTimer(): void {
    if (this.timerId >= 0) {
      this.tick();
      this.accumulated = this.elapsedMs;
      clearInterval(this.timerId);
      this.timerId = -1;
    }
    this.paused = false;
  }
}
