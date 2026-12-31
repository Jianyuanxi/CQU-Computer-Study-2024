import { ModelInfo } from '../model/ModelInfo';

interface Stat {
  label: string;
  value: string;
}

interface Tip {
  symbol: Resource;
  text: string;
}

/**
 * 展品资料面板：模型统计、手势说明、作者署名。
 */
@ComponentV2
export struct InfoSheet {
  @Require @Param info: ModelInfo;
  @Require @Param accent: string;
  private readonly tips: Tip[] = [
    { symbol: $r('sys.symbol.hand_draw'), text: '单指拖动旋转，松手后带惯性' },
    { symbol: $r('sys.symbol.plus_magnifyingglass'), text: '双指张合缩放，范围 0.4～2.5 倍' },
    { symbol: $r('sys.symbol.scope'), text: '双击画面，视角回到初始位置' }
  ];

  private stats(): Stat[] {
    return [
      { label: '三角面', value: this.info.triangles.toLocaleString('en-US') },
      { label: '顶点', value: this.info.vertices.toLocaleString('en-US') },
      { label: '网格', value: this.info.meshes.toString() },
      { label: '材质', value: this.info.materials.toString() },
      { label: '贴图', value: this.info.textures.toString() },
      { label: '动画', value: '1' }
    ];
  }

  build() {
    Column({ space: 20 }) {
      GridRow({ columns: 3, gutter: 10 }) {
        ForEach(this.stats(), (stat: Stat) => {
          GridCol() {
            Column({ space: 4 }) {
              Text(stat.value).fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.accent)
              Text(stat.label).fontSize(13).fontColor('#B3FFFFFF')
            }
            .width('100%')
            .padding({ top: 14, bottom: 14 })
            .borderRadius(18)
            .backgroundColor('#14FFFFFF')
          }
        }, (stat: Stat) => stat.label)
      }

      Column({ space: 14 }) {
        ForEach(this.tips, (tip: Tip) => {
          Row({ space: 12 }) {
            SymbolGlyph(tip.symbol).fontSize(22).fontColor([this.accent])
            Text(tip.text).fontSize(15).fontColor('#E6FFFFFF')
          }
          .width('100%')
        }, (tip: Tip) => tip.text)
      }

      Column({ space: 4 }) {
        Text('模型作者').fontSize(13).fontColor('#B3FFFFFF')
        Text(this.info.author).fontSize(15).fontColor('#E6FFFFFF')
        Text('许可协议 ' + this.info.license).fontSize(13).fontColor('#B3FFFFFF').margin({ top: 4 })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 4, bottom: 36 })
  }
}
