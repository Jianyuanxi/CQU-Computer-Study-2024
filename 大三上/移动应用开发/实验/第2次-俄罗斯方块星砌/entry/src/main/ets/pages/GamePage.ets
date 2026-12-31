/**
 * 游戏页：棋盘渲染（Canvas + displaySync 逐帧）、手势/按键/按钮操作、HUD、暂停与结算。
 * 布局随窗口自适应（API 26 @Env 读取窗口尺寸）：窄屏上下排布，宽屏左右排布。
 */
import { bottomInset, topInset } from '../common/SafeArea';
import { displaySync } from '@kit.ArkGraphics2D';
import { window } from '@kit.ArkUI';
import { KeyCode } from '@kit.InputKit';
import { image } from '@kit.ImageKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { fileIo } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { curves, promptAction } from '@kit.ArkUI';
import {
  BOARD_HEIGHT, BOARD_WIDTH, ENERGY_MAX, EventKind, GameEngine, GameEvent, GameStatus, HIDDEN_ROWS,
  starsFor, VISIBLE_HEIGHT
} from '../model/GameEngine';
import { ActivePiece, Cell } from '../model/Piece';
import { CONSTELLATIONS, findStage, StageConfig, STAGES, STAGES_PER_CHAPTER } from '../model/Stages';
import { drawBlock, drawGhost } from '../view/BlockPainter';
import { EffectLayer } from '../view/Effects';
import { ACCENT, ACCENT_WARM, cellColor, TEXT_MAIN, TEXT_SUB } from '../common/Theme';
import { StarfieldBg } from '../components/StarfieldBg';
import { GlassButton, GlassPanel } from '../components/GlassPanel';
import { PiecePreview } from '../components/PiecePreview';
import { ConstellationView } from '../components/ConstellationView';
import { SaveService } from '../service/SaveService';
import { ScoreDb, ScoreRecord } from '../service/ScoreDb';
import { Haptics } from '../service/Haptics';
import { MaterialHelper } from '../common/Material';
/** 进入游戏页的参数 */
export class GameArgs {
  /** 0 表示无尽模式 */
  stageId: number = 0;
  /** 是否从存档继续 */
  resume: boolean = false;

  constructor(stageId: number, resume: boolean) {
    this.stageId = stageId;
    this.resume = resume;
  }
}

const CLEAR_NAMES: string[] = ['', '单行', '双行', '三行', '四行·星河!'];

@ComponentV2
export struct GamePage {
  @Consumer('nav') pathStack: NavPathStack = new NavPathStack();
  @Env(ReadonlyEnvKey.WINDOW_AVOID_AREA) avoid: window.UIEnvWindowAvoidAreaInfoVP;
  /** API 26：通过 @Env 直接拿到窗口尺寸（vp），窗口变化时自动刷新布局 */
  @Env(ReadonlyEnvKey.WINDOW_SIZE) winSize: window.SizeInVP;

  // ---------- HUD 状态 ----------
  @Local score: number = 0;
  @Local lines: number = 0;
  @Local level: number = 1;
  @Local energy: number = 0;
  @Local holdType: number = 0;
  @Local canHold: boolean = true;
  @Local next0: number = 0;
  @Local next1: number = 0;
  @Local next2: number = 0;
  @Local progress: number = 0;
  @Local goalLine: string = '';
  @Local paused: boolean = false;
  @Local showResult: boolean = false;
  /** 暂停/结算后已绘制的帧数 */
  private idleFrames: number = 0;
  @Local won: boolean = false;
  @Local resultStars: number = 0;
  @Local newBest: boolean = false;
  @Local cellSize: number = 24;
  @Local starAnim: number = 0;

  private engine: GameEngine = new GameEngine(Date.now(), null);
  private stage: StageConfig | null = null;
  private effects: EffectLayer = new EffectLayer();
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private sync: displaySync.DisplaySync | undefined = undefined;
  private frame: OffscreenCanvas | undefined = undefined;
  private frameCtx: OffscreenCanvasRenderingContext2D | undefined = undefined;
  private lastNs: number = 0;
  private time: number = 0;
  private ended: boolean = false;
  private panX: number = 0;
  private panY: number = 0;
  private repeatTimer: number = -1;
  private repeatDelay: number = -1;
  private areaW: number = 0;
  private areaH: number = 0;

  // ================= 生命周期 =================

  private setup(args: GameArgs | undefined): void {
    const stageId: number = args === undefined ? 0 : args.stageId;
    this.stage = stageId > 0 ? (findStage(stageId) ?? null) : null;
    this.engine = new GameEngine(Date.now(), this.stage);
    if (args !== undefined && args.resume) {
      const snap = SaveService.loadGame();
      if (snap !== null) {
        this.stage = snap.stageId > 0 ? (findStage(snap.stageId) ?? null) : null;
        this.engine = new GameEngine(1, this.stage);
        this.engine.restore(snap);
        this.paused = true;
      }
    }
    this.ended = false;
    this.effects.clear();
    this.syncHud(true);
  }

