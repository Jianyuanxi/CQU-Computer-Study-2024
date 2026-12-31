import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { MaterialHelper } from '../common/Material';
import { bottomInset, topInset } from '../common/SafeArea';
import { LIGHT_PRESETS } from '../engine/LightRig';
import { StageEngine } from '../engine/StageEngine';
import { ModelInfo, WATCH } from '../model/ModelInfo';
import { SKINS } from '../model/WatchSkin';
import { GestureLayer } from '../view/GestureLayer';
import { InfoSheet } from '../view/InfoSheet';
import { LightPanel } from '../view/LightPanel';
import { ModelSwitch } from '../view/ModelSwitch';
import { MotionPanel } from '../view/MotionPanel';
import { PillButton } from '../view/PillButton';
import { SkinPanel } from '../view/SkinPanel';
import { TabStrip } from '../view/TabStrip';
import { ToolButton } from '../view/ToolButton';

@Entry
@ComponentV2
struct Index {
  /** 状态栏、导航条高度（API 26 环境变量） */
  @Env(ReadonlyEnvKey.WINDOW_AVOID_AREA) avoid: window.UIEnvWindowAvoidAreaInfoVP;
  @Local info: ModelInfo = WATCH;
  @Local options: SceneOptions | null = null;
  @Local loading: boolean = true;
  @Local failed: string = '';
  @Local tab: string = '配色';
  @Local spinning: boolean = true;
  @Local exploded: boolean = false;
  @Local clockOn: boolean = false;
  @Local zoomText: string = '1.0x';
  @Local playing: boolean = true;
  @Local progress: number = 0;
  @Local duration: number = 0;
  @Local speed: number = 1;
  @Local skin: number = 0;
  @Local light: number = 0;
  @Local lightLevel: number = 1;
  @Local showInfo: boolean = false;
  private engine: StageEngine = new StageEngine();
  private started: boolean = false;
  private pending: ModelInfo | null = null;
  private frameCount: number = 0;

  @Computed
  get accent(): string {
    return this.info.id === WATCH.id ? SKINS[this.skin].accent : this.info.accent;
  }

  @Computed
  get backdrop(): string[] {
    return this.info.id === WATCH.id ? SKINS[this.skin].backdrop : this.info.backdrop;
  }

  @Computed
  get tabs(): string[] {
    return this.info.id === WATCH.id ? ['配色', '动画', '灯光'] : ['动画', '灯光'];
  }

  aboutToAppear(): void {
    this.engine.onFrame = () => this.refreshReadout();
  }

  aboutToDisappear(): void {
    this.engine.stopLoop();
    this.engine.release();
  }

  onPageShow(): void {
    this.engine.startLoop();
  }

  onPageHide(): void {
    this.engine.stopLoop();
  }

  /** 读数每 6 帧刷新一次，避免界面频繁重绘 */
  private refreshReadout(): void {
    this.frameCount++;
    if (this.frameCount % 6 !== 0 || this.loading) {
      return;
    }
    this.zoomText = this.engine.orbit.zoom().toFixed(1) + 'x';
    this.progress = this.engine.progress();
  }

  /** 加载展品：先卸下旧画面再释放旧场景，最后加载新场景 */
  private async open(info: ModelInfo): Promise<void> {
    this.loading = true;
    this.failed = '';
    this.options = null;
    this.info = info;
    this.tab = info.id === WATCH.id ? '配色' : '动画';
    await new Promise<void>((resolve: () => void) => setTimeout(resolve, 120));
    this.engine.release();
    try {
      const options = await this.engine.load(info);
      this.playing = true;
      this.speed = 1;
      this.skin = 0;
      this.exploded = false;
      this.clockOn = false;
      this.duration = this.engine.duration();
      this.options = options;
    } catch (err) {
      this.failed = (err as Error).message;
      hilog.error(0x3D01, 'Index', 'load failed: %{public}s', this.failed);
    }
    this.loading = false;
    // 加载期间又点了别的展品，以最后一次点击为准
    const next = this.pending;
    this.pending = null;
    if (next && next.id !== this.info.id) {
      this.open(next);
    }
  }

  private toggleExplode(): void {
    this.exploded = !this.exploded;
    this.engine.exploder.setExploded(this.exploded);
    if (this.exploded) {
      const view = this.info.explodeView;
      this.engine.orbit.flyTo(view[0], view[1], view[2]);
    } else {
      this.engine.orbit.reset();
    }
  }

  private setClock(on: boolean): void {
    this.clockOn = on;
    this.playing = !on;
    this.engine.setClock(on);
  }

  private togglePlay(): void {
    if (this.clockOn) {
      this.setClock(false);
      return;
    }
    this.playing = !this.playing;
    this.engine.setPlaying(this.playing);
  }

  @Builder
  infoBuilder() {
    InfoSheet({ info: this.info, accent: this.accent })
  }

