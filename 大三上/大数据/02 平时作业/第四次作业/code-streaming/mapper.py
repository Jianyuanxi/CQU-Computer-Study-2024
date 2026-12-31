#!/usr/bin/env python3
"""矩阵乘法 C = A x B 的 Mapper（一步法）。

输入每行一个非零元素：  矩阵名,行号,列号,值   例如 A,0,2,3 或 B,2,1,4
A 是 M x N 矩阵，B 是 N x P 矩阵，M 和 P 由环境变量传入。
输出：  键 "i,k"  值 "A,j,a_ij" 或 "B,j,b_jk"
  A 的元素 a_ij 会参与 C 第 i 行的所有元素，因此复制 P 份（k = 0..P-1）
  B 的元素 b_jk 会参与 C 第 k 列的所有元素，因此复制 M 份（i = 0..M-1）
"""
import os
import sys

M = int(os.environ["MATRIX_M"])  # A 的行数 = C 的行数
P = int(os.environ["MATRIX_P"])  # B 的列数 = C 的列数

for line in sys.stdin:
    line = line.strip()
    if not line:
        continue
    name, r, c, v = line.split(",")
    if name == "A":
        i, j = r, c
        for k in range(P):
            print(f"{i},{k}\tA,{j},{v}")
    elif name == "B":
        j, k = r, c
        for i in range(M):
            print(f"{i},{k}\tB,{j},{v}")
