#!/usr/bin/env python3
"""矩阵乘法 C = A x B 的 Reducer。

Shuffle 后同一个键 "i,k" 的值连续到达，其中包含 A 第 i 行和 B 第 k 列的非零元素。
按 j 配对相乘再求和：c_ik = sum_j a_ij * b_jk，输出 "i,k<TAB>c_ik"。
"""
import sys


def emit(key, a_row, b_col):
    # 只有 j 同时出现在两边才有乘积；稀疏存储下缺失即为 0
    total = sum(a_row[j] * b_col[j] for j in a_row.keys() & b_col.keys())
    if total != 0:
        print(f"{key}\t{total:g}")


cur_key, a_row, b_col = None, {}, {}
for line in sys.stdin:
    key, value = line.rstrip("\n").split("\t")
    if key != cur_key:
        if cur_key is not None:
            emit(cur_key, a_row, b_col)
        cur_key, a_row, b_col = key, {}, {}
    name, j, v = value.split(",")
    (a_row if name == "A" else b_col)[int(j)] = float(v)

if cur_key is not None:
    emit(cur_key, a_row, b_col)
