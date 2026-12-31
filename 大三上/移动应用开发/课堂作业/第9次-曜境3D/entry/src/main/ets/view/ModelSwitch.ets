import { MODELS, ModelInfo } from '../model/ModelInfo';

/**
 * 展品切换条：选中的一项用主题色填充。
 */
@ComponentV2
export struct ModelSwitch {
  @Require @Param current: string;
  @Require @Param accent: string;
  @Event onPick: (info: ModelInfo) => void = () => {
  };

  build() {
    Row() {
      ForEach(MODELS, (info: ModelInfo) => {
        Row({ space: 8 }) {
          SymbolGlyph(info.symbol).fontSize(20).fontColor([this.current === info.id ? '#14110B' : '#FFFFFF'])
          Text(info.tab)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.current === info.id ? '#14110B' : '#FFFFFF')
        }
        .layoutWeight(1)
        .height(44)
        .justifyContent(FlexAlign.Center)
        .borderRadius(22)
        .backgroundColor(this.current === info.id ? this.accent : '#00FFFFFF')
        .animation({ duration: 220, curve: Curve.EaseOut })
        .onClick(() => this.onPick(info))
      }, (info: ModelInfo) => info.id)
    }
    .width('100%')
    .padding(4)
    .borderRadius(26)
    .backgroundColor('#1FFFFFFF')
  }
}
