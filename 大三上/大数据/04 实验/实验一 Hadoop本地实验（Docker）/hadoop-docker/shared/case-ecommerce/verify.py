#!/usr/bin/env python3
"""不经过 MapReduce，用单机 Python 从 HDFS 原始数据独立复算一遍，与作业链结果逐项核对。

用法：python3 verify.py 驱动程序日志 [TopN]
核对两项：① 6 个数据质量计数器；② 每省 Top-N 品类（名次、品类、金额、订单数）。
"""
import collections
import io
import re
import subprocess
import sys

log_path = sys.argv[1]
top_n = int(sys.argv[2]) if len(sys.argv) > 2 else 3


def cat(path):
    p = subprocess.Popen(["hdfs", "dfs", "-cat", path], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    for line in io.TextIOWrapper(p.stdout, encoding="utf-8"):
        yield line.rstrip("\n")
    p.wait()


products = {f[0]: (f[1], int(f[2])) for f in (l.split(",") for l in cat("/input/ecom/products/products.csv")) if len(f) == 3}
users = {f[0]: f[3] for f in (l.split(",") for l in cat("/input/ecom/users/*")) if len(f) == 4}

cnt = collections.Counter()
agg = collections.defaultdict(lambda: [0, 0])
INT = re.compile(r"[+-]?\d+")  # 与 Java Integer.parseInt 接受的格式一致
for line in cat("/input/ecom/orders/*"):
    f = line.split(",")
    if len(f) != 6 or not INT.fullmatch(f[3]) or int(f[3]) <= 0:
        cnt["MALFORMED"] += 1
        continue
    if f[5] != "PAID":
        cnt["NOT_PAID"] += 1
        continue
    if f[2] not in products:
        cnt["UNKNOWN_PRODUCT"] += 1
        continue
    cnt["VALID_ORDER"] += 1
    if f[1] not in users:
        cnt["ORPHAN_ORDER"] += 1
        continue
    cnt["JOINED_ORDER"] += 1
    cat_, price = products[f[2]]
    a = agg[(users[f[1]], cat_)]
    a[0] += int(f[3]) * price
    a[1] += 1

ok = True
print("① 数据质量计数器（MapReduce 计数器 vs 单机复算）")
mr = {m[1]: int(m[2]) for m in re.finditer(r"^COUNTER (\w+) (\d+)$", open(log_path, encoding="utf-8").read(), re.M)}
for k in ("MALFORMED", "NOT_PAID", "UNKNOWN_PRODUCT", "VALID_ORDER", "ORPHAN_ORDER", "JOINED_ORDER"):
    same = mr.get(k) == cnt[k]
    ok &= same
    print(f"   {k:16s} {mr.get(k, '缺失')!s:>10} {cnt[k]:>10}  {'一致' if same else '不一致'}")

expect = []
by_prov = collections.defaultdict(list)
for (prov, c), (cents, n) in agg.items():
    by_prov[prov].append((cents, c, n))
for prov in sorted(by_prov):
    for rank, (cents, c, n) in enumerate(sorted(by_prov[prov], reverse=True)[:top_n], 1):
        expect.append(f"{prov}\t{rank}\t{c}\t{cents // 100}.{cents % 100:02d}\t{n}")
got = sorted(cat("/output/ecom/3-topn/part-*"))
expect.sort()
print(f"\n② 每省 Top-{top_n}：MapReduce {len(got)} 行，单机复算 {len(expect)} 行")
diff = sorted(set(got) ^ set(expect))
ok &= not diff and len(got) == len(expect)
print("   逐行完全一致" if not diff else "   不一致的行：\n" + "\n".join(diff[:20]))
print("\n结论：" + ("全部核对通过" if ok else "存在不一致"))
sys.exit(0 if ok else 1)
