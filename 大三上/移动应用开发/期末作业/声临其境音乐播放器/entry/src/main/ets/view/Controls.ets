/**
 * 通用控件：
 * - Haptic：轻触震动
 * - IconBtn：图标按钮（图标是 media 里的 SVG，fillColor 上色）。
 *   点击：按下缩小、松手回弹 + 轻震；fx='spin' 时图标转一圈（补全、刷新类）。
 *   active：开关类按钮开启时图标换主题色、下方亮起一个小圆点（不加底圈）。
 *   beat：传入节拍计数，每变一次按钮随节拍弹一下（播放时界面跟着跳）。
 *   用组件而不是 @Builder：@Builder 的参数不会随状态刷新，按钮图标会停在旧状态。
 * - SpinIcon：行内图标，外部计数每 +1 转一圈。
 */
import { vibrator } from '@kit.SensorServiceKit';
import { curves } from '@kit.ArkUI';
import { C } from '../common/Theme';

export class Haptic {
  // 12ms 的短震动，模拟「点到实物」的手感；usage: touch 让系统按触感类震动处理
  static tap(): void {
    try {
      vibrator.startVibration({ type: 'time', duration: 12 }, { id: 0, usage: 'touch' }).catch(() => {});
    } catch (e) {
      // 设备不支持震动时忽略
    }
  }
}

@ComponentV2
export struct IconBtn {
  @Param icon: Resource = $r('app.media.ic_play');
  @Param iconSize: number = 24;
  @Param side: number = 48;
  // 以下 @Param 由父组件传入（只读）：active 开关类按钮的开启态，filled 主按钮实心底
  @Param active: boolean = false;      // 开启状态：图标主题色 + 小圆点
  @Param filled: boolean = false;      // 实心主题色底（主按钮）
  @Param glassBg: boolean = false;     // 半透明玻璃底（叠在画面上的按钮）
  @Param accent: string = C.DEFAULT_ACCENT;
  @Param fg: string = C.TEXT;
  @Param fx: string = 'pop';           // pop 回弹 / spin 转一圈
  @Param beat: number = 0;             // 节拍计数，变化时弹一下
  @Param beatAmp: number = 0;          // 节拍弹跳幅度，0 不跳
  @Param glow: string = '';            // 圆形投影颜色，空则不加（加在组件外层会变成方形）
  @Event onTap: () => void = () => {};
  // 当前缩放倍数（按下/节拍时被动画改动，1 为原始大小）
  @Local sc: number = 1;
  // 当前旋转角度（fx='spin' 时每次点击 +360，动画转一圈）
  @Local rot: number = 0;

  @Monitor('beat')
  onBeat(): void {
    // 幅度为 0 表示这个按钮不跟节拍跳
    if (this.beatAmp <= 0) {
      return;
    }
    // 约 70ms 鼓起、260ms 回落，和地形的节拍冲击包络一致
    // 关键帧动画：先放大 beatAmp 倍再回落
    this.getUIContext().keyframeAnimateTo({ iterations: 1 }, [
      { duration: 70, curve: Curve.EaseOut, event: () => this.sc = 1 + this.beatAmp },
      { duration: 260, curve: Curve.EaseInOut, event: () => this.sc = 1 }
    ]);
  }

  // 点击反馈：spin 型先转一圈；然后统一做「缩到 82% 再弹簧回弹」
  private tapFx(): void {
    if (this.fx === 'spin') {
      this.getUIContext().animateTo({ duration: 600, curve: Curve.EaseInOut }, () => this.rot += 360);
    }
    this.getUIContext().keyframeAnimateTo({ iterations: 1 }, [
      // 90ms 快速按下缩到 82%，随后 320ms 弹簧回弹到 1
      { duration: 90, curve: Curve.EaseOut, event: () => this.sc = 0.82 },
      { duration: 320, curve: curves.springMotion(0.32, 0.5), event: () => this.sc = 1 }
    ]);
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Image(this.icon)
        .width(this.iconSize).height(this.iconSize)
        .fillColor(this.filled ? C.INK : (this.active ? this.accent : this.fg))
        .rotate({ angle: this.rot })
      // 开启指示：图标下方的小圆点
      // 开关开启指示：5px 小圆点，开启时淡入并从 0.2 倍弹到 1 倍
      Circle()
        .width(5).height(5).fill(this.accent)
        .opacity(this.active ? 1 : 0)
        .scale({ x: this.active ? 1 : 0.2, y: this.active ? 1 : 0.2 })
        .animation({ duration: 240, curve: curves.springMotion(0.35, 0.6) })
        // 圆点水平居中（减去半径 2.5），垂直在图标下沿再下移 3
        .position({ x: this.side / 2 - 2.5, y: this.side / 2 + this.iconSize / 2 + 3 })
    }
    .width(this.side).height(this.side).borderRadius(this.side / 2)
    // 底色三选一：实心主题色 / 半透明玻璃 / 透明
    .backgroundColor(this.filled ? this.accent : (this.glassBg ? 'rgba(255,255,255,0.09)' : Color.Transparent))
    .border({ width: this.glassBg ? 0.6 : 0, color: 'rgba(255,255,255,0.16)', radius: this.side / 2 })
    // 圆形光晕加在按钮自身上（加在外层会变成方形阴影）
    .shadow(this.glow ? { radius: 24, color: this.glow, offsetY: 6 } : { radius: 0, color: Color.Transparent })
    .scale({ x: this.sc, y: this.sc })
    .onClick(() => {
      Haptic.tap();
      this.tapFx();
      this.onTap();
    })
  }
}

