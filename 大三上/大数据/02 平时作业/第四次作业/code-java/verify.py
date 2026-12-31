#!/usr/bin/env python3
"""不经过 MapReduce，单机直接计算 A x B，与作业输出逐项比对。

用法：python3 verify.py 矩阵输入文件 MapReduce输出文件
"""
import sys
from collections import defaultdict

A, B = defaultdict(dict), defaultdict(dict)  # A[i][j]，B[j][k]
for line in open(sys.argv[1]):
    name, r, c, v = line.strip().split(",")
    (A if name == "A" else B)[int(r)][int(c)] = float(v)

expect = defaultdict(float)
for i, row in A.items():
    for j, a in row.items():
        for k, b in B.get(j, {}).items():
            expect[(i, k)] += a * b
expect = {key: v for key, v in expect.items() if v != 0}

got = {}
for line in open(sys.argv[2]):
    key, v = line.strip().split("\t")
    i, k = key.split(",")
    got[(int(i), int(k))] = float(v)

diff = [key for key in expect.keys() | got.keys()
        if abs(expect.get(key, 0) - got.get(key, 0)) > 1e-9]
print(f"单机计算的非零元素：{len(expect)}，MapReduce 输出：{len(got)}，不一致：{len(diff)}")
print("校验通过" if not diff else f"校验失败，例如 {sorted(diff)[:5]}")
