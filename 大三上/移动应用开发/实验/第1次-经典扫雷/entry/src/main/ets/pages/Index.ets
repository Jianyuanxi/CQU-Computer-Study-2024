import { SafeArea } from '../common/SafeArea';
import { GameConfig, ModeKey, PRESETS, DifficultyPreset } from '../common/GameConfig';
import { AppRouter, RouteName } from '../common/AppRouter';
import { TimeUtil } from '../common/TimeUtil';
import { StatsStore } from '../utils/StatsStore';
import { LevelUtil, LevelInfo } from '../utils/LevelUtil';
import { PageBackground } from '../components/PageBackground';
import { GamePage } from './GamePage';
import { StatsPage } from './StatsPage';
import { SettingsPage } from './SettingsPage';

/** 自定义难度的滑块行 */
@ComponentV2
struct SliderRow {
  @Param label: string = '';
  @Param value: number = 0;
  @Param min: number = 0;
  @Param max: number = 10;
  @Event onValue: (v: number) => void = (v: number) => {};

  build() {
    Row({ space: 8 }) {
      Text(this.label).fontSize(14).fontColor($r('app.color.text_secondary')).width(42)
      Slider({ value: this.value, min: this.min, max: this.max, step: 1 })
        .layoutWeight(1)
        .selectedColor($r('app.color.primary'))
        .onChange((v: number) => this.onValue(Math.round(v)))
      Text(this.value.toString()).fontSize(15).fontColor($r('app.color.text_primary')).width(32).textAlign(TextAlign.End)
    }
    .width('100%')
  }
}

/** 首页：玩家信息、难度选择、无猜模式、每日挑战与各页面入口 */
@Entry
@ComponentV2
struct Index {
  @Local selected: string = ModeKey.BEGINNER;
  @Local customRows: number = 12;
  @Local customCols: number = 12;
  @Local customMines: number = 25;
  private store: StatsStore = StatsStore.instance;

  get level(): LevelInfo {
    return LevelUtil.of(this.store.data.exp);
  }

  get maxCustomMines(): number {
    return Math.floor(this.customRows * this.customCols * 0.35);
  }

  get dailyDone(): boolean {
    return this.store.data.dailyDate === TimeUtil.todayKey();
  }

  /** 按选中的难度生成配置并进入游戏 */
  private startGame(): void {
    const config = new GameConfig();
    config.mode = this.selected;
    config.noGuess = this.store.data.noGuess;
    const preset = PRESETS.find((p: DifficultyPreset) => p.key === this.selected);
    if (preset !== undefined) {
      config.label = preset.label;
      config.rows = preset.rows;
      config.cols = preset.cols;
      config.mines = preset.mines;
    } else {
      config.label = '自定义';
      config.rows = this.customRows;
      config.cols = this.customCols;
      config.mines = Math.min(this.customMines, this.maxCustomMines);
    }
    AppRouter.push(RouteName.GAME, config);
  }

  private startDaily(): void {
    const config = new GameConfig();
    config.mode = ModeKey.DAILY;
    config.label = '每日挑战';
    config.rows = 16;
    config.cols = 16;
    config.mines = 40;
    config.noGuess = true;
    config.seed = TimeUtil.todaySeed();
    AppRouter.push(RouteName.GAME, config);
  }

  @Builder
  pageMap(name: string, param: Object) {
    if (name === RouteName.GAME) {
      GamePage({ config: param as GameConfig })
    } else if (name === RouteName.STATS) {
      StatsPage()
    } else if (name === RouteName.SETTINGS) {
      SettingsPage()
    }
  }

