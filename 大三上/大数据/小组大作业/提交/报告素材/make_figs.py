"""报告插图：架构图、修复流程图、三组对比、各场景用时。白底细线。"""
import os
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib import font_manager as fm
from matplotlib.patches import FancyBboxPatch, Polygon

OUT = os.path.dirname(os.path.abspath(__file__))
fm.fontManager.addfont("C:/Windows/Fonts/msyh.ttc")
plt.rcParams["font.family"] = "Microsoft YaHei"
plt.rcParams["axes.unicode_minus"] = False
DPI = 220


def box(ax, x, y, w, h, title, sub="", ec="#2C6DB0", fc="#EEF4FB", fs=11):
    ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0.02,rounding_size=0.08", ec=ec, fc=fc, lw=1.2))
    if sub:
        ax.text(x + w / 2, y + h * 0.64, title, ha="center", va="center", fontsize=fs, weight="bold", color="#13294B")
        ax.text(x + w / 2, y + h * 0.3, sub, ha="center", va="center", fontsize=fs - 2.5, color="#333333")
    else:
        ax.text(x + w / 2, y + h / 2, title, ha="center", va="center", fontsize=fs, weight="bold", color="#13294B")


def arrow(ax, x1, y1, x2, y2, text="", color="#333333", ls="-", tx=0, ty=0.12):
    ax.annotate("", xy=(x2, y2), xytext=(x1, y1),
                arrowprops=dict(arrowstyle="-|>", color=color, lw=1.1, linestyle=ls, shrinkA=0, shrinkB=0))
    if text:
        ax.text((x1 + x2) / 2 + tx, (y1 + y2) / 2 + ty, text, ha="center", va="bottom", fontsize=8.5, color="#444444")


def fig_arch():
    fig, ax = plt.subplots(figsize=(8.6, 5.4))
    ax.set_xlim(0, 10); ax.set_ylim(0, 6.3); ax.axis("off")
    # 第一层：数据流水线
    ax.text(0.1, 6.05, "数据流水线（常驻运行，不调用大模型）", fontsize=10, color="#2C6DB0", weight="bold")
    xs = [0.1, 2.1, 4.1, 6.1, 8.1]
    items = [("重放程序", "模拟业务系统\n120 条/秒"), ("Kafka", "主题 orders\n可倒带重读"), ("Flink SQL", "实时数仓作业\n质量监测作业"),
             ("MySQL", "明细/汇总/隔离区\n对账单/审计"), ("网页作战室", "FastAPI\n+ ECharts")]
    for x, (t, s) in zip(xs, items):
        box(ax, x, 4.55, 1.75, 1.25, t, s)
    for a, b in zip(xs[:-1], xs[1:]):
        arrow(ax, a + 1.75, 5.18, b, 5.18)
    # 第二层：检测与修复
    ax.text(2.9, 3.85, "检测与修复回路（报警后才启动）", fontsize=10, color="#1A8C7E", weight="bold")
    box(ax, 0.1, 2.45, 2.2, 1.2, "体检员（规则）", "每 10 秒查 dq_metrics\n与上游对账单", ec="#1A8C7E", fc="#ECF7F5")
    box(ax, 2.9, 2.45, 2.2, 1.2, "排错 Agent", "DeepSeek + 5 个只读工具\n只写方案，无执行权", ec="#6B4FBB", fc="#F2EFFA")
    box(ax, 5.7, 2.45, 2.0, 1.2, "影子作业", "独立消费组重读 Kafka\n结果写 sh* 隔离表", ec="#1A8C7E", fc="#ECF7F5")
    box(ax, 8.1, 2.45, 1.75, 1.2, "验收检查", "8 项确定性\n检查", ec="#1A8C7E", fc="#ECF7F5")
    arrow(ax, 2.3, 3.05, 2.9, 3.05, "报警")
    arrow(ax, 5.1, 3.05, 5.7, 3.05, "方案")
    arrow(ax, 7.7, 3.05, 8.1, 3.05)
    arrow(ax, 1.2, 4.55, 1.2, 3.65, "读指标", color="#1A8C7E", ls="--", tx=0.45, ty=-0.1)
    arrow(ax, 6.7, 4.55, 6.7, 3.65, "重读历史", color="#1A8C7E", ls="--", tx=0.55, ty=-0.1)
    # 第三层：人与执行
    ax.text(2.9, 1.6, "上线（人批准，程序执行）", fontsize=10, color="#B7791F", weight="bold")
    box(ax, 0.1, 0.25, 2.2, 1.2, "人工审批", "批准必须带方案编号", ec="#B7791F", fc="#FBF5E8")
    box(ax, 2.9, 0.25, 2.6, 1.2, "执行程序", "停旧作业留存档点、备份\n从故障前 1 分钟重算", ec="#B7791F", fc="#FBF5E8")
    box(ax, 6.1, 0.25, 1.9, 1.2, "线上复查", "8 项检查查线上表", ec="#B7791F", fc="#FBF5E8")
    box(ax, 8.4, 0.25, 1.45, 1.2, "自动回滚", "恢复旧作业\n与结果备份", ec="#C8322B", fc="#FBEDEC")
    ax.plot([8.95, 8.95, 1.2], [2.45, 2.1, 2.1], color="#555555", lw=1.1)
    arrow(ax, 1.2, 2.1, 1.2, 1.45, color="#555555")
    ax.text(5.6, 2.14, "全部合格才出批准按钮", ha="center", va="bottom", fontsize=8.5, color="#444444")
    arrow(ax, 2.3, 0.85, 2.9, 0.85)
    arrow(ax, 5.5, 0.85, 6.1, 0.85)
    arrow(ax, 8.0, 0.85, 8.4, 0.85, "不合格", color="#C8322B")
    fig.savefig(os.path.join(OUT, "fig_arch.png"), dpi=DPI, bbox_inches="tight", facecolor="white")
    plt.close(fig)


