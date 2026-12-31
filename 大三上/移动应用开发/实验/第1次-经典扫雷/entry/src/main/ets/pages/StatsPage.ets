import { SafeArea } from '../common/SafeArea';
import { AppRouter } from '../common/AppRouter';
import { ModeKey, modeLabel } from '../common/GameConfig';
import { TimeUtil } from '../common/TimeUtil';
import { StatsStore, ModeStat, GameRecord } from '../utils/StatsStore';
import { LevelUtil, LevelInfo } from '../utils/LevelUtil';
import { ACHIEVEMENTS, Achievement } from '../utils/Achievements';
import { PageBackground, TopBar } from '../components/PageBackground';

/** 卡片通用样式 */
@Extend(Column)
function cardStyle() {
  .width('100%')
  .padding(16)
  .borderRadius(20)
  .backgroundColor($r('app.color.card_bg'))
  .alignItems(HorizontalAlign.Start)
}

/** 战绩页：等级、各难度统计、成就墙、最近记录 */
@ComponentV2
export struct StatsPage {
  private store: StatsStore = StatsStore.instance;
  private modes: string[] = [ModeKey.BEGINNER, ModeKey.INTERMEDIATE, ModeKey.EXPERT, ModeKey.CUSTOM, ModeKey.DAILY];

  get level(): LevelInfo {
    return LevelUtil.of(this.store.data.exp);
  }

  private winRate(s: ModeStat): string {
    return s.played === 0 ? '--' : `${Math.round(s.won * 100 / s.played)}%`;
  }

  @Builder
  CardTitle(title: string) {
    Text(title).fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
  }

