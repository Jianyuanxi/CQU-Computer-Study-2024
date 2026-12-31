"""大作业结果图：24 小时用电波峰波谷折线、按类型/区域柱状图。数据来自 Hive 查询结果（10 段录像）。"""
import os
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

OUT = os.path.dirname(os.path.abspath(__file__))
plt.rcParams.update({
    "font.family": "Microsoft YaHei", "axes.unicode_minus": False,
    "figure.facecolor": "#fcfcfb", "axes.facecolor": "#fcfcfb",
    "axes.edgecolor": "#c3c2b7", "axes.labelcolor": "#52514e",
    "xtick.color": "#52514e", "ytick.color": "#52514e", "font.size": 12,
})
BLUE, INK, MUTED = "#2a78d6", "#0b0b0b", "#52514e"

hourly = [19132.8, 18951.6, 18885.5, 18956.5, 18907.3, 20795.9, 21208.8, 20919.5,
          20948.3, 20652.4, 27465.5, 28484.5, 27320.8, 27156.6, 28003.8, 27081.5,
          27238.4, 20936.4, 21183.3, 21207.5, 20366.1, 20811.5, 20141.1, 20639.5]
by_type = {"类型 0": 9229.1, "类型 1": 383215.0, "类型 2": 144951.1}
by_district = {"1 区": 97532.0, "2 区": 116551.7, "3 区": 112307.5, "4 区": 104987.4, "5 区": 106016.6}


def style(ax, title):
    ax.set_title(title, loc="left", color=INK, fontsize=15, pad=12)
    for s in ("top", "right"):
        ax.spines[s].set_visible(False)
    ax.grid(axis="y", color="#e6e5e0", linewidth=0.8)
    ax.set_axisbelow(True)


# 1. 波峰波谷折线
fig, ax = plt.subplots(figsize=(10, 5), dpi=200)
hours = list(range(1, 25))
ax.plot(hours, hourly, color=BLUE, linewidth=2, marker="o", markersize=5)
pk, tr = hourly.index(max(hourly)), hourly.index(min(hourly))
ax.annotate(f"波峰 {hours[pk]} 时\n{hourly[pk]:,.1f}", (hours[pk], hourly[pk]),
            xytext=(0, 14), textcoords="offset points", ha="center", va="bottom", color=INK)
ax.annotate(f"波谷 {hours[tr]} 时\n{hourly[tr]:,.1f}", (hours[tr], hourly[tr]),
            xytext=(0, -14), textcoords="offset points", ha="center", va="top", color=INK)
ax.axvspan(10.5, 17.5, color=BLUE, alpha=0.07, linewidth=0)
ax.text(14, 19300, "用电高峰 11～17 时", ha="center", color=MUTED, fontsize=11)
ax.set_xticks(hours)
ax.set_xlim(0.5, 24.5)
ax.set_ylim(17000, 30500)
ax.set_xlabel("时段（2019-01-01，小时）")
ax.set_ylabel("全部用户用电量合计")
style(ax, "24 小时用电量波峰波谷（crest_trough）")
fig.tight_layout()
fig.savefig(os.path.join(OUT, "chart_crest_trough.png"))


# 2/3. 柱状图
def bars(data, title, fname, xlabel):
    fig, ax = plt.subplots(figsize=(8, 5), dpi=200)
    names, vals = list(data), list(data.values())
    b = ax.bar(names, vals, color=BLUE, width=0.55)
    for rect, v in zip(b, vals):
        ax.text(rect.get_x() + rect.get_width() / 2, v, f"{v:,.1f}",
                ha="center", va="bottom", color=INK, fontsize=11)
    ax.set_xlabel(xlabel)
    ax.set_ylabel("用电量合计")
    ax.margins(y=0.12)
    style(ax, title)
    fig.tight_layout()
    fig.savefig(os.path.join(OUT, fname))


bars(by_type, "按用电类型统计用电量（user_electric）", "chart_by_type.png", "用电类型")
bars(by_district, "按区域统计用电量（district_electric）", "chart_by_district.png", "区域")
print("ok")
