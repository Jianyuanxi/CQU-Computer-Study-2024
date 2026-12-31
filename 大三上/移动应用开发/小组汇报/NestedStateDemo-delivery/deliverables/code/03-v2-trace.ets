// 独立示例：复制到一个支持 V2 的空白项目 pages/Index.ets 即可运行。
@ObservedV2
class Detail {
  @Trace price: number = 299;
  @Trace stock: number = 20;
  constructor(price: number, stock: number) { this.price = price; this.stock = stock; }
}
@ObservedV2
class Product {
  id: number;
  name: string;
  @Trace detail: Detail = new Detail(299, 20);
  constructor(id: number, name: string, price: number, stock: number) {
    this.id = id; this.name = name; this.detail = new Detail(price, stock);
  }
}

@ComponentV2
struct ProductView {
  @Require @Param product: Product;
  build() {
    // 不再需要 DetailView 包装层；直接读取嵌套的 @Trace 属性。
    Text(`${this.product.name}：¥${this.product.detail.price} / 库存 ${this.product.detail.stock}`)
  }
}

@Entry
@ComponentV2
struct Index {
  @Local products: Product[] = [new Product(1, '耳机', 299, 20), new Product(2, '音箱', 199, 35)];
  build() {
    Column({ space: 20 }) {
      ForEach(this.products, (item: Product) => {
        ProductView({ product: item })
      }, (item: Product) => item.id.toString())
      Button('修改第一件商品').onClick(() => {
        this.products[0].detail.price -= 30;
        this.products[0].detail.stock -= 1;
      })
    }.width('100%').padding(24)
  }
}
