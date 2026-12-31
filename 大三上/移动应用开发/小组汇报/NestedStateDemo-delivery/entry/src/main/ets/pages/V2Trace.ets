import { V2Product, v2Products } from '../model/Products';
import { DemoHeader, ExperimentIntro, ProductIdentity, PriceStock, DataReadout, ExperimentActions,
  MechanismNote, PAGE_BG, CARD_BG } from '../components/DemoParts';

// 按商品拆分组件用于业务复用；不再需要给 detail 增加一层包装组件。
@ComponentV2
struct ProductViewV2 {
  @Require @Param product: V2Product;
  build() {
    Row({ space: 14 }) {
      ProductIdentity(this.product.id, this.product.name, this.product.subtitle)
      Column({ space: 8 }) {
        PriceStock({ price: this.product.detail.price, stock: this.product.detail.stock, id: this.product.id })
      }.alignItems(HorizontalAlign.End)
    }.width('100%').padding(16).backgroundColor(CARD_BG).borderRadius(20)
  }
}

@Entry
@ComponentV2
struct V2Trace {
  @Local products: V2Product[] = v2Products();
  @Local actual: string = '¥299 · 库存 20';
  @Local changes: number = 0;

  private modify(): void {
    this.products[0].detail.price -= 30;
    this.products[0].detail.stock -= 1;
    this.actual = `¥${this.products[0].detail.price} · 库存 ${this.products[0].detail.stock}`;
    this.changes += 1;
    console.info(`[NestedState][V2-Trace] actual=${this.actual}`);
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
        DemoHeader(2, this.getUIContext())
        ExperimentIntro(2)
        Column({ space: 12 }) {
          ForEach(this.products, (product: V2Product) => {
            ProductViewV2({ product: product })
          }, (product: V2Product) => product.id)
        }
        DataReadout({ actual: this.actual, changes: this.changes, version: 2 })
        ExperimentActions({ modify: () => this.modify(), reset: () => this.reset(), changes: this.changes })
        MechanismNote(2)
      }.width('100%').padding({ left: 22, right: 22, top: 16, bottom: 28 })
    }.width('100%').height('100%').backgroundColor(PAGE_BG).scrollBar(BarState.Off)
  }
}
