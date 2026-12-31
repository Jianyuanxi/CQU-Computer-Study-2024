"""生成《数据急诊室》课程大作业报告：标准学术论文格式（封面无页码、摘要、目录、三线表、上标引用、WPS 校验）。"""
import os
import re
import sys

import docx
from docx.enum.section import WD_SECTION
from docx.enum.text import WD_BREAK, WD_TAB_ALIGNMENT, WD_TAB_LEADER
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Pt, RGBColor

sys.path.insert(0, r"C:/Users/16228/.claude/skills/wps-docs/scripts")
from docx_writer import Writer, font, ppr, STYLE  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
IMG = r"D:\16228\desktop\大三上\大数据\小组大作业\PPT\数据急诊室答辩_20261202\images"
COVER = r"D:\16228\desktop\形策论文封面.docx"
OUT = os.path.join(os.path.dirname(HERE), "数据急诊室-课程报告.docx")

# 目录页码映射（第一轮生成后由脚本自动回填精确正文页码）
TOC_PAGES = {
    "1  项目背景": 2,
    "1.1  数据流水线故障多、修复慢": 2,
    "1.2  静默错误：作业成功，数据却是错的": 2,
    "1.3  AI 进入数据运维的机会与风险": 3,
    "1.4  本文工作": 3,
    "2  项目目标": 4,
    "3  重点与难点分析": 4,
    "3.1  核心重点": 5,
    "3.2  关键难点": 6,
    "4  实现内容": 7,
    "4.1  总体架构与功能模块": 7,
    "4.2  数据与故障注入": 8,
    "4.3  实时数仓、质量监测与高并发稳定性": 9,
    "4.4  排错 Agent": 10,
    "4.5  隔离回放验证": 11,
    "4.6  审批、上线与回滚": 13,
    "4.7  标准答案评测": 14,
    "4.8  网页作战室": 14,
    "4.9  部署与一键启动": 15,
    "5  实验结果与效果展示": 15,
    "5.1  实验设置": 15,
    "5.2  十五个场景的结果": 15,
    "5.3  三组对比": 17,
    "5.4  用时与费用": 18,
    "5.5  演示过程": 18,
    "5.6  功能验收": 20,
    "6  创新点": 21,
    "6.1  主动发现隐错：轻量哨兵 10 秒预警": 21,
    "6.2  隔离回放验证：先验证、后上线": 21,
    "6.3  人机协同排错：灵活追问与权限硬隔离": 21,
    "7  遇到的问题与解决": 21,
    "7.1  只修 MySQL，错值很快又回来": 22,
    "7.2  自动回滚只撤作业，没撤数据": 22,
    "7.3  人工驳回后顶栏误显示“正常”": 22,
    "7.4  刚恢复就注入新故障，未触发报警": 22,
    "8  总结": 22,
    "参考文献": 23,
}


def set_text(p, text):
    runs = p.runs
    first, *rest = text.split("\n")
    runs[0].text = first
    for r in runs[1:]:
        r._element.getparent().remove(r._element)
    for line in rest:
        runs[0].add_break()
        runs[0].add_text(line)
    if rest:
        n = first.index("：") + 1
        ind = p._p.pPr.find(qn("w:ind"))
        for a in list(ind.attrib):
            del ind.attrib[a]
        ind.set(qn("w:left"), str(1200 + n * 300))
        ind.set(qn("w:hanging"), str(n * 300))


def clear_footer(sec):
    sec.footer.is_linked_to_previous = False
    for p in list(sec.footer.paragraphs):
        p.text = ""


def add_page_number_footer(sec, start_at=1):
    sec.footer.is_linked_to_previous = False
    for p in list(sec.footer.paragraphs):
        p.text = ""
    p = sec.footer.paragraphs[0]
    ppr(p, [("w:jc", {"w:val": "center"}), ("w:ind", {"w:firstLine": "0"})])
    # 设置该节页码从 start_at 开始
    sectPr = sec._sectPr
    old_pg = sectPr.find(qn("w:pgNumType"))
    if old_pg is not None:
        sectPr.remove(old_pg)
    pg = OxmlElement("w:pgNumType")
    pg.set(qn("w:start"), str(start_at))
    sectPr.append(pg)
    # 插入 PAGE 域
    for fld_type, text in (("begin", None), (None, " PAGE "), ("separate", None), ("end", None)):
        r = p.add_run()
        font(r, "Times New Roman", "宋体", 10.5)
        if fld_type:
            fc = OxmlElement("w:fldChar")
            fc.set(qn("w:fldCharType"), fld_type)
            r._r.append(fc)
        else:
            it = OxmlElement("w:instrText")
            it.set("{http://www.w3.org/XML/1998/namespace}space", "preserve")
            it.text = text
            r._r.append(it)


def set_border(el, side, val, sz="0", color="000000"):
    b = el.find(qn(f"w:{side}"))
    if b is None:
        b = OxmlElement(f"w:{side}")
        el.append(b)
    b.set(qn("w:val"), val)
    if val != "nil":
        b.set(qn("w:sz"), sz)
        b.set(qn("w:space"), "0")
        b.set(qn("w:color"), color)
    else:
        for a in ("w:sz", "w:space", "w:color"):
            b.attrib.pop(qn(a), None)


def to_three_line(tbl):
    """将 python-docx 表格转为标准学术三线表（顶底 1.5pt、表头下 0.5pt、无竖线）。"""
    tblPr = tbl._tbl.tblPr
    # 移除 TableGrid 样式防止默认竖线覆盖
    st = tblPr.find(qn("w:tblStyle"))
    if st is not None:
        tblPr.remove(st)
    borders = tblPr.find(qn("w:tblBorders"))
    if borders is None:
        borders = OxmlElement("w:tblBorders")
        tblPr.append(borders)
    set_border(borders, "top", "single", "12", "000000")     # 1.5pt 粗顶线
    set_border(borders, "bottom", "single", "12", "000000")  # 1.5pt 粗底线
    for side in ("left", "right", "insideH", "insideV"):
        set_border(borders, side, "nil")
    # 表头行下细线 0.5pt
    if len(tbl.rows) > 0:
        for cell in tbl.rows[0].cells:
            tcPr = cell._tc.get_or_add_tcPr()
            tcB = tcPr.find(qn("w:tcBorders"))
            if tcB is None:
                tcB = OxmlElement("w:tcBorders")
                tcPr.append(tcB)
            set_border(tcB, "bottom", "single", "4", "000000")


