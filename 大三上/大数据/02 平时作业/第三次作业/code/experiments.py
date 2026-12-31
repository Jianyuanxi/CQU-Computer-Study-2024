"""PCA 两组实验：鸢尾花数据降维、灰度图像压缩。结果写到 ../图 和 results.json。"""
import json
import pathlib

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
from sklearn.datasets import load_iris, load_sample_image
from sklearn.decomposition import PCA as SkPCA
from sklearn.model_selection import StratifiedKFold
from sklearn.neighbors import KNeighborsClassifier
from sklearn.preprocessing import StandardScaler

from pca import PCA

HERE = pathlib.Path(__file__).resolve().parent
FIG = HERE.parent / "图"
FIG.mkdir(exist_ok=True)
plt.rcParams["font.sans-serif"] = ["Microsoft YaHei", "SimHei"]
plt.rcParams["axes.unicode_minus"] = False
plt.rcParams["savefig.dpi"] = 200
res = {}

# ---------------- 实验一：鸢尾花 ----------------
iris = load_iris()
X, y = iris.data, iris.target
feat = ["花萼长度", "花萼宽度", "花瓣长度", "花瓣宽度"]

raw = PCA().fit(X)
std = PCA(standardize=True).fit(X)
res["iris_raw_eig"] = raw.explained_variance_all_.round(4).tolist()
res["iris_raw_ratio"] = (raw.explained_variance_all_ / raw.explained_variance_all_.sum()).round(4).tolist()
res["iris_std_eig"] = std.explained_variance_all_.round(4).tolist()
res["iris_std_ratio"] = (std.explained_variance_all_ / std.explained_variance_all_.sum()).round(4).tolist()
res["iris_std_vectors"] = std.components_.round(4).tolist()
res["iris_std_loadings"] = std.loadings_.round(4).tolist()
res["iris_var_std"] = X.var(axis=0, ddof=1).round(4).tolist()

# 与 sklearn 对比（标准化后的数据）
Zs = StandardScaler().fit_transform(X) * np.sqrt(149 / 150)  # sklearn 用 ddof=0，换成 ddof=1
sk = SkPCA().fit(Zs)
own_T = std.transform(X)
sk_T = sk.transform(Zs)
sign = np.sign((own_T * sk_T).sum(axis=0))
res["cmp_eig_maxdiff"] = float(np.abs(sk.explained_variance_ - std.explained_variance_all_).max())
res["cmp_score_maxdiff"] = float(np.abs(own_T - sk_T * sign).max())
res["cmp_ratio_maxdiff"] = float(np.abs(sk.explained_variance_ratio_ - std.explained_variance_ratio_).max())

# 图1：碎石图 + 累计贡献率
fig, ax = plt.subplots(1, 2, figsize=(9, 3.4))
idx = np.arange(1, 5)
for a, m, t in [(ax[0], raw, "原始数据（仅中心化）"), (ax[1], std, "标准化后")]:
    r = m.explained_variance_all_ / m.explained_variance_all_.sum()
    a.bar(idx, r * 100, color="#4C72B0", width=0.55, label="单个贡献率")
    a.plot(idx, np.cumsum(r) * 100, "o-", color="#DD8452", label="累计贡献率")
    a.axhline(85, ls="--", color="gray", lw=1)
    for i, v in zip(idx, np.cumsum(r) * 100):
        a.text(i, v + 2, f"{v:.1f}%", ha="center", fontsize=8)
    a.set_xticks(idx, [f"PC{i}" for i in idx])
    a.set_ylim(0, 110)
    a.set_ylabel("方差贡献率 / %")
    a.set_title(t, fontsize=10)
    a.legend(fontsize=8, loc="center right")
fig.tight_layout()
fig.savefig(FIG / "图1-碎石图.png")
plt.close(fig)

# 图2：二维得分散点 + 载荷箭头（双标图）
T = std.transform(X)
fig, ax = plt.subplots(figsize=(6.2, 4.6))
colors = ["#4C72B0", "#DD8452", "#55A868"]
names = ["山鸢尾 setosa", "变色鸢尾 versicolor", "维吉尼亚鸢尾 virginica"]
for c in range(3):
    ax.scatter(T[y == c, 0], T[y == c, 1], s=16, color=colors[c], alpha=0.75, label=names[c])
