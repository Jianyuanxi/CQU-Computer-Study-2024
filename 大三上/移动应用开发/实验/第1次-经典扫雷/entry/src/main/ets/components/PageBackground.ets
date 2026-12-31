import { SafeArea } from '../common/SafeArea';
/**
 * 页面渐变背景。扩展到状态栏和导航条区域（沉浸式），内容仍留在安全区内。
 */
@ComponentV2
export struct PageBackground {
  build() {
    Column()
      .width('100%')
      .height('100%')
      .linearGradient({
        angle: 180,
        colors: [[$r('app.color.bg_top'), 0], [$r('app.color.bg_bottom'), 0.45], [$r('app.color.bg_bottom'), 1]]
      })
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}

/** 通用顶部栏：返回按钮 + 标题 */
@ComponentV2
export struct TopBar {
  @Param title: string = '';
  @Event onBack: () => void = () => {};

  build() {
    Row() {
      Button({ type: ButtonType.Circle }) {
        Text('‹').fontSize(28).fontColor($r('app.color.text_primary')).margin({ bottom: 3 })
      }
      .width(40)
      .height(40)
      .backgroundColor($r('app.color.card_bg'))
      .onClick(() => this.onBack())

      Text(this.title)
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .margin({ left: 12 })
        .layoutWeight(1)
    }
    .width('100%')
    .height(56)
    .padding({ left: 16, right: 16 })
    .margin({ top: SafeArea.instance.top })
  }
}