  aboutToDisappear(): void {
    this.stopLoop();
    this.stopRepeat();
  }

  private startLoop(): void {
    if (this.sync !== undefined) {
      return;
    }
    this.sync = displaySync.create();
    const range: ExpectedFrameRateRange = { expected: 60, min: 30, max: 120 };
    this.sync.setExpectedFrameRateRange(range);
    this.sync.on('frame', (info: displaySync.IntervalInfo) => {
      const dt: number = this.lastNs === 0 ? 1 / 60 : Math.min(0.05, (info.timestamp - this.lastNs) / 1e9);
      this.lastNs = info.timestamp;
      this.tick(dt);
    });
    this.sync.start();
  }

  private stopLoop(): void {
    if (this.sync !== undefined) {
      this.sync.stop();
      this.sync.off('frame');
      this.sync = undefined;
    }
    this.lastNs = 0;
  }

  /** 每帧：推进引擎 → 处理事件 → 更新特效 → 重绘 → 同步 HUD */
  private tick(dt: number): void {
    // 暂停/结算时再画约半秒让特效收尾，然后停止重绘：
    // 画布不变，盖在上面的毛玻璃层就不必每帧重算模糊（软件渲染下这是主要负担）
    if (this.paused || this.showResult) {
      if (this.idleFrames > 30) {
        return;
      }
      this.idleFrames++;
    } else {
      this.idleFrames = 0;
    }
    this.time += dt;
    this.engine.update(dt * 1000);
    this.handleEvents(this.engine.drainEvents());
    this.effects.update(dt);
    this.draw();
    this.syncHud(false);
  }

  /** 离开页面/切到后台：自动暂停并存档 */
  private autoSave(): void {
    if (this.ended) {
      return;
    }
    if (this.engine.status === GameStatus.PLAYING) {
      this.engine.pause();
      this.paused = true;
    }
    if (this.engine.status === GameStatus.PAUSED) {
      SaveService.saveGame(this.engine.snapshot());
    }
  }

  // ================= HUD 同步 =================

  private syncHud(force: boolean): void {
    const e: GameEngine = this.engine;
    // 只在数值变化时写入 @Local，避免每帧触发界面刷新
    if (force || this.score !== e.score) {
      this.score = e.score;
    }
    if (force || this.lines !== e.lines) {
      this.lines = e.lines;
    }
    if (force || this.level !== e.level) {
      this.level = e.level;
    }
    if (force || this.energy !== e.energy) {
      this.energy = e.energy;
    }
    const h: number = e.hold === null ? 0 : e.hold as number;
    if (force || this.holdType !== h) {
      this.holdType = h;
    }
    if (force || this.canHold !== e.canHold) {
      this.canHold = e.canHold;
    }
    if (force || this.next0 !== e.queue[0]) {
      this.next0 = e.queue[0];
      this.next1 = e.queue[1];
      this.next2 = e.queue[2];
    }
    const p: number = Math.round(e.goalProgress() * 100) / 100;
    if (force || this.progress !== p) {
      this.progress = p;
    }
    const g: string = this.goalStatus();
    if (force || this.goalLine !== g) {
      this.goalLine = g;
    }
  }

  /** 目标状态文字，如“剩余星核 3”“倒计时 72s” */
  private goalStatus(): string {
    const e: GameEngine = this.engine;
    if (this.stage === null) {
      return `无尽 · 最高 ${SaveService.state.endlessBest}`;
    }
    const tl: number = e.timeLeft();
    if (tl >= 0) {
      return `${e.lines}/${this.stage.targetLines} 行 · ${Math.ceil(tl)}s`;
    }
    const pl: number = e.piecesLeft();
    if (pl >= 0) {
      return `${e.lines}/${this.stage.targetLines} 行 · 余 ${pl} 块`;
    }
    if (this.stage.targetLines > 0) {
      return `${e.lines}/${this.stage.targetLines} 行`;
    }
    return `剩余星核 ${e.coresLeft()}`;
  }

  // ================= 事件 → 特效/振动 =================

