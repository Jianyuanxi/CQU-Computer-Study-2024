#!/usr/bin/env python3
"""WordCount Mapper：逐行读标准输入，每个单词输出 "word\t1"。

默认按空白分词，与 Hadoop 自带 wordcount 一致；
设置环境变量 WC_SEP（如 -cmdenv WC_SEP=,）后，该字符也当作分隔符。
"""
import os
import re
import sys

sep = os.environ.get("WC_SEP", "")
splitter = re.compile("[\\s" + re.escape(sep) + "]+") if sep else None

for line in sys.stdin:
    words = splitter.split(line.strip()) if splitter else line.split()
    for word in words:
        if word:
            print(f"{word}\t1")
