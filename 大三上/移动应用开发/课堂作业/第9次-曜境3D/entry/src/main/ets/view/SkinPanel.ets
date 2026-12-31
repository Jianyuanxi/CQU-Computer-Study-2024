import { SKINS, WatchSkin } from '../model/WatchSkin';

/**
 * 配色面板：四个等分的色块，选中的带描边。
 */
@ComponentV2
export struct SkinPanel {
  @Require @Param selected: number;
  @Event onPick: (index: number) => void = () => {
  };

  build() {
    Row() {
      ForEach(SKINS, (skin: WatchSkin, index: number) => {
        Column({ space: 8 }) {
          Stack() {
            Circle().width(42).height(42).fill(skin.accent)
          }
          .width(54)
          .height(54)
          .borderRadius(27)
          .border({ width: 2, color: this.selected === index ? skin.accent : '#00FFFFFF' })
          .animation({ duration: 200 })

          Text(skin.name).fontSize(13).fontColor(this.selected === index ? skin.accent : '#E6FFFFFF')
        }
        .layoutWeight(1)
        .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.92 })
        .onClick(() => this.onPick(index))
      }, (skin: WatchSkin) => skin.name)
    }
    .width('100%')
  }
}