  private handleEvents(events: GameEvent[]): void {
    const cs: number = this.cellSize;
    const bw: number = cs * BOARD_WIDTH;
    events.forEach((ev: GameEvent) => {
      switch (ev.kind) {
        case EventKind.LOCK:
          Haptics.light();
          break;
        case EventKind.HARD_DROP:
          ev.cells.forEach((c: Cell) => {
            const top: number = (c.y - ev.distance - HIDDEN_ROWS) * cs;
            this.effects.trail(c.x * cs, Math.max(0, top), cs, (c.y - HIDDEN_ROWS) * cs - Math.max(0, top),
              cellColor(this.engine.getCell(c.x, c.y) || 1));
          });
          this.effects.shake(Math.min(6, 2 + ev.distance * 0.25));
          break;
        case EventKind.CLEAR:
        case EventKind.SKILL:
          ev.rows.forEach((y: number, i: number) => {
            const py: number = (y - HIDDEN_ROWS) * cs;
            this.effects.flashRow(py, cs);
            ev.rowCells[i].forEach((v: number, x: number) => {
              if (v !== 0) {
                this.effects.burst(x * cs + cs / 2, py + cs / 2, cellColor(v), 5, 160 + cs * 4);
              }
            });
          });
          if (ev.kind === EventKind.SKILL) {
            this.effects.text('星爆!', bw / 2, cs * 8, ACCENT, 30);
            this.effects.shake(10);
            Haptics.heavy();
          } else {
            const n: number = ev.rows.length;
            this.effects.text(`${CLEAR_NAMES[Math.min(4, n)]} +${ev.points}`, bw / 2, (ev.rows[0] - HIDDEN_ROWS) * cs,
              n >= 4 ? ACCENT_WARM : TEXT_MAIN, n >= 4 ? 28 : 22);
            if (ev.combo > 0) {
              this.effects.text(`连击 ×${ev.combo}`, bw / 2, (ev.rows[0] - HIDDEN_ROWS) * cs + 34, ACCENT, 18);
            }
            this.effects.shake(n * 2.5);
            if (n >= 4) {
              Haptics.heavy();
            } else {
              Haptics.medium();
            }
          }
          break;
        case EventKind.LEVEL_UP:
          this.effects.text(`等级 ${this.engine.level}`, bw / 2, cs * 6, ACCENT_WARM, 26);
          Haptics.heavy();
          break;
        case EventKind.WIN:
        case EventKind.GAME_OVER:
          this.onGameEnd(ev.kind === EventKind.WIN);
          break;
        default:
          break;
      }
    });
  }

  private onGameEnd(won: boolean): void {
    if (this.ended) {
      return;
    }
    this.ended = true;
    this.won = won;
    SaveService.clearGame();
    const rec: ScoreRecord = new ScoreRecord();
    rec.score = this.engine.score;
    rec.lines = this.engine.lines;
    rec.level = this.engine.level;
    rec.playedAt = Date.now();
    if (this.stage !== null) {
      this.resultStars = won ? starsFor(this.stage, this.engine.score) : 0;
      if (won) {
        SaveService.recordStage(this.stage.id, this.resultStars, this.engine.score);
        rec.mode = 'stage';
        rec.stage = this.stage.id;
        ScoreDb.insert(rec);
      }
    } else {
      this.resultStars = 0;
      this.newBest = SaveService.recordEndless(this.engine.score);
      rec.mode = 'endless';
      ScoreDb.insert(rec);
    }
    Haptics.heavy();
    this.effects.shake(won ? 4 : 12);
    // 稍等特效播完再弹结算
    setTimeout(() => {
      this.starAnim = 0;
      this.showResult = true;
      setTimeout(() => {
        this.starAnim = 1;
      }, 120);
    }, 700);
  }

  // ================= 绘制 =================

  private draw(): void {
    // 整帧先画进离屏画布，最后一次性交给屏幕 Canvas。
    // 直接在屏幕 Canvas 上逐格 drawImage(ImageBitmap) 时，每次调用都会把位图句柄发给渲染服务，
    // 满盘约 80 次/帧；模拟器软件渲染消化不及就会积压，超过系统 29000 上限后应用被强杀。
    const sw: number = this.ctx.width;
    const sh: number = this.ctx.height;
    if (this.frame === undefined || this.frameCtx === undefined || this.frame.width !== sw || this.frame.height !== sh) {
      this.frame = new OffscreenCanvas(sw, sh);
      this.frameCtx = this.frame.getContext('2d');
    }
    const ctx: OffscreenCanvasRenderingContext2D = this.frameCtx;
    this.paintFrame(ctx);
    this.ctx.transferFromImageBitmap(this.frame.transferToImageBitmap());
  }

