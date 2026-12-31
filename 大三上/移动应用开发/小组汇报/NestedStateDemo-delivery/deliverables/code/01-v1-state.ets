// 独立示例：复制到一个空白项目的 pages/Index.ets 即可运行。
class Detail {
  price: number = 299;
  stock: number = 20;
  constructor(price: number, stock: number) { this.price = price; this.stock = stock; }
}
class Product {
  id: number;
  name: string;
  detail: Detail = new Detail(299, 20);
  constructor(id: number, name: string, price: number, stock: number) {
    this.id = id; this.name = name; this.detail = new Detail(price, stock);
  }
}

@Entry
@Component
struct Index {
  @State products: Product[] = [new Product(1, '耳机', 299, 20), new Product(2, '音箱', 199, 35)];

  build() {
    Column({ space: 20 }) {
      ForEach(this.products, (item: Product) => {
        Text(`${item.name}：¥${item.detail.price} / 库存 ${item.detail.stock}`)
      }, (item: Product) => item.id.toString())
      Button('修改第一件商品').onClick(() => {
        this.products[0].detail.price -= 30;
        this.products[0].detail.stock -= 1;
        // 数据改变，Text 不刷新；可在日志看到实际价格。
        console.info(`实际价格：${this.products[0].detail.price}`);
      })
    }.width('100%').padding(24)
  }
}
