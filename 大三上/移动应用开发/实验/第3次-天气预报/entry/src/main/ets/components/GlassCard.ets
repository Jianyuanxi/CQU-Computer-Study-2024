/**
 * 玻璃卡片：套用 API 26 沉浸光感材质（systemMaterial），不支持时退化为背景模糊。
 */
import { MaterialHelper } from '../common/Material';
import { TEXT_DIM } from '../common/Theme';

@ComponentV2
export struct GlassCard {
  @Param title: string = '';
  @Param icon: Resource | undefined = undefined;
  @Param padValue: number = 16;
  @Param radius: number = 22;
  /** 是否撑满父容器高度（网格里的等高卡片用） */
  @Param fillHeight: boolean = false;
  @BuilderParam content: () => void;

  build() {
    Column() {
      if (this.title.length > 0) {
        Row({ space: 6 }) {
          if (this.icon !== undefined) {
            Image(this.icon).width(15).height(15).opacity(0.65)
          }
          Text(this.title).fontSize(13).fontColor(TEXT_DIM)
        }
        .margin({ bottom: 10 })
      }
      this.content()
    }
    .width('100%')
    .height(this.fillHeight ? '100%' : 'auto')
    .alignItems(HorizontalAlign.Start)
    .padding(this.padValue)
    .borderRadius(this.radius)
    .systemMaterial(MaterialHelper.card())
    .backgroundColor(MaterialHelper.fallbackBg(0.13))
    .backgroundBlurStyle(MaterialHelper.fallbackBlur())
    .border({ width: 1, color: 'rgba(255,255,255,0.22)' })
  }
}

/** 圆形玻璃图标按钮（顶栏用） */
@ComponentV2
export struct GlassIconButton {
  @Param icon: Resource = $r('app.media.ic_plus');
  @Param btnSize: number = 40;
  @Event onTap: () => void = () => {
  };

  build() {
    Row() {
      Image(this.icon).width(20).height(20)
    }
    .width(this.btnSize)
    .height(this.btnSize)
    .justifyContent(FlexAlign.Center)
    .borderRadius(this.btnSize / 2)
    .systemMaterial(MaterialHelper.button())
    .backgroundColor(MaterialHelper.fallbackBg(0.16))
    .backgroundBlurStyle(MaterialHelper.fallbackBlur())
    .stateStyles({
      pressed: {
        .scale({ x: 0.92, y: 0.92 })
      },
      normal: {
        .scale({ x: 1, y: 1 })
      }
    })
    .animation({ duration: 120, curve: Curve.EaseOut })
    .onClick(() => this.onTap())
  }
}