  @Builder
  header() {
    Row() {
      Column({ space: 4 }) {
        Text(this.info.title).fontSize(28).fontWeight(FontWeight.Bold).fontColor('#FFFFFF')
        Text(this.info.subtitle).fontSize(12).letterSpacing(2).fontColor('#B3FFFFFF')
      }
      .alignItems(HorizontalAlign.Start)

      Blank()

      Text(this.zoomText)
        .fontSize(14)
        .fontColor('#E6FFFFFF')
        .height(44)
        .padding({ left: 14, right: 14 })
        .borderRadius(22)
        .backgroundColor('#1FFFFFFF')
        .margin({ right: 10 })

      Stack() {
        SymbolGlyph($r('sys.symbol.info_circle')).fontSize(24).fontColor(['#FFFFFF'])
      }
      .id('infoButton')
      .width(44)
      .height(44)
      .borderRadius(22)
      .systemMaterial(MaterialHelper.button())
      .backgroundColor(MaterialHelper.fallbackBg(0.12))
      .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.92 })
      .onClick(() => {
        this.showInfo = true;
      })
    }
    .width('100%')
    .padding({ left: 20, right: 20 })
  }

  @Builder
  tools() {
    Row() {
      ToolButton({
        symbol: $r('sys.symbol.a_360_degree_rotation'),
        label: '自转',
        active: this.spinning,
        accent: this.accent,
        onTap: () => {
          this.spinning = !this.spinning;
          this.engine.orbit.spinning = this.spinning;
        }
      })
      ToolButton({
        symbol: $r('sys.symbol.square_stack_3d_fill'),
        label: '拆解',
        active: this.exploded,
        accent: this.accent,
        onTap: () => this.toggleExplode()
      })
      if (this.info.id === WATCH.id) {
        ToolButton({
          symbol: $r('sys.symbol.clock'),
          label: '走时',
          active: this.clockOn,
          accent: this.accent,
          onTap: () => this.setClock(!this.clockOn)
        })
      }
      ToolButton({
        symbol: $r('sys.symbol.scope'),
        label: '复位',
        accent: this.accent,
        onTap: () => this.engine.orbit.reset()
      })
    }
    .width('92%')
    .hitTestBehavior(HitTestMode.BLOCK_HIERARCHY)
    .enabled(!this.loading && !this.failed)
  }

  @Builder
  panel() {
    Column({ space: 12 }) {
      TabStrip({
        labels: this.tabs,
        current: this.tab,
        accent: this.accent,
        onPick: (label: string) => {
          this.tab = label;
        }
      })
      Column() {
        if (this.tab === '配色') {
          SkinPanel({
            selected: this.skin,
            onPick: (index: number) => {
              this.skin = index;
              this.engine.painter.paint(SKINS[index]);
            }
          })
        } else if (this.tab === '动画') {
          MotionPanel({
            label: this.clockOn ? '真实走时中' : this.info.motion,
            playing: this.playing,
            progress: this.progress,
            duration: this.duration,
            speed: this.speed,
            accent: this.accent,
            onToggle: () => this.togglePlay(),
            onSeek: (value: number) => {
              if (this.clockOn) {
                this.setClock(false);
              }
              this.engine.seek(value);
            },
            onSpeed: (value: number) => {
              this.speed = value;
              this.engine.setSpeed(value);
            }
          })
        } else {
          LightPanel({
            selected: this.light,
            lightLevel: this.lightLevel,
            accent: this.accent,
            onPick: (index: number) => {
              this.light = index;
              this.engine.lights.setPreset(LIGHT_PRESETS[index]);
            },
            onBrightness: (value: number) => {
              this.lightLevel = value;
              this.engine.lights.setBrightness(value);
            }
          })
        }
      }
      .width('100%')
      .height(96)
      .justifyContent(FlexAlign.Center)
      .enabled(!this.loading && !this.failed)

      ModelSwitch({
        current: this.info.id,
        accent: this.accent,
        onPick: (info: ModelInfo) => {
          if (this.loading) {
            this.pending = info;
          } else if (info.id !== this.info.id) {
            this.open(info);
          }
        }
      })
    }
    .width('92%')
    .padding({ left: 16, right: 16, top: 10, bottom: 16 })
    .borderRadius(28)
    .systemMaterial(MaterialHelper.card())
    .backgroundColor(MaterialHelper.fallbackBg(0.1))
    .backgroundBlurStyle(MaterialHelper.fallbackBlur())
    // 面板上的触摸不再传给下面的手势层，拖滑条时模型不会跟着转
    .hitTestBehavior(HitTestMode.BLOCK_HIERARCHY)
  }

  build() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .radialGradient({
          center: ['50%', '38%'],
          radius: '75%',
          colors: [[this.backdrop[0], 0], [this.backdrop[1], 0.55], [this.backdrop[2], 1]]
        })

      if (this.options) {
        Component3D(this.options)
          .width('100%')
          .height('100%')
          .transition(TransitionEffect.OPACITY.animation({ duration: 400 }))
      }

      GestureLayer({ orbit: this.engine.orbit })

      if (this.loading) {
        LoadingProgress().width(48).height(48).color(this.accent)
      } else if (this.failed) {
        Column({ space: 16 }) {
          Text('加载失败：' + this.failed).fontSize(16).fontColor('#FFFFFF')
          PillButton({
            symbol: $r('sys.symbol.arrow_clockwise'),
            label: '重新加载',
            active: true,
            accent: this.accent,
            onTap: () => {
              this.open(this.info);
            }
          })
        }
      }

      Column() {
        this.header()
        Blank()
        this.tools()
        Column().height(14)
        this.panel()
      }
      .width('100%')
      .height('100%')
      .padding({ top: topInset(this.avoid) + 12, bottom: bottomInset(this.avoid) + 12 })
      .hitTestBehavior(HitTestMode.Transparent)
    }
    .width('100%')
    .height('100%')
    .bindSheet(this.showInfo!!, this.infoBuilder(), {
      detents: [SheetSize.FIT_CONTENT],
      title: { title: this.info.title, subtitle: this.info.subtitle },
      backgroundColor: '#F21A1917',
      blurStyle: BlurStyle.Thin,
      maskColor: '#66000000'
    })
    .onAppear(() => {
      // 页面首帧显示之后再加载模型
      setTimeout(() => {
        if (!this.started) {
          this.started = true;
          this.open(WATCH);
        }
      }, 100);
    })
  }
}