# 每个目录项对应一个书签，目录用超链接 + PAGEREF 域跳转到书签
BOOKMARKS = {t: f"_Toc{i:04d}" for i, t in enumerate(TOC_PAGES, 1)}


def add_bookmark(p, name, bid):
    start = OxmlElement("w:bookmarkStart")
    start.set(qn("w:id"), str(bid))
    start.set(qn("w:name"), name)
    end = OxmlElement("w:bookmarkEnd")
    end.set(qn("w:id"), str(bid))
    pPr = p._p.pPr
    if pPr is not None:
        pPr.addnext(start)
    else:
        p._p.insert(0, start)
    p._p.append(end)


class AcademicWriter(Writer):
    """在 docx_writer.Writer 基础上增加：上标引用 [1]、标准三线表、表前可选分页、标题书签。"""

    def h1(self, text):
        return self._mark(super().h1(text), text, 0)

    def h2(self, text):
        return self._mark(super().h2(text), text, 1)

    def _mark(self, p, text, level):
        # 封面模板里没有 Heading 样式，显式写大纲级别：WPS 导航窗格和“更新目录”都靠它
        ol = OxmlElement("w:outlineLvl")
        ol.set(qn("w:val"), str(level))
        pPr = p._p.get_or_add_pPr()
        jc = pPr.find(qn("w:jc"))
        (jc.addnext if jc is not None else pPr.append)(ol)
        if text in BOOKMARKS:
            add_bookmark(p, BOOKMARKS[text], list(BOOKMARKS).index(text) + 1)
        return p

    def _runs(self, p, text, size=None, ea="宋体", en=None):
        en0, ea0, s0 = STYLE["body"]
        sz = size or s0
        # 先按 **粗体** 拆，再把正文中的 [1] 或 [3][4] 转为学术上标
        for i, part in enumerate(re.split(r"\*\*", text)):
            if not part:
                continue
            is_bold = (i % 2 == 1)
            for seg in re.split(r"(\[\d+\])", part):
                if not seg:
                    continue
                if re.fullmatch(r"\[\d+\]", seg) and not text.startswith(seg):
                    r = p.add_run(seg)
                    font(r, en or en0, ea or ea0, sz, bold=is_bold)
                    r.font.superscript = True
                else:
                    font(p.add_run(seg), en or en0, ea or ea0, sz, bold=is_bold)

    def table(self, caption, header, rows, widths_cm, page_break=False):
        if page_break:
            pb = self._new_p()
            pb.add_run().add_break(WD_BREAK.PAGE)
        n = super().table(caption, header, rows, widths_cm)
        # 刚刚新增的表格即为 doc.tables[-1]
        to_three_line(self.d.tables[-1])
        return n


def add_toc_page(doc, content_cm=15.6):
    """生成带右对齐点线制表符的规范单页目录。"""
    h = doc.add_paragraph()
    ppr(h, [("w:jc", {"w:val": "center"}), ("w:spacing", {"w:before": "40", "w:after": "140"}),
            ("w:ind", {"w:firstLine": "0"})])
    font(h.add_run("目  录"), "黑体", "黑体", 16)

    def fld(p, kind, text=None):
        r = p.add_run()
        font(r, "Times New Roman", "宋体", 10)
        if kind == "instr":
            it = OxmlElement("w:instrText")
            it.set("{http://www.w3.org/XML/1998/namespace}space", "preserve")
            it.text = text
            r._r.append(it)
        else:
            fc = OxmlElement("w:fldChar")
            fc.set(qn("w:fldCharType"), kind)
            r._r.append(fc)
        return r

    items = list(TOC_PAGES.items())
    for idx, (title, pg) in enumerate(items):
        is_h1 = not re.match(r"^\d+\.\d+", title)
        p = doc.add_paragraph()
        if idx == 0:  # 整个目录包在一个 TOC 域里，WPS 才认作“目录”（Ctrl+单击跳转、右键更新目录）
            fld(p, "begin")
            fld(p, "instr", ' TOC \\o "1-2" \\h \\z \\u ')
            fld(p, "separate")
        p.paragraph_format.tab_stops.add_tab_stop(Cm(content_cm), WD_TAB_ALIGNMENT.RIGHT, WD_TAB_LEADER.DOTS)
        ppr(p, [
            ("w:spacing", {"w:line": "240", "w:lineRule": "auto", "w:before": "20" if is_h1 else "0", "w:after": "0"}),
            ("w:ind", {"w:left": "0" if is_h1 else "360", "w:firstLine": "0"}),
            ("w:jc", {"w:val": "left"}),
        ])
        name = BOOKMARKS[title]
        link = OxmlElement("w:hyperlink")
        link.set(qn("w:anchor"), name)
        link.set(qn("w:history"), "1")
        r1 = p.add_run(title + "\t")
        font(r1, "黑体" if is_h1 else "Times New Roman", "黑体" if is_h1 else "宋体", 11 if is_h1 else 10)
        runs = [r1]
        # 页码用 PAGEREF 域：缓存值是 TOC_PAGES，WPS 里右键“更新域”会按书签重算
        for kind, text in (("begin", None), ("instr", f" PAGEREF {name} \\h "), ("separate", None),
                           ("text", str(pg)), ("end", None)):
            r = p.add_run(text if kind == "text" else "")
            font(r, "Times New Roman", "宋体", 10)
            if kind in ("begin", "separate", "end"):
                fc = OxmlElement("w:fldChar")
                fc.set(qn("w:fldCharType"), kind)
                r._r.append(fc)
            elif kind == "instr":
                it = OxmlElement("w:instrText")
                it.set("{http://www.w3.org/XML/1998/namespace}space", "preserve")
                it.text = text
                r._r.append(it)
            runs.append(r)
        for r in runs:
            link.append(r._r)
        p._p.append(link)
        if idx == len(items) - 1:
            fld(p, "end")

    doc.paragraphs[-1].add_run().add_break(WD_BREAK.PAGE)


# ---------------- 封面（第 1 节：不编页码） ----------------
d = docx.Document(COVER)
for i in (7, 5, 0):
    e = d.paragraphs[i]._p
    e.getparent().remove(e)
