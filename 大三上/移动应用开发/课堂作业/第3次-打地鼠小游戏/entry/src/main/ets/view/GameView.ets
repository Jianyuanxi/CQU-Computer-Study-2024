/**
 * 游戏页：状态栏 + 洞口棋盘
 * 窄屏：状态栏在上、棋盘在下；宽屏：棋盘在左、状态面板在右
 */
import { GameEngine, Hole } from '../model/GameEngine';
import { GAME_DURATION } from '../model/GameConfig';
import { HoleView } from './HoleView';

interface StatParam {
  label: string;
  value: string;
  color: ResourceColor;
}

@ComponentV2
export struct GameView {
  @Require @Param engine: GameEngine;
  @Param isWide: boolean = false;
  @Event onQuit: () => void = () => {};
  @Local boardSide: number = 300;

  private holeSize(): number {
    const gap = 8;
    return Math.max(40, (this.boardSide - gap * (this.engine.grid + 1)) / this.engine.grid);
  }

  // 只有一个对象字面量参数时 @Builder 按引用传参，数值变化才会刷新
  @Builder
  statItem(p: StatParam) {
    Column({ space: 2 }) {
      Text(p.label).fontSize(12).fontColor('#FFF3E0').opacity(0.85)
      Text(p.value).fontSize(22).fontWeight(FontWeight.Bold).fontColor(p.color)
    }
    .layoutWeight(this.isWide ? 0 : 1)
    .alignItems(this.isWide ? HorizontalAlign.Start : HorizontalAlign.Center)
  }

  @Builder
  hud() {
    Column({ space: 10 }) {
      Flex({
        direction: this.isWide ? FlexDirection.Column : FlexDirection.Row,
        justifyContent: this.isWide ? FlexAlign.SpaceEvenly : FlexAlign.SpaceAround,
        alignItems: this.isWide ? ItemAlign.Start : ItemAlign.Center
      }) {
        this.statItem({ label: '得分', value: `${this.engine.score}`, color: '#FFD54F' })
        this.statItem({ label: '关卡', value: `Lv.${this.engine.level}`, color: Color.White })
        this.statItem({
          label: '连击',
          value: `${this.engine.combo >= 5 ? '🔥' : ''}${this.engine.combo} ×${this.engine.multiplier}`,
          color: this.engine.combo >= 5 ? '#FFAB40' : '#80DEEA'
        })
        this.statItem({ label: '生命', value: `❤️${this.engine.lives}/${this.engine.maxLives}`, color: '#FF8A80' })
      }
      .height(this.isWide ? 320 : 'auto')
      .padding({ left: this.isWide ? 8 : 0 })

      Row({ space: 8 }) {
        Text(`${Math.ceil(this.engine.timeLeft / 1000)}s`)
          .fontSize(16).fontColor(Color.White).width(40)
        Progress({ value: this.engine.timeLeft, total: GAME_DURATION, type: ProgressType.Linear })
          .color(this.engine.timeLeft < 10000 ? '#FF5252' : '#AED581')
          .layoutWeight(1)
        Button('⏸ 暂停')
          .fontSize(14)
          .height(36)
          .backgroundColor('#33FFFFFF')
          .border({ width: 1, color: '#66FFFFFF' })
          .onClick(() => this.engine.pause())
      }
      .width('100%')
    }
    .padding(12)
    .borderRadius(20)
    .linearGradient({ angle: 135, colors: [['#66000000', 0], ['#33000000', 1]] })
    .border({ width: 1, color: '#40FFFFFF' })
    .backdropBlur(12)
    .shadow({ radius: 12, color: '#33000000', offsetY: 4 })
    .width(this.isWide ? 260 : '100%')
  }

  @Builder
  board() {
    Stack() {
      Grid() {
        ForEach(this.engine.holes, (hole: Hole) => {
          GridItem() {
            HoleView({
              hole: hole,
              holeSize: this.holeSize(),
              onWhack: (id: number) => {
                this.engine.whack(id);
              }
            })
          }
        }, (hole: Hole) => `${this.engine.grid}-${hole.id}`)
      }
      .columnsTemplate('1fr '.repeat(this.engine.grid).trim())
      .rowsTemplate('1fr '.repeat(this.engine.grid).trim())
      .columnsGap(8)
      .rowsGap(8)
      .padding(8)
      .width(this.boardSide)
      .height(this.boardSide)
      .borderRadius(28)
      // 草地：径向渐变 + 深绿描边 + 投影
      .radialGradient({ center: ['50%', '40%'], radius: '75%', colors: [['#9CCC65', 0], ['#7CB342', 0.6], ['#558B2F', 1]] })
      .border({ width: 4, color: '#33691E' })
      .shadow({ radius: 20, color: '#55000000', offsetY: 8 })

      if (this.engine.banner !== '') {
        Text(this.engine.banner)
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
          .padding({ left: 20, right: 20, top: 10, bottom: 10 })
          .borderRadius(24)
          .backgroundColor('#CCFF7043')
          .shadow({ radius: 12, color: '#66BF360C' })
          .hitTestBehavior(HitTestMode.None)
          .transition(TransitionEffect.scale({ x: 0.5, y: 0.5 }).combine(TransitionEffect.OPACITY)
            .animation({ duration: 250, curve: Curve.FastOutSlowIn }))
      }
    }
    .layoutWeight(1)
    .width('100%')
    .height('100%')   // 宽屏时撑满行高，否则高度随棋盘收缩，尺寸永远算不大
    .onAreaChange((_old: Area, area: Area) => {
      const w = Number(area.width);
      const h = Number(area.height);
      this.boardSide = Math.floor(Math.min(w, h, 720));
    })
  }

  @Builder
  pauseMask() {
    Column({ space: 16 }) {
      Text('已暂停').fontSize(30).fontWeight(FontWeight.Bold).fontColor(Color.White)
      Button('继续游戏').width(180).backgroundColor('#FF7043').onClick(() => this.engine.resume())
      Button('返回首页').width(180).backgroundColor('#78909C').onClick(() => this.onQuit())
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#AA000000')
  }

  build() {
    Stack() {
      if (this.isWide) {
        Row({ space: 16 }) {
          this.board()
          this.hud()
        }
        .padding(16)
        .width('100%')
        .height('100%')
      } else {
        Column({ space: 12 }) {
          this.hud()
          this.board()
        }
        .padding(12)
        .width('100%')
        .height('100%')
      }

      if (this.engine.paused) {
        this.pauseMask()
      }
    }
    .width('100%')
    .height('100%')
  }
}