  @Builder
  PlayerCard() {
    Row({ space: 14 }) {
      Text(this.level.icon)
        .fontSize(30)
        .width(56)
        .height(56)
        .textAlign(TextAlign.Center)
        .borderRadius(28)
        .backgroundColor($r('app.color.primary_soft'))
      Column({ space: 6 }) {
        Row() {
          Text(this.store.data.nickname)
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .layoutWeight(1)
          Text(`Lv.${this.level.index + 1} ${this.level.name}`)
            .fontSize(13)
            .fontColor($r('app.color.primary'))
        }
        .width('100%')
        Progress({ value: this.level.progress * 100, total: 100, type: ProgressType.Linear })
          .color($r('app.color.primary'))
          .width('100%')
        Text(this.level.nextExp > 0 ? `经验 ${this.level.exp} / ${this.level.nextExp}` : `经验 ${this.level.exp} · 已满级`)
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding(16)
    .borderRadius(20)
    .backgroundColor($r('app.color.card_bg'))
    .onClick(() => AppRouter.push(RouteName.STATS))
  }

  @Builder
  DifficultyCard(key: string, icon: string, label: string, desc: string) {
    Column({ space: 4 }) {
      Text(icon).fontSize(24)
      Text(label)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.selected === key ? Color.White : $r('app.color.text_primary'))
      Text(desc)
        .fontSize(11)
        .fontColor(this.selected === key ? '#DDE6FF' : $r('app.color.text_secondary'))
    }
    .layoutWeight(1)
    .padding({ top: 12, bottom: 12 })
    .borderRadius(16)
    .backgroundColor(this.selected === key ? $r('app.color.primary') : $r('app.color.card_soft'))
    .animation({ duration: 200 })
    .onClick(() => {
      this.selected = key;
    })
  }

  @Builder
  HomeContent() {
    Stack() {
      PageBackground()
      Scroll() {
        Column({ space: 16 }) {
          // 标题
          Column({ space: 4 }) {
            Text('💣 扫雷').fontSize(34).fontWeight(FontWeight.Bolder).fontColor($r('app.color.text_primary'))
            Text('经典益智 · 逻辑推理').fontSize(14).fontColor($r('app.color.text_secondary'))
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ top: 12 + SafeArea.instance.top })

          this.PlayerCard()

          // 难度选择
          Column({ space: 12 }) {
            Text('选择难度').fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
            Row({ space: 8 }) {
              ForEach(PRESETS, (p: DifficultyPreset) => {
                this.DifficultyCard(p.key, p.icon, p.label, `${p.rows}×${p.cols} · ${p.mines}雷`)
              }, (p: DifficultyPreset) => p.key)
              this.DifficultyCard(ModeKey.CUSTOM, '🛠', '自定义', '自由设置')
            }
            .width('100%')

            if (this.selected === ModeKey.CUSTOM) {
              Column({ space: 4 }) {
                SliderRow({ label: '行数', value: this.customRows, min: 9, max: 30, onValue: (v: number) => {
                  this.customRows = v;
                } })
                SliderRow({ label: '列数', value: this.customCols, min: 9, max: 16, onValue: (v: number) => {
                  this.customCols = v;
                } })
                SliderRow({ label: '雷数', value: Math.min(this.customMines, this.maxCustomMines), min: 5, max: this.maxCustomMines,
                  onValue: (v: number) => {
                    this.customMines = v;
                  } })
              }
              .transition(TransitionEffect.OPACITY.animation({ duration: 200 }))
            }

            Row() {
              Column({ space: 2 }) {
                Text('🎯 无猜模式').fontSize(15).fontColor($r('app.color.text_primary'))
                Text('保证整盘只靠逻辑就能解开，不用碰运气').fontSize(12).fontColor($r('app.color.text_secondary'))
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.store.data.noGuess })
                .selectedColor($r('app.color.primary'))
                .onChange((on: boolean) => this.store.setNoGuess(on))
            }
            .width('100%')

            Button('开始游戏')
              .width('100%')
              .height(52)
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .backgroundColor($r('app.color.primary'))
              .onClick(() => this.startGame())
          }
          .width('100%')
          .padding(16)
          .borderRadius(20)
          .backgroundColor($r('app.color.card_bg'))
          .alignItems(HorizontalAlign.Start)

          // 每日挑战
          Row({ space: 12 }) {
            Text('🏁').fontSize(32)
            Column({ space: 4 }) {
              Text(`每日挑战 · ${TimeUtil.todayKey()}`)
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
              Text(this.dailyDone ?
                (this.store.data.dailyBestMs > 0 ? `今日最佳 ${TimeUtil.formatMs(this.store.data.dailyBestMs)}，可继续刷新` : '今日已挑战，还没成功，再试一次') :
                '所有人同一张无猜雷盘，比比谁更快')
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Text('挑战 ›').fontSize(15).fontColor($r('app.color.primary'))
          }
          .width('100%')
          .padding(16)
          .borderRadius(20)
          .backgroundColor($r('app.color.card_bg'))
          .onClick(() => this.startDaily())

          Row({ space: 12 }) {
            Button('🏆 战绩与成就')
              .layoutWeight(1)
              .height(48)
              .fontColor($r('app.color.text_primary'))
              .backgroundColor($r('app.color.card_bg'))
              .onClick(() => AppRouter.push(RouteName.STATS))
            Button('⚙️ 设置与帮助')
              .layoutWeight(1)
              .height(48)
              .fontColor($r('app.color.text_primary'))
              .backgroundColor($r('app.color.card_bg'))
              .onClick(() => AppRouter.push(RouteName.SETTINGS))
          }
          .width('100%')
        }
        .padding({ left: 16, right: 16, bottom: 24 + SafeArea.instance.bottom })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Navigation(AppRouter.stack) {
      this.HomeContent()
    }
    .navDestination(this.pageMap)
    .hideTitleBar(true)
    .hideToolBar(true)
    .mode(NavigationMode.Stack)
  }
}
