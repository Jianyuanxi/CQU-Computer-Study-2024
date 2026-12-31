/**
 * 2×4 桌面卡片：底色是封面主题色渐变，左边方形封面，右边歌名、歌手和上一首/播放/下一首。
 * 三个按钮发 call 事件给 EntryAbility 控制播放；点其他地方打开应用。
 */
// 卡片页面的状态存储，数据由 CardSync 经 updateForm 推送
let wideStorage: LocalStorage = new LocalStorage();

@Entry(wideStorage)
@Component
struct WideCard {
  // 歌名、歌手、是否播放、封面、主题色、深色底（含义同 MiniCard）
  @LocalStorageProp('title') title: string = '声临其境';
  @LocalStorageProp('artist') artist: string = '点一首歌开始播放';
  @LocalStorageProp('playing') playing: boolean = false;
  @LocalStorageProp('img') img: string = '';
  @LocalStorageProp('accent') accent: string = '#F5C27A';
  @LocalStorageProp('deep') deep: string = '#2A1E10';

  /** 卡片上的圆形按钮，点击通过 postCardAction 调用应用里的播放控制 */
  @Builder
  btn(side: number, size: number, filled: boolean, method: string) {
    Stack() {
      // 图标在 builder 内按状态取：@Builder 按值传参不会随状态刷新
      Image(method === 'prev' ? $r('app.media.ic_prev') : method === 'next' ? $r('app.media.ic_next') :
        (this.playing ? $r('app.media.ic_pause') : $r('app.media.ic_play'))).width(size).height(size).fillColor(filled ? '#14110C' : Color.White)
    }
    // side 是圆按钮直径，size 是图标尺寸；filled 的主按钮用主题色实心，其余用 13% 白的半透明底
    .width(side).height(side).borderRadius(side / 2)
    .backgroundColor(filled ? this.accent : '#22FFFFFF')
    .onClick(() => {
      // method 取 prev / toggle / next，对应 EntryAbility 里注册的三个 callee 方法
      postCardAction(this, { action: 'call', abilityName: 'EntryAbility', params: { method: method } });
    })
  }

  build() {
    // 左：方形封面；右：文字 + 三个按钮
    Row({ space: 14 }) {
      Stack() {
        if (this.img) {
          Image(this.img).width('100%').height('100%').objectFit(ImageFit.Cover)
        } else {
          Image($r('app.media.ic_wave')).width(36).height(36).fillColor(this.accent)
        }
      }
      // 封面高度铺满、宽度 = 高度（aspectRatio 1），保持正方形
      .height('100%').aspectRatio(1).borderRadius(16).clip(true)
      .backgroundColor('#33000000')
      .border({ width: 1, color: '#33FFFFFF', radius: 16 })

      Column() {
        Text(this.title).fontSize(17).fontWeight(FontWeight.Bold).fontColor(Color.White)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.artist).fontSize(12).fontColor('#C8FFFFFF').maxLines(1).margin({ top: 2 })
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        // 把按钮行顶到底部
        Blank()
        Row() {
          this.btn(36, 18, false, 'prev')
          // 中间的播放/暂停按钮比两侧略大（44 vs 36）并填色，突出主操作
          this.btn(44, 20, true, 'toggle')
          this.btn(36, 18, false, 'next')
        }.width('100%').justifyContent(FlexAlign.SpaceBetween)
      }
      .layoutWeight(1).height('100%').alignItems(HorizontalAlign.Start)
    }
    .width('100%').height('100%').padding(12)
    // 背景：封面主题深色 -> 近黑，斜向渐变
    .linearGradient({ angle: 135, colors: [[this.deep, 0], ['#14110C', 1]] })
    .onClick(() => {
      // 点卡片空白处打开应用
      postCardAction(this, { action: 'router', abilityName: 'EntryAbility', params: {} });
    })
  }
}
