/**
 * 排行榜：从关系型数据库读取前 20 名，分“无尽 / 关卡”两个标签。
 */
import { bottomInset, topInset } from '../common/SafeArea';
import { window } from '@kit.ArkUI';
import { StarfieldBg } from '../components/StarfieldBg';
import { ACCENT, ACCENT_WARM, TEXT_MAIN, TEXT_SUB } from '../common/Theme';
import { ScoreDb, ScoreRecord } from '../service/ScoreDb';
import { MaterialHelper } from '../common/Material';
import { findStage } from '../model/Stages';

@ComponentV2
export struct LeaderboardPage {
  @Consumer('nav') pathStack: NavPathStack = new NavPathStack();
  @Env(ReadonlyEnvKey.WINDOW_AVOID_AREA) avoid: window.UIEnvWindowAvoidAreaInfoVP;
  @Local mode: string = 'endless';
  @Local records: ScoreRecord[] = [];

  private async load(): Promise<void> {
    this.records = await ScoreDb.top(this.mode, 20);
  }

  private formatDate(ms: number): string {
    const d: Date = new Date(ms);
    const pad = (n: number): string => n < 10 ? `0${n}` : `${n}`;
    return `${d.getMonth() + 1}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`;
  }

  @Builder
  tab(label: string, value: string) {
    Text(label)
      .fontSize(15)
      .fontColor(this.mode === value ? '#0B1026' : TEXT_MAIN)
      .padding({ left: 22, right: 22, top: 8, bottom: 8 })
      .borderRadius(18)
      .backgroundColor(this.mode === value ? ACCENT : 'rgba(255,255,255,0.08)')
      .onClick(() => {
        this.mode = value;
        this.load();
      })
  }

  build() {
    NavDestination() {
      Stack() {
        StarfieldBg()
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        Column({ space: 14 }) {
          Row() {
            Text('‹').fontSize(34).fontColor(TEXT_MAIN).padding({ right: 12 })
              .onClick(() => this.pathStack.pop())
            Text('排行榜').fontSize(24).fontWeight(FontWeight.Bold).fontColor(TEXT_MAIN)
          }
          .width('100%')
          Row({ space: 10 }) {
            this.tab('无尽星河', 'endless')
            this.tab('星图之旅', 'stage')
          }
          if (this.records.length === 0) {
            Text('还没有记录，去玩一局吧').fontSize(14).fontColor(TEXT_SUB).margin({ top: 60 })
          }
          List({ space: 8 }) {
            ForEach(this.records, (r: ScoreRecord, i: number) => {
              ListItem() {
                Row({ space: 12 }) {
                  Text(`${i + 1}`)
                    .fontSize(i < 3 ? 22 : 16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(i === 0 ? ACCENT_WARM : i < 3 ? ACCENT : TEXT_SUB)
                    .width(32)
                    .textAlign(TextAlign.Center)
                  Column({ space: 2 }) {
                    Text(`${r.score}`).fontSize(18).fontColor(TEXT_MAIN).fontWeight(FontWeight.Medium)
                    Text(r.mode === 'stage' ? `第${r.stage}关 · ${findStage(r.stage)?.title ?? ''}` : `等级 ${r.level} · ${r.lines} 行`)
                      .fontSize(12).fontColor(TEXT_SUB)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  Text(this.formatDate(r.playedAt)).fontSize(12).fontColor(TEXT_SUB)
                }
                .padding(14)
                .borderRadius(16)
                .systemMaterial(MaterialHelper.thin())
                .backgroundColor(MaterialHelper.fallbackBg(0.07))
                .border({ width: 1, color: 'rgba(255,255,255,0.1)' })
              }
              .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ x: 40 }))
                .animation({ duration: 300, delay: i * 30 }))
            }, (r: ScoreRecord, i: number) => `${this.mode}-${i}-${r.playedAt}`)
          }
          .layoutWeight(1)
          .width('100%')
        }
        .padding({ left: 16, right: 16, top: topInset(this.avoid) + 8, bottom: bottomInset(this.avoid) })
        .width('100%')
        .height('100%')
        .constraintSize({ maxWidth: 640 })
      }
    }
    .hideTitleBar(true)
    .onShown(() => {
      this.load();
    })
  }
}
