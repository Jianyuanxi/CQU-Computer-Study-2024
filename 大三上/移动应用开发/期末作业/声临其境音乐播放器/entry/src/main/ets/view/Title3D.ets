/**
 * 页面大标题（曲库 / 歌单 / 我的）：
 * - 立体字：正面一层亮字 + 底下 5 层主题色错位叠出厚度，外加主题色辉光；
 * - 轻微摆动：绕近似竖轴带透视来回转 ±7°，像悬在空中；
 * - 光影：一道高光每隔几秒从左到右扫过字面（SRC_ATOP 只画在字上）；
 * - 粒子：字周围一圈小光点不断上浮消散。
 * 全部用声明式动画（iterations: -1），不开定时器。
 */
import { C } from '../common/Theme';

// 标题周围的上浮光点；dl 是起始延迟（毫秒），让光点错开出现
class Spark {
  x: number = 0;
  y: number = 0;
  s: number = 2;      // 直径
  d: number = 2000;   // 一次上浮的时长
  dl: number = 0;     // 起始延迟
  warm: boolean = true;
}

// 字号 32；DEPTH 是五层厚度叠层的偏移系数；PAD 是给辉光留的四周边距
const FONT: number = 32;
const DEPTH: number[] = [5, 4, 3, 2, 1];
const PAD: number = 20;

@ComponentV2
export struct Title3D {
  @Param text: string = '';
  @Param accent: string = C.DEFAULT_ACCENT;
  // 摆动角度（度）：从 -7° 动画到 +7° 再回来
  @Local ang: number = -7;
  // 动画是否已启动（光点用它在「起点/终点」两种状态间切换，声明式动画自动补间）
  @Local go: boolean = false;
  // 扫光进度 0~1（0 在最左边之外，1 在最右边之外）
  @Local sweep: number = 0;
  private sparks: Spark[] = [];
  private boxW: number = 120;

  aboutToAppear(): void {
    // 估算文字宽度：每字 FONT + 2（字间距）再加 36 余量
    this.boxW = this.text.length * (FONT + 2) + 36;
    // 固定种子的伪随机：每次进来粒子位置一样，不闪
    // 用标题首字做种子的线性同余随机数：同一标题每次生成的光点位置都一样，不会一进来就闪变
    let seed: number = this.text.charCodeAt(0) * 9301 + 49297;
    const rnd = (): number => {
      seed = (seed * 9301 + 49297) % 233280;
      return seed / 233280;
    };
    for (let i = 0; i < 22; i++) {
      const p: Spark = new Spark();
      p.x = rnd() * this.boxW;
      p.y = 6 + rnd() * 50;
      p.s = 2 + rnd() * 3.2;
      p.d = 1600 + rnd() * 2200;
      p.dl = rnd() * 1800;
      // 约 65% 的光点是主题色，其余偏白，增加层次
      p.warm = rnd() > 0.35;
      this.sparks.push(p);
    }
  }

  private start(): void {
    const ui: UIContext = this.getUIContext();
    this.go = true;
    // 无限循环往返摆动（3.2 秒单程）；iterations -1 = 一直重复，不需要定时器
    ui.animateTo({ duration: 3200, iterations: -1, playMode: PlayMode.Alternate, curve: Curve.EaseInOut },
      () => this.ang = 7);
    // 扫光 4.2 秒一轮，到头直接跳回起点重来
    ui.animateTo({ duration: 4200, iterations: -1, curve: Curve.EaseInOut }, () => this.sweep = 1);
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 上浮光点
      // 光点：go 变 true 后从（下方 6、不透明 0.9、原大小）动画到（上方 -30、透明、0.3 倍），无限循环
      ForEach(this.sparks, (p: Spark, i: number) => {
        Circle()
          .width(p.s).height(p.s)
          .fill(p.warm ? this.accent : '#FFF6E8')
          .position({ x: p.x, y: p.y })
          .translate({ y: this.go ? -30 : 6 })
          .opacity(this.go ? 0 : 0.9)
          .scale({ x: this.go ? 0.3 : 1, y: this.go ? 0.3 : 1 })
          .animation({ duration: p.d, delay: p.dl, iterations: -1, curve: Curve.EaseOut })
      }, (p: Spark, i: number) => `${i}`)

      Stack({ alignContent: Alignment.TopStart }) {
        // 厚度：主题色错位叠层，越往后越暗
        ForEach(DEPTH, (k: number) => {
          Text(this.text)
            .fontSize(FONT).fontWeight(FontWeight.Bolder).letterSpacing(2)
            .fontColor(this.accent)
            // 越靠后的层越暗（0.16~0.52），形成立体厚度
            .opacity(0.16 + (5 - k) * 0.09)
            .padding(PAD)
            // 每层向右下错开 0.55×k / 0.9×k，叠出斜后方的厚度
            .translate({ x: k * 0.55, y: k * 0.9 })
        }, (k: number) => `${k}`)
        // 正面 + 扫光
        Stack({ alignContent: Alignment.TopStart }) {
          Text(this.text)
            .fontSize(FONT).fontWeight(FontWeight.Bolder).letterSpacing(2)
            .fontColor(C.TEXT)
            .textShadow({ radius: 16, color: this.accent, offsetX: 0, offsetY: 0 })
            .padding(PAD)    // 给辉光留边：离屏层按组件尺寸裁剪，不留边辉光会被切成方块
          Column()
            .width(46).height(FONT + 14 + PAD * 2)
            .linearGradient({
              angle: 105,
              colors: [['rgba(255,240,214,0)', 0], ['rgba(255,240,214,0.95)', 0.5], ['rgba(255,240,214,0)', 1]]
            })
            // 高光条从 -120 移到 boxW + 120：完全移出文字两侧，循环时不会突兀
            .translate({ x: -120 + this.sweep * (this.boxW + 240) })
            // SRC_ATOP：高光只画在已有像素（文字）上，不会涂到透明背景
            .blendMode(BlendMode.SRC_ATOP)
        }
        // 离屏合成：让上面的 SRC_ATOP 只作用于这一组，而不是整页
        .blendMode(BlendMode.SRC_OVER, BlendApplyType.OFFSCREEN)
      }
      .width(this.boxW + PAD * 2)   // 文字加了留边，内层要放得下一整行，否则会折成竖排
      // 绕「几乎竖直」的轴（y=1，x 略倾斜）转动，perspective 260 给近大远小的透视
      .rotate({ x: 0.16, y: 1, z: 0, angle: this.ang, perspective: 260 })
      // 抵消 padding 带来的位移，让文字位置不变
      .offset({ x: -PAD, y: -PAD + 6 })
    }
    .width(this.boxW).height(FONT + 26)
    .onAppear(() => this.start())
  }
}
