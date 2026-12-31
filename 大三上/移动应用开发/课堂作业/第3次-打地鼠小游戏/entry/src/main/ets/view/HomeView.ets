/**
 * 首页：标题、难度选择、最高分、玩法说明
 */
import { Difficulty, DIFFICULTIES, DifficultyConfig } from '../model/GameConfig';
import { BestRecord } from '../model/BestRecord';

interface LegendItem {
  icon: string;
  text: string;
}

const LEGEND: LegendItem[] = [
  { icon: '🐹', text: '普通地鼠 +10' },
  { icon: '🌟', text: '金色地鼠 +30，时间 +3s' },
  { icon: '⛑️', text: '头盔地鼠，敲两下 +20' },
  { icon: '💣', text: '炸弹，敲到 -1 命 -20 分' }
];

@ComponentV2
export struct HomeView {
  @Require @Param best: BestRecord;
  @Param isWide: boolean = false;
  @Event onStart: (d: Difficulty) => void = (d: Difficulty) => {};
  @Local selected: Difficulty = Difficulty.NORMAL;
  @Local bounce: boolean = false;

  private icon(d: Difficulty): string {
    return d === Difficulty.EASY ? '🌱 ' : (d === Difficulty.HARD ? '🔥 ' : '⚡ ');
  }

  @Builder
  titleBlock() {
    Column({ space: 8 }) {
      Stack({ alignContent: Alignment.Bottom }) {
        Ellipse().width(this.isWide ? 130 : 100).height(this.isWide ? 30 : 24).fill('#5D4037')
        // 吉祥物上下弹跳（无限往返动画）
        Text('🐹')
          .fontSize(this.isWide ? 96 : 72)
          .margin({ bottom: 8 })
          .translate({ y: this.bounce ? -14 : 0 })
          .animation({ duration: 600, curve: Curve.EaseInOut, iterations: -1, playMode: PlayMode.Alternate })
          .onAppear(() => this.bounce = true)
      }
      Text('打地鼠')
        .fontSize(this.isWide ? 52 : 44)
        .fontWeight(FontWeight.Bolder)
        .fontColor(Color.White)
        .textShadow({ radius: 0, color: '#BF360C', offsetX: 3, offsetY: 4 })
      Text('Whack-a-Mole · HarmonyOS').fontSize(14).fontColor('#FFF3E0').letterSpacing(1)
    }
  }

  @Builder
  startBlock() {
    Column({ space: 14 }) {
      Row({ space: 10 }) {
        ForEach(DIFFICULTIES, (d: DifficultyConfig) => {
          Button(this.icon(d.id) + d.name)
            .fontColor(this.selected === d.id ? '#BF360C' : Color.White)
            .fontWeight(this.selected === d.id ? FontWeight.Bold : FontWeight.Normal)
            .backgroundColor(this.selected === d.id ? Color.White : '#33FFFFFF')
            .border({ width: 1, color: '#80FFFFFF' })
            .width(96)
            .scale({ x: this.selected === d.id ? 1.08 : 1, y: this.selected === d.id ? 1.08 : 1 })
            .animation({ duration: 200, curve: Curve.FastOutSlowIn })
            .onClick(() => this.selected = d.id)
        }, (d: DifficultyConfig) => `${d.id}`)
      }
      Text(`🏆 最高分：${this.best.get(this.selected)}    已玩 ${this.best.games} 局`)
        .fontSize(16).fontColor(Color.White)
        .padding({ left: 14, right: 14, top: 6, bottom: 6 })
        .borderRadius(20)
        .backgroundColor('#33000000')
      Button('🔨 开始游戏')
        .id('startBtn')
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .width(220)
        .height(56)
        .backgroundColor(Color.Transparent)
        .linearGradient({ angle: 90, colors: [['#FF7043', 0], ['#F4511E', 1]] })
        .border({ width: 2, color: '#FFE0B2' })
        .shadow({ radius: 16, color: '#88BF360C', offsetY: 6 })
        .stateEffect(true)
        .onClick(() => this.onStart(this.selected))
    }
  }

  @Builder
  legendBlock() {
    Column({ space: 10 }) {
      Text('玩法说明').fontSize(18).fontWeight(FontWeight.Bold).fontColor(Color.White)
      ForEach(LEGEND, (item: LegendItem) => {
        Row({ space: 10 }) {
          Text(item.icon).fontSize(26)
          Text(item.text).fontSize(15).fontColor(Color.White)
        }
        .width('100%')
      }, (item: LegendItem) => item.icon)
      Text('连击每满 5 次倍率 +0.5（最高 ×3）；分数达标自动升级，洞口变多、速度变快。')
        .fontSize(13).fontColor('#FFF3E0')
    }
    .padding(16)
    .borderRadius(20)
    .backgroundColor('#33000000')
    .border({ width: 1, color: '#40FFFFFF' })
    .backdropBlur(10)
    .width(this.isWide ? 360 : '100%')
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    if (this.isWide) {
      Row({ space: 48 }) {
        Column({ space: 32 }) {
          this.titleBlock()
          this.startBlock()
        }
        this.legendBlock()
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    } else {
      Scroll() {
        Column({ space: 28 }) {
          this.titleBlock()
          this.startBlock()
          this.legendBlock()
        }
        .padding({ left: 20, right: 20, top: 40, bottom: 24 })
        .width('100%')
      }
      .width('100%')
      .height('100%')
    }
  }
}
