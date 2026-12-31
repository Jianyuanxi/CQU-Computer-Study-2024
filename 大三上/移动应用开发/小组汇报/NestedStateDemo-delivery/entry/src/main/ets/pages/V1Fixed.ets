import { V1Product, V1Detail, v1Products } from '../model/Products';
import { DemoHeader, ExperimentIntro, ProductIdentity, PriceStock, DataReadout, ExperimentActions,
  MechanismNote, PAGE_BG, CARD_BG } from '../components/DemoParts';

// 每一层观测对象由对应子组件直接接收，形成完整的 V1 观测链。
@Component
struct DetailView {
  @ObjectLink detail: V1Detail;
  productId: string = '';
  build() {
    Column({ space: 8 }) {
      PriceStock({ price: this.detail.price, stock: this.detail.stock, id: this.productId })
    }.alignItems(HorizontalAlign.End)
  }
}

@Component
struct ProductView {
  @ObjectLink product: V1Product;
  build() {
    Row({ space: 14 }) {
      ProductIdentity(this.product.id, this.product.name, this.product.subtitle)
      DetailView({ detail: this.product.detail, productId: this.product.id })
    }.width('100%').padding(16).backgroundColor(CARD_BG).borderRadius(20)
  }
}

@Entry
@Component
struct V1Fixed {
  @State products: V1Product[] = v1Products();
  @State actual: string = '¥299 · 库存 20';
  @State changes: number = 0;

  private modify(): void {
    this.products[0].detail.price -= 30;
    this.products[0].detail.stock -= 1;
    this.actual = `¥${this.products[0].detail.price} · 库存 ${this.products[0].detail.stock}`;
    this.changes += 1;
    console.info(`[NestedState][V1-ObjectLink] actual=${this.actual}`);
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
        DemoHeader(1, this.getUIContext())
        ExperimentIntro(1)
        Column({ space: 12 }) {
          ForEach(this.products, (product: V1Product) => {
            ProductView({ product: product })
          }, (product: V1Product) => product.id)
        }
        DataReadout({ actual: this.actual, changes: this.changes, version: 1 })
        ExperimentActions({ modify: () => this.modify(), reset: () => this.reset(), changes: this.changes })
        MechanismNote(1)
      }.width('100%').padding({ left: 22, right: 22, top: 16, bottom: 28 })
    }.width('100%').height('100%').backgroundColor(PAGE_BG).scrollBar(BarState.Off)
  }
}