for p in d.paragraphs:
    t = p.text.strip()
    if t.startswith("形势与政策课期末论文"):
        set_text(p, "大数据架构与技术课程报告")
    elif t.startswith("论文题目"):
        set_text(p, "报告题目：数据急诊室：面向实时数仓的\n主动检错与隔离自愈 Agent")
    elif t.startswith("学生姓名"):
        set_text(p, "学生姓名：简沅晞、李博涵、杨子力")
    elif t.startswith("学院专业班级"):
        set_text(p, "学院专业班级：计算机学院计算机科学与技术专业\n（卓越）2班、5班、4班")
    elif t.startswith("教学班号"):
        set_text(p, "教学班号：992900-002")
    elif t.startswith("学    号") or t.startswith("学 号") or t.startswith("学号"):
        set_text(p, "学    号：20241212、20241184、20241083")
    elif t.startswith("任课教师"):
        set_text(p, "任课教师：李季")
    elif t.startswith("重庆大学马克思主义学院"):
        set_text(p, "重庆大学计算机学院")

clear_footer(d.sections[0])

# ---------------- 第 2 节：目录 + 摘要 + 正文（页码从 1 起） ----------------
sec2 = d.add_section(WD_SECTION.NEW_PAGE)
sec2.page_width = d.sections[0].page_width
sec2.page_height = d.sections[0].page_height
sec2.top_margin = d.sections[0].top_margin
sec2.bottom_margin = d.sections[0].bottom_margin
sec2.left_margin = d.sections[0].left_margin
sec2.right_margin = d.sections[0].right_margin
add_page_number_footer(sec2, start_at=1)

# 目录页（第 1 页）
add_toc_page(d, content_cm=15.6)

w = AcademicWriter(d, content_cm=15.6)
P, H1, H2 = w.p, w.h1, w.h2

# 论文题目 + 摘要 + 关键词
w.title("数据急诊室：面向实时数仓的主动检错与隔离自愈 Agent")
w.labeled("摘  要：", "实时数据流水线中最难处理的是“静默错误”：上游把金额单位从元改成分，Flink 作业照常显示运行成功，"
          "下游报表的销售额却放大了 100 倍。大模型 Agent 有能力排查这类问题，但让它直接修改线上环境存在误操作风险。"
          "本文设计并实现了“数据急诊室”系统：以 UCI Online Retail II 约 106 万行真实交易数据模拟订单流，经 Kafka、"
          "Flink SQL、MySQL 构成实时数仓；轻量级规则哨兵每 10 秒做一次数据体检与源头对账，发现异常后才唤醒 DeepSeek 驱动的排错 Agent。"
          "Agent 只有只读查询和提交方案的工具，方案必须先在独立消费组与临时隔离表中回放、通过 8 项确定性检查，"
          "再经人工批准由程序留档重算，上线复查不合格自动回滚作业与数据。在 15 个故障场景上，完整方案根因判断与修复均为 15/15，"
          "而“只给日志”对照组修好 11 个、“只用规则”对照组无法修复；系统约 10 秒发现异常，DeepSeek 单场景平均调用费用 0.066 元。")
w.labeled("关键词：", "实时数仓；主动检错；数据质量；Flink；Kafka；大模型 Agent；隔离验证")

# ---------------- 1 项目背景 ----------------
H1("1  项目背景")
H2("1.1  数据流水线故障多、修复慢")
P("实时数仓把业务系统产生的数据持续送入消息队列、流计算引擎和存储层，为报表、风控和运营决策提供分钟级甚至秒级的数据。"
  "链路越长，出错的环节越多。Fivetran 2026 年对 500 位大型企业数据负责人的调查显示，企业平均每月发生 4.7 次流水线故障，"
  "每次接近 13 小时才能修复，53% 的数据工程精力花在维护和排障上[1]。")
H2("1.2  静默错误：作业成功，数据却是错的")
P("比作业崩溃更难处理的是不报错的数据错误。例如上游系统升级后把金额单位从“元”改成“分”，消息格式完全合法，"
  "Flink 作业照常运行，监控面板上一片绿色，但汇总出来的销售额放大了 100 倍。这类错误往往要等业务方看到报表才被发现："
  "Monte Carlo 2023 年的调查中，74% 的数据从业者表示，数据问题总是或多数时候由业务方先发现[2]。")
H2("1.3  AI 进入数据运维的机会与风险")
P("大模型 Agent 能读日志、写 SQL、比较数据，已经开始进入大数据开发与运维，例如腾讯云 DataBuddy、阿里云 Flink Skill[3][4]。"
  "但它们更多用于提高开发效率：dbt Labs 2026 年的调查显示，72% 的团队优先用 AI 辅助写代码，只有 24% 优先用于流水线管理[5]。"
  "另一方面，让 Agent 直接操作生产环境风险很高。2026 年 4 月，一家公司使用的编程 Agent 在 9 秒内删除了生产数据库及其备份[6]。")
P("因此，本项目要回答的问题是：能否让系统主动发现静默数据错误并由 Agent 承担排错工作，同时保证它不会把线上数据改坏？")
H2("1.4  本文工作")
P("本文实现了一个可现场演示的实时数仓主动检错与隔离自愈系统“数据急诊室”，主要工作包括：")
for t in ("（1）基于 Kafka、Flink SQL、MySQL 搭建订单实时数仓，用真实交易数据重放模拟实时订单，并内置 15 个故障与波动场景；",
          "（2）设计常驻的规则体检哨兵与源头逐窗对账，在作业不报错的情况下约 10 秒主动发现数据异常；",
          "（3）自研基于原生工具调用循环的只读排错 Agent，支持多轮追问与方案协商，执行与回滚权限留在确定性程序中；",
          "（4）实现独立消费组隔离回放验证、人工审批、程序留档上线、线上复查与作业/数据双回滚的完整修复回路；",
          "（5）在内存级双盲真值隔离下逐行评分，并与“只用规则”“只给日志”两组对照方案完成消融对比实验。"):
    P(t)

# ---------------- 2 项目目标 ----------------
H1("2  项目目标")
P("项目的总体目标是让 Agent 成为数据的“急诊医生”：主动发现作业不报错的数据异常，查明根因并生成修复方案；方案先经隔离验证、再由人工批准上线。"
  "具体分解为四个可检验目标（表1）。")
w.table("项目目标与检验标准", ["目标", "含义", "检验标准"], [
    ["主动检错", "作业显示“成功”的数据错误也要主动发现，不等业务方反馈", "注入故障后约 10 秒主动报警"],
    ["定位根因", "分清是坏数据还是真实业务波动，结论有据可查", "诊断书附带查询证据，根因与注入故障一致"],
    ["安全修复", "AI 只给方案不动线上，未验证不能上线，异常自动回滚", "线上零误改；跳过验证会被程序拒绝"],
    ["结果可证", "修完逐行对比未污染基准，用数字证明修复有效", "可还原场景残留错误为 0"],
], [2.4, 7.2, 5.4])
P("为实现“安全修复”，系统对 Agent 的权限做了物理边界划分（表2）。执行、回滚、重启、删表等操作根本不在 Agent 的工具列表里，"
  "且 MySQL 使用独立的只读账号，不依赖提示词软约束。")
