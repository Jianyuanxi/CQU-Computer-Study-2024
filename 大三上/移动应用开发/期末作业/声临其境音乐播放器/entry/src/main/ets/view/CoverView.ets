/** 封面：有图片就显示（按显示尺寸解码，列表几百首也不卡），没有就用主题色渐变 + 首字 */
import { Song, hsv, hex } from '../model/Song';

@ComponentV2
export struct CoverView {
  @Param song: Song | undefined = undefined;
  // 边长（vp），封面是正方形
  @Param side: number = 48;
  @Param radius: number = -1;   // -1 表示按尺寸自动：min(48, side*0.3)

  /** 圆角半径 */
  private r(): number {
    // 自动圆角：边长的 30%，最大 48
    return this.radius >= 0 ? this.radius : Math.min(48, Math.round(this.side * 0.3));
  }

  build() {
    Stack() {
      if (this.song !== undefined && this.song.d.cover) {
        Image(`file://${this.song.d.cover}`)
          .width(this.side).height(this.side)
          .objectFit(ImageFit.Cover)
          // 按显示尺寸的 3 倍解码（照顾高密度屏），上限 600，避免大图占内存
          .sourceSize({ width: Math.min(600, this.side * 3), height: Math.min(600, this.side * 3) })
          // 小图同步解码：切页、列表复用时直接出图，不先闪一下渐变底；大图（播放页）仍异步，不卡界面
          .syncLoad(this.side <= 72)
          .draggable(false)
      } else {
        // 没有封面：显示歌名首字（没歌时显示音符），底下是主题色渐变
        Text(this.song !== undefined ? this.song.d.title.charAt(0) : '♪')
          .fontSize(this.side * 0.42).fontWeight(FontWeight.Bold).fontColor('rgba(255,255,255,0.9)')
      }
    }
    .width(this.side).height(this.side)
    .borderRadius(this.r())
    .clip(true)
    .linearGradient({
      angle: 135,
      // 渐变：亮的主题色 -> 偏移 40° 色相的暗色，30 是没有歌曲时的默认色相
      colors: [[hex(hsv(this.song?.d.hue ?? 30, 0.55, 0.85)), 0], [hex(hsv(((this.song?.d.hue ?? 30) + 40) % 360, 0.6, 0.3)), 1]]
    })
    .border({ width: 0.5, color: 'rgba(255,255,255,0.08)', radius: this.r() })
  }
}

/** 律动指纹：整首歌 14 段能量的小柱，一眼看出歌的起伏 */
@ComponentV2
export struct Finger {
  // 14 段能量（0~1），来自整首歌的分析结果
  @Param vals: number[] = [];
  @Param color: string = '#E3A35C';

  build() {
    Row({ space: 1.5 }) {
      // 未分析的歌画 14 根等高的淡色占位柱
      ForEach(this.vals.length > 0 ? this.vals : new Array<number>(14).fill(0.15), (v: number, i: number) => {
        // 柱高 3~18；能量越大越高、越不透明（0.35~0.9），形成一眼可辨的起伏轮廓
        Column().width(2).height(3 + v * 15).borderRadius(1).backgroundColor(this.color)
          .opacity(this.vals.length > 0 ? 0.35 + v * 0.55 : 0.18)
      }, (v: number, i: number) => `${i}_${v}`)
    }.height(18).alignItems(VerticalAlign.Bottom)
  }
}
