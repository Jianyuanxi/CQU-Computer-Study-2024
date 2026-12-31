import { LIGHT_PRESETS, LightPreset } from '../engine/LightRig';

/**
 * 灯光面板：三种布光方案 + 亮度滑条。
 */
@ComponentV2
export struct LightPanel {
  @Require @Param selected: number;
  @Require @Param lightLevel: number;
  @Require @Param accent: string;
  @Event onPick: (index: number) => void = () => {
  };
  @Event onBrightness: (value: number) => void = () => {
  };

  build() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        ForEach(LIGHT_PRESETS, (preset: LightPreset, index: number) => {
          Row({ space: 6 }) {
            SymbolGlyph(preset.symbol).fontSize(18).fontColor([this.selected === index ? this.accent : '#FFFFFF'])
            Text(preset.name)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.selected === index ? this.accent : '#FFFFFF')
          }
          .layoutWeight(1)
          .height(40)
          .justifyContent(FlexAlign.Center)
          .borderRadius(20)
          .backgroundColor(this.selected === index ? '#2EFFFFFF' : '#14FFFFFF')
          .onClick(() => this.onPick(index))
        }, (preset: LightPreset) => preset.name)
      }
      .width('100%')

      Row({ space: 10 }) {
        Text('亮度').fontSize(14).fontColor('#FFFFFF')
        Slider({ value: this.lightLevel, min: 0.2, max: 2, step: 0.05 })
          .layoutWeight(1)
          .trackThickness(4)
          .selectedColor(this.accent)
          .trackColor('#33FFFFFF')
          .blockColor('#FFFFFF')
          .onChange((value: number) => this.onBrightness(value))
        Text(`${Math.round(this.lightLevel * 100)}%`)
          .width(46)
          .fontSize(14)
          .textAlign(TextAlign.End)
          .fontColor('#B3FFFFFF')
      }
      .width('100%')
      .height(44)
    }
    .width('100%')
  }
}
