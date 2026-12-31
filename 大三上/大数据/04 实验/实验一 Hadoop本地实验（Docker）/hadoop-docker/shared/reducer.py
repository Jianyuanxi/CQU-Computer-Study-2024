#!/usr/bin/env python3
"""WordCount Reducer：累加同一单词的计数。

Hadoop Streaming 保证 Reducer 收到的输入已按键排序，相同单词连续出现，
所以只需记住当前单词，换词时输出，内存占用与数据量无关。
同一脚本也可作 Combiner（-combiner），输入输出格式相同。
"""
import sys

current, total = None, 0
for line in sys.stdin:
    word, _, count = line.rstrip("\n").partition("\t")
    if not count:
        continue
    if word != current:
        if current is not None:
            print(f"{current}\t{total}")
        current, total = word, 0
    total += int(count)

if current is not None:
    print(f"{current}\t{total}")
