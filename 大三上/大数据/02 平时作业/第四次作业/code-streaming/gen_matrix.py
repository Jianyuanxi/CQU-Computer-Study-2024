#!/usr/bin/env python3
"""生成随机稀疏矩阵 A(M x N) 和 B(N x P)，每行一个非零元素：矩阵名,行,列,值。

用法：python3 gen_matrix.py M N P 密度 种子 > 输出文件
"""
import random
import sys

M, N, P = (int(x) for x in sys.argv[1:4])
density = float(sys.argv[4])
random.seed(int(sys.argv[5]))

for name, rows, cols in (("A", M, N), ("B", N, P)):
    for r in range(rows):
        for c in range(cols):
            if random.random() < density:
                print(f"{name},{r},{c},{random.randint(1, 9)}")
