// 三套模型互相独立，同一组初始值和同一种深层写操作。
export class PlainDetail {
  price: number;
  stock: number;
  constructor(price: number, stock: number) { this.price = price; this.stock = stock; }
}

export class PlainProduct {
  id: string;
  name: string;
  subtitle: string;
  detail: PlainDetail;
  constructor(id: string, name: string, subtitle: string, price: number, stock: number) {
    this.id = id; this.name = name; this.subtitle = subtitle;
    this.detail = new PlainDetail(price, stock);
  }
}

export function plainProducts(): PlainProduct[] {
  return [new PlainProduct('headphones', '轻音头戴耳机', '曜石蓝 / 无线降噪', 299, 20),
    new PlainProduct('speaker', '随行蓝牙音箱', '暖沙色 / 便携款', 199, 35)];
}

@Observed
export class V1Detail {
  price: number;
  stock: number;
  constructor(price: number, stock: number) { this.price = price; this.stock = stock; }
}

@Observed
export class V1Product {
  id: string;
  name: string;
  subtitle: string;
  detail: V1Detail;
  constructor(id: string, name: string, subtitle: string, price: number, stock: number) {
    this.id = id; this.name = name; this.subtitle = subtitle;
    this.detail = new V1Detail(price, stock);
  }
}

export function v1Products(): V1Product[] {
  return [new V1Product('headphones', '轻音头戴耳机', '曜石蓝 / 无线降噪', 299, 20),
    new V1Product('speaker', '随行蓝牙音箱', '暖沙色 / 便携款', 199, 35)];
}

@ObservedV2
export class V2Detail {
  @Trace price: number = 0;
  @Trace stock: number = 0;
  constructor(price: number, stock: number) { this.price = price; this.stock = stock; }
}

@ObservedV2
export class V2Product {
  id: string;
  name: string;
  subtitle: string;
  @Trace detail: V2Detail = new V2Detail(0, 0);
  constructor(id: string, name: string, subtitle: string, price: number, stock: number) {
    this.id = id; this.name = name; this.subtitle = subtitle;
    this.detail = new V2Detail(price, stock);
  }
}

export function v2Products(): V2Product[] {
  return [new V2Product('headphones', '轻音头戴耳机', '曜石蓝 / 无线降噪', 299, 20),
    new V2Product('speaker', '随行蓝牙音箱', '暖沙色 / 便携款', 199, 35)];
}
