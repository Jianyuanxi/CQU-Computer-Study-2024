import { SafeArea } from '../common/SafeArea';
import { GameResult } from '../utils/StatsStore';
import { LevelUtil } from '../utils/LevelUtil';
import { Achievement } from '../utils/Achievements';
import { TimeUtil } from '../common/TimeUtil';

/** 结算面板：胜负、用时、得分、经验、等级变化、新成就 */
@ComponentV2
export struct ResultPanel {
  @Require @Param result: GameResult;
  @Param modeLabel: string = '';
  @Event onReplay: () => void = () => {};
  @Event onHome: () => void = () => {};
  @Event onViewBoard: () => void = () => {};

  @Builder
  StatItem(value: string, label: string) {
    Column({ space: 4 }) {
      Text(value).fontSize(17).maxLines(1).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
      Text(label).fontSize(12).fontColor($r('app.color.text_secondary'))
    }
    .layoutWeight(1)
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // 半透明遮罩
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        .onClick(() => this.onViewBoard())

      Column({ space: 14 }) {
        Text(this.result.won ? '🎉' : '💥').fontSize(52)
        Text(this.result.won ? '扫雷成功' : '踩雷了，再接再厉')
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.result.won ? $r('app.color.success') : $r('app.color.danger'))
        Text(`${this.modeLabel}${this.result.isNewBest ? ' · 🏅 新纪录！' : ''}`)
          .fontSize(14)
          .fontColor($r('app.color.text_secondary'))

        Row() {
          this.StatItem(TimeUtil.formatMs(this.result.ms), '用时')
          this.StatItem(this.result.score.toString(), '得分')
          this.StatItem(`+${this.result.exp}`, '经验')
          this.StatItem(this.result.won ? TimeUtil.formatMs(this.result.bestMs) : '--', '最佳')
        }
        .width('100%')
        .padding({ top: 12, bottom: 12 })
        .borderRadius(16)
        .backgroundColor($r('app.color.card_soft'))

        Row({ space: 8 }) {
          Text(`${LevelUtil.ICONS[this.result.levelAfter]} 玩家等级：${LevelUtil.NAMES[this.result.levelAfter]}`)
            .fontSize(15)
            .fontColor($r('app.color.text_primary'))
          if (this.result.levelAfter > this.result.levelBefore) {
            Text('升级！')
              .fontSize(12)
              .fontColor(Color.White)
              .backgroundColor($r('app.color.warning'))
              .borderRadius(8)
              .padding({ left: 8, right: 8, top: 2, bottom: 2 })
          }
        }

        if (this.result.hintsUsed > 0) {
          Text(`本局使用提示 ${this.result.hintsUsed} 次`).fontSize(12).fontColor($r('app.color.text_secondary'))
        }

        if (this.result.newAchievements.length > 0) {
          Column({ space: 6 }) {
            Text('解锁新成就').fontSize(13).fontColor($r('app.color.text_secondary'))
            ForEach(this.result.newAchievements, (a: Achievement) => {
              Text(`${a.icon} ${a.name} · ${a.desc}`).fontSize(14).fontColor($r('app.color.text_primary'))
            }, (a: Achievement) => a.id)
          }
          .width('100%')
          .padding(12)
          .borderRadius(12)
          .backgroundColor($r('app.color.primary_soft'))
        }

        Row({ space: 12 }) {
          Button('返回首页')
            .layoutWeight(1)
            .height(46)
            .fontColor($r('app.color.primary'))
            .backgroundColor($r('app.color.primary_soft'))
            .onClick(() => this.onHome())
          Button('再来一局')
            .layoutWeight(1)
            .height(46)
            .backgroundColor($r('app.color.primary'))
            .onClick(() => this.onReplay())
        }
        .width('100%')

        Text('点击空白处查看雷盘')
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 24, bottom: 20 + SafeArea.instance.bottom })
      .backgroundColor($r('app.color.card_bg'))
      .borderRadius({ topLeft: 28, topRight: 28 })
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
    }
    .width('100%')
    .height('100%')
  }
}