def diamond(ax, cx, cy, w, h, text):
    ax.add_patch(Polygon([(cx, cy + h / 2), (cx + w / 2, cy), (cx, cy - h / 2), (cx - w / 2, cy)], closed=True, ec="#333333", fc="white", lw=1.1))
    ax.text(cx, cy, text, ha="center", va="center", fontsize=9.5)


def rect(ax, cx, cy, w, h, text, ec="#333333"):
    ax.add_patch(FancyBboxPatch((cx - w / 2, cy - h / 2), w, h, boxstyle="round,pad=0.01,rounding_size=0.06", ec=ec, fc="white", lw=1.1))
    ax.text(cx, cy, text, ha="center", va="center", fontsize=9.5)


def fig_flow():
    fig, ax = plt.subplots(figsize=(7.2, 8.6))
    ax.set_xlim(0, 8); ax.set_ylim(0, 11.6); ax.axis("off")
    cx = 3.0
    rect(ax, cx, 11.1, 2.8, 0.6, "体检员每 10 秒检查一次")
    diamond(ax, cx, 10.0, 2.8, 1.0, "出现异常信号？")
    rect(ax, cx, 8.9, 2.8, 0.6, "调用 Agent 排查根因")
    rect(ax, cx, 7.9, 2.8, 0.6, "Agent 提出修复方案")
    diamond(ax, cx, 6.75, 2.8, 1.0, "影子验证 8 项合格？")
    diamond(ax, cx, 5.35, 2.8, 1.0, "人工批准？")
    rect(ax, cx, 4.25, 3.4, 0.6, "程序备份并从故障前重算")
    diamond(ax, cx, 3.1, 2.8, 1.0, "线上复查合格？")
    rect(ax, cx, 1.95, 2.8, 0.6, "事故恢复，记入审计")
    rect(ax, 6.5, 3.1, 2.2, 0.6, "自动回滚", ec="#C8322B")
    rect(ax, 6.5, 5.35, 2.2, 0.6, "不改线上，显示\n“数据仍异常”", ec="#333333")
    rect(ax, 6.5, 7.9, 2.2, 0.6, "Agent 读失败项\n改方案（最多 3 次）")
    for y1, y2 in ((10.8, 10.5), (9.5, 9.2), (8.6, 8.2), (7.6, 7.25), (6.25, 5.85), (4.85, 4.55), (3.95, 3.6), (2.6, 2.25)):
        arrow(ax, cx, y1, cx, y2)
    for y, t in ((9.35, "是"), (6.0, "是"), (4.6, "批准"), (2.33, "是")):
        ax.text(cx + 0.15, y, t, fontsize=8.5, color="#444444")
    # 否分支
    ax.plot([1.6, 0.9, 0.9], [10.0, 10.0, 11.1], color="#333", lw=1.1)
    arrow(ax, 0.9, 11.1, 1.6, 11.1)
    ax.text(1.0, 10.1, "否", fontsize=8.5, color="#444444")
    arrow(ax, 4.4, 6.75, 6.5, 6.75); arrow(ax, 6.5, 6.75, 6.5, 7.6)
    ax.text(5.3, 6.8, "否", fontsize=8.5, color="#444444")
    arrow(ax, 6.5, 8.2, 6.5, 8.5); ax.plot([6.5, 6.5], [8.2, 8.5], color="#333", lw=1.1)
    ax.plot([6.5, 4.4], [8.5, 8.5], color="#333", lw=1.1)
    arrow(ax, 4.4, 8.5, 4.4, 8.2)
    arrow(ax, 4.4, 5.35, 5.4, 5.35, "驳回")
    arrow(ax, 4.4, 3.1, 5.4, 3.1, "否", color="#C8322B")
    fig.savefig(os.path.join(OUT, "fig_flow.png"), dpi=DPI, bbox_inches="tight", facecolor="white")
    plt.close(fig)


