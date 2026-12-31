# -*- coding: utf-8 -*-
"""ItemCF：基于物品的协同过滤示例。

运行：在 VS Code 终端中执行 python ItemCF.py
"""

import numpy as np
import pandas as pd


# 课件中的物品评分数据
item_data = {
    "item1": {"user1": 5, "user2": 3, "user3": 4, "user4": 3, "user5": 1},
    "item2": {"user1": 3, "user2": 1, "user3": 3, "user4": 3, "user5": 5},
    "item3": {"user1": 4, "user2": 2, "user3": 4, "user4": 1, "user5": 5},
    "item4": {"user1": 4, "user2": 3, "user3": 3, "user4": 5, "user5": 2},
    "item5": {"user2": 3, "user3": 5, "user4": 4, "user5": 1},
}


# 计算物品之间的皮尔逊相关系数
items = list(item_data)
similarity_matrix = pd.DataFrame(
    np.identity(len(items)), index=items, columns=items, dtype=float
)

for item1, users1 in item_data.items():
    for item2, users2 in item_data.items():
        if item1 == item2:
            continue

        vec1, vec2 = [], []
        for user, rating1 in users1.items():
            if user in users2:
                vec1.append(rating1)
                vec2.append(users2[user])

        # 课件数据中每一对物品都有足够的共同评分用户
        if len(vec1) >= 2:
            similarity_matrix.loc[item1, item2] = np.corrcoef(vec1, vec2)[0, 1]


# 找出与 item5 最相似、且 user1 评分过的 2 个物品
target_user = "user1"
target_item = "item5"
num = 2
sim_items = []
sim_list = similarity_matrix.loc[target_item].sort_values(ascending=False).index.tolist()

for item in sim_list:
    if target_user in item_data[item]:
        sim_items.append(item)
    if len(sim_items) == num:
        break


# 使用皮尔逊相关系数加权预测 user1 对 item5 的评分
target_mean = np.mean(list(item_data[target_item].values()))
weighted_scores = 0.0
corr_sum = 0.0
for item in sim_items:
    corr = similarity_matrix.loc[target_item, item]
    user_mean = np.mean(list(item_data[item].values()))
    weighted_scores += corr * (item_data[item][target_user] - user_mean)
    corr_sum += corr

prediction = target_mean + weighted_scores / corr_sum


# 输出便于截图的完整结果
pd.set_option("display.float_format", lambda value: f"{value:.6f}")
print("=" * 72)
print("ItemCF：基于物品的协同过滤")
print("=" * 72)
print("物品相似度矩阵：")
print(similarity_matrix)
print()
print(f"与 {target_item} 最相似、且 {target_user} 评分过的 {num} 个物品：{sim_items}")
print(f"{target_user} 对 {target_item} 的预测评分：{prediction:.3f}")
print("=" * 72)
