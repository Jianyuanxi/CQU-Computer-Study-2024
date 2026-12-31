/**
 * 结算页：本局得分、是否破纪录、统计数据
 */
import { curves } from '@kit.ArkUI';
import { GameEngine } from '../model/GameEngine';

@ComponentV2
export struct ResultView {
  @Require @Param engine: GameEngine;
  @Param newRecord: boolean = false;
  @Param best: number = 0;
  @Event onReplay: () => void = () => {};
  @Event onHome: () => void = () => {};

  @Builder
  row(label: string, value: string) {
    Row() {
      Text(label).fontSize(16).fontColor('#5D4037')
      Blank()
      Text(value).fontSize(16).fontWeight(FontWeight.Bold).fontColor('#3E2723')
    }
    .width('100%')
  }

  build() {
    Column({ space: 14 }) {
      Text(this.engine.lives <= 0 ? '💣 生命耗尽' : '⏰ 时间到').fontSize(22).fontColor('#5D4037')
      Text(`${this.engine.score}`).fontSize(64).fontWeight(FontWeight.Bolder).fontColor('#E64A19')
      if (this.newRecord) {
        Text('🏆 新纪录！').fontSize(20).fontColor('#F9A825').fontWeight(FontWeight.Bold)
      } else {
        Text(`最高分 ${this.best}`).fontSize(16).fontColor('#8D6E63')
      }
      Divider()
      this.row('难度', this.engine.difficulty.name)
      this.row('到达关卡', `Lv.${this.engine.level}`)
      this.row('击中', `${this.engine.hits}`)
      this.row('最大连击', `${this.engine.maxCombo}`)
      this.row('命中率', `${this.engine.accuracy}%`)
      this.row('漏掉', `${this.engine.escaped}`)
      Row({ space: 16 }) {
        Button('🔁 再来一局').backgroundColor('#FF7043')
          .shadow({ radius: 8, color: '#55FF7043', offsetY: 3 }).layoutWeight(1).onClick(() => this.onReplay())
        Button('返回首页').backgroundColor('#78909C').layoutWeight(1).onClick(() => this.onHome())
      }
      .margin({ top: 8 })
    }
    .padding(24)
    .width('90%')
    .constraintSize({ maxWidth: 420 })
    .borderRadius(24)
    .linearGradient({ angle: 180, colors: [['#FFFDE7', 0], ['#FFE0B2', 1]] })
    .border({ width: 3, color: '#FFB74D' })
    .shadow({ radius: 24, color: '#66000000', offsetY: 8 })
    // 入场：缩放 + 淡入，弹簧曲线
    .transition(TransitionEffect.scale({ x: 0.7, y: 0.7 }).combine(TransitionEffect.OPACITY)
      .animation({ curve: curves.springMotion(0.4, 0.7) }))
  }
}
