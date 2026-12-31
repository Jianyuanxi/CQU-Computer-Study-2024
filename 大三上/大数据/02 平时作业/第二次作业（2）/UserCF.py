# -*- coding: utf-8 -*-
"""UserCF：基于用户的协同过滤示例。

运行：在 VS Code 终端中执行 python UserCF.py
"""

import numpy as np
import pandas as pd


# 课件中的用户评分数据
user_data = {
    "user1": {"item1": 5, "item2": 3, "item3": 4, "item4": 4},
    "user2": {"item1": 3, "item2": 1, "item3": 2, "item4": 3, "item5": 3},
    "user3": {"item1": 4, "item2": 3, "item3": 4, "item4": 3, "item5": 5},
    "user4": {"item1": 3, "item2": 3, "item3": 1, "item4": 5, "item5": 4},
    "user5": {"item1": 1, "item2": 5, "item3": 5, "item4": 2, "item5": 1},
}


# 计算用户之间的皮尔逊相关系数
users = list(user_data)
similarity_matrix = pd.DataFrame(
    np.identity(len(users)), index=users, columns=users, dtype=float
)

for user1, items1 in user_data.items():
    for user2, items2 in user_data.items():
        if user1 == user2:
            continue

        vec1, vec2 = [], []
        for item, rating1 in items1.items():
            if item in items2:
                vec1.append(rating1)
                vec2.append(items2[item])

        # 课件数据中每一对用户都有足够的共同评分项
        if len(vec1) >= 2:
            similarity_matrix.loc[user1, user2] = np.corrcoef(vec1, vec2)[0, 1]


# 找出与 user1 最相似的 2 个用户
target_user = "user1"
num = 2
sim_users = (
    similarity_matrix.loc[target_user]
    .drop(labels=target_user)
    .sort_values(ascending=False)
    .head(num)
    .index.tolist()
)


# 使用皮尔逊相关系数加权预测 user1 对 item5 的评分
target_item = "item5"
weighted = 0.0
corr_sum = 0.0
for user in sim_users:
    corr = similarity_matrix.loc[target_user, user]
    user_mean = np.mean(list(user_data[user].values()))
    weighted += corr * (user_data[user][target_item] - user_mean)
    corr_sum += corr

target_mean = np.mean(list(user_data[target_user].values()))
prediction = target_mean + weighted / corr_sum


# 输出便于截图的完整结果
pd.set_option("display.float_format", lambda value: f"{value:.6f}")
print("=" * 72)
print("UserCF：基于用户的协同过滤")
print("=" * 72)
print("用户相似度矩阵：")
print(similarity_matrix)
print()
print(f"与 {target_user} 最相似的 {num} 个用户：{sim_users}")
print(f"{target_user} 对 {target_item} 的预测评分：{prediction:.3f}")
print("=" * 72)
