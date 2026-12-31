/**
 * 动画面板：播放/暂停、拖动进度、调节速度。
 */
@ComponentV2
export struct MotionPanel {
  @Require @Param label: string;
  @Require @Param playing: boolean;
  /** 播放进度 0～1 */
  @Require @Param progress: number;
  /** 动画总时长，秒 */
  @Require @Param duration: number;
  @Require @Param speed: number;
  @Require @Param accent: string;
  @Event onToggle: () => void = () => {
  };
  @Event onSeek: (value: number) => void = () => {
  };
  @Event onSpeed: (value: number) => void = () => {
  };
  private readonly speeds: number[] = [0.5, 1, 2, 4];

  build() {
    Column({ space: 12 }) {
      Row({ space: 12 }) {
        Stack() {
          SymbolGlyph(this.playing ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'))
            .fontSize(22)
            .fontColor(['#14110B'])
        }
        .id('playButton')
        .width(44)
        .height(44)
        .borderRadius(22)
        .backgroundColor(this.accent)
        .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.92 })
        .onClick(() => this.onToggle())

        Column({ space: 2 }) {
          Row() {
            Text(this.label).fontSize(15).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
            Blank()
            Text(`${(this.progress * this.duration).toFixed(1)} / ${this.duration.toFixed(1)} 秒`)
              .fontSize(13)
              .fontColor('#B3FFFFFF')
          }
          .width('100%')

          Slider({ value: this.progress, min: 0, max: 1, step: 0.002 })
            .width('100%')
            .height(26)
            .trackThickness(4)
            .selectedColor(this.accent)
            .trackColor('#33FFFFFF')
            .blockColor('#FFFFFF')
            .onChange((value: number, mode: SliderChangeMode) => {
              if (mode !== SliderChangeMode.End) {
                this.onSeek(value);
              }
            })
        }
        .layoutWeight(1)
      }
      .width('100%')

      Row({ space: 8 }) {
        ForEach(this.speeds, (value: number) => {
          Text(`${value}x`)
            .layoutWeight(1)
            .height(36)
            .textAlign(TextAlign.Center)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.speed === value ? this.accent : '#FFFFFF')
            .borderRadius(18)
            .backgroundColor(this.speed === value ? '#2EFFFFFF' : '#14FFFFFF')
            .onClick(() => this.onSpeed(value))
        }, (value: number) => value.toString())
      }
      .width('100%')
    }
    .width('100%')
  }
}
