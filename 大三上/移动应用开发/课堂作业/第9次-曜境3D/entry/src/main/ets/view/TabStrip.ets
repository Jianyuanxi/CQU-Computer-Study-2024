/**
 * 面板页签：选中项文字用主题色，下方有短横线。
 */
@ComponentV2
export struct TabStrip {
  @Require @Param labels: string[];
  @Require @Param current: string;
  @Require @Param accent: string;
  @Event onPick: (label: string) => void = () => {
  };

  build() {
    Row() {
      ForEach(this.labels, (label: string) => {
        Column({ space: 5 }) {
          Text(label)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.current === label ? this.accent : '#B3FFFFFF')
          Row()
            .width(18)
            .height(3)
            .borderRadius(2)
            .backgroundColor(this.current === label ? this.accent : '#00FFFFFF')
        }
        .layoutWeight(1)
        .height(34)
        .justifyContent(FlexAlign.Center)
        .onClick(() => this.onPick(label))
      }, (label: string) => label)
    }
    .width('100%')
  }
}