/**
 * 统一玻璃材质（所有页面的卡片、面板、弹窗共用）：
 * 背景模糊 + 左上亮右下暗的斜向光泽（模拟顶光）+ 顶边高光描边 + 柔和投影。
 */
export class Glass {
  /** 斜向光泽：左上一层亮光，中间透明，右下边缘一点反光 */
  // 斜向光泽渐变（155° 近似左上到右下）：四个色标的白色透明度依次 0.15 / 0.05 / 0.02 / 0.07
  static readonly SHEEN: LinearGradient = {
    angle: 155,
    colors: [['rgba(255,255,255,0.15)', 0], ['rgba(255,255,255,0.05)', 0.4], ['rgba(255,255,255,0.02)', 0.72],
      ['rgba(255,255,255,0.07)', 1]]
  };

  static paint<T>(a: CommonMethod<T>, radius: number): void {
    // 每个属性单独调用：链式调用的返回类型是泛型 T，编译器认不出后续方法
    // 玻璃底色：很淡的深紫黑（透明度 0.28），透出背景封面色
    a.backgroundColor('rgba(18,16,24,0.28)');
    a.linearGradient(Glass.SHEEN);
    // 背景模糊半径 26
    a.backdropBlur(26);
    a.borderRadius(radius);
    a.border({
        // 描边上粗下细、上亮下暗：模拟顶光照在玻璃边缘
        width: { top: 1, left: 0.6, right: 0.6, bottom: 0.6 },
        color: { top: 'rgba(255,255,255,0.30)', left: 'rgba(255,255,255,0.13)', right: 'rgba(255,255,255,0.07)',
          bottom: 'rgba(255,255,255,0.04)' },
        radius: radius
      });
    // 向下偏移 10 的柔和投影，让卡片浮起来
    a.shadow({ radius: 30, color: 'rgba(0,0,0,0.34)', offsetY: 10 });
  }
}

/** 玻璃卡片（Column） */
export class CardCol implements AttributeModifier<ColumnAttribute> {
  radius: number = 24;

  constructor(radius?: number) {
    this.radius = radius ?? 24;
  }

  applyNormalAttribute(a: ColumnAttribute): void {
    Glass.paint<ColumnAttribute>(a, this.radius);
  }
}

/** 玻璃卡片（Row） */
export class CardRow implements AttributeModifier<RowAttribute> {
  radius: number = 24;

  constructor(radius?: number) {
    this.radius = radius ?? 24;
  }

  applyNormalAttribute(a: RowAttribute): void {
    Glass.paint<RowAttribute>(a, this.radius);
  }
}

/** 玻璃面板（List，曲库/歌单列表整块铺在一张玻璃上） */
export class CardList implements AttributeModifier<ListAttribute> {
  radius: number = 28;

  constructor(radius?: number) {
    this.radius = radius ?? 28;
  }

  applyNormalAttribute(a: ListAttribute): void {
    Glass.paint<ListAttribute>(a, this.radius);
  }
}

/** 弹窗（bindSheet）本身完全透明、不用系统模糊（系统厚模糊看起来是实心灰），玻璃由内容根节点的 SheetGlass 画 */
export const SHEET_BG: string = 'rgba(0,0,0,0)';
export const SHEET_BLUR: BlurStyle = BlurStyle.NONE;

