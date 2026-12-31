import { window } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { THEMES } from '../common/Settings';

const TICK_MS: number = 20;

@Entry
@Component
struct Prompter {
  @StorageLink('script') script: string = '';
  @StorageLink('fontSize') fontSize: number = 40;
  @StorageLink('speed') speed: number = 50;
  @StorageLink('themeIdx') themeIdx: number = 0;
  @StorageLink('mirror') mirror: boolean = false;
  @StorageProp('orient') orient: number = 0;
  @State playing: boolean = false;
  @State countdown: number = 0;
  @State progress: number = 0;
  @State viewW: number = 0;
  @State viewH: number = 0;
  private contentH: number = 0;
  private scroller: Scroller = new Scroller();
  private timer: number = -1;
  private cdTimer: number = -1;
  private win: window.Window | undefined = undefined;

  aboutToAppear(): void {
    this.enterFullScreen();
    this.startCountdown();
  }

  aboutToDisappear(): void {
    this.stopScroll();
    clearInterval(this.cdTimer);
    this.exitFullScreen();
  }

  // 全屏工作模式：沉浸式布局、隐藏状态栏和导航条、屏幕常亮、按设置锁定方向
  async enterFullScreen(): Promise<void> {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      this.win = await window.getLastWindow(ctx);
      await this.win.setWindowLayoutFullScreen(true);
      await this.win.setSpecificSystemBarEnabled('status', false);
      await this.win.setSpecificSystemBarEnabled('navigationIndicator', false);
      await this.win.setWindowKeepScreenOn(true);
      const orientations: window.Orientation[] = [
        window.Orientation.AUTO_ROTATION_RESTRICTED, window.Orientation.PORTRAIT, window.Orientation.LANDSCAPE
      ];
      await this.win.setPreferredOrientation(orientations[this.orient]);
    } catch (e) {
      console.error('enterFullScreen failed: ' + JSON.stringify(e));
    }
  }

  async exitFullScreen(): Promise<void> {
    const w = this.win;
    if (!w) {
      return;
    }
    try {
      await w.setWindowLayoutFullScreen(false);
      await w.setSpecificSystemBarEnabled('status', true);
      await w.setSpecificSystemBarEnabled('navigationIndicator', true);
      await w.setWindowKeepScreenOn(false);
      await w.setPreferredOrientation(window.Orientation.AUTO_ROTATION_RESTRICTED);
    } catch (e) {
      console.error('exitFullScreen failed: ' + JSON.stringify(e));
    }
  }

  startCountdown(): void {
    this.stopScroll();
    clearInterval(this.cdTimer);
    this.countdown = 3;
    this.cdTimer = setInterval(() => {
      this.countdown--;
      if (this.countdown <= 0) {
        clearInterval(this.cdTimer);
        this.startScroll();
      }
    }, 1000);
  }

  // 自动滚动：定时器按 速度(vp/秒) 逐帧推进
  startScroll(): void {
    this.stopScroll();
    if (this.scroller.isAtEnd()) {
      this.scroller.scrollTo({ xOffset: 0, yOffset: 0 });
    }
    this.playing = true;
    this.timer = setInterval(() => {
      this.scroller.scrollBy(0, this.speed * TICK_MS / 1000);
      if (this.scroller.isAtEnd()) {
        this.stopScroll();
      }
    }, TICK_MS);
  }

  stopScroll(): void {
    if (this.timer !== -1) {
      clearInterval(this.timer);
      this.timer = -1;
    }
    this.playing = false;
  }

  toggle(): void {
    if (this.countdown > 0) {
      return;
    }
    if (this.playing) {
      this.stopScroll();
    } else {
      this.startScroll();
    }
  }

  restart(): void {
    this.scroller.scrollTo({ xOffset: 0, yOffset: 0 });
    this.startCountdown();
  }

  updateProgress(): void {
    const y = this.scroller.currentOffset().yOffset;
    const max = this.contentH - this.viewH;
    this.progress = max > 0 ? Math.min(1, Math.max(0, y / max)) : 0;
  }

  @Builder
  CtrlButton(label: string, action: () => void) {
    Button(label)
      .fontSize(13)
      .height(36)
      .padding({ left: 10, right: 10 })
      .margin(3)
      .backgroundColor('#99333333')
      .fontColor(Color.White)
      .onClick(action)
  }

  build() {
    Stack() {
      Scroll(this.scroller) {
        Column() {
          Text(this.script)
            .fontSize(this.fontSize)
            .fontColor(THEMES[this.themeIdx].text)
            .lineHeight(this.fontSize * 1.6)
            .width('100%')
            .padding({ left: 32, right: 32, top: this.viewH * 0.35, bottom: this.viewH * 0.65 })
        }
        .scale({ x: this.mirror ? -1 : 1 })
        .onAreaChange((oldValue: Area, newValue: Area) => {
          this.contentH = Number(newValue.height);
        })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.None)
      .onDidScroll(() => this.updateProgress())
      .onClick(() => this.toggle())

      // 阅读参考线
      Row()
        .width('100%')
        .height(2)
        .backgroundColor('#88FF5252')
        .position({ x: 0, y: this.viewH * 0.35 })
        .hitTestBehavior(HitTestMode.None)

      Progress({ value: this.progress * 100, total: 100, type: ProgressType.Linear })
        .width('100%')
        .color('#FF6D00')
        .position({ x: 0, y: 0 })
        .hitTestBehavior(HitTestMode.None)

      if (this.countdown > 0) {
        Text(`${this.countdown}`)
          .fontSize(120)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FF5252')
          .hitTestBehavior(HitTestMode.None)
      }

      if (!this.playing && this.countdown <= 0) {
        Column({ space: 6 }) {
          Text(`速度 ${this.speed}  ·  字号 ${this.fontSize}  ·  进度 ${Math.round(this.progress * 100)}%  ·  轻触屏幕暂停/继续`)
            .fontSize(12)
            .fontColor('#DDDDDD')
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center }) {
            this.CtrlButton('返回', () => this.getUIContext().getRouter().back())
            this.CtrlButton('重来', () => this.restart())
            this.CtrlButton('减速', () => {
              this.speed = Math.max(10, this.speed - 10);
            })
            this.CtrlButton('播放', () => this.toggle())
            this.CtrlButton('加速', () => {
              this.speed = Math.min(200, this.speed + 10);
            })
            this.CtrlButton('A-', () => {
              this.fontSize = Math.max(20, this.fontSize - 4);
            })
            this.CtrlButton('A+', () => {
              this.fontSize = Math.min(80, this.fontSize + 4);
            })
            this.CtrlButton('镜像', () => {
              this.mirror = !this.mirror;
            })
          }
        }
        .width('100%')
        .padding(10)
        .backgroundColor('#AA000000')
        .position({ x: 0, y: this.viewH - (this.viewW > this.viewH ? 84 : 132) })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(THEMES[this.themeIdx].bg)
    .onAreaChange((oldValue: Area, newValue: Area) => {
      this.viewW = Number(newValue.width);
      this.viewH = Number(newValue.height);
    })
  }
}
