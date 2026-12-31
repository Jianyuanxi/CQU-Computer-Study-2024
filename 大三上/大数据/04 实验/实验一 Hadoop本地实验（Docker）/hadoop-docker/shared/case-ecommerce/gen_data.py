#!/usr/bin/env python3
"""生成电商模拟数据（固定随机种子，可复现）。

用法：python3 gen_data.py 输出目录 [订单行数]
  users.csv     user_id,gender,age,province          20 万用户，省份按人口加权
  products.csv  product_id,category,price_cents      3000 个商品，12 个品类
  orders.log    order_id,user_id,product_id,qty,ts,status
                默认 500 万行；故意混入脏数据：格式错误、未支付、不存在的商品、不存在的用户
"""
import bisect
import itertools
import os
import random
import sys

out_dir = sys.argv[1]
n_orders = int(sys.argv[2]) if len(sys.argv) > 2 else 5_000_000
os.makedirs(out_dir, exist_ok=True)
rng = random.Random(20241212)

PROVINCES = [("广东", 126), ("山东", 101), ("河南", 99), ("江苏", 85), ("四川", 84), ("河北", 75), ("湖南", 66),
             ("浙江", 65), ("安徽", 61), ("湖北", 58), ("广西", 50), ("云南", 47), ("江西", 45), ("辽宁", 43),
             ("福建", 41), ("陕西", 40), ("贵州", 39), ("山西", 35), ("重庆", 32), ("黑龙江", 31), ("新疆", 26),
             ("甘肃", 25), ("上海", 25), ("内蒙古", 24), ("吉林", 24), ("北京", 22), ("天津", 14), ("海南", 10),
             ("宁夏", 7), ("青海", 6), ("西藏", 4)]
CATEGORIES = {"手机数码": (99900, 699900), "电脑办公": (199900, 999900), "家用电器": (29900, 599900),
              "服装鞋帽": (5900, 59900), "美妆个护": (3900, 49900), "食品生鲜": (990, 19900),
              "图书音像": (1990, 12900), "运动户外": (4900, 159900), "母婴玩具": (2900, 39900),
              "家居家装": (1900, 299900), "珠宝首饰": (29900, 999900), "医药保健": (1990, 59900)}
N_USERS, N_PRODUCTS = 200_000, 3000


def picker(weights):
    """返回按权重抽样的函数（累积权重 + 二分，比 random.choices 逐个调用快）"""
    cum = list(itertools.accumulate(weights))
    total = cum[-1]
    return lambda: bisect.bisect(cum, rng.random() * total)


# 商品
cats = list(CATEGORIES)
products_by_cat = {c: [] for c in cats}
with open(f"{out_dir}/products.csv", "w", encoding="utf-8", newline="\n") as f:
    for i in range(N_PRODUCTS):
        c = cats[i % len(cats)]
        lo, hi = CATEGORIES[c]
        price = int(lo * (hi / lo) ** rng.random())  # 对数均匀：便宜货多、贵的少
        pid = f"P{i:05d}"
        products_by_cat[c].append(pid)
        f.write(f"{pid},{c},{price}\n")

# 用户
pick_prov = picker([w for _, w in PROVINCES])
user_prov = []
with open(f"{out_dir}/users.csv", "w", encoding="utf-8", newline="\n") as f:
    for i in range(1, N_USERS + 1):
        p = PROVINCES[pick_prov()][0]
        user_prov.append(p)
        f.write(f"U{i:06d},{rng.choice('MF')},{rng.randint(18, 65)},{p}\n")

# 每个省对品类有不同偏好，Top-N 结果才有差异
prov_cat_pick = {p: picker([rng.uniform(0.3, 3.0) for _ in cats]) for p, _ in PROVINCES}
pick_qty = picker([60, 22, 10, 5, 3])
pick_status = picker([90, 6, 4])
STATUS = ["PAID", "REFUNDED", "CANCELLED"]
T0 = 1767196800  # 2026-01-01 00:00:00 +08:00

with open(f"{out_dir}/orders.log", "w", encoding="utf-8", newline="\n") as f:
    buf = []
    for i in range(n_orders):
        r = rng.random()
        if r < 0.002:  # 0.2% 脏行
            buf.append(rng.choice(["", f"O{i:08d},U000001", f"O{i:08d},U000001,P00001,abc,{T0},PAID",
                                   f"O{i:08d},U000001,P00001,-1,{T0},PAID"]))
            continue
        uidx = int(N_USERS * rng.random() ** 2)  # 活跃度长尾：少数用户贡献大量订单
        uid = f"U{uidx + 1:06d}"
        prov = user_prov[uidx]
        if r < 0.004:  # 0.2% 用户表里不存在的用户
            uid = f"U9{rng.randint(0, 99999):05d}"
        c = cats[prov_cat_pick[prov]()]
        pid = rng.choice(products_by_cat[c])
        if 0.004 <= r < 0.005:  # 0.1% 商品表里不存在的商品（与上面的孤儿用户区间不重叠，两种脏数据都能触发）
            pid = f"P9{rng.randint(0, 9999):04d}"
        buf.append(f"O{i:08d},{uid},{pid},{pick_qty() + 1},{T0 + rng.randint(0, 365 * 86400 - 1)},{STATUS[pick_status()]}")
        if len(buf) >= 100_000:
            f.write("\n".join(buf) + "\n")
            buf.clear()
    if buf:
        f.write("\n".join(buf) + "\n")

for name in ("users.csv", "products.csv", "orders.log"):
    print(f"{name:13s} {os.path.getsize(f'{out_dir}/{name}') / 1024 / 1024:8.1f} MB")
