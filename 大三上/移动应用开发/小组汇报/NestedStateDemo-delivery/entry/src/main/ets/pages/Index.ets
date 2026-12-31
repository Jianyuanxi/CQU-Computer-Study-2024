import { PlainProduct, plainProducts } from '../model/Products';
import { DemoHeader, ExperimentIntro, ProductIdentity, PriceStock, DataReadout, ExperimentActions,
  MechanismNote, PAGE_BG, CARD_BG } from '../components/DemoParts';

// 版本一：数组引用未变，普通对象的深层属性变化不会通知 @State。
@Entry
@Component
struct Index {
  @State products: PlainProduct[] = plainProducts();
  @State actual: string = '¥299 · 库存 20';
  @State changes: number = 0;

  private modify(): void {
    this.products[0].detail.price -= 30;
    this.products[0].detail.stock -= 1;
    // 独立读数只更新下方读数区域；没有替换数组或强制刷新商品。
    this.actual = `¥${this.products[0].detail.price} · 库存 ${this.products[0].detail.stock}`;
    this.changes += 1;
    console.info(`[NestedState][V1-State] actual=${this.actual}`);
  }

  private reset(): void {
    this.products[0].detail.price = 299;
    this.products[0].detail.stock = 20;
    this.actual = '¥299 · 库存 20';
    this.changes = 0;
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        DemoHeader(0, this.getUIContext())
        ExperimentIntro(0)
        Column({ space: 12 }) {
          ForEach(this.products, (product: PlainProduct) => {
            Row({ space: 14 }) {
              ProductIdentity(product.id, product.name, product.subtitle)
              Column({ space: 8 }) {
                PriceStock({ price: product.detail.price, stock: product.detail.stock, id: product.id })
              }.alignItems(HorizontalAlign.End)
            }.width('100%').padding(16).backgroundColor(CARD_BG).borderRadius(20)
          }, (product: PlainProduct) => product.id)
        }
        DataReadout({ actual: this.actual, changes: this.changes, version: 0 })
        ExperimentActions({ modify: () => this.modify(), reset: () => this.reset(), changes: this.changes })
        MechanismNote(0)
      }.width('100%').padding({ left: 22, right: 22, top: 16, bottom: 28 })
    }.width('100%').height('100%').backgroundColor(PAGE_BG).scrollBar(BarState.Off)
  }
}
