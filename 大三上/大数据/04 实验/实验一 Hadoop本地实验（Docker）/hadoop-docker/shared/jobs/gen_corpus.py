#!/usr/bin/env python3
"""生成服从 Zipf 分布的英文词语料，用于观察多分片 MapReduce 和 Combiner 效果。

用法：python3 gen_corpus.py 输出文件 目标MB
固定随机种子，任何时候生成的内容都一样，结果可复现。
"""
import random
import sys

out, target_mb = sys.argv[1], int(sys.argv[2])
rng = random.Random(20241212)

letters = "abcdefghijklmnopqrstuvwxyz"
vocab = sorted({"".join(rng.choice(letters) for _ in range(rng.randint(3, 9))) for _ in range(60000)})
rng.shuffle(vocab)
# Zipf：第 k 个词的权重 ∝ 1/k，少数高频词占大头，和真实文本相似
weights = [1 / (k + 1) for k in range(len(vocab))]

target = target_mb * 1024 * 1024
written = 0
with open(out, "w", encoding="ascii") as f:
    while written < target:
        words = rng.choices(vocab, weights=weights, k=200_000)
        lines = [" ".join(words[i:i + 12]) for i in range(0, len(words), 12)]
        chunk = "\n".join(lines) + "\n"
        f.write(chunk)
        written += len(chunk)
print(f"{out}: {written / 1024 / 1024:.1f} MB, vocab={len(vocab)}")
