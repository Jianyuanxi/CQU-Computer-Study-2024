import { PlainProduct, plainProducts, V1Product, V1Detail, v1Products, V2Product, v2Products }
  from '../model/Products';
import { DemoHeader, ExperimentIntro, PriceStock, DataReadout, ExperimentActions, PAGE_BG, CARD_BG, RED, BLUE }
  from '../components/DemoParts';

// 三版同屏：同一次点击同时修改三套数据的 products[0].detail，看哪一版的卡片会刷新。
@Component
struct CmpDetailV1 {
  @ObjectLink detail: V1Detail;
  build() {
    Column({ space: 6 }) {
      PriceStock({ price: this.detail.price, stock: this.detail.stock, id: 'b' })
    }
  }
}

@Component
struct CmpProductV1 {
  @ObjectLink product: V1Product;
  build() {
    CmpDetailV1({ detail: this.product.detail })
  }
}

@ComponentV2
struct CmpProductV2 {
  @Require @Param product: V2Product;
  build() {
    Column({ space: 6 }) {
      PriceStock({ price: this.product.detail.price, stock: this.product.detail.stock, id: 'c' })
    }
  }
}

@Builder
function ColumnHead(no: string, title: string, sub: string, color: string) {
  Text(no + ' ' + title).fontSize(12).fontWeight(FontWeight.Bold).fontColor(Color.White)
    .backgroundColor(color).borderRadius(10).padding({ left: 8, right: 8, top: 3, bottom: 3 })
  Text(sub).fontSize(10).fontColor('#86909C').textAlign(TextAlign.Center).height(30)
  Image($r('app.media.headphones')).width(40).height(46).objectFit(ImageFit.Contain)
}

@Entry
@Component
struct Compare {
  @State plain: PlainProduct[] = plainProducts();   // ① 只用 @State
  @State linked: V1Product[] = v1Products();        // ② @Observed + @ObjectLink
  private traced: V2Product[] = v2Products();       // ③ @ObservedV2 + @Trace
  @State actual: string = '三版都是 ¥299 · 库存 20';
  @State changes: number = 0;

  private modify(): void {
    this.plain[0].detail.price -= 30;
    this.plain[0].detail.stock -= 1;
    this.linked[0].detail.price -= 30;
    this.linked[0].detail.stock -= 1;
    this.traced[0].detail.price -= 30;
    this.traced[0].detail.stock -= 1;
    this.actual = `三版都是 ¥${this.plain[0].detail.price} · 库存 ${this.plain[0].detail.stock}`;
    this.changes += 1;
  }

  private reset(): void {
    this.plain[0].detail.price = 299;
    this.plain[0].detail.stock = 20;
    this.linked[0].detail.price = 299;
    this.linked[0].detail.stock = 20;
    this.traced[0].detail.price = 299;
    this.traced[0].detail.stock = 20;
    this.actual = '三版都是 ¥299 · 库存 20';
    this.changes = 0;
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        DemoHeader(3, this.getUIContext())
        ExperimentIntro(3)
        Row({ space: 8 }) {
          Column({ space: 8 }) {
            ColumnHead('①', 'V1', '只用 @State', RED)
            Column({ space: 6 }) {
              PriceStock({ price: this.plain[0].detail.price, stock: this.plain[0].detail.stock, id: 'a' })
            }
          }.layoutWeight(1).padding({ top: 14, bottom: 16 }).backgroundColor(CARD_BG).borderRadius(16)
          Column({ space: 8 }) {
            ColumnHead('②', 'V1', '@Observed\n+ @ObjectLink', BLUE)
            CmpProductV1({ product: this.linked[0] })
          }.layoutWeight(1).padding({ top: 14, bottom: 16 }).backgroundColor(CARD_BG).borderRadius(16)
          Column({ space: 8 }) {
            ColumnHead('③', 'V2', '@ObservedV2\n+ @Trace', BLUE)
            CmpProductV2({ product: this.traced[0] })
          }.layoutWeight(1).padding({ top: 14, bottom: 16 }).backgroundColor(CARD_BG).borderRadius(16)
        }.width('100%')
        DataReadout({ actual: this.actual, changes: this.changes, version: 3 })
        ExperimentActions({ modify: () => this.modify(), reset: () => this.reset(), changes: this.changes,
          hint: '每次三个版本同时：价格 −30 元、库存 −1。' })
      }.width('100%').padding({ left: 22, right: 22, top: 16, bottom: 28 })
    }.width('100%').height('100%').backgroundColor(PAGE_BG).scrollBar(BarState.Off)
  }
}
