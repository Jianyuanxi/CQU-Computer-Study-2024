import { mediaquery, window } from '@kit.ArkUI';
import {
  BG_COLORS,
  DEFAULT_TEXT,
  K_BG_COLOR,
  K_BOLD,
  K_FONT_SIZE,
  K_RTL,
  K_SAFE_BOTTOM,
  K_SAFE_TOP,
  K_SPEED,
  K_TEXT,
  K_TEXT_COLOR,
  TEXT_COLORS
} from '../model/Settings';
import { saveSettings, SettingsSnapshot } from '../model/SettingsPersistence';
import { MarqueeText } from '../view/MarqueeText';

const ACCENT: string = '#FF4F64';
const NIGHT: string = '#0B1020';
const INK: string = '#151927';
const MUTED: string = '#696D7B';
const PAPER: string = '#F4F5FA';
const LINE: string = '#E1E3EA';

@Entry
@Component
struct Index {
  @StorageLink(K_TEXT) @Watch('persistSettings') private text: string = DEFAULT_TEXT;
  @StorageLink(K_FONT_SIZE) @Watch('persistSettings') private fontSize: number = 48;
  @StorageLink(K_SPEED) @Watch('persistSettings') private speed: number = 120;
  @StorageLink(K_TEXT_COLOR) @Watch('persistSettings') private textColor: string = '#FFFFFF';
  @StorageLink(K_BG_COLOR) @Watch('persistSettings') private bgColor: string = '#000000';
  @StorageLink(K_RTL) @Watch('persistSettings') private rightToLeft: boolean = true;
  @StorageLink(K_BOLD) @Watch('persistSettings') private bold: boolean = false;
  @StorageLink(K_SAFE_TOP) private safeTop: number = 0;
  @StorageLink(K_SAFE_BOTTOM) private safeBottom: number = 0;
  @State @Watch('onOrientationChange') private isLandscape: boolean = false;
  @State private immersive: boolean = false;

  private listener: mediaquery.MediaQueryListener = mediaquery.matchMediaSync('(orientation: landscape)');
  private persistTimer: number = -1;

  private currentSettings(): SettingsSnapshot {
    return {
      text: this.text,
      fontSize: this.fontSize,
      speed: this.speed,
      textColor: this.textColor,
      bgColor: this.bgColor,
      rightToLeft: this.rightToLeft,
      bold: this.bold
    };
  }

  private persistSettings(): void {
    if (this.persistTimer !== -1) {
      clearTimeout(this.persistTimer);
    }
    this.persistTimer = setTimeout((): void => {
      this.persistTimer = -1;
      void saveSettings(getContext(this), this.currentSettings());
    }, 180);
  }

  aboutToAppear(): void {
    this.listener = mediaquery.matchMediaSync('(orientation: landscape)');
    this.listener.on('change', (res: mediaquery.MediaQueryResult): void => {
      this.isLandscape = res.matches;
    });
    this.isLandscape = this.listener.matches;
    this.updateKeepScreenOn();
  }

  aboutToDisappear(): void {
    this.listener.off('change');
    if (this.persistTimer !== -1) {
      clearTimeout(this.persistTimer);
      this.persistTimer = -1;
      void saveSettings(getContext(this), this.currentSettings());
    }
    window.getLastWindow(getContext(this)).then((currentWindow: window.Window): void => {
      currentWindow.setWindowKeepScreenOn(false);
      currentWindow.setWindowSystemBarEnable(['status', 'navigation']);
    });
  }

  private onOrientationChange(): void {
    this.updateKeepScreenOn();
    if (!this.isLandscape && this.immersive) {
      this.immersive = false;
      this.applyImmersive();
    }
  }

  private updateKeepScreenOn(): void {
    window.getLastWindow(getContext(this)).then((currentWindow: window.Window): void => {
      currentWindow.setWindowKeepScreenOn(this.isLandscape);
    });
  }

  private applyImmersive(): void {
    window.getLastWindow(getContext(this)).then((currentWindow: window.Window): void => {
      currentWindow.setWindowSystemBarEnable(this.immersive ? [] : ['status', 'navigation']);
    });
  }

  @Builder
  private colorPicker(label: string, colors: string[], isTextPicker: boolean): void {
    Column({ space: 10 }) {
      Text(label)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(INK)
        .width('100%')

      Row({ space: 8 }) {
        ForEach(colors, (color: string): void => {
          Stack() {
            Row()
              .width(28)
              .height(28)
              .backgroundColor(color)
              .borderRadius(14)
              .border({ width: 1, color: color === '#FFFFFF' ? '#B9BCC6' : color })
          }
          .width(44)
          .height(44)
          .borderRadius(22)
          .border({
            width: (isTextPicker ? this.textColor : this.bgColor) === color ? 2 : 0,
            color: ACCENT
          })
          .alignContent(Alignment.Center)
          .onClick((): void => {
            if (isTextPicker) {
              this.textColor = color;
            } else {
              this.bgColor = color;
            }
          })
        }, (color: string): string => color)
      }
      .width('100%')
    }
    .width('100%')
  }

  @Builder
  private sliderRow(label: string, isFontSize: boolean): void {
    Column({ space: 6 }) {
      Row() {
        Text(label)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(INK)
          .layoutWeight(1)
        Text(isFontSize ? `${this.fontSize} fp` : `${this.speed} vp/s`)
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(ACCENT)
      }
      .width('100%')

      Slider({
        value: isFontSize ? this.fontSize : this.speed,
        min: isFontSize ? 16 : 30,
        max: isFontSize ? 120 : 400,
        step: isFontSize ? 2 : 10
      })
        .width('100%')
        .selectedColor(ACCENT)
        .trackColor('#D5D8E2')
        .blockColor(NIGHT)
        .onChange((newValue: number): void => {
          if (isFontSize) {
            this.fontSize = newValue;
          } else {
            this.speed = newValue;
          }
        })
    }
    .width('100%')
  }

