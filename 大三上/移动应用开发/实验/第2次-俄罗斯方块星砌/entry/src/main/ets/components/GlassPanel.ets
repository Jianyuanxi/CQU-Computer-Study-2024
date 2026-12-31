/**
 * 玻璃面板与玻璃按钮：统一套用 API 26 沉浸式材质，不支持时自动退化为背景模糊。
 */
import { MaterialHelper } from '../common/Material';
import { TEXT_MAIN } from '../common/Theme';

@ComponentV2
export struct GlassPanel {
  @Param radius: number = 20;
  @Param padValue: number = 12;
  @Param thin: boolean = false;
  /** true 时撑满父容器宽度（列表式页面）；false 时按内容收缩（游戏页小卡片） */
  @Param stretch: boolean = false;
  @BuilderParam content: () => void;

  build() {
    Column() {
      this.content()
    }
    .constraintSize({ minWidth: this.stretch ? '100%' : 0 })
    .padding(this.padValue)
    .borderRadius(this.radius)
    .systemMaterial(this.thin ? MaterialHelper.thin() : MaterialHelper.panel())
    .backgroundColor(MaterialHelper.fallbackBg(this.thin ? 0.06 : 0.09))
    .backgroundBlurStyle(MaterialHelper.fallbackBlur())
    .border({ width: 1, color: 'rgba(255,255,255,0.14)' })
  }
}

@ComponentV2
export struct GlassButton {
  @Param label: string = '';
  @Param sub: string = '';
  @Param widthValue: Length = '100%';
  @Param heightValue: number = 56;
  @Param accent: ResourceColor = TEXT_MAIN;
  @Param enabledValue: boolean = true;
  @Event onTap: () => void = () => {
  };

  build() {
    Column({ space: 2 }) {
      Text(this.label)
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.accent)
      if (this.sub.length > 0) {
        Text(this.sub)
          .fontSize(12)
          .fontColor('rgba(220,228,255,0.7)')
      }
    }
    .justifyContent(FlexAlign.Center)
    .width(this.widthValue)
    .height(this.heightValue)
    .borderRadius(this.heightValue / 2)
    .systemMaterial(MaterialHelper.button())
    .backgroundColor(MaterialHelper.fallbackBg(0.12))
    .backgroundBlurStyle(MaterialHelper.fallbackBlur())
    .border({ width: 1, color: 'rgba(160,230,255,0.28)' })
    .opacity(this.enabledValue ? 1 : 0.4)
    .stateStyles({
      pressed: {
        .scale({ x: 0.96, y: 0.96 })
      },
      normal: {
        .scale({ x: 1, y: 1 })
      }
    })
    .animation({ duration: 120, curve: Curve.EaseOut })
    .onClick(() => {
      if (this.enabledValue) {
        this.onTap();
      }
    })
  }
}