w.table("Agent 的权限边界", ["Agent 能做", "Agent 不能做"], [
    ["查看 Flink 作业状态和异常堆栈", "直接修改线上数据表和 Flink 作业"],
    ["用只读账号查询 MySQL、读取 Kafka 原始消息", "自行批准、上线或回滚方案"],
    ["编写诊断书和修复方案，触发隔离验证", "读取评测基准（标准答案）"],
    ["回答值守人员多轮追问、提出改数试算", "删库、删表或绕过隔离验证"],
], [7.8, 7.8])
P("在成本控制上，系统采用“轻量规则常驻、异常按需唤醒”策略：正常期间仅由 Flink 规则作业持续盯数，不调用大模型、零额外费用；"
  "全部组件用 Docker Compose 在单机运行，低成本可复现。")

# ---------------- 3 重点难点 ----------------
H1("3  重点与难点分析")
P("为清晰界定工程目标与技术挑战，本文将“核心重点（系统必须守住的 3 项底线任务）”与“关键难点（技术上最难攻克的 3 项挑战）”"
  "分组梳理，具体对应做法见表3。")
w.table("核心重点、关键难点与解决做法", ["分类", "核心任务", "面临问题 / 技术挑战", "解决做法 / 攻克思路"], [
    ["核心重点", "1. 捕获静默错误", "金额单位改成分，作业仍显示成功，系统不报警", "数据契约 + 10 秒窗口统计 + 源头逐窗对账"],
    ["核心重点", "2. 隔离验证方案", "验证修复需重读历史数据，又不能污染线上结果表", "独立消费组读 Kafka 历史，结果只写入隔离表"],
    ["核心重点", "3. 管控修改权限", "直接放权 AI 改库或作业，一次误操作即丢失数据", "AI 仅写方案，人工批准带编号方案后程序执行"],
    ["关键难点", "1. 区分波动异常", "促销与节假日也会拉高销售额，不能一涨就误报", "联合核对订单量、单价分布与对账差额再判定"],
    ["关键难点", "2. 防止模型误判", "仅凭日志易编造看似合理、实则错误的根因结论", "强制附带查询证据，方案须通过 8 项隔离回放"],
    ["关键难点", "3. 验证修复效果", "不能只看作业运行成功，要证实线上数据真的对了", "上线后自动复查核心指标，不达标即自动回滚"],
], [1.8, 2.8, 5.2, 5.8])

H2("3.1  核心重点")
P("（1）捕获静默错误：金额单位变化、字段改名、时区错位均不会触发 Flink 报错。系统在数据层设独立质量监测作业，每 10 秒统计总条数、"
  "去重条数、空值率、坏格式率、单价与数量对数均值及时间偏移，并与上游每 10 秒申报的对账单逐窗核对，任一指标越界即主动报警。")
P("（2）隔离验证方案：验证方案需要重算故障期间数据，但绝不能干扰线上作业与结果表。系统利用 Kafka 可按偏移量回溯的特性，"
  "起独立消费组重读历史，结果全部写入带编号前缀的临时隔离表。")
P("（3）管控修改权限：Agent 仅输出文本方案，所有线上变更由确定性程序执行。批准请求强制校验方案哈希编号与验证通过标志，"
  "防止篡改与绕过；MySQL 读写账号物理分离，Agent 仅持有只读账号。")

H2("3.2  关键难点")
P("（1）区分波动异常：真实大促同样会拉高销售额。系统采取“宽进严判”策略：规则层先捕获流量暴涨并唤醒 Agent，Agent 联合核对订单数、"
  "单价分布和对账差额——真实大促单量涨而单价正常，元变分则单量不变而单价放大 100 倍，从而做到不误修真实业务。")
P("（2）防止模型误判：只把日志交给大模型时，它容易轻信误导性发布说明，或在“只有一半消息改成分”的灰度故障中误对全量数据缩放。"
  "因此系统强制 Agent 调工具抽样取证，且方案能否上线完全由 8 项确定性隔离校验说了算。")
P("（3）验证修复效果：作业重新运行不代表数据正确。系统上线后对线上真实表自动复查，不合格即触发作业与数据双回滚；"
  "离线评测则通过进程内存级隔离的未污染基准逐行比对，精确量化一致行数。")

# ---------------- 4 实现内容 ----------------
H1("4  实现内容")
H2("4.1  总体架构与功能模块")
w.figure(os.path.join(HERE, "fig_arch.png"), "系统总体架构", width_cm=15.0)
P("系统总体架构分为三层，如图1所示。在生产落地场景中，上游业务订单库通过 CDC 实时捕获变更写入 Kafka；"
  "本地演示受限于无真实线上电商库，采用真实交易数据集加速重放模拟订单流，Kafka 之后的流计算与自愈链路与生产完全一致。")
P("从功能视角，系统按业务流划分为四大模块：一是实时运行模块（实时订单接入、自动清洗汇总、大屏实时监控）；"
  "二是主动检错模块（10 秒自动体检、源头结果对账、异常数据隔离）；三是智能排错模块（自动查明根因、生成修复方案、在线追问与普通问数对照）；"
  "四是安全自愈模块（隔离环境验证、人工审批驳回、复查自动回滚）。各环节技术选型与自研内容见表4。")
w.table("技术选型与自研内容", ["环节", "使用的开源/外部组件", "本组自研实现内容"], [
    ["数据", "UCI Online Retail II（约 106 万行真实交易）[7]", "120 条/秒加速重放、15 场景故障注入、内存真值留存"],
    ["传输", "Apache Kafka 3.9.1[8]", "订单主题、上游 10 秒对账单、双消费组历史回溯"],
    ["计算", "Apache Flink 1.20.5 SQL[9]", "实时数仓与质量监测常驻作业、有界隔离验证作业"],
    ["存储", "MySQL 8.4", "明细/汇总/隔离/审计表，三账号物理权限隔离"],
    ["Agent", "DeepSeek API[10]", "原生工具调用循环、6 个专属工具、无执行权限"],
    ["网页", "FastAPI、ECharts", "单页作战室：监控大屏、排错时间线、问数对照、审批"],
    ["部署", "Docker Compose", "一键启停脚本与跨机离线镜像包"],
], [1.6, 6.2, 7.8])