/** 弹窗内容的玻璃：低透明度深色 + 强背景模糊 + 斜向光泽 + 顶边高光，只圆上面两个角 */
export class SheetGlass implements AttributeModifier<ColumnAttribute> {
  applyNormalAttribute(a: ColumnAttribute): void {
    a.backgroundColor('rgba(14,12,20,0.26)');
    a.linearGradient(Glass.SHEEN);
    // 弹窗模糊更强（44）：弹窗盖在复杂内容上，需要更强的虚化才读得清
    a.backdropBlur(44);
    // 弹窗从底部升起，只圆上面两个角
    a.borderRadius({ topLeft: 32, topRight: 32 });
    a.border({
      width: { top: 1.2, left: 0.6, right: 0.6, bottom: 0 },
      color: { top: 'rgba(255,255,255,0.34)', left: 'rgba(255,255,255,0.12)', right: 'rgba(255,255,255,0.06)',
        bottom: 'rgba(0,0,0,0)' },
      radius: { topLeft: 32, topRight: 32 }
    });
  }
}

/** 弹窗里的小玻璃块（选项、图标底）：比面板再亮一层 */
export const CHIP_BG: string = 'rgba(255,255,255,0.08)';
export const CHIP_LINE: string = 'rgba(255,255,255,0.14)';

/** 可点的行/卡片的按下反馈：缩小一点 */
// 按压反馈：缩到 97%（轻量级点击效果，用于整行/整卡）
export function pressFx(): ClickEffect {
  return { level: ClickEffectLevel.LIGHT, scale: 0.97 };
}

/** 节拍弹跳容器：beat 每变一次，内容鼓一下再回落（封面、歌词等跟着节拍跳） */
@ComponentV2
export struct Pulse {
  @Param beat: number = 0;
  // 弹跳幅度（0.05 = 放大 5%）
  @Param amp: number = 0.05;
  // 外部传入的内容（尾随闭包），套一层会跳动的 Stack
  @BuilderParam content: () => void;
  @Local sc: number = 1;

  @Monitor('beat')
  onBeat(): void {
    this.getUIContext().keyframeAnimateTo({ iterations: 1 }, [
      // 70ms 鼓起、280ms 回落，与地形节拍包络同节奏
      { duration: 70, curve: Curve.EaseOut, event: () => this.sc = 1 + this.amp },
      { duration: 280, curve: Curve.EaseInOut, event: () => this.sc = 1 }
    ]);
  }

  build() {
    Stack() {
      this.content()
    }.scale({ x: this.sc, y: this.sc })
  }
}

/** 底栏页签：图标在上、文字常驻在下；选中时图标先缩后弹（伸缩），底下铺主题色淡胶囊 */
@ComponentV2
export struct TabItem {
  @Param icon: Resource = $r('app.media.ic_lib');
  @Param label: string = '';
  @Param selected: boolean = false;
  @Param accent: string = C.DEFAULT_ACCENT;
  @Param accentSoft: string = 'rgba(242,184,128,0.16)';
  @Local sc: number = 1;

  @Monitor('selected')
  onSel(): void {
    // 只在「变成选中」时播放伸缩动画，取消选中不动
    if (!this.selected) {
      return;
    }
    this.getUIContext().keyframeAnimateTo({ iterations: 1 }, [
      // 先缩到 72%，再用弹簧弹回 1：产生「被按下又弹起」的伸缩感
      { duration: 100, curve: Curve.EaseOut, event: () => this.sc = 0.72 },
      { duration: 380, curve: curves.springMotion(0.36, 0.45), event: () => this.sc = 1 }
    ]);
  }

  build() {
    Column({ space: 2 }) {
      Image(this.icon).width(24).height(24)
        .fillColor(this.selected ? this.accent : C.TEXT2)
        .scale({ x: this.sc, y: this.sc })
      Text(this.label).fontSize(10).fontWeight(this.selected ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.selected ? this.accent : C.TEXT2)
    }
    // 页签胶囊 72×48，圆角取高度一半；选中时底色是主题色淡胶囊
    .width(72).height(48).justifyContent(FlexAlign.Center).borderRadius(24)
    .backgroundColor(this.selected ? this.accentSoft : Color.Transparent)
    .animation({ duration: 220, curve: Curve.EaseOut })
  }
}

@ComponentV2
export struct SpinIcon {
  @Param icon: Resource = $r('app.media.ic_sync');
  @Param iconSize: number = 20;
  @Param color: string = C.TEXT;
  // 外部计数器，值每变一次就触发一圈旋转
  @Param turn: number = 0;            // 外部每 +1 转一圈
  @Local rot: number = 0;

  @Monitor('turn')
  onTurn(): void {
    // 650ms 缓入缓出转一圈（累加 360，所以每次都是顺时针再转一圈）
    this.getUIContext().animateTo({ duration: 650, curve: Curve.EaseInOut }, () => this.rot += 360);
  }

  build() {
    Image(this.icon).width(this.iconSize).height(this.iconSize).fillColor(this.color).rotate({ angle: this.rot })
  }
}
