/**
 * 设置：方块皮肤（实时预览）、振动、落点虚影；显示沉浸式材质能力；重置进度。
 */
import { bottomInset, topInset } from '../common/SafeArea';
import { window } from '@kit.ArkUI';
import { StarfieldBg } from '../components/StarfieldBg';
import { GlassPanel } from '../components/GlassPanel';
import { PiecePreview } from '../components/PiecePreview';
import { ACCENT, Skin, SKIN_NAMES, TEXT_MAIN, TEXT_SUB } from '../common/Theme';
import { SaveService } from '../service/SaveService';
import { ScoreDb } from '../service/ScoreDb';
import { MaterialHelper } from '../common/Material';
import { PieceType } from '../model/Piece';

@ComponentV2
export struct SettingsPage {
  @Consumer('nav') pathStack: NavPathStack = new NavPathStack();
  @Env(ReadonlyEnvKey.WINDOW_AVOID_AREA) avoid: window.UIEnvWindowAvoidAreaInfoVP;

  @Builder
  skinCard(skin: Skin) {
    Column({ space: 6 }) {
      Row() {
        PiecePreview({ pieceType: PieceType.T, skin: skin, sizeValue: 70 })
      }
      Row() {
        PiecePreview({ pieceType: PieceType.L, skin: skin, sizeValue: 70 })
      }
      Text(SKIN_NAMES[skin]).fontSize(14).fontColor(SaveService.settings.skin === skin ? ACCENT : TEXT_MAIN)
    }
    .padding(10)
    .layoutWeight(1)
    .borderRadius(16)
    .border({ width: SaveService.settings.skin === skin ? 2 : 1,
      color: SaveService.settings.skin === skin ? ACCENT : 'rgba(255,255,255,0.12)' })
    .backgroundColor(SaveService.settings.skin === skin ? 'rgba(127,231,255,0.10)' : 'rgba(255,255,255,0.04)')
    .animation({ duration: 200 })
    .onClick(() => {
      SaveService.settings.skin = skin;
      SaveService.saveSettings();
    })
  }

  @Builder
  switchRow(title: string, desc: string, isOn: boolean, onChange: (v: boolean) => void) {
    Row() {
      Column({ space: 2 }) {
        Text(title).fontSize(16).fontColor(TEXT_MAIN)
        Text(desc).fontSize(12).fontColor(TEXT_SUB)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: isOn })
        .selectedColor(ACCENT)
        .onChange(onChange)
    }
    .width('100%')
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
              Text('设置').fontSize(24).fontWeight(FontWeight.Bold).fontColor(TEXT_MAIN)
            }
            .width('100%')

            GlassPanel({ padValue: 14, stretch: true }) {
              Column({ space: 10 }) {
                Text('方块皮肤').fontSize(16).fontColor(TEXT_MAIN).width('100%')
                Row({ space: 10 }) {
                  this.skinCard(Skin.NEON)
                  this.skinCard(Skin.PIXEL)
                  this.skinCard(Skin.CANDY)
                }
              }
            }

            GlassPanel({ padValue: 14, stretch: true }) {
              Column({ space: 14 }) {
                this.switchRow('振动反馈', '落地、消行、星爆时轻震', SaveService.settings.vibrate, (v: boolean) => {
                  SaveService.settings.vibrate = v;
                  SaveService.saveSettings();
                })
                Divider().color('rgba(255,255,255,0.1)')
                this.switchRow('落点虚影', '显示方块将要落下的位置', SaveService.settings.ghost, (v: boolean) => {
                  SaveService.settings.ghost = v;
                  SaveService.saveSettings();
                })
              }
            }

            GlassPanel({ padValue: 14, stretch: true }) {
              Column({ space: 6 }) {
                Text('沉浸式材质（HarmonyOS 26）').fontSize(16).fontColor(TEXT_MAIN).width('100%')
                Text(`设备支持：${MaterialHelper.supported ? '是' : '否（已自动退化为背景模糊）'}`)
                  .fontSize(13).fontColor(TEXT_SUB).width('100%')
                Text(`设备材质等级：${MaterialHelper.levelText}`).fontSize(13).fontColor(TEXT_SUB).width('100%')
                Text(`应用材质状态：${MaterialHelper.stateText}`).fontSize(13).fontColor(TEXT_SUB).width('100%')
              }
            }

            Button('重置全部进度')
              .backgroundColor('rgba(255,90,120,0.2)')
              .fontColor('#FF8FA6')
              .width('100%')
              .onClick(() => {
                this.getUIContext().showAlertDialog({
                  title: '重置进度',
                  message: '将清除关卡星级、最高分、存档和排行榜，无法恢复。',
                  primaryButton: { value: '取消', action: () => {
                  } },
                  secondaryButton: { value: '重置', fontColor: '#FF4D6A', action: () => {
                    SaveService.resetProgress();
                    ScoreDb.clear();
                    this.getUIContext().getPromptAction().openToast({ message: '已重置' });
                  } }
                });
              })
          }
          .padding({ left: 16, right: 16, top: topInset(this.avoid) + 8, bottom: bottomInset(this.avoid) + 24 })
          .width('100%')
          .constraintSize({ maxWidth: 640 })
        }
        .width('100%')
        .height('100%')
        .align(Alignment.Top)
      }
    }
    .hideTitleBar(true)
  }
}