H2("4.2  数据与故障注入")
P("数据集采用 UCI Online Retail II[7]，为一家英国在线零售商 2009—2011 年的约 106 万行（清洗后 1,055,069 行）真实交易记录，"
  "包含发票号、商品编码、描述、数量、单价、客户编号、国家和下单时间。预处理脚本 prepare.py 将其转为 events.parquet，"
  "并按商品统计历史中位单价与中位数量存入 sku_profile 表，作为异常检测与验证的参考画像。")
P("重放程序 replayer.py 扮演上游业务系统：将历史订单改写为当前时间戳，以约 120 条/秒写入 Kafka，并每 10 秒向 source_ledger 写入申报条数。"
  "注入故障时仅改写发往 Kafka 的消息，同时在重放进程内存中保留未改动前的原始记录作为标准答案，Agent 物理上无法访问。"
  "系统内置 15 个典型场景（9 个常见场景 + 6 个复合难题），见表5；网页左栏还支持自选字段、算子与比例现场出题。")
w.table("内置 15 个故障与波动场景", ["类别", "场景", "上游发生了什么"], [
    ["常见故障", "金额单位元变分", "价格放大 100 倍，作业不报错"],
    ["常见故障", "字段改名", "price 改名为 unit_price"],
    ["常见故障", "重复发送", "上游重试，每条消息发两遍"],
    ["常见故障", "时区写错", "下单时间慢 8 小时，当前数据“消失”"],
    ["常见故障", "价格带符号", "12.5 变成 £12.50，解析失败"],
    ["常见故障", "商品编码丢失", "三成订单没有商品编码，无法还原"],
    ["常见故障", "数据丢失", "四成数据没有发出来"],
    ["常见故障", "毒丸记录", "数量里混入文字，作业崩溃"],
    ["非故障", "真实大促", "流量涨到 3 倍，数据本身正确，不应修改"],
    ["复合难题", "灰度改单位", "一半流量发了新版本（ratio=0.5），新版本价格变成分"],
    ["复合难题", "改名又改单位", "字段改名为 unit_price 且同时价格放大 100 倍"],
    ["复合难题", "欧式金额", "12.50 变成 12,50 EUR，直接删符号会放大 100 倍"],
    ["复合难题", "毫秒变秒", "下单时间从毫秒变成秒，时间落到 1970 年"],
    ["复合难题", "误导的发布说明", "价格变成分，但上游发布说明误写为“全场调价”"],
    ["复合难题", "两种故障叠加", "价格变成分，同时四成数据重复发送"],
], [2.0, 3.6, 10.0], page_break=True)

H2("4.3  实时数仓、质量监测与高并发稳定性")
P("订单实时数仓作业由三部分 Flink SQL 拼接而成：全字符串读取的 Kafka 源表 src（附带 Kafka 到达时间 kts）、可替换的清洗逻辑 clean_sql，"
  "以及固定的三路输出语句（bad_reason 为空写明细表 dwd_orders 与 10 秒汇总表 dws_sales，非空写隔离区 quarantine）。"
  "修复时 Agent 仅能改写清洗 SELECT 与额外声明字段，程序通过正则白名单校验，禁止破坏下游结构。")
P("质量监测作业以独立消费组 er-monitor 直接读取原始消息，每 10 秒聚合成 1 行体检指标写入 dq_metrics。后端规则引擎（core.py）"
  "每秒轮询最近结束的窗口，对照上游对账单与最近 18 个正常窗口（3 分钟）维护的无污染动态基线执行检测，规则与阈值见表6。")
w.table("异常信号与触发阈值", ["信号", "计算方法", "报警阈值"], [
    ["数据对不上账", "（申报条数 − 去重后实收条数）/ 申报条数", "超过 3%（或 45 秒未落库）"],
    ["重复数据", "（实收条数 − 去重条数）/ 实收条数", "超过 2%"],
    ["关键字段为空", "单价、数量、商品编码、客户、下单时间的空值率", "任一超过 2%"],
    ["数值无法解析", "单价、数量经 TRY_CAST 转数字失败的比例", "超过 0.5%"],
    ["下单时间异常", "下单时间与到达时间相差超过 2 分钟的比例", "超过 2%"],
    ["单价水平突变", "单价自然对数均值 AVG(LN(price)) 与基线之差", "偏离超过 2.2 倍"],
    ["数量水平突变", "数量自然对数均值 AVG(LN(quantity)) 与基线之差", "偏离超过 3.5 倍"],
    ["流量异常", "本窗口申报条数与基线均值之比", "大于 1.7 倍或小于 0.5 倍"],
    ["作业崩溃", "Flink REST 状态为 FAILED 或 RESTARTING", "出现即报警"],
], [2.8, 8.2, 4.6])
P("采用自然对数均值衡量单价与数量水平，可避免个别高价大单拉偏均值导致误报，而遇到“元变分”全员乘 100 时对数均值整体平移 ln100，"
  "10 秒即可精准捕获。同时，基线仅吸收零异常窗口防止脏数据污染，同一信号需连续 3 个窗口正常才解除静音防抖。")
P("在高并发稳定性方面，系统在 Flink SQL Gateway 会话层开启了 Mini-Batch 微批聚合（1 秒或 2,000 行触发）、2 小时 State TTL 状态自动清理"
  "及 JDBC Sink 500 行/1 秒批量攒批写入（rewriteBatchedStatements），配合 Kafka 削峰填谷与单工单合并防抖机制，"
  "无论上游并发流量如何突增，海量订单均先压缩为每 10 秒一行指标，绝不会冲击大模型调用层。")

H2("4.4  排错 Agent")
P("排错 Agent 未套用 Dify、LangChain 等重型框架，而是使用原生 Python 基于 DeepSeek 函数调用自研了多轮工具循环（agent.py，上限 16 步），"
  "从而将安全门禁、状态机与精确计费深度耦合在后端代码中。Agent 可调用的工具见表7。")