def fig_compare():
    fig, ax = plt.subplots(figsize=(7.0, 3.6))
    groups = ["只用规则", "只给日志", "完整方案"]
    root = [15, 14, 15]; fixed = [0, 11, 15]
    x = range(3); w = 0.34
    b1 = ax.bar([i - w / 2 for i in x], root, w, color="#5FB3A6", label="根因判断正确")
    b2 = ax.bar([i + w / 2 for i in x], fixed, w, color="#2C6DB0", label="修好")
    for bars in (b1, b2):
        for b in bars:
            ax.text(b.get_x() + b.get_width() / 2, b.get_height() + 0.3, f"{int(b.get_height())}", ha="center", fontsize=10)
    ax.set_xticks(list(x)); ax.set_xticklabels(groups, fontsize=10.5)
    ax.set_ylim(0, 19.5); ax.set_yticks(range(0, 16, 5)); ax.set_ylabel("场景数（共 15 个）", fontsize=9.5)
    ax.spines[["top", "right"]].set_visible(False)
    ax.grid(axis="y", color="#E0E0E0", lw=0.6); ax.set_axisbelow(True)
    ax.legend(frameon=False, fontsize=9, loc="upper center", ncol=2)
    fig.savefig(os.path.join(OUT, "fig_compare.png"), dpi=DPI, bbox_inches="tight", facecolor="white")
    plt.close(fig)


def fig_time():
    names = ["金额单位元变分", "字段改名", "重复发送", "时区写错", "价格带符号", "商品编码丢失", "数据丢失", "毒丸记录",
             "真实大促", "灰度改单位", "改名又改单位", "欧式金额", "毫秒变秒", "误导的发布说明", "两种故障叠加"]
    det = [10, 10, 10, 10, 10, 10, 10, 6, 10, 20, 10, 10, 10, 10, 10]
    rep = [58, 50, 74, 135, 62, 86, 76, 90, 56, 103, 90, 62, 54, 52, 76]
    fig, ax = plt.subplots(figsize=(7.2, 5.0))
    y = list(range(len(names)))[::-1]
    ax.barh(y, rep, color="#C9D9EE", label="注入到交出诊断书")
    ax.barh(y, det, color="#2C6DB0", label="注入到报警")
    for yi, r in zip(y, rep):
        ax.text(r + 1.5, yi, f"{r}", va="center", fontsize=8.5)
    ax.set_yticks(y); ax.set_yticklabels(names, fontsize=9)
    ax.set_xlabel("秒", fontsize=9.5); ax.set_xlim(0, 150)
    ax.spines[["top", "right"]].set_visible(False)
    ax.grid(axis="x", color="#E0E0E0", lw=0.6); ax.set_axisbelow(True)
    ax.legend(frameon=False, fontsize=9, loc="lower right")
    fig.savefig(os.path.join(OUT, "fig_time.png"), dpi=DPI, bbox_inches="tight", facecolor="white")
    plt.close(fig)


if __name__ == "__main__":
    fig_arch(); fig_flow(); fig_compare(); fig_time()
    print("ok")
