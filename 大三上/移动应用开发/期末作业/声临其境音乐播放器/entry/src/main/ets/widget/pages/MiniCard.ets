/**
 * 2×2 桌面卡片：封面铺满 + 底部渐暗，左下歌名歌手，右下播放/暂停。
 * 点按钮发 call 事件给 EntryAbility 直接控制播放（不打开应用）；点其他地方打开应用。
 */
// 卡片页面的状态存储：EntryFormAbility 用 updateForm 推送数据，这里按 key 自动同步到下面的 @LocalStorageProp
let miniStorage: LocalStorage = new LocalStorage();

@Entry(miniStorage)
@Component
struct MiniCard {
  // 以下 6 项都由 model/CardSync 写入：歌名、歌手、是否播放、封面（formImages 的名字）、主题色、深色底
  @LocalStorageProp('title') title: string = '声临其境';
  @LocalStorageProp('artist') artist: string = '点一首歌开始播放';
  @LocalStorageProp('playing') playing: boolean = false;
  @LocalStorageProp('img') img: string = '';
  @LocalStorageProp('accent') accent: string = '#F5C27A';
  @LocalStorageProp('deep') deep: string = '#2A1E10';

  build() {
    // 三层叠放：封面 / 底部渐暗 / 文字与按钮，整体对齐左下
    Stack({ alignContent: Alignment.BottomStart }) {
      // 封面；没有封面时用主题色渐变
      if (this.img) {
        Image(this.img).width('100%').height('100%').objectFit(ImageFit.Cover)
      } else {
        Column().width('100%').height('100%')
          .linearGradient({ angle: 150, colors: [[this.accent, 0], [this.deep, 1]] })
      }
      // 底部渐暗，保证文字看得清
      Column().width('100%').height('100%')
        // 从 30% 高度处开始由透明渐变为 85% 黑（0xD9），保证白字在亮封面上也清楚
        .linearGradient({ angle: 180, colors: [['#00000000', 0.3], ['#D9000000', 1]] })
      Row() {
        Column({ space: 2 }) {
          Text(this.title).fontSize(15).fontWeight(FontWeight.Bold).fontColor(Color.White)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.artist).fontSize(11).fontColor('#C8FFFFFF').maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        // 播放/暂停按钮：40×40 主题色圆，图标随 playing 切换
        Stack() {
          Image(this.playing ? $r('app.media.ic_pause') : $r('app.media.ic_play'))
            .width(18).height(18).fillColor('#14110C')
        }
        .width(40).height(40).borderRadius(20).backgroundColor(this.accent)
        .shadow({ radius: 12, color: '#66000000', offsetY: 3 })
        .onClick(() => {
          // call 事件：不拉起应用界面，直接在后台调用 EntryAbility 里注册的 toggle 方法
          postCardAction(this, { action: 'call', abilityName: 'EntryAbility', params: { method: 'toggle' } });
        })
      }.width('100%').padding({ left: 12, right: 10, bottom: 10 })
    }
    .width('100%').height('100%')
    .onClick(() => {
      // router 事件：点卡片其他区域，拉起应用主界面
      postCardAction(this, { action: 'router', abilityName: 'EntryAbility', params: {} });
    })
  }
}