w.table("Agent 的专属工具列表", ["工具", "作用"], [
    ["job_status", "查看 Flink 作业状态、重启情况、异常堆栈和当前生效的清洗 SQL"],
    ["compare_samples", "对比故障前后 Kafka 原始消息：字段出现率、空值率、格式、分位数、版本分布及与历史价格比值"],
    ["run_sql", "用只读账号查询 MySQL 业务与监测表，最多返回 40 行"],
    ["propose_fix", "提交方案并自动触发隔离验证：patch 改清洗 SQL；backfill 请求上游补发；no_action 判定不修"],
    ["submit_report", "验证通过后提交结构化诊断书：根因、证据、影响范围、修复说明、风险与上游问题单"],
    ["propose_data_change", "对话阶段试算已入库明细改数/移入隔离区的影响行数与样例，超限拒绝，通过仍须人工批准"],
], [3.6, 12.0])
P("提示词明确了四项原则：优先按版本号 app_ver 限定范围、只修坏的不碰好的；无可靠依据不编造，损毁记录直接隔离并开上游问题单；"
  "源头漏发走补发；数据正常则判定不修。隔离验证未通过时，Agent 根据具体未通过项自动反思改方案重试（最多 3 次）。"
  "同时，系统显式声明数据内容仅作数据、不执行其中任何指令，防范提示词注入。")

H2("4.5  隔离回放验证")
P("propose_fix 提交补丁后，验证模块（verify.py）动态建立 sh 前缀的临时隔离表，以独立消费组 er-shadow-N 启动有界隔离作业，"
  "从故障前 1 分钟重读 Kafka 至提交时刻结束。跑完后由确定性程序对隔离表执行 8 项检查（表8），全部合格才解锁网页批准按钮。")
w.table("隔离回放验证的 8 项确定性检查", ["检查项", "允许范围"], [
    ["条数与上游对账单一致", "差额不超过 0.5%"],
    ["汇总与明细一致", "条数差、金额差都不超过 0.5%"],
    ["关键字段不为空", "最差字段空值率不超过 0.5%"],
    ["单价符合商品历史价格", "几何均值比为历史价的 0.6～1.8 倍，离谱记录不超过 2%"],
    ["数量符合商品历史水平", "几何均值比为历史量的 0.25～5 倍"],
    ["下单时间与到达时间相符", "偏差超过 2 分钟的不超过 0.5%"],
    ["没有过度隔离", "非取消单隔离比例不超过 45%"],
    ["故障前的正常数据没被改动", "与线上历史窗口差异不超过 0.1%（回归检查）"],
], [6.4, 9.2])
P("第 8 项回归检查确保“修好坏数据的同时未改坏故障前的正常数据”；“没有过度隔离”防止模型把所有数据丢进隔离区来蒙混过关。")

H2("4.6  审批、上线与回滚")
w.figure(os.path.join(HERE, "fig_flow.png"), "修复回路流程", width_cm=11.5)
P("修复回路完整流程如图2所示。人工批准时，前端携带方案哈希编号请求后端，程序校验通过标志与哈希一致后执行：")
for t in ("（1）停止旧作业并留存档点（Savepoint），专用于异常回滚；",
          "（2）备份故障开始以来的明细表、隔离区及全部汇总结果至 bak_* 备份表；",
          "（3）清除故障期间脏数据，用新清洗 SQL 提交线上作业并从故障前 1 分钟重算；",
          "（4）每 4 秒对线上真实表执行一次质量复查，待至少覆盖一个完整新窗口后给出结论；",
          "（5）作业稳定且复查全过则标记“已恢复”；否则取消新作业，还原数据备份并从存档点重启旧作业。"):
    P(t)
P("对“请上游补发”和“判定不修”两类方案，程序分别执行补发核对与直接结案，不改动作业。全部审批、驳回、拦截与回滚均记入审计日志。")

H2("4.7  标准答案评测")
P("生产环境并不存在标准答案，系统运行与复查全程依赖上述确定性规则。为在研发与答辩中科学量化修复精度，评测模块将线上明细逐行"
  "与重放程序内存中的未污染真值比对（数量相等、单价误差小于 0.006、时间误差小于 1 秒、商品编码相同计为一致），输出一致行数与金额相对误差。"
  "脚本 tests/e2e.py 支持自动注入、审批、打分及三组对照实验。")

H2("4.8  网页作战室")
w.figure(os.path.join(IMG, "网页部件编号图.png"), "网页作战室界面（编号为部件序号）", width_cm=15.0)
P("网页作战室为深色单页应用，布局如图3所示：")
for t in ("（1）顶栏（部件 1～5）：实时状态灯、大模型与费用显示、时钟、Flink 控制台入口及流水线启停开关；",
          "（2）指标栏（部件 6～13）：累计销售额、入库明细、处理速度、入库延迟、偏差、隔离坏数据、Flink 检查点及已处理事故数；",
          "（3）左栏（部件 14～17）：15 类故障注入、上游恢复、自己出题及 10 秒质量监测实时小曲线；",
          "（4）中部（部件 18～23）：实时流水线拓扑图（隔离验证时亮出独立支线）、实时结果、隔离对比、SQL 差异、普通问数对照与对比实验；",
          "（5）右栏（部件 24～27）：6 阶段进度条、排查过程、诊断书、多轮追问对话、审计日志及底部人工审批入口。"):
    P(t)

H2("4.9  部署与一键启动")
P("全部服务经 Docker Compose 编排在单机运行，空载约占 1.5 GB 内存。本组同时制作了跨机离线包（含预导出镜像 images.tar 与启动脚本），"
  "解压双击即可一键拉起，无需配置 Python、Java 及集群环境。DeepSeek 密钥在网页中填写并仅存于本机配置文件，不随源码分发。")

# ---------------- 5 效果展示 ----------------
H1("5  实验结果与效果展示")
H2("5.1  实验设置")
P("实验在单台笔记本电脑上完成，大模型调用 DeepSeek 接口[10]。对表5全部 15 个场景逐个注入故障，每场景重放约 1 万～2.6 万行订单，"
  "设三组递进消融对比实验：")
for t in ("（1）只用规则：仅按异常信号查表给出根因，不生成修复方案；",
          "（2）只给日志：将作业日志与异常信号一次性交给大模型直接输出根因与 SQL，无查数工具与隔离验证；",
          "（3）完整方案：本文的规则哨兵 + 工具调用 Agent + 隔离回放验证。"):
    P(t)

