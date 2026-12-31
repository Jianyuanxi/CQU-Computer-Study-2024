import { UIContext } from '@kit.ArkUI';

// 与汇报 PPT 一致：白底，鸿蒙红 = 问题 / V1，鸿蒙蓝 = 解决 / V2
export const PAGE_BG: string = '#FFFFFF';
export const CARD_BG: string = '#F5F7FA';
export const RED: string = '#C7000B';
export const BLUE: string = '#0A59F7';
const INK: string = '#1E1E20';
const MUTED: string = '#86909C';
const TEAL: string = BLUE;
const AMBER: string = RED;
const RED_T: string = '#FDECEC';
const BLUE_T: string = '#EAF1FE';
export function accentOf(version: number): string { return version === 0 ? RED : BLUE; }
const LABELS: string[] = ['V1 问题', 'V1 修复', 'V2 进阶', '同屏对比'];
const URLS: string[] = ['pages/Index', 'pages/V1Fixed', 'pages/V2Trace', 'pages/Compare'];
const TITLES: string[] = ['数据改了，界面呢？', '逐层连接，恢复响应', '深层变化，直接响应', '同一次点击，三种结果'];
const DESCRIPTIONS: string[] = ['仅使用 @State，复现嵌套对象不刷新',
  '@Observed + @ObjectLink 建立逐层观测', '@ObservedV2 + @Trace 追踪深层属性',
  '一个按钮同时修改三个版本的第一件商品'];
const CODES: string[] = ['@State products: Product[] = [...]\n\n// 普通嵌套对象，未触发观察\nthis.products[0].detail.price -= 30;',
  '@Observed class Detail { price = 299; }\n@ObjectLink product: Product;\n// 下一层组件直接接收 detail\n@ObjectLink detail: Detail;',
  '@ObservedV2 class Detail {\n  @Trace price: number = 299;\n}\n@Local products: Product[] = [...]'];
const NOTES: string[] = ['@State 观察数组赋值、元素替换等第一层变化。直接改 detail.price，数组和元素引用都未变。',
  '商品和规格类分别加 @Observed；商品组件和规格组件分别用 @ObjectLink 接收对应实例。',
  '用 new 创建可观察类，在变化属性上标注 @Trace。@Param 接收商品，直接读取 detail.price 建立依赖。'];

@Builder
export function DemoHeader(version: number, context: UIContext) {
  Column({ space: 18 }) {
    Row() {
      Row({ space: 7 }) {
        Text('S').fontSize(18).fontWeight(FontWeight.Bold).fontColor(Color.White)
          .width(30).height(30).textAlign(TextAlign.Center).backgroundColor(TEAL).borderRadius(10)
        Text('STATE LAB').fontSize(14).fontWeight(FontWeight.Bold).fontColor(INK).letterSpacing(2)
      }
      Blank()
      Text('ARKTS  /  0' + (version + 1)).fontSize(10).fontColor(MUTED).letterSpacing(1)
    }.width('100%')
    Row({ space: 4 }) {
      ForEach(LABELS, (label: string, index: number) => {
        Button(label, { type: ButtonType.Normal })
          .id(`nav-${index}`).layoutWeight(1).height(38).fontSize(13).padding(0)
          .fontWeight(FontWeight.Medium).fontColor(version === index ? Color.White : MUTED)
          .backgroundColor(version === index ? accentOf(index) : CARD_BG).borderRadius(12)
          .onClick(() => {
            if (index !== version) {
              context.getRouter().replaceUrl({ url: URLS[index] });
            }
          })
      }, (label: string) => label)
    }.width('100%').padding(4).backgroundColor(CARD_BG).borderRadius(16)
  }.width('100%')
}

@Builder
export function ExperimentIntro(version: number) {
  Column({ space: 8 }) {
    Text('嵌套对象 · 商品列表').fontSize(11).fontColor(accentOf(version)).fontWeight(FontWeight.Medium)
    Text(TITLES[version]).fontSize(27).fontWeight(FontWeight.Bold).fontColor(INK)
    Text(DESCRIPTIONS[version]).fontSize(12).fontColor(MUTED)
    Row({ space: 6 }) {
      Text('products[0]').fontSize(11).fontColor(accentOf(version))
      Text('→').fontSize(11).fontColor(MUTED)
      Text('detail').fontSize(11).fontColor(accentOf(version))
      Text('→').fontSize(11).fontColor(MUTED)
      Text('price / stock').fontSize(11).fontColor(accentOf(version))
    }.padding({ top: 6 })
  }.width('100%').alignItems(HorizontalAlign.Start)
}

