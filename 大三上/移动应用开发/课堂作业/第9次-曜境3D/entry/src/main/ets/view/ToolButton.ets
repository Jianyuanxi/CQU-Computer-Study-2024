import { MaterialHelper } from '../common/Material';

/**
 * 圆形工具按钮：图标在上、文字在下，激活时用主题色填充。
 */
@ComponentV2
export struct ToolButton {
  @Require @Param symbol: Resource;
  @Require @Param label: string;
  @Param active: boolean = false;
  @Require @Param accent: string;
  @Event onTap: () => void = () => {
  };

  build() {
    Column({ space: 6 }) {
      Stack() {
        SymbolGlyph(this.symbol)
          .fontSize(24)
          .fontColor([this.active ? '#14110B' : '#FFFFFF'])
      }
      .width(52)
      .height(52)
      .borderRadius(26)
      .systemMaterial(this.active ? undefined : MaterialHelper.button())
      .backgroundColor(this.active ? this.accent : MaterialHelper.fallbackBg(0.14))
      .animation({ duration: 200, curve: Curve.EaseOut })

      Text(this.label).fontSize(13).fontColor('#E6FFFFFF')
    }
    .layoutWeight(1)
    .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.92 })
    .onClick(() => this.onTap())
  }
}