  private paintFrame(ctx: OffscreenCanvasRenderingContext2D): void {
    const cs: number = this.cellSize;
    const bw: number = cs * BOARD_WIDTH;
    const bh: number = cs * VISIBLE_HEIGHT;
    const skin = SaveService.settings.skin;
    const e: GameEngine = this.engine;
    ctx.clearRect(0, 0, this.ctx.width, this.ctx.height);
    ctx.save();
    ctx.translate(this.effects.shakeX, this.effects.shakeY);

    // 棋盘底板与网格
    ctx.fillStyle = 'rgba(6,10,30,0.62)';
    ctx.fillRect(0, 0, bw, bh);
    ctx.strokeStyle = 'rgba(140,160,255,0.07)';
    ctx.lineWidth = 1;
    ctx.beginPath();
    for (let x = 1; x < BOARD_WIDTH; x++) {
      ctx.moveTo(x * cs, 0);
      ctx.lineTo(x * cs, bh);
    }
    for (let y = 1; y < VISIBLE_HEIGHT; y++) {
      ctx.moveTo(0, y * cs);
      ctx.lineTo(bw, y * cs);
    }
    ctx.stroke();

    // 危险提示：堆到上方 4 行时顶部泛红
    let danger: boolean = false;
    for (let y = HIDDEN_ROWS; y < HIDDEN_ROWS + 4 && !danger; y++) {
      for (let x = 0; x < BOARD_WIDTH; x++) {
        if (e.getCell(x, y) !== 0) {
          danger = true;
          break;
        }
      }
    }
    if (danger) {
      const g: CanvasGradient = ctx.createLinearGradient(0, 0, 0, cs * 5);
      g.addColorStop(0, `rgba(255,70,110,${0.35 + 0.15 * Math.sin(this.time * 6)})`);
      g.addColorStop(1, 'rgba(255,70,110,0)');
      ctx.fillStyle = g;
      ctx.fillRect(0, 0, bw, cs * 5);
    }

    this.effects.drawUnder(ctx);

    // 已锁定的格子
    for (let y = HIDDEN_ROWS; y < BOARD_HEIGHT; y++) {
      for (let x = 0; x < BOARD_WIDTH; x++) {
        const v: number = e.getCell(x, y);
        if (v !== 0) {
          drawBlock(ctx, x * cs, (y - HIDDEN_ROWS) * cs, cs, v, skin, 1, this.time);
        }
      }
    }

    // 落点虚影与当前方块
    const cur: ActivePiece | null = e.current;
    if (cur !== null && e.status !== GameStatus.LOST) {
      if (SaveService.settings.ghost) {
        const g: ActivePiece | null = e.ghost();
        if (g !== null && g.y !== cur.y) {
          g.absoluteCells().forEach((c: Cell) => {
            if (c.y >= HIDDEN_ROWS) {
              drawGhost(ctx, c.x * cs, (c.y - HIDDEN_ROWS) * cs, cs, cur.type);
            }
          });
        }
      }
      cur.absoluteCells().forEach((c: Cell) => {
        if (c.y >= HIDDEN_ROWS) {
          drawBlock(ctx, c.x * cs, (c.y - HIDDEN_ROWS) * cs, cs, cur.type, skin, 1, this.time);
        }
      });
    }

    this.effects.drawOver(ctx, bw);

    // 边框辉光
    // 宽而淡的一圈叠窄而亮的一圈，模拟辉光（不用 shadowBlur）
    ctx.strokeStyle = 'rgba(127,231,255,0.12)';
    ctx.lineWidth = 6;
    ctx.strokeRect(3, 3, bw - 6, bh - 6);
    ctx.strokeStyle = 'rgba(127,231,255,0.5)';
    ctx.lineWidth = 1.5;
    ctx.strokeRect(0.75, 0.75, bw - 1.5, bh - 1.5);
    ctx.restore();
  }

  // ================= 操作 =================

  private act(fn: () => void): void {
    if (this.paused || this.showResult) {
      return;
    }
    fn();
  }

  private doLeft(): void {
    this.act(() => {
      this.engine.moveLeft();
    });
  }

  private doRight(): void {
    this.act(() => {
      this.engine.moveRight();
    });
  }

  private doRotate(): void {
    this.act(() => {
      this.engine.rotate(1);
    });
  }

  private doSoft(): void {
    this.act(() => {
      this.engine.softDrop();
    });
  }

  private doHard(): void {
    this.act(() => {
      this.engine.hardDrop();
    });
  }

  private doHold(): void {
    this.act(() => {
      this.engine.holdPiece();
    });
  }

  private doSkill(): void {
    this.act(() => {
      if (!this.engine.useSkill()) {
        promptAction.openToast({ message: `星能未满（${this.engine.energy}/${ENERGY_MAX}），消行可充能` });
      }
    });
  }

  private togglePause(): void {
    if (this.showResult) {
      return;
    }
    if (this.paused) {
      this.engine.resume();
      this.paused = false;
    } else {
      this.engine.pause();
      this.paused = true;
      SaveService.saveGame(this.engine.snapshot());
    }
  }

  private restart(): void {
    SaveService.clearGame();
    this.setup(new GameArgs(this.stage === null ? 0 : this.stage.id, false));
    this.paused = false;
    this.showResult = false;
    this.newBest = false;
  }

  private quit(): void {
    this.autoSave();
    this.pathStack.pop();
  }