@Builder
export function ProductIdentity(id: string, name: string, subtitle: string) {
  Row({ space: 12 }) {
    Image(id === 'headphones' ? $r('app.media.headphones') : $r('app.media.speaker'))
      .width(54).height(64).objectFit(ImageFit.Contain)
    Column({ space: 7 }) {
      Text(name).fontSize(14).fontWeight(FontWeight.Bold).fontColor(INK)
      Text(subtitle).fontSize(10).fontColor(MUTED)
      Text(id === 'headphones' ? '01  修改目标' : '02  对照商品')
        .fontSize(9).fontColor(id === 'headphones' ? TEAL : MUTED)
    }.alignItems(HorizontalAlign.Start)
  }.layoutWeight(1)
}

interface PriceParams { price: number; stock: number; id: string; }

@Builder
export function PriceStock($$: PriceParams) {
  Text(`¥${$$.price}`).id(`price-${$$.id}`).fontSize(23).fontWeight(FontWeight.Bold).fontColor(INK)
  Text(`库存 ${$$.stock}`).id(`stock-${$$.id}`).fontSize(11).fontColor(MUTED)
}

interface ReadoutParams { actual: string; changes: number; version: number; }

@Builder
export function DataReadout($$: ReadoutParams) {
  Column({ space: 10 }) {
    Row() {
      Text('●  实际数据读数').fontSize(12).fontWeight(FontWeight.Medium).fontColor(accentOf($$.version))
      Blank()
      Text($$.changes === 0 ? '等待操作' : `已修改 ${$$.changes} 次`).id('change-count')
        .fontSize(10).fontColor(MUTED)
    }.width('100%')
    Text($$.actual).id('actual-data').fontSize(22).fontWeight(FontWeight.Bold).fontColor(INK)
    Text($$.changes === 0 ? '点击下方按钮，观察第一件商品与读数是否一致。' :
      ($$.version === 0 ? '数据已改变，商品卡片仍停留在初始值。' :
        $$.version === 3 ? '三个版本数据一致，只有 ① 的卡片停在初始值。' : '商品卡片与实际数据同步更新。'))
      .id('result-text').fontSize(11)
      .fontColor(($$.version === 0 || $$.version === 3) && $$.changes > 0 ? AMBER : MUTED)
  }.width('100%').padding(16).alignItems(HorizontalAlign.Start)
    .backgroundColor($$.version === 0 ? RED_T : BLUE_T).borderRadius(18)
}

interface ActionParams { modify: () => void; reset: () => void; changes: number; hint?: string; }

@Builder
export function ExperimentActions($$: ActionParams) {
  Column({ space: 8 }) {
    Row({ space: 10 }) {
      Button('修改第一件商品', { type: ButtonType.Normal }).id('modify-button')
        .layoutWeight(1).height(46).fontSize(14).fontWeight(FontWeight.Medium)
        .backgroundColor(TEAL).fontColor(Color.White).borderRadius(14)
        .enabled($$.changes < 5).onClick($$.modify)
      Button('重置', { type: ButtonType.Normal }).id('reset-button')
        .width(72).height(46).fontSize(13).fontColor(INK).backgroundColor(CARD_BG)
        .borderRadius(14).onClick($$.reset)
    }.width('100%')
    Text($$.hint ?? '每次价格 −30 元、库存 −1；对照商品保持原值。').fontSize(10).fontColor(MUTED)
  }.width('100%')
}

@Builder
export function MechanismNote(version: number) {
  Column({ space: 10 }) {
    Row() {
      Text('观察机制').fontSize(12).fontWeight(FontWeight.Bold).fontColor(INK)
      Blank()
      Text(version === 0 ? '浅层观察' : version === 1 ? '逐层观测' : '属性依赖')
        .fontSize(10).fontColor(accentOf(version))
    }.width('100%')
    Text(CODES[version]).fontFamily('monospace').fontSize(10).lineHeight(17)
      .fontColor('#D4D4D4').width('100%').padding(14).backgroundColor('#1E1E1E').borderRadius(12)
    Text(NOTES[version]).fontSize(11).fontColor(MUTED).lineHeight(18)
    Text('同一组数据 · 同一种操作 · 三种观察方式').fontSize(9).fontColor(MUTED)
  }.width('100%').alignItems(HorizontalAlign.Start)
}