  @Builder
  LevelSection() {
    Column({ space: 10 }) {
      Row({ space: 12 }) {
        Text(this.level.icon).fontSize(40)
        Column({ space: 4 }) {
          Text(`${this.store.data.nickname} · Lv.${this.level.index + 1} ${this.level.name}`)
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Text(this.level.nextExp > 0 ? `距离「${LevelUtil.NAMES[this.level.index + 1]}」还差 ${this.level.nextExp - this.level.exp} 经验` : '已达到最高等级')
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
        }
        .alignItems(HorizontalAlign.Start)
      }
      Progress({ value: this.level.progress * 100, total: 100, type: ProgressType.Linear })
        .color($r('app.color.primary'))
        .width('100%')
      Row() {
        ForEach(LevelUtil.NAMES, (name: string, i: number) => {
          Text(`${LevelUtil.ICONS[i]}\n${name}`)
            .fontSize(11)
            .textAlign(TextAlign.Center)
            .fontColor(i <= this.level.index ? $r('app.color.primary') : $r('app.color.text_secondary'))
            .opacity(i <= this.level.index ? 1 : 0.5)
            .layoutWeight(1)
        }, (name: string) => name)
      }
      .width('100%')
      Row() {
        this.Summary(this.store.totalPlayed(this.store.data).toString(), '总局数')
        this.Summary(this.store.totalWon(this.store.data).toString(), '胜利')
        this.Summary(this.store.data.streak.toString(), '当前连胜')
        this.Summary(this.store.data.maxStreak.toString(), '最高连胜')
      }
      .width('100%')
      .padding({ top: 6 })
    }
    .width('100%')
    .padding(16)
    .borderRadius(20)
    .backgroundColor($r('app.color.card_bg'))
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  Summary(value: string, label: string) {
    Column({ space: 2 }) {
      Text(value).fontSize(20).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
      Text(label).fontSize(12).fontColor($r('app.color.text_secondary'))
    }
    .layoutWeight(1)
  }

  @Builder
  ModeTable() {
    Column() {
      Row() {
        Text('模式').layoutWeight(1.3)
        Text('局数').layoutWeight(1).textAlign(TextAlign.Center)
        Text('胜率').layoutWeight(1).textAlign(TextAlign.Center)
        Text('最佳用时').layoutWeight(1.5).textAlign(TextAlign.End)
      }
      .width('100%')
      .height(32)
      .opacity(0.6)
      ForEach(this.modes, (mode: string) => {
        Row() {
          Text(modeLabel(mode)).layoutWeight(1.3).fontColor($r('app.color.text_primary'))
          Text(StatsStore.modeStat(this.store.data, mode).played.toString())
            .layoutWeight(1).textAlign(TextAlign.Center).fontColor($r('app.color.text_primary'))
          Text(this.winRate(StatsStore.modeStat(this.store.data, mode)))
            .layoutWeight(1).textAlign(TextAlign.Center).fontColor($r('app.color.text_primary'))
          Text(TimeUtil.formatMs(StatsStore.modeStat(this.store.data, mode).bestMs))
            .layoutWeight(1.5).textAlign(TextAlign.End).fontColor($r('app.color.primary'))
        }
        .width('100%')
        .height(40)
        .border({ width: { top: 1 }, color: $r('app.color.divider') })
      }, (mode: string) => mode)
    }
    .width('100%')
  }

  @Builder
  AchievementWall() {
    Grid() {
      ForEach(ACHIEVEMENTS, (a: Achievement) => {
        GridItem() {
          Column({ space: 4 }) {
            Text(a.icon).fontSize(28).opacity(this.store.data.achievements.includes(a.id) ? 1 : 0.25)
            Text(a.name)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.store.data.achievements.includes(a.id) ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
            Text(a.desc).fontSize(10).fontColor($r('app.color.text_secondary')).textAlign(TextAlign.Center).maxLines(2)
          }
          .width('100%')
          .height(104)
          .justifyContent(FlexAlign.Center)
          .padding(8)
          .borderRadius(14)
          .backgroundColor(this.store.data.achievements.includes(a.id) ? $r('app.color.primary_soft') : $r('app.color.card_soft'))
        }
      }, (a: Achievement) => a.id)
    }
    .columnsTemplate('1fr 1fr 1fr')
    .columnsGap(8)
    .rowsGap(8)
    .width('100%')
    .height(3 * 104 + 16)
  }

  @Builder
  RecordList() {
    if (this.store.data.records.length === 0) {
      Text('还没有游戏记录，去玩一局吧').fontSize(13).fontColor($r('app.color.text_secondary'))
    } else {
      Column() {
        ForEach(this.store.data.records.slice(0, 10), (r: GameRecord) => {
          Row({ space: 8 }) {
            Text(r.won ? '✅' : '💥').fontSize(16)
            Text(r.label).fontSize(14).fontColor($r('app.color.text_primary')).width(70)
            Text(TimeUtil.formatMs(r.ms)).fontSize(14).fontColor($r('app.color.text_primary')).layoutWeight(1)
            Text(`+${r.exp}`).fontSize(13).fontColor($r('app.color.success'))
            Text(TimeUtil.formatStamp(r.stamp)).fontSize(12).fontColor($r('app.color.text_secondary'))
          }
          .width('100%')
          .height(40)
          .border({ width: { top: 1 }, color: $r('app.color.divider') })
        }, (r: GameRecord) => r.stamp.toString())
      }
      .width('100%')
    }
  }

  build() {
    NavDestination() {
      Stack() {
        PageBackground()
        Column() {
          TopBar({ title: '战绩与成就', onBack: () => AppRouter.back() })
          Scroll() {
            Column({ space: 16 }) {
              this.LevelSection()
              Column({ space: 12 }) {
                this.CardTitle('各难度统计')
                this.ModeTable()
              }
              .cardStyle()

              Column({ space: 12 }) {
                this.CardTitle(`成就（${this.store.data.achievements.length}/${ACHIEVEMENTS.length}）`)
                this.AchievementWall()
              }
              .cardStyle()

              Column({ space: 12 }) {
                this.CardTitle('最近 10 局')
                this.RecordList()
              }
              .cardStyle()
            }
            .padding({ left: 16, right: 16, bottom: 24 + SafeArea.instance.bottom })
          }
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .align(Alignment.Top)
        }
        .width('100%')
        .height('100%')
      }
    }
    .hideTitleBar(true)
  }
}