  /** 按住按钮连续触发（左右移动、软降） */
  private startRepeat(fn: () => void): void {
    this.stopRepeat();
    fn();
    this.repeatDelay = setTimeout(() => {
      this.repeatTimer = setInterval(fn, 55);
    }, 170);
  }

  private stopRepeat(): void {
    if (this.repeatDelay >= 0) {
      clearTimeout(this.repeatDelay);
      this.repeatDelay = -1;
    }
    if (this.repeatTimer >= 0) {
      clearInterval(this.repeatTimer);
      this.repeatTimer = -1;
    }
  }

  /** 键盘操作（模拟器 / 平板外接键盘 / PC） */
  private onKey(e: KeyEvent): boolean {
    if (e.type !== KeyType.Down) {
      return false;
    }
    switch (e.keyCode) {
      case KeyCode.KEYCODE_DPAD_LEFT:
      case KeyCode.KEYCODE_A:
        this.doLeft();
        return true;
      case KeyCode.KEYCODE_DPAD_RIGHT:
      case KeyCode.KEYCODE_D:
        this.doRight();
        return true;
      case KeyCode.KEYCODE_DPAD_DOWN:
      case KeyCode.KEYCODE_S:
        this.doSoft();
        return true;
      case KeyCode.KEYCODE_DPAD_UP:
      case KeyCode.KEYCODE_X:
      case KeyCode.KEYCODE_W:
        this.doRotate();
        return true;
      case KeyCode.KEYCODE_Z:
        this.act(() => {
          this.engine.rotate(-1);
        });
        return true;
      case KeyCode.KEYCODE_SPACE:
        this.doHard();
        return true;
      case KeyCode.KEYCODE_C:
        this.doHold();
        return true;
      case KeyCode.KEYCODE_E:
        this.doSkill();
        return true;
      case KeyCode.KEYCODE_P:
      case KeyCode.KEYCODE_ESCAPE:
        this.togglePause();
        return true;
      default:
        return false;
    }
  }

  // ================= 布局计算 =================

  private isWide(): boolean {
    return this.winSize.width >= 600 && this.winSize.width > this.winSize.height * 0.9;
  }

  /** 根据棋盘区域可用宽高计算格子边长 */
  private recalcCell(): void {
    if (this.areaW <= 0 || this.areaH <= 0) {
      return;
    }
    const cs: number = Math.floor(Math.min(this.areaW / BOARD_WIDTH, this.areaH / VISIBLE_HEIGHT));
    if (cs !== this.cellSize && cs > 4) {
      this.cellSize = cs;
    }
  }

  // ================= 界面构建 =================

  @Builder
  label(text: string) {
    Text(text).fontSize(11).fontColor(TEXT_SUB).letterSpacing(2)
  }

  @Builder
  holdPanel() {
    GlassPanel({ thin: true, padValue: 8, radius: 16 }) {
      Column({ space: 4 }) {
        this.label('暂存')
        PiecePreview({ pieceType: this.holdType, skin: SaveService.settings.skin, sizeValue: 60, dim: !this.canHold })
      }
      .alignItems(HorizontalAlign.Center)
      .onClick(() => this.doHold())
    }
  }

  @Builder
  nextPanel(vertical: boolean) {
    GlassPanel({ thin: true, padValue: 8, radius: 16 }) {
      Column({ space: 2 }) {
        this.label('下一个')
        PiecePreview({ pieceType: this.next0, skin: SaveService.settings.skin, sizeValue: 60 })
        if (vertical) {
          PiecePreview({ pieceType: this.next1, skin: SaveService.settings.skin, sizeValue: 46, dim: true })
          PiecePreview({ pieceType: this.next2, skin: SaveService.settings.skin, sizeValue: 46, dim: true })
        } else {
          Row({ space: 0 }) {
            PiecePreview({ pieceType: this.next1, skin: SaveService.settings.skin, sizeValue: 32, dim: true })
            PiecePreview({ pieceType: this.next2, skin: SaveService.settings.skin, sizeValue: 32, dim: true })
          }
        }
      }
      .alignItems(HorizontalAlign.Center)
    }
  }

  @Builder
  statsPanel() {
    Column({ space: 4 }) {
      Text(this.stage === null ? '无尽模式' : `第${this.stage.id}关 · ${this.stage.title}`)
        .fontSize(12).fontColor(TEXT_SUB).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(`${this.score}`)
        .fontSize(28).fontWeight(FontWeight.Bold).fontColor(TEXT_MAIN)
        .fontFamily('HarmonyOS Sans').fontFeature('"tnum" on')
        .textShadow({ radius: 12, color: 'rgba(127,231,255,0.6)' })
      Text(`等级 ${this.level} · ${this.lines} 行`).fontSize(12).fontColor(TEXT_SUB)
      Progress({ value: this.progress * 100, total: 100, type: ProgressType.Capsule })
        .color(ACCENT).backgroundColor('rgba(255,255,255,0.12)').height(6).width('100%')
      Text(this.goalLine).fontSize(11).fontColor(ACCENT).maxLines(1)
    }
    .alignItems(HorizontalAlign.Center)
    .layoutWeight(1)
    .padding({ left: 6, right: 6 })
  }

