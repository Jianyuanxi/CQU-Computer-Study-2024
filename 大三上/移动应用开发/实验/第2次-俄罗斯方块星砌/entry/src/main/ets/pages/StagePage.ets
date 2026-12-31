/**
 * 关卡选择：三章星座，每章 4 关。点亮的连线代表已通关的关卡。
 */
import { bottomInset, topInset } from '../common/SafeArea';
import { window } from '@kit.ArkUI';
import { StarfieldBg } from '../components/StarfieldBg';
import { GlassPanel } from '../components/GlassPanel';
import { ConstellationView } from '../components/ConstellationView';
import { CONSTELLATIONS, StageConfig, STAGES, STAGES_PER_CHAPTER } from '../model/Stages';
import { ACCENT, ACCENT_WARM, TEXT_MAIN, TEXT_SUB } from '../common/Theme';
import { SaveService } from '../service/SaveService';
import { GameArgs } from './GamePage';
import { MaterialHelper } from '../common/Material';

const CHAPTER_NAMES: string[] = ['第一章 · 北斗', '第二章 · 猎户', '第三章 · 天鹅'];

@ComponentV2
export struct StagePage {
  @Consumer('nav') pathStack: NavPathStack = new NavPathStack();
  @Env(ReadonlyEnvKey.WINDOW_AVOID_AREA) avoid: window.UIEnvWindowAvoidAreaInfoVP;
  /** 用于在返回本页时刷新星级 */
  @Local refresh: number = 0;

  private stagesOf(chapter: number): StageConfig[] {
    return STAGES.filter((s: StageConfig) => s.chapter === chapter);
  }

  private litCount(chapter: number): number {
    let n: number = 0;
    this.stagesOf(chapter).forEach((s: StageConfig) => {
      if (SaveService.starsOf(s.id) > 0) {
        n++;
      }
    });
    return n;
  }

  @Builder
  stageCell(s: StageConfig) {
    Column({ space: 4 }) {
      Text(`${s.id}`)
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(SaveService.isUnlocked(s.id) ? TEXT_MAIN : 'rgba(255,255,255,0.3)')
      Text(s.title).fontSize(11).fontColor(TEXT_SUB).maxLines(1)
      Text(SaveService.isUnlocked(s.id) ? '★'.repeat(SaveService.starsOf(s.id)) + '☆'.repeat(3 - SaveService.starsOf(s.id)) : '🔒')
        .fontSize(12)
        .fontColor(ACCENT_WARM)
    }
    .justifyContent(FlexAlign.Center)
    .layoutWeight(1)
    .height(84)
    .borderRadius(16)
    .systemMaterial(MaterialHelper.thin())
    .backgroundColor(MaterialHelper.fallbackBg(0.07))
    .border({ width: 1, color: SaveService.starsOf(s.id) > 0 ? 'rgba(127,231,255,0.5)' : 'rgba(255,255,255,0.12)' })
    .opacity(SaveService.isUnlocked(s.id) ? 1 : 0.55)
    .onClick(() => {
      if (!SaveService.isUnlocked(s.id)) {
        this.getUIContext().getPromptAction().openToast({ message: '先通关前一关来解锁' });
        return;
      }
      this.showStory(s);
    })
  }

  /** 开局前弹出剧情与目标 */
  private showStory(s: StageConfig): void {
    this.getUIContext().showAlertDialog({
      title: `第${s.id}关 · ${s.title}`,
      message: `${s.story}\n\n目标：${s.goalText()}\n速度等级：${s.speedLevel}`,
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '出发',
        fontColor: '#0A84FF',
        action: () => {
          SaveService.clearGame();
          this.pathStack.pushPathByName('game', new GameArgs(s.id, false));
        }
      }
    });
  }

  build() {
    NavDestination() {
      Stack() {
        StarfieldBg()
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        Scroll() {
          Column({ space: 16 }) {
            Row() {
              Text('‹').fontSize(34).fontColor(TEXT_MAIN).padding({ right: 12 })
                .onClick(() => this.pathStack.pop())
              Text('星图之旅').fontSize(24).fontWeight(FontWeight.Bold).fontColor(TEXT_MAIN)
              Blank()
              Text(`★ ${SaveService.state.totalStars}/${STAGES.length * 3}`).fontSize(16).fontColor(ACCENT_WARM)
            }
            .width('100%')

            ForEach([0, 1, 2], (ch: number) => {
              GlassPanel({ padValue: 14, radius: 22, stretch: true }) {
                Column({ space: 10 }) {
                  Row() {
                    Text(CHAPTER_NAMES[ch]).fontSize(16).fontColor(TEXT_MAIN).fontWeight(FontWeight.Medium)
                    Blank()
                    Text(`${this.litCount(ch)}/${STAGES_PER_CHAPTER}`).fontSize(13).fontColor(ACCENT)
                  }
                  .width('100%')
                  ConstellationView({
                    constellation: CONSTELLATIONS[ch],
                    litSegments: this.litCount(ch) + this.refresh * 0,
                    heightValue: 120
                  })
                  Row({ space: 8 }) {
                    ForEach(this.stagesOf(ch), (s: StageConfig) => {
                      this.stageCell(s)
                    }, (s: StageConfig) => `${s.id}-${SaveService.starsOf(s.id)}-${this.refresh}`)
                  }
                  .width('100%')
                }
              }
            }, (ch: number) => `ch${ch}-${this.refresh}`)
          }
          .padding({ left: 16, right: 16, top: topInset(this.avoid) + 8, bottom: bottomInset(this.avoid) + 24 })
          .width('100%')
          .constraintSize({ maxWidth: 640 })
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
      }
    }
    .hideTitleBar(true)
    .onShown(() => {
      this.refresh++;
    })
  }
}
