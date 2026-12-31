/**
 * 全局背景：当前歌曲封面放大 + 强模糊铺满屏幕，再压一层渐变暗纱，让整个界面带上封面的色调。
 * 性能：封面只按 48×48 解码（放大本身就是一层模糊），整层 renderGroup 缓存成一张位图，
 * 上面的列表滚动、粒子动画不会让它重复模糊。没有封面时用主题色的两团光晕代替。
 */
import { Song, hsv, hex } from '../model/Song';

@ComponentV2
export struct Backdrop {
  @Param song: Song | undefined = undefined;

  build() {
    Stack() {
      if (this.song !== undefined && this.song.d.cover) {
        // 有封面：用封面图本身当背景
        Image(`file://${this.song.d.cover}`)
          .width('100%').height('100%')
          .objectFit(ImageFit.Cover)
          // 只按 48×48 解码：背景反正要放大并模糊，小图省内存也更快
          .sourceSize({ width: 48, height: 48 })
          .syncLoad(true)   // 48px 小图同步解码，换页不闪
          .interpolation(ImageInterpolation.High)
          // 强模糊 40 + 放大 1.25 倍：去掉图案细节、只留色调，放大还能避免模糊后边缘透出黑边
          .blur(40)
          .scale({ x: 1.25, y: 1.25 })
          .opacity(0.9)
          .transition(TransitionEffect.OPACITY.animation({ duration: 600 }))
      } else {
        // 无封面：主题色光晕
        Column().width('100%').height('100%')
          .radialGradient({
            // 左上角的主题色光晕（亮度 0.55）
            center: ['20%', '15%'], radius: '70%',
            colors: [[hex(hsv(this.song?.d.hue ?? 30, 0.6, 0.55)), 0], ['#000B0A0F', 1]]
          })
        Column().width('100%').height('100%')
          .radialGradient({
            // 右下角偏移 40° 色相的第二团光晕（亮度更低 0.4），让背景有冷暖层次
            center: ['90%', '70%'], radius: '60%',
            colors: [[hex(hsv(((this.song?.d.hue ?? 30) + 40) % 360, 0.6, 0.4)), 0], ['#000B0A0F', 1]]
          })
      }
      // 暗纱：上面轻、下面重，保证文字可读又留住封面颜色
      Column().width('100%').height('100%')
        .linearGradient({
          angle: 180,
          // 暗纱透明度：顶部 0.42、中段 0.62、底部 0.86；底部要放控制卡和导航，需要更暗保证可读
          colors: [['rgba(11,10,15,0.42)', 0], ['rgba(11,10,15,0.62)', 0.45], ['rgba(11,10,15,0.86)', 1]]
        })
    }
    .width('100%').height('100%')
    .backgroundColor('#0B0A0F')
    // 整个背景渲染成一张缓存位图，列表滚动、粒子动画时不必重新计算模糊
    .renderGroup(true)
    // 纯装饰层，不拦截任何触摸
    .hitTestBehavior(HitTestMode.None)
    .clip(true)
  }
}