  @Builder
  roundKey(text: string, size: number, onDown: () => void, repeat: boolean) {
    Text(text)
      .fontSize(size * 0.42)
      .fontColor(TEXT_MAIN)
      .textAlign(TextAlign.Center)
      .width(size)
      .height(size)
      .borderRadius(size / 2)
      .systemMaterial(MaterialHelper.button())
      .backgroundColor(MaterialHelper.fallbackBg(0.12))
      .backgroundBlurStyle(MaterialHelper.fallbackBlur())
      .border({ width: 1, color: 'rgba(160,230,255,0.3)' })
      .stateStyles({
        pressed: {
          .scale({ x: 0.9, y: 0.9 })
          .backgroundColor('rgba(127,231,255,0.25)')
        },
        normal: {
          .scale({ x: 1, y: 1 })
        }
      })
      .animation({ duration: 90 })
      .onTouch((e: TouchEvent) => {
        if (e.type === TouchType.Down) {
          if (repeat) {
            this.startRepeat(onDown);
          } else {
            onDown();
          }
        } else if (e.type === TouchType.Up || e.type === TouchType.Cancel) {
          this.stopRepeat();
        }
      })
  }

  @Builder
  pill(text: string, active: boolean, onTap: () => void) {
    Text(text)
      .fontSize(14)
      .fontColor(active ? '#0B1026' : TEXT_MAIN)
      .padding({ left: 16, right: 16 })
      .height(36)
      .borderRadius(18)
      .backgroundColor(active ? ACCENT : MaterialHelper.fallbackBg(0.12))
      .systemMaterial(active ? undefined : MaterialHelper.button())
      .border({ width: 1, color: 'rgba(160,230,255,0.3)' })
      .onClick(onTap)
  }

  @Builder
  skillPill() {
    Stack() {
      // 能量条
      Row()
        .width(`${Math.round(this.energy / ENERGY_MAX * 100)}%`)
        .height('100%')
        .linearGradient({ angle: 90, colors: [['rgba(127,231,255,0.15)', 0], ['rgba(127,231,255,0.55)', 1]] })
        .animation({ duration: 300 })
      Text(this.energy >= ENERGY_MAX ? '✦ 星爆就绪' : `星能 ${this.energy}/${ENERGY_MAX}`)
        .fontSize(14)
        .fontColor(this.energy >= ENERGY_MAX ? ACCENT_WARM : TEXT_MAIN)
        .width('100%')
        .textAlign(TextAlign.Center)
    }
    .alignContent(Alignment.Start)
    .width(132)
    .height(36)
    .borderRadius(18)
    .clip(true)
    .backgroundColor(MaterialHelper.fallbackBg(0.1))
    .systemMaterial(MaterialHelper.button())
    .border({ width: 1, color: this.energy >= ENERGY_MAX ? ACCENT_WARM : 'rgba(160,230,255,0.3)' })
    .onClick(() => this.doSkill())
  }

  /** 棋盘区域：Canvas + 手势 */
  @Builder
  boardArea() {
    Stack() {
      Canvas(this.ctx)
        .width(this.cellSize * BOARD_WIDTH)
        .height(this.cellSize * VISIBLE_HEIGHT)
        .borderRadius(6)
        .onReady(() => {
          this.startLoop();
        })
        .gesture(
          GestureGroup(GestureMode.Exclusive,
            TapGesture({ count: 1 })
              .onAction(() => this.doRotate()),
            PanGesture({ direction: PanDirection.All, distance: 6 })
              .onActionStart(() => {
                this.panX = 0;
                this.panY = 0;
              })
              .onActionUpdate((ev: GestureEvent) => {
                const step: number = this.cellSize * 0.9;
                // 水平拖动：每拖过约一格移动一次
                while (ev.offsetX - this.panX >= step) {
                  this.doRight();
                  this.panX += step;
                }
                while (ev.offsetX - this.panX <= -step) {
                  this.doLeft();
                  this.panX -= step;
                }
                // 竖直慢拖：软降
                if (Math.abs(ev.offsetY) > Math.abs(ev.offsetX) && Math.abs(ev.velocityY) < 1200) {
                  while (ev.offsetY - this.panY >= step) {
                    this.doSoft();
                    this.panY += step;
                  }
                }
              })
              .onActionEnd((ev: GestureEvent) => {
                const vertical: boolean = Math.abs(ev.offsetY) > Math.abs(ev.offsetX) * 1.2;
                if (vertical && ev.velocityY > 1200) {
                  this.doHard();
                } else if (vertical && ev.velocityY < -900) {
                  this.doHold();
                }
              })
          )
        )
    }
    .width('100%')
    .layoutWeight(1)
    .onAreaChange((_old: Area, now: Area) => {
      this.areaW = now.width as number;
      this.areaH = now.height as number;
      this.recalcCell();
    })
  }

