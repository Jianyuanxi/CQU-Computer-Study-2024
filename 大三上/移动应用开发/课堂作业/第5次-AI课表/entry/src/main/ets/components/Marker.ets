// 荧光笔标记：课程名下面的一道色带，出现时从左往右划过
import { HIGHLIGHTS, Palette } from '../model/Course';

@Component
export struct Marker {
  @Prop label: string = '';
  @Prop colorIdx: number = 0;
  @Prop fontPx: number = 16;
  // 双色带（下粉上黄），用于交叉验证里的“冲突”
  @Prop doubleBand: boolean = false;
  // 虚线下划线，用于“只有一个模型识别到”
  @Prop dashed: boolean = false;
  @State private bandW: number = 0;

  aboutToAppear(): void {
    setTimeout(() => {
      this.getUIContext().animateTo({ duration: 520, curve: Curve.EaseOut }, () => {
        this.bandW = 100;
      });
    }, 60);
  }

  // 色带画在文字的背景层里，百分比尺寸相对文字本身
  @Builder
  Band() {
    Stack({ alignContent: Alignment.BottomStart }) {
      if (this.dashed) {
        Row()
          .width(`${this.bandW}%`)
          .height(3)
          .border({ width: { bottom: 2 }, color: Palette.INK, style: BorderStyle.Dashed })
      } else {
        Row()
          .width(`${this.bandW}%`)
          .height('46%')
          .backgroundColor(this.doubleBand ? Palette.PINK : HIGHLIGHTS[this.colorIdx % HIGHLIGHTS.length])
          .borderRadius(2)
          .rotate({ angle: -1 })
        if (this.doubleBand) {
          Row()
            .width(`${this.bandW * 0.9}%`)
            .height('22%')
            .backgroundColor(Palette.YELLOW)
            .borderRadius(2)
            .margin({ bottom: '30%' })
            .rotate({ angle: 1 })
        }
      }
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Text(this.label)
      .fontSize(this.fontPx)
      .fontWeight(FontWeight.Bold)
      .fontColor(Palette.INK)
      .padding({ left: 2, right: 4 })
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .background(this.Band(), { align: Alignment.BottomStart })
  }
}