  @Builder
  private portraitView(): void {
    Column() {
      Scroll() {
        Column({ space: 16 }) {
          Row({ space: 12 }) {
            Row()
              .width(10)
              .height(38)
              .backgroundColor(ACCENT)
              .borderRadius(5)
            Column({ space: 1 }) {
              Text('流光')
                .fontSize(30)
                .fontWeight(FontWeight.Bold)
                .fontColor('#FFFFFF')
                .width('100%')
              Text('走马灯编辑器')
                .fontSize(14)
                .fontColor('#B8BDCD')
                .width('100%')
            }
            .layoutWeight(1)
          }
          .width('100%')
          .margin({ bottom: 4 })

          Column({ space: 10 }) {
            Row() {
              Text('播报文案')
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor(INK)
                .layoutWeight(1)
              Text(`${this.text.length} 字`)
                .fontSize(13)
                .fontColor(MUTED)
            }
            .width('100%')

            TextArea({ text: this.text, placeholder: '输入要滚动显示的内容' })
              .width('100%')
              .height(82)
              .fontSize(17)
              .fontColor(INK)
              .placeholderColor('#8B8F9B')
              .caretColor(ACCENT)
              .backgroundColor(PAPER)
              .borderRadius(12)
              .padding(14)
              .onChange((value: string): void => {
                this.text = value;
              })
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(16)

          Column({ space: 10 }) {
            Row() {
              Text('实时预览')
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor('#FFFFFF')
                .layoutWeight(1)
              Text('横屏自动播放')
                .fontSize(12)
                .fontColor('#B8BDCD')
            }
            .width('100%')

            MarqueeText({
              text: this.text,
              fontSize: this.fontSize,
              speed: this.speed,
              textColor: this.textColor,
              bgColor: this.bgColor,
              rightToLeft: this.rightToLeft,
              bold: this.bold
            })
              .width('100%')
              .height(112)
              .borderRadius(12)
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#151B2F')
          .borderRadius(16)

          Column({ space: 20 }) {
            Text('显示调校')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(INK)
              .width('100%')

            this.sliderRow('字号', true)
            this.sliderRow('速度', false)

            Divider().color(LINE).strokeWidth(1)

            Column({ space: 14 }) {
              this.colorPicker('文字颜色', TEXT_COLORS, true)
              this.colorPicker('背景颜色', BG_COLORS, false)
            }
            .width('100%')

            Divider().color(LINE).strokeWidth(1)

            Column({ space: 10 }) {
              Text('滚动方向')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(INK)
                .width('100%')
              Row() {
                Button('向左')
                  .layoutWeight(1)
                  .height(44)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.rightToLeft ? '#FFFFFF' : INK)
                  .backgroundColor(this.rightToLeft ? ACCENT : '#ECEEF4')
                  .borderRadius({ topLeft: 12, bottomLeft: 12, topRight: 0, bottomRight: 0 })
                  .onClick((): void => {
                    this.rightToLeft = true;
                  })
                Button('向右')
                  .layoutWeight(1)
                  .height(44)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.rightToLeft ? INK : '#FFFFFF')
                  .backgroundColor(this.rightToLeft ? '#ECEEF4' : ACCENT)
                  .borderRadius({ topLeft: 0, bottomLeft: 0, topRight: 12, bottomRight: 12 })
                  .onClick((): void => {
                    this.rightToLeft = false;
                  })
              }
              .width('100%')
            }
            .width('100%')

            Row() {
              Column({ space: 3 }) {
                Text('粗体显示')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(INK)
                  .width('100%')
                Text('增强远距离辨识度')
                  .fontSize(12)
                  .fontColor(MUTED)
                  .width('100%')
              }
              .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.bold })
                .selectedColor(ACCENT)
                .onChange((isOn: boolean): void => {
                  this.bold = isOn;
                })
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(16)

          Text('旋转设备至横屏，轻触画面进入沉浸播放')
            .fontSize(13)
            .fontColor('#B8BDCD')
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ top: 2, bottom: 6 })
        }
        .width('100%')
        .constraintSize({ maxWidth: 720 })
        .padding({ left: 18, right: 18, top: 20, bottom: 20 })
      }
      .width('100%')
      .layoutWeight(1)
      .scrollable(ScrollDirection.Vertical)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(NIGHT)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .padding({ top: this.safeTop, bottom: this.safeBottom })
  }

  @Builder
  private landscapeView(): void {
    Stack({ alignContent: Alignment.TopEnd }) {
      MarqueeText({
        text: this.text,
        fontSize: this.fontSize,
        speed: this.speed,
        textColor: this.textColor,
        bgColor: this.bgColor,
        rightToLeft: this.rightToLeft,
        bold: this.bold
      })
        .width('100%')
        .height('100%')

      if (!this.immersive) {
        Row({ space: 8 }) {
          Row()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(ACCENT)
          Text('轻触进入全屏 · 旋转回竖屏编辑')
            .fontSize(14)
            .fontColor('#FFFFFF')
        }
        .backgroundColor('#D9151B2F')
        .borderRadius(12)
        .padding({ left: 14, right: 14, top: 10, bottom: 10 })
        .margin({ top: this.safeTop + 16, right: 16, bottom: 16, left: 16 })
      }
    }
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM],
      [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM, SafeAreaEdge.START, SafeAreaEdge.END])
    .onClick((): void => {
      this.immersive = !this.immersive;
      this.applyImmersive();
    })
  }

  build(): void {
    if (this.isLandscape) {
      this.landscapeView();
    } else {
      this.portraitView();
    }
  }
}
