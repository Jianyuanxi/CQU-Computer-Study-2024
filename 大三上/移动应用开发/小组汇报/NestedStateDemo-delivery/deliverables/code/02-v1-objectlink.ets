// 独立示例：复制到一个空白项目的 pages/Index.ets 即可运行。
@Observed
class Detail {
  price: number = 299;
  stock: number = 20;
  constructor(price: number, stock: number) { this.price = price; this.stock = stock; }
}
@Observed
class Product {
  id: number;
  name: string;
  detail: Detail = new Detail(299, 20);
  constructor(id: number, name: string, price: number, stock: number) {
    this.id = id; this.name = name; this.detail = new Detail(price, stock);
  }
}

@Component
struct DetailView {
  @ObjectLink detail: Detail;
  build() {
    Text(`¥${this.detail.price} / 库存 ${this.detail.stock}`)
  }
}
@Component
struct ProductView {
  @ObjectLink product: Product;
  build() {
    Row({ space: 12 }) {
      Text(this.product.name)
      DetailView({ detail: this.product.detail })
    }
  }
}

@Entry
@Component
struct Index {
  @State products: Product[] = [new Product(1, '耳机', 299, 20), new Product(2, '音箱', 199, 35)];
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
