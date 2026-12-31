/**
 * 通用小组件（方案五 · 多彩玻璃）：
 * 玻璃卡片、色块胶囊、站点序号、渐变主按钮、分节标题、圆形材质按钮、二级页顶栏。
 * 原则：文字不裸放，说明、数据、提示都装进胶囊、色块或卡片。
 */
import { window } from '@kit.ArkUI';
import { MaterialHelper } from '../common/Material';
import { topInset } from '../common/SafeArea';
import { BLUE, BLUE_D, BLUE_T, GRAD_MAIN, INK, INK3 } from '../common/Theme';

/** 玻璃卡片：沉浸光感材质，不支持时退回半透明白 + 背景模糊 */
@ComponentV2
export struct GlassCard {
  @Param radius: number = 20;
  @Param pad: Padding | number = 12;
  /** 不透明度：浮在地图上的面板要更实一点 */
  @Param alpha: number = 0.72;
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  emptyContent() {
  }

  build() {
    Column() {
      this.content()
    }
    .width('100%')
    .padding(this.pad)
    .borderRadius(this.radius)
    .systemMaterial(MaterialHelper.panel())
    .backgroundColor(MaterialHelper.fallbackBg(this.alpha))
    .backgroundBlurStyle(MaterialHelper.fallbackBlur())
    .border({ width: 1, color: 'rgba(255,255,255,0.85)' })
    .shadow({ radius: 22, color: 'rgba(30,45,90,0.12)', offsetY: 6 })
  }
}

/** 色块胶囊：图标 + 文字，前景/背景成对使用（如 BLUE / BLUE_T） */
@ComponentV2
export struct Chip {
  @Param text: string = '';
  @Param icon: Resource | undefined = undefined;
  @Param fg: ResourceColor = BLUE;
  @Param bg: ResourceColor = BLUE_T;
  @Param chipHeight: number = 26;
  @Param textSize: number = 12;
  @Event onTap: () => void = () => {};

  build() {
    Row({ space: 4 }) {
      if (this.icon !== undefined) {
        SymbolGlyph(this.icon).fontSize(this.textSize + 1).fontColor([this.fg])
      }
      Text(this.text).fontSize(this.textSize).fontWeight(FontWeight.Bold).fontColor(this.fg).maxLines(1)
    }
    .height(this.chipHeight)
    .padding({ left: 9, right: 9 })
    .borderRadius(this.chipHeight / 2)
    .backgroundColor(this.bg)
    .onClick(() => this.onTap())
  }
}

/** 站点序号圆点：起点写「起」，目的地写数字 */
@ComponentV2
export struct StopBadge {
  @Param label: string = '1';
  @Param tint: ResourceColor = BLUE;
  @Param badgeSize: number = 22;

  build() {
    Text(this.label)
      .width(this.badgeSize)
      .height(this.badgeSize)
      .textAlign(TextAlign.Center)
      .fontSize(this.badgeSize * 0.5)
      .fontWeight(FontWeight.Bolder)
      .fontColor('#FFFFFF')
      .borderRadius(this.badgeSize / 2)
      .backgroundColor(this.tint)
  }
}

/** 渐变主按钮（默认蓝紫，拍照打卡传粉色） */
@ComponentV2
export struct GradButton {
  @Param label: string = '';
  @Param icon: Resource | undefined = undefined;
  @Param iconEnd: boolean = false;
  @Param colors: Array<[ResourceColor, number]> = GRAD_MAIN;
  @Param btnHeight: number = 48;
  @Param busy: boolean = false;
  @Event onTap: () => void = () => {};

  build() {
    Row({ space: 6 }) {
      if (this.busy) {
        LoadingProgress().width(20).height(20).color('#FFFFFF')
      } else if (this.icon !== undefined && !this.iconEnd) {
        SymbolGlyph(this.icon).fontSize(17).fontColor(['#FFFFFF'])
      }
      Text(this.label).fontSize(15).fontWeight(FontWeight.Bolder).fontColor('#FFFFFF').maxLines(1)
      if (this.icon !== undefined && this.iconEnd) {
        SymbolGlyph(this.icon).fontSize(17).fontColor(['#FFFFFF'])
      }
    }
    .width('100%')
    .height(this.btnHeight)
    .justifyContent(FlexAlign.Center)
    .borderRadius(this.btnHeight / 2)
    .linearGradient({ angle: 135, colors: this.colors })
    .shadow({ radius: 14, color: 'rgba(47,123,255,0.30)', offsetY: 5 })
    .onClick(() => {
      if (!this.busy) {
        this.onTap();
      }
    })
  }
}

/** 分节标题：彩色小方块图标 + 标题 + 右侧胶囊 */
@ComponentV2
export struct SecHead {
  @Param title: string = '';
  @Param icon: Resource = $r('sys.symbol.clock');
  @Param fg: ResourceColor = BLUE;
  @Param bg: ResourceColor = BLUE_T;
  @Param tail: string = '';

  build() {
    Row({ space: 8 }) {
      Stack() {
        SymbolGlyph(this.icon).fontSize(15).fontColor([this.fg])
      }
      .width(26)
      .height(26)
      .borderRadius(8)
      .backgroundColor(this.bg)

      Text(this.title).fontSize(15).fontWeight(FontWeight.Bolder).fontColor(INK).layoutWeight(1).maxLines(1)
      if (this.tail.length > 0) {
        Chip({ text: this.tail, fg: '#4C5266', bg: '#EEF0F5' })
      }
    }
    .width('100%')
  }
}