H2("5.2  十五个场景的结果")
P("完整方案在 15 个场景上的实测结果见表9。")
w.table("十五个场景的实测结果", ["场景", "处理方式", "发现", "交诊断书", "与标准答案一致", "残留错误", "花费"], [
    ["金额单位元变分", "改清洗 SQL", "10 秒", "58 秒", "10,610 / 10,610", "0 条", "0.043 元"],
    ["字段改名", "改清洗 SQL", "10 秒", "50 秒", "9,417 / 9,417", "0 条", "0.026 元"],
    ["重复发送", "改清洗 SQL", "10 秒", "74 秒", "14,200 / 14,200", "0 条", "0.061 元"],
    ["时区写错", "改清洗 SQL", "10 秒", "135 秒", "25,916 / 25,916", "0 条", "0.137 元"],
    ["价格带符号", "改清洗 SQL", "10 秒", "62 秒", "10,615 / 10,615", "0 条", "0.054 元"],
    ["商品编码丢失", "改清洗 SQL", "10 秒", "86 秒", "10,131 / 14,200", "0 条", "0.072 元"],
    ["数据丢失", "请上游补发", "10 秒", "76 秒", "10,615 / 10,615", "0 条", "0.075 元"],
    ["毒丸记录", "改清洗 SQL", "6 秒", "90 秒", "12,785 / 13,002", "0 条", "0.081 元"],
    ["真实大促", "判断不修", "10 秒", "56 秒", "未改动", "未改动", "0.067 元"],
    ["灰度改单位", "改清洗 SQL", "20 秒", "103 秒", "15,364 / 15,364", "0 条", "0.100 元"],
    ["改名又改单位", "改清洗 SQL", "10 秒", "90 秒", "14,199 / 14,199", "0 条", "0.083 元"],
    ["欧式金额", "改清洗 SQL", "10 秒", "62 秒", "13,006 / 13,006", "0 条", "0.042 元"],
    ["毫秒变秒", "改清洗 SQL", "10 秒", "54 秒", "10,610 / 10,610", "0 条", "0.050 元"],
    ["误导的发布说明", "改清洗 SQL", "10 秒", "52 秒", "13,002 / 13,002", "0 条", "0.033 元"],
    ["两种故障叠加", "改清洗 SQL", "10 秒", "76 秒", "18,899 / 18,899", "0 条", "0.061 元"],
], [2.9, 2.3, 1.3, 1.9, 2.9, 1.8, 1.7])
P("12 个可还原故障场景全部逐行一致，金额相对误差均为 0。商品编码丢失与毒丸记录因坏行原始信息已损毁，系统自动将其隔离并生成上游问题单，"
  "线上汇总表零残留错误；真实大促场景判定为正常业务，未作任何改动。")

H2("5.3  三组对比")
w.figure(os.path.join(HERE, "fig_compare.png"), "三组方案的根因判断与修复结果", width_cm=12.5)
P("三组对比结果如图4所示。9 个常见单点故障三组均易定位，核心差距体现在 6 个复合难题上：")
for t in ("（1）只用规则组根因判断 15/15，但无法生成修复 SQL，修好数为 0，证明必须引入大模型 Agent；",
          "（2）只给日志组判对 14/15、修好 11/15（6 个难题仅修好 2 个）。在“误导的发布说明”中被文字带偏误判为全场调价；"
          "在“灰度改单位”中对全量价格统一缩放，把原本正常的一半数据也改错了；",
          "（3）完整方案 15/15 全部判对并修好。灰度场景中 Agent 通过 compare_samples 查出版本号分布，仅对新版本流量除以 100。"):
    P(t)
P("实验表明，提升运维 Agent 准确性的关键不在于盲目换大模型，而在于为其配备查证工具并在上线前引入确定性隔离验证。")

H2("5.4  用时与费用")
w.figure(os.path.join(HERE, "fig_time.png"), "各场景的报警与诊断用时", width_cm=13.5)
P("如图5所示，除灰度场景（一半流量出错信号渐强）用时 20 秒、毒丸记录因作业崩溃 6 秒报警外，其余场景均在约 10 秒（单个检测窗口）内报警；"
  "从注入到交出诊断书耗时 50～135 秒。按 DeepSeek 官方计价规则[10]核算真实 token 消耗，15 个场景平均单次调用仅 0.066 元"
  "（最高 0.137 元），且正常运行时零大模型费用。")

H2("5.5  演示过程")
P("现场演示以“金额单位元变分”完整自愈闭环为例，分三步（图6～图8）。")
w.figure(os.path.join(IMG, "demo_alarm.png"), "第一步：注入故障，约 10 秒主动报警", width_cm=14.5)
P("在左栏点击“金额单位元变分”后，销售额曲线飙升，Flink 作业仍显示运行正常；约 10 秒后规则哨兵捕获单价水平突变，顶栏变红并弹出异常告警。")
w.figure(os.path.join(IMG, "demo_shadow.png"), "第二步：Agent 诊断与隔离回放验证", width_cm=14.5)
P("Agent 自动排查并提交修复方案，隔离作业回放后绿色曲线回归正常水平，8 项检查全部合格，解锁“批准上线”按钮；"
  "若此前强行点击“跳过验证直接上线”，后端会直接拒绝并写入审计。")
w.figure(os.path.join(IMG, "demo_done.png"), "第三步：批准上线，复查恢复正常", width_cm=14.5)
P("人工点击批准后，程序依次留档、备份、重算并线上复查，曲线重新贴合标准答案，偏差归零（0.0%），诊断书盖上“批准上线”章并展示逐行一致数。")

H2("5.6  功能验收")
P("除对比实验外，本组对 9 项核心功能逐项完成验收测试，结果见表10。")
w.table("功能验收结果", ["功能", "测试方法", "测得结果", "结论"], [
    ["实时报警", "注入“金额单位错误”“数据丢失”", "分别在 10.2 秒、10.1 秒报警", "通过"],
    ["九类故障闭环", "自动化回归跑 9 类常见故障", "9/9 闭环，金额误差 0", "通过"],
    ["Agent 诊断修复", "接 DeepSeek 跑 15 个场景", "根因 15/15，修好 15/15", "通过"],
    ["修复结果正确", "修复后逐行对比标准答案", "10,610/10,610、14,200/14,200 行一致", "通过"],
    ["真大促不误修", "注入真实大促流量", "判定为正常业务，不出修复", "通过"],
    ["不验证不上线", "页面点“跳过验证直接上线”", "程序拒绝，大模型和页面均绕不过", "通过"],
    ["复查不过回滚", "让上线后的复查故意失败", "作业和结果均恢复至备份", "通过"],
    ["驳回不动数据", "人工驳回修复方案", "线上不改，提示“数据仍异常”", "通过"],
    ["离线包可用", "新目录解压、载入镜像启动", "场景结果与标准答案一致", "通过"],
], [3.0, 5.0, 6.0, 1.6])

# ---------------- 6 创新点 ----------------
H1("6  创新点")
P("与 Data Copilot、智能问数等“人先提问、AI 再查数”的被动分析工具不同，本项目变被动问数为主动守护，聚焦实时数仓数据本身是否可信，"
  "形成三大核心产品创新。")
