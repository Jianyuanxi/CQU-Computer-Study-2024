/**
 * 入口页：管理“首页 → 游戏 → 结算”三个阶段、游戏计时器与屏幕宽窄判断
 */
import { GameEngine } from '../model/GameEngine';
import { Difficulty } from '../model/GameConfig';
import { BestRecord, loadBestRecord } from '../model/BestRecord';
import { HomeView } from '../view/HomeView';
import { GameView } from '../view/GameView';
import { ResultView } from '../view/ResultView';

enum Phase {
  HOME = 0,
  PLAYING = 1,
  RESULT = 2
}

/** 宽度 ≥ 600vp 且横向更宽时用左右布局 */
const WIDE_MIN_WIDTH: number = 600;
const TICK_MS: number = 50;

@Entry
@ComponentV2
struct Index {
  @Local phase: Phase = Phase.HOME;
  @Local isWide: boolean = false;
  @Local newRecord: boolean = false;
  @Local engine: GameEngine = new GameEngine();
  @Local best: BestRecord = loadBestRecord();
  private difficulty: Difficulty = Difficulty.NORMAL;
  private timerId: number = -1;
  private lastTick: number = 0;

  aboutToDisappear(): void {
    this.stopTimer();
  }

  onPageHide(): void {
    // 切到后台自动暂停，回来时由玩家点“继续”
    if (this.phase === Phase.PLAYING) {
      this.engine.pause();
    }
  }

  private startGame(d: Difficulty): void {
    this.difficulty = d;
    this.engine.start(d);
    this.phase = Phase.PLAYING;
    this.lastTick = Date.now();
    this.stopTimer();
    this.timerId = setInterval(() => this.onTick(), TICK_MS);
  }

  private onTick(): void {
    const now = Date.now();
    this.engine.tick(now - this.lastTick);
    this.lastTick = now;
    if (this.engine.over) {
      this.stopTimer();
      this.newRecord = this.best.submit(this.difficulty, this.engine.score);
      this.phase = Phase.RESULT;
    }
  }

  private stopTimer(): void {
    if (this.timerId !== -1) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
  }

  private goHome(): void {
    this.stopTimer();
    this.phase = Phase.HOME;
  }

  build() {
    Stack() {
      // 背景层延伸进状态栏和导航条区域（扩展安全区），内容层仍留在安全区内
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({ angle: 165, colors: [['#FFB74D', 0], ['#FF8A65', 0.35], ['#9CCC65', 0.75], ['#558B2F', 1]] })
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

      if (this.phase === Phase.HOME) {
        HomeView({
          best: this.best,
          isWide: this.isWide,
          onStart: (d: Difficulty) => this.startGame(d)
        })
      } else {
        GameView({
          engine: this.engine,
          isWide: this.isWide,
          onQuit: () => this.goHome()
        })
        if (this.phase === Phase.RESULT) {
          Column() {
            ResultView({
              engine: this.engine,
              newRecord: this.newRecord,
              best: this.best.get(this.difficulty),
              onReplay: () => this.startGame(this.difficulty),
              onHome: () => this.goHome()
            })
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .backgroundColor('#99000000')
          .backdropBlur(8)
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
          .transition(TransitionEffect.OPACITY.animation({ duration: 250 }))
        }
      }
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_old: Area, area: Area) => {
      const w = Number(area.width);
      const h = Number(area.height);
      this.isWide = w >= WIDE_MIN_WIDTH && w > h * 0.9;
    })
  }
}
