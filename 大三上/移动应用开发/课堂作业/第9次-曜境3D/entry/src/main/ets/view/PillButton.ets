/**
 * 带图标的胶囊按钮，激活时用主题色填充。
 */
@ComponentV2
export struct PillButton {
  @Require @Param symbol: Resource;
  @Require @Param label: string;
  @Param active: boolean = false;
  @Param accent: string = '#E9B872';
  @Event onTap: () => void = () => {
  };

  build() {
    Row({ space: 6 }) {
      SymbolGlyph(this.symbol).fontSize(20).fontColor([this.active ? '#14110B' : '#FFFFFF'])
      Text(this.label).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.active ? '#14110B' : '#FFFFFF')
    }
    .height(44)
    .padding({ left: 18, right: 18 })
    .borderRadius(22)
    .backgroundColor(this.active ? this.accent : '#24FFFFFF')
    .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.94 })
    .onClick(() => this.onTap())
  }
}