/** 浮层圆形按钮（玻璃材质）。图标外套 Stack 居中：SymbolGlyph 直接设宽高会靠左 */
@ComponentV2
export struct RoundButton {
  @Param icon: Resource = $r('sys.symbol.plus');
  @Param tint: ResourceColor = INK;
  @Param btnSize: number = 42;
  @Event onTap: () => void = () => {};

  build() {
    Stack() {
      SymbolGlyph(this.icon).fontSize(20).fontColor([this.tint])
    }
    .width(this.btnSize)
    .height(this.btnSize)
    .borderRadius(this.btnSize / 2)
    .systemMaterial(MaterialHelper.button())
    .backgroundColor(MaterialHelper.fallbackBg(0.86))
    .backgroundBlurStyle(MaterialHelper.fallbackBlur())
    .border({ width: 1, color: 'rgba(255,255,255,0.85)' })
    .shadow({ radius: 12, color: 'rgba(30,45,90,0.16)', offsetY: 4 })
    .onClick(() => this.onTap())
  }
}

/** 胶囊按钮：solid 为实心主色，否则浅底 */
@ComponentV2
export struct PillButton {
  @Param icon: Resource | undefined = undefined;
  @Param label: string = '';
  @Param solid: boolean = false;
  @Param bg: ResourceColor | undefined = undefined;
  @Param fg: ResourceColor | undefined = undefined;
  @Param pillHeight: number = 36;
  @Param enabledState: boolean = true;
  /** 撑满父容器给的宽度（配合 layoutWeight 均分一行） */
  @Param fill: boolean = false;
  @Event onTap: () => void = () => {};

  build() {
    Row({ space: 6 }) {
      if (this.icon !== undefined) {
        SymbolGlyph(this.icon).fontSize(16).fontColor([this.fgColor()])
      }
      Text(this.label).fontSize(14).fontWeight(FontWeight.Bold).fontColor(this.fgColor()).maxLines(1)
    }
    .width(this.fill ? '100%' : 'auto')
    .height(this.pillHeight)
    .padding({ left: 14, right: 14 })
    .borderRadius(this.pillHeight / 2)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.bg ?? (this.solid ? BLUE : BLUE_T))
    .opacity(this.enabledState ? 1 : 0.45)
    .onClick(() => {
      if (this.enabledState) {
        this.onTap();
      }
    })
  }

  private fgColor(): ResourceColor {
    return this.fg ?? (this.solid ? '#FFFFFF' : BLUE_D);
  }
}

/** 二级页顶栏：返回 + 标题 + 右侧插槽；顶部留出状态栏高度 */
@ComponentV2
export struct PageHeader {
  @Env(ReadonlyEnvKey.WINDOW_AVOID_AREA) avoid: window.UIEnvWindowAvoidAreaInfoVP;
  @Param title: string = '';
  @Event onBack: () => void = () => {};
  @BuilderParam trailing: () => void = this.emptyTrailing;

  @Builder
  emptyTrailing() {
  }

  build() {
    Row({ space: 10 }) {
      RoundButton({ icon: $r('sys.symbol.chevron_left'), btnSize: 40, onTap: () => this.onBack() })
      Text(this.title).fontSize(22).fontWeight(FontWeight.Bolder).fontColor(INK).layoutWeight(1).maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      this.trailing()
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: topInset(this.avoid) + 6, bottom: 8 })
  }
}

/** 非地图页的彩色背景：几团柔和的径向色斑，玻璃卡片透出颜色 */
@ComponentV2
export struct BlobBg {
  build() {
    Stack() {
      Column().width('100%').height('100%').backgroundColor('#F3F5FA')
      Column().width('100%').height('100%')
        .radialGradient({ center: ['12%', '6%'], radius: '75%', colors: [['#CADCFF', 0], ['rgba(202,220,255,0)', 0.5]] })
      Column().width('100%').height('100%')
        .radialGradient({ center: ['92%', '18%'], radius: '60%', colors: [['#FFD9EA', 0], ['rgba(255,217,234,0)', 0.5]] })
      Column().width('100%').height('100%')
        .radialGradient({ center: ['75%', '72%'], radius: '75%', colors: [['#E0D6FF', 0], ['rgba(224,214,255,0)', 0.5]] })
      Column().width('100%').height('100%')
        .radialGradient({ center: ['10%', '92%'], radius: '55%', colors: [['#D4F3E4', 0], ['rgba(212,243,228,0)', 0.5]] })
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
  }
}

/** 空状态：图标块 + 两行说明，整体装在玻璃卡里 */
@ComponentV2
export struct EmptyHint {
  @Param icon: Resource = $r('sys.symbol.picture');
  @Param title: string = '';
  @Param sub: string = '';
  @Param fg: ResourceColor = BLUE;
  @Param bg: ResourceColor = BLUE_T;

  build() {
    Column({ space: 10 }) {
      Stack() {
        SymbolGlyph(this.icon).fontSize(30).fontColor([this.fg])
      }
      .width(64)
      .height(64)
      .borderRadius(22)
      .backgroundColor(this.bg)

      Text(this.title).fontSize(16).fontWeight(FontWeight.Bolder).fontColor(INK)
      Chip({ text: this.sub, fg: INK3, bg: '#EEF0F5', chipHeight: 28 })
    }
    .width('100%')
    .padding({ top: 28, bottom: 28 })
    .borderRadius(22)
    .backgroundColor('rgba(255,255,255,0.7)')
    .border({ width: 1, color: 'rgba(255,255,255,0.85)' })
  }
}
