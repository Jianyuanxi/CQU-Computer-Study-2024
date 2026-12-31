import { SafeArea } from '../common/SafeArea';
import { AppRouter } from '../common/AppRouter';
import { StatsStore } from '../utils/StatsStore';
import { PageBackground, TopBar } from '../components/PageBackground';

/** 帮助条目 */
class HelpItem {
  title: string;
  body: string;

  constructor(title: string, body: string) {
    this.title = title;
    this.body = body;
  }
}

const HELP_ITEMS: HelpItem[] = [
  new HelpItem('🎮 玩法', '雷盘中藏着若干地雷。翻开的数字表示周围 8 格中地雷的数量。根据数字推理出地雷的位置并插旗，翻开所有安全格即获胜；翻到地雷则游戏结束。'),
  new HelpItem('👆 操作', '单击：翻开格子\n长按：插旗 / 取消插旗\n点击已翻开的数字：周围旗数等于数字时，自动翻开其余格子\n底栏可切换「插旗模式」，单击即插旗\n双指捏合或 ＋/－ 按钮：缩放雷盘'),
  new HelpItem('💡 智能提示', '每局 3 次。推理引擎只根据已翻开的数字进行单格推理、子集推理和全局推理，高亮一个可以确定的格子并说明理由。使用提示会少量扣减经验。'),
  new HelpItem('🎯 无猜模式', '生成雷盘后由推理引擎模拟求解，只有能纯逻辑解开的盘面才会被采用，彻底告别“二选一靠运气”。'),
  new HelpItem('📅 每日挑战', '以当天日期为随机种子生成同一张 16×16 无猜雷盘，所有玩家盘面相同，比拼用时。'),
  new HelpItem('🏅 等级与成就', '胜利获得经验：难度基础分 + 速度奖励 − 提示扣分。经验累积提升等级：新手 → 学徒 → 熟练 → 专家 → 大师 → 扫雷之神。达成条件可解锁 9 枚成就徽章。')
];

/** 设置与帮助页 */
@ComponentV2
export struct SettingsPage {
  @Local nickname: string = StatsStore.instance.data.nickname;
  private store: StatsStore = StatsStore.instance;

  private saveNickname(): void {
    const name = this.nickname.trim();
    if (name.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '昵称不能为空' });
      return;
    }
    this.store.setNickname(name.substring(0, 12));
    this.getUIContext().getPromptAction().showToast({ message: '昵称已保存' });
  }

  private confirmReset(): void {
    this.getUIContext().showAlertDialog({
      title: '清空战绩',
      message: '将清空所有对局记录、经验和成就，且无法恢复。确定吗？',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '清空',
        fontColor: $r('app.color.danger'),
        action: () => {
          this.store.resetStats();
          this.getUIContext().getPromptAction().showToast({ message: '战绩已清空' });
        }
      }
    });
  }

  @Builder
  SwitchRow(title: string, desc: string, isOn: boolean, onChange: (on: boolean) => void) {
    Row() {
      Column({ space: 2 }) {
        Text(title).fontSize(15).fontColor($r('app.color.text_primary'))
        Text(desc).fontSize(12).fontColor($r('app.color.text_secondary'))
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: isOn })
        .selectedColor($r('app.color.primary'))
        .onChange((on: boolean) => onChange(on))
    }
    .width('100%')
    .height(56)
  }

  build() {
    NavDestination() {
      Stack() {
        PageBackground()
        Column() {
          TopBar({ title: '设置与帮助', onBack: () => AppRouter.back() })
          Scroll() {
            Column({ space: 16 }) {
              Column({ space: 8 }) {
                Text('玩家昵称').fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
                Row({ space: 10 }) {
                  TextInput({ text: this.nickname, placeholder: '输入昵称（最多 12 字）' })
                    .maxLength(12)
                    .layoutWeight(1)
                    .height(44)
                    .onChange((v: string) => {
                      this.nickname = v;
                    })
                  Button('保存')
                    .height(44)
                    .backgroundColor($r('app.color.primary'))
                    .onClick(() => this.saveNickname())
                }
                .width('100%')
                this.SwitchRow('震动反馈', '翻开、插旗、踩雷时的触感反馈', this.store.data.vibration,
                  (on: boolean) => this.store.setVibration(on))
                this.SwitchRow('默认无猜模式', '新开局时生成可纯逻辑解开的雷盘', this.store.data.noGuess,
                  (on: boolean) => this.store.setNoGuess(on))
                Button('清空战绩')
                  .width('100%')
                  .height(44)
                  .fontColor($r('app.color.danger'))
                  .backgroundColor($r('app.color.card_soft'))
                  .onClick(() => this.confirmReset())
              }
              .width('100%')
              .padding(16)
              .borderRadius(20)
              .backgroundColor($r('app.color.card_bg'))
              .alignItems(HorizontalAlign.Start)

              ForEach(HELP_ITEMS, (item: HelpItem) => {
                Column({ space: 8 }) {
                  Text(item.title).fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
                  Text(item.body).fontSize(14).lineHeight(22).fontColor($r('app.color.text_secondary'))
                }
                .width('100%')
                .padding(16)
                .borderRadius(20)
                .backgroundColor($r('app.color.card_bg'))
                .alignItems(HorizontalAlign.Start)
              }, (item: HelpItem) => item.title)

              Text('扫雷 v1.0.0 · 简沅晞 20241212')
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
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
