const storage: LocalStorage = new LocalStorage();

@Entry(storage)
@Component
struct WidgetCard {
  @LocalStorageProp('title') title: string = '还没有倒计时';
  @LocalStorageProp('days') days: string = '--';
  @LocalStorageProp('date') date: string = '';

  build() {
    Column({ space: 4 }) {
      Text('日期助手').fontSize(12).fontColor('#CCFFFFFF')
      Text(this.title).fontSize(15).fontColor(Color.White).maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Row({ space: 4 }) {
        Text(this.days).fontSize(36).fontWeight(FontWeight.Bold).fontColor(Color.White)
        Text('天').fontSize(14).fontColor(Color.White).margin({ bottom: 6 })
      }.alignItems(VerticalAlign.Bottom)
      Text(this.date).fontSize(11).fontColor('#CCFFFFFF')
    }
    .width('100%')
    .height('100%')
    .padding(14)
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Center)
    .linearGradient({ angle: 135, colors: [['#3F6FE0', 0], ['#7B5CE0', 1]] })
    .onClick(() => {
      postCardAction(this, { action: 'router', abilityName: 'EntryAbility' });
    })
  }
}