L = std.loadings_
for j in range(4):
    ax.arrow(0, 0, L[j, 0] * 2.2, L[j, 1] * 2.2, color="#C44E52", width=0.012, head_width=0.09)
    dy = {2: 0.22, 3: -0.22}.get(j, 0)            # 花瓣两项方向几乎重合，标签上下错开
    ax.text(L[j, 0] * 2.55, L[j, 1] * 2.55 + dy, feat[j], color="#C44E52", fontsize=9,
            ha="center", va="center", bbox=dict(fc="white", ec="none", alpha=0.8, pad=1))
r = std.explained_variance_all_ / std.explained_variance_all_.sum()
ax.set_xlabel(f"PC1（{r[0]*100:.1f}%）")
ax.set_ylabel(f"PC2（{r[1]*100:.1f}%）")
ax.axhline(0, color="gray", lw=0.5)
ax.axvline(0, color="gray", lw=0.5)
ax.legend(fontsize=8, loc="lower right")
fig.tight_layout()
fig.savefig(FIG / "图2-鸢尾花双标图.png")
plt.close(fig)

# 保留维度 k 对重构误差与分类的影响
cv = StratifiedKFold(5, shuffle=True, random_state=2026)
rows = []
for k in range(1, 5):
    m = PCA(k, standardize=True).fit(X)
    Xr = m.inverse_transform(m.transform(X))
    mse = float(((X - Xr) ** 2).mean())
    rel = float(np.linalg.norm(X - Xr) / np.linalg.norm(X - X.mean(0)))
    # 每折内重新拟合 PCA，避免用到测试折信息
    accs = []
    for tr, te in cv.split(X, y):
        mk = PCA(k, standardize=True).fit(X[tr])
        clf = KNeighborsClassifier(5).fit(mk.transform(X[tr]), y[tr])
        accs.append(clf.score(mk.transform(X[te]), y[te]))
    rows.append({"k": k, "cum_ratio": float(m.explained_variance_ratio_.sum()), "mse": mse,
                 "rel": rel, "acc": float(np.mean(accs)), "acc_std": float(np.std(accs))})
res["iris_k"] = rows

# ---------------- 实验二：灰度图像压缩 ----------------
img = load_sample_image("china.jpg").astype(float)
gray = img @ np.array([0.299, 0.587, 0.114])          # 427×640
h, w = gray.shape
res["img_shape"] = [h, w]
full = PCA().fit(gray)
cum = np.cumsum(full.explained_variance_all_) / full.explained_variance_all_.sum()
res["img_k90"] = int(np.searchsorted(cum, 0.90) + 1)
res["img_k95"] = int(np.searchsorted(cum, 0.95) + 1)
res["img_k99"] = int(np.searchsorted(cum, 0.99) + 1)
ks = [5, 20, 50, 100]
img_rows = []
fig, ax = plt.subplots(2, 3, figsize=(10, 4.8))
ax = ax.ravel()
ax[0].imshow(gray, cmap="gray", vmin=0, vmax=255)
ax[0].set_title(f"原图 {h}×{w}", fontsize=10)
for i, k in enumerate(ks, start=1):
    m = PCA(k).fit(gray)
    rec = np.clip(m.inverse_transform(m.transform(gray)), 0, 255)
    mse = float(((gray - rec) ** 2).mean())
    psnr = float(10 * np.log10(255 ** 2 / mse))
    stored = h * k + k * w + w                      # 得分 + 主成分 + 均值
    img_rows.append({"k": k, "cum": float(cum[k - 1]), "psnr": psnr,
                     "ratio": stored / (h * w)})
    ax[i].imshow(rec, cmap="gray", vmin=0, vmax=255)
    ax[i].set_title(f"k={k}  PSNR={psnr:.1f} dB", fontsize=10)
ax[5].plot(np.arange(1, len(cum) + 1), cum * 100, color="#4C72B0")
for k in ks:
    ax[5].plot(k, cum[k - 1] * 100, "o", color="#DD8452", ms=4)
ax[5].set_xlim(0, 200)
ax[5].set_xlabel("主成分个数 k", fontsize=9)
ax[5].set_ylabel("累计贡献率 / %", fontsize=9)
ax[5].set_title("累计贡献率曲线", fontsize=10)
for a in ax[:5]:
    a.axis("off")
fig.tight_layout()
fig.savefig(FIG / "图3-图像压缩重构.png")
plt.close(fig)
res["img_rows"] = img_rows

(HERE / "results.json").write_text(json.dumps(res, ensure_ascii=False, indent=1), encoding="utf-8")
print(json.dumps(res, ensure_ascii=False, indent=1))