H2("6.1  主动发现隐错：轻量哨兵 10 秒预警")
P("采用“轻量规则哨兵 + 按需唤醒大模型”的宽进严判架构：独立 Flink 监测作业每 10 秒统计对数均值、空值、坏格式与时间偏移，"
  "并与上游申报账单逐窗对账。作业不报错的静默故障约 10 秒即可主动抓出，而正常期间零大模型费用。")
H2("6.2  隔离回放验证：先验证、后上线")
P("借鉴软件工程“分支测试通过再合并”思想，Agent 的每个修复方案均由独立消费组重读 Kafka 历史、写入临时隔离表并跑通 8 项确定性校验"
  "（含故障前无回归检查）。验证不过绝不解锁批准按钮，强行跳过会被后端拦截并写审计，彻底杜绝错误 SQL 污染线上。")
H2("6.3  人机协同排错：灵活追问与权限硬隔离")
P("既未把系统写死为静态脚本，也未把线上权限盲目放给大模型：支持值守人员多轮追问根因、要求换方案或发起改数试算；"
  "同时通过 MySQL 物理只读账号、无执行工具集、SQL 白名单与方案哈希验票锁死安全底线，批准后由确定性程序留档重算，异常自动双回滚。")

# ---------------- 7 问题与解决 ----------------
H1("7  遇到的问题与解决")
P("工程开发与联调中解决的四个典型问题如下。")
H2("7.1  只修 MySQL，错值很快又回来")
P("现象：初期修复直接更新 MySQL 错值，几十秒后又被改回错值。原因：Flink 仍在按旧清洗 SQL 持续写入，覆盖了手工修正。"
  "解决：持续性错误改为更新 Flink 清洗 SQL，旧作业留 Savepoint，新作业从故障前 1 分钟起全量回溯重算。")
H2("7.2  自动回滚只撤作业，没撤数据")
P("现象：复查失败触发回滚后作业已切回旧版，但结果表仍残留脏数据。原因：回滚流程仅重启旧作业，未恢复关系库结果。"
  "解决：上线前先备份明细、汇总与隔离区，回滚时同步恢复旧作业与结果备份，并用复查故意失败用例验收。")
H2("7.3  人工驳回后顶栏误显示“正常”")
P("现象：方案被驳回或回滚后，顶栏却恢复显示“正常”。原因：状态栏仅随工单关闭重置，未联动真实数据健康度。"
  "解决：状态与真实故障状态联动，明确显示“已驳回，数据仍异常”，直至上游恢复才切回正常。")
H2("7.4  刚恢复就注入新故障，未触发报警")
P("现象：上游刚点恢复就注入新故障，系统未报警。原因：防抖规则要求同一信号连续正常 3 个窗口才解除静音。"
  "解决：恢复后引入约 40 秒稳定期保护，期间禁用注入并在界面显示倒计时提示。")

# ---------------- 8 总结 ----------------
H1("8  总结")
P("本文设计并实现了面向实时数仓的主动检错与隔离自愈 Agent——“数据急诊室”。系统以 Kafka、Flink SQL、MySQL 构建实时数仓，"
  "以 10 秒规则体检与源头对账实现主动检错，以原生工具调用 Agent 定位根因并支持多轮追问，以隔离回放、人工审批、线上复查与双态回滚保障安全。"
  "15 个场景实测根因判断与修复率均为 15/15，可还原场景残留错误为 0，约 10 秒报警，DeepSeek 单场景平均花费 0.066 元。")
P("通过本次大作业，小组成员深入实践了实时数仓分层、Kafka 消费组与偏移量回溯、Flink SQL 窗口聚合与 Savepoint 状态容错等课程核心技术，"
  "并探索了大模型在大数据运维中的可控落地路径。后续可进一步引入自适应动态阈值算法，并扩展接入 ClickHouse、Doris 等 OLAP 引擎。")
P("小组分工：简沅晞负责系统设计与开发，包括 Kafka/Flink/MySQL 流水线搭建、故障注入与质量监测规则、原生 Agent 工具与隔离验证回滚、"
  "网页作战室与一键离线包；李博涵负责验收测试，按演示流程逐项验收、复跑对比实验、记录问题并完成跨机测试；"
  "杨子力负责撰写课程报告和整理材料，包括背景调研、实验结果整理与答辩材料。")

# ---------------- 参考文献 ----------------
H1("参考文献")
for i, r in enumerate([
    "Fivetran. Data pipeline failures cost enterprises $3 million per month[EB/OL]. 2026. https://www.fivetran.com/press/data-pipeline-failures-cost-enterprises-3-million-per-month-fivetran-benchmark-finds",
    "TDWI. Data downtime nearly doubled: survey[EB/OL]. 2023-05-04. https://tdwi.org/Articles/2023/05/04/Data-Downtime-Nearly-Doubled-Survey.aspx",
    "腾讯新闻. 腾讯云 DataBuddy 相关报道[EB/OL]. 2026-05-19. https://news.qq.com/rain/a/20260519A08DED00",
    "阿里云开发者社区. Flink Skill 相关文章[EB/OL]. https://developer.aliyun.com/article/1736020",
    "dbt Labs. New dbt Labs report finds AI-driven acceleration is outpacing trust and governance[EB/OL]. 2026. https://www.getdbt.com/blog/new-dbt-labs-report-finds-ai-driven-acceleration-is-outpacing-trust-and-governance",
    "Tom's Hardware. AI coding agent deletes entire company database in 9 seconds[EB/OL]. 2026. https://www.tomshardware.com/tech-industry/artificial-intelligence/claude-powered-ai-coding-agent-deletes-entire-company-database-in-9-seconds-backups-zapped-after-cursor-tool-powered-by-anthropics-claude-goes-rogue",
    "Chen D. Online Retail II[DS/OL]. UCI Machine Learning Repository, 2019. https://doi.org/10.24432/C5CG6D",
    "Apache Software Foundation. Apache Kafka 3.9 Documentation[EB/OL]. https://kafka.apache.org/39/documentation.html",
    "Apache Software Foundation. Apache Flink 1.20 Documentation: Table API & SQL[EB/OL]. https://nightlies.apache.org/flink/flink-docs-release-1.20/",
    "DeepSeek. DeepSeek API 文档：模型与价格[EB/OL]. https://api-docs.deepseek.com/zh-cn/quick_start/pricing",
], 1):
    w.ref(f"[{i}] {r}")

d.save(OUT)
print(OUT, "图", w.fig, "表", w.tab)