  @Builder
  controlPad(keySize: number) {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        this.pill('暂存', false, () => this.doHold())
        this.skillPill()
        this.pill(this.paused ? '继续' : '暂停', false, () => this.togglePause())
      }
      Row({ space: keySize * 0.22 }) {
        this.roundKey('←', keySize, () => this.doLeft(), true)
        this.roundKey('↻', keySize, () => this.doRotate(), false)
        this.roundKey('↓', keySize, () => this.doSoft(), true)
        this.roundKey('⤓', keySize, () => this.doHard(), false)
        this.roundKey('→', keySize, () => this.doRight(), true)
      }
    }
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  portraitLayout() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        this.holdPanel()
        this.statsPanel()
        this.nextPanel(false)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      this.boardArea()
      this.controlPad(Math.min(64, (this.winSize.width - 40) / 6))
    }
    .padding({ left: 12, right: 12, top: topInset(this.avoid) + 4, bottom: bottomInset(this.avoid) + 6 })
    .width('100%')
    .height('100%')
  }

  @Builder
  wideLayout() {
    Row({ space: 16 }) {
      Column({ space: 12 }) {
        this.holdPanel()
        GlassPanel({ padValue: 12 }) {
          this.statsPanel()
        }
        Text('键盘：←→ 移动  ↑ 旋转\n↓ 软降  空格 硬降\nC 暂存  E 星爆  P 暂停')
          .fontSize(11).fontColor(TEXT_SUB).lineHeight(18)
      }
      .width(180)
      Column() {
        this.boardArea()
      }
      .layoutWeight(1)
      .height('100%')
      Column({ space: 12 }) {
        this.nextPanel(true)
        this.controlPad(52)
      }
      .width(320)
    }
    .padding({ left: 16, right: 16, top: topInset(this.avoid) + 8, bottom: bottomInset(this.avoid) + 8 })
    .width('100%')
    .height('100%')
  }

  @Builder
  pauseOverlay() {
    Column() {
      GlassPanel({ padValue: 24, radius: 28 }) {
        Column({ space: 14 }) {
          Text('暂停').fontSize(26).fontWeight(FontWeight.Bold).fontColor(TEXT_MAIN)
          if (this.stage !== null) {
            Text(this.stage.goalText()).fontSize(14).fontColor(ACCENT)
          }
          GlassButton({ label: '继续', widthValue: 220, onTap: () => this.togglePause() })
          GlassButton({ label: '重新开始', widthValue: 220, onTap: () => this.restart() })
          GlassButton({ label: '保存并退出', sub: '下次可从首页继续', widthValue: 220, heightValue: 62,
            onTap: () => this.quit() })
        }
        .alignItems(HorizontalAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('rgba(3,6,20,0.45)')
    .transition(TransitionEffect.OPACITY.animation({ duration: 200 }))
  }

  @Builder
  starRow() {
    Row({ space: 10 }) {
      ForEach([0, 1, 2], (i: number) => {
        Text('★')
          .fontSize(40)
          .fontColor(i < this.resultStars ? ACCENT_WARM : 'rgba(255,255,255,0.18)')
          .textShadow(i < this.resultStars ? { radius: 16, color: 'rgba(255,200,107,0.8)' } : { radius: 0, color: Color.Transparent })
          .scale({ x: this.starAnim === 1 ? 1 : 0.2, y: this.starAnim === 1 ? 1 : 0.2 })
          .opacity(this.starAnim)
          .animation({ duration: 420, delay: i * 180, curve: curves.springMotion(0.45, 0.6) })
      }, (i: number) => `${i}`)
    }
  }

  @Builder
  resultOverlay() {
    Column({ space: 14 }) {
      // 成绩卡：可截图保存到相册
      Column({ space: 10 }) {
        Text(this.won ? '星图修复成功' : (this.stage === null ? '星河终局' : '星光黯淡了'))
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor(TEXT_MAIN)
        if (this.stage !== null) {
          Text(`第${this.stage.id}关 · ${this.stage.title}`).fontSize(14).fontColor(TEXT_SUB)
          if (this.won) {
            this.starRow()
          }
          ConstellationView({
            constellation: CONSTELLATIONS[this.stage.chapter],
            litSegments: ((this.stage.id - 1) % STAGES_PER_CHAPTER) + (this.won ? 1 : 0),
            animateLast: this.won,
            heightValue: 130
          })
          Text(`${CONSTELLATIONS[this.stage.chapter].name}座`).fontSize(12).fontColor(ACCENT)
        } else if (this.newBest) {
          Text('新纪录!').fontSize(18).fontColor(ACCENT_WARM)
        }
        Row() {
          Column() {
            Text(`${this.score}`).fontSize(22).fontColor(TEXT_MAIN).fontWeight(FontWeight.Bold)
            Text('得分').fontSize(11).fontColor(TEXT_SUB)
          }.layoutWeight(1)
          Column() {
            Text(`${this.lines}`).fontSize(22).fontColor(TEXT_MAIN).fontWeight(FontWeight.Bold)
            Text('消行').fontSize(11).fontColor(TEXT_SUB)
          }.layoutWeight(1)
          Column() {
            Text(`${Math.floor(this.engine.elapsedMs / 1000)}s`).fontSize(22).fontColor(TEXT_MAIN).fontWeight(FontWeight.Bold)
            Text('用时').fontSize(11).fontColor(TEXT_SUB)
          }.layoutWeight(1)
        }
        .width('100%')
        Text('星砌 · 修复破碎的星空').fontSize(10).fontColor('rgba(200,210,255,0.5)')
      }
      .id('shareCard')
      .padding(20)
      .width(300)
      .borderRadius(24)
      .linearGradient({ angle: 160, colors: [['#1A2260', 0], ['#2B1658', 1]] })
      .border({ width: 1, color: 'rgba(160,230,255,0.3)' })
      .alignItems(HorizontalAlign.Center)

      if (this.won && this.stage !== null && this.stage.id < STAGES.length) {
        GlassButton({ label: '下一关', widthValue: 240, accent: ACCENT, onTap: () => {
          const nextId: number = (this.stage as StageConfig).id + 1;
          this.setup(new GameArgs(nextId, false));
          this.showResult = false;
          this.paused = false;
        } })
      }
      Row({ space: 12 }) {
        GlassButton({ label: '再来一局', widthValue: 114, onTap: () => this.restart() })
        GlassButton({ label: '返回', widthValue: 114, onTap: () => this.pathStack.pop() })
      }
      // 安全控件：无需申请相册权限即可保存成绩卡
      SaveButton({ icon: SaveIconStyle.FULL_FILLED, text: SaveDescription.SAVE_IMAGE, buttonType: ButtonType.Capsule })
        .backgroundColor('rgba(127,231,255,0.85)')
        .fontColor('#0B1026')
        .onClick(async (_e: ClickEvent, result: SaveButtonOnClickResult) => {
          if (result === SaveButtonOnClickResult.SUCCESS) {
            await this.saveCard();
          }
        })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('rgba(3,6,20,0.55)')
    .transition(TransitionEffect.OPACITY.animation({ duration: 260 })
      .combine(TransitionEffect.scale({ x: 0.92, y: 0.92 })))
  }

  /** 组件截图 → PNG → 写入相册 */
  private async saveCard(): Promise<void> {
    try {
      const pm: image.PixelMap = await this.getUIContext().getComponentSnapshot().get('shareCard');
      const packer: image.ImagePacker = image.createImagePacker();
      const opts: image.PackingOption = { format: 'image/png', quality: 100 };
      const data: ArrayBuffer = await packer.packToData(pm, opts);
      const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const helper: photoAccessHelper.PhotoAccessHelper = photoAccessHelper.getPhotoAccessHelper(ctx);
      const uri: string = await helper.createAsset(photoAccessHelper.PhotoType.IMAGE, 'png');
      const file: fileIo.File = fileIo.openSync(uri, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE);
      fileIo.writeSync(file.fd, data);
      fileIo.closeSync(file);
      packer.release();
      promptAction.openToast({ message: '成绩卡已保存到相册' });
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      promptAction.openToast({ message: `保存失败：${err.message}` });
    }
  }

  build() {
    NavDestination() {
      Stack() {
        StarfieldBg({ animated: false })
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        if (this.isWide()) {
          this.wideLayout()
        } else {
          this.portraitLayout()
        }
        if (this.paused && !this.showResult) {
          this.pauseOverlay()
        }
        if (this.showResult) {
          this.resultOverlay()
        }
      }
      .width('100%')
      .height('100%')
      .focusable(true)
      .defaultFocus(true)
      .onKeyEvent((e: KeyEvent) => this.onKey(e))
    }
    .hideTitleBar(true)
    .onReady((ctx: NavDestinationContext) => {
      this.setup(ctx.pathInfo.param as GameArgs);
    })
    .onHidden(() => {
      this.autoSave();
    })
    .onBackPressed(() => {
      this.autoSave();
      return false;
    })
  }
}
