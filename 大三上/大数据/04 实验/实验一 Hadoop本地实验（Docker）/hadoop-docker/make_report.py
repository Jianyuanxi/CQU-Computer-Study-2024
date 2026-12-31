"""按 04 实验/实验报告模板.docx 生成 ../实验报告.docx。
数据来自 ../结果/ 下的实验输出，截图来自 ../截图/。用法：python make_report.py"""
import copy
import io
import pathlib
import re

from docx import Document
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Pt
from PIL import Image, ImageChops

ROOT = pathlib.Path(__file__).resolve().parent.parent
RES, IMG = ROOT / "结果", ROOT / "截图"
TEMPLATE = ROOT.parent / "实验报告模板.docx"

BODY_CN, BODY_EN, HEAD_CN, CODE_EN = "宋体", "Times New Roman", "黑体", "Consolas"
BODY_PT, SMALL_PT, CODE_PT = 10.5, 9, 8.5
IMG_W = 13.5  # 单元格内宽约 14.5 cm


def res(name):
    return next(RES.glob(f"{name}*.txt")).read_text(encoding="utf-8")


def section_of(text, start, end=None):
    """截取结果文件中两个小节标题之间的内容，去掉空行"""
    seg = text.split(start, 1)[1]
    if end:
        seg = seg.split(end, 1)[0]
    return "\n".join(l for l in seg.splitlines()[1:] if l.strip() and not l.startswith("===="))


def font(run, cn=BODY_CN, en=BODY_EN, size=BODY_PT, bold=False):
    run.font.name, run.font.size, run.bold = en, Pt(size), bold
    run._element.get_or_add_rPr().get_or_add_rFonts().set(qn("w:eastAsia"), cn)


doc = Document(TEMPLATE)
form = doc.tables[0]


def uniq(row):
    seen, out = set(), []
    for c in row.cells:
        if id(c._tc) not in seen:
            seen.add(id(c._tc))
            out.append(c)
    return out


def fill(cell, text):
    """表头信息格：沿用模板第一个 run 的格式"""
    p = cell.paragraphs[0]
    if p.runs:
        p.runs[0].text = text
    else:
        font(p.add_run(text), bold=True)


# 原模板正文栏目左内边距 142、右内边距 567（twip），内容区域偏左，居中的表格和图片看起来也靠左；改成左右对称
for ri in range(5, 10):
    for m in uniq(form.rows[ri])[0]._tc.tcPr.iter(qn("w:right")):
        m.set(qn("w:w"), "142")

# ---------------- 表头 ----------------
title = doc.paragraphs[0]
title.runs[0].text = "《大数据架构与技术》实验报告"
for r in title.runs[1:]:
    r.text = ""
fill(uniq(form.rows[1])[1], "Hadoop 伪分布式环境搭建与 MapReduce 编程")
fill(uniq(form.rows[2])[1], "2026.10.17")

# 实验性质：勾选“综合性”（模板里勾号是 Symbol 字体的 sym，和“综合性”前的 □ 互换位置）
runs = uniq(form.rows[3])[-1].paragraphs[0].runs
sym_run = next(r for r in runs if r._r.find(qn("w:sym")) is not None)
box_run = [r for r in runs if r.text == "□"][-1]
sym = sym_run._r.find(qn("w:sym"))
sym_run._r.remove(sym)
sym_run.text = "□"
box_run.text = ""
box_run._r.append(copy.deepcopy(sym))

# ---------------- 正文写入工具 ----------------
cur = None  # 当前写入的单元格


def section(row, title):
    """进入模板第 row 行的栏目，把模板原来的栏目名换成 title"""
    global cur
    cur = uniq(form.rows[row])[0]
    head = cur.paragraphs[0]
    head.runs[0].text = title
    for r in head.runs[1:]:
        r.text = ""
    last = cur.paragraphs[-1]
    if not last.text.strip():  # 模板里标题后的空段落
        last._p.getparent().remove(last._p)


def para(text="", indent=True, size=BODY_PT, align=None, space_after=2):
    p = cur.add_paragraph()
    pf = p.paragraph_format
    pf.line_spacing, pf.space_before, pf.space_after = 1.25, Pt(0), Pt(space_after)
    if indent:
        pf.first_line_indent = Pt(size * 2)
    if align is not None:
        p.alignment = align
    if text:
        font(p.add_run(text), size=size)
    return p


def sub(text):
    """小标题：中西文都用黑体、不加粗，和模板的大标题一致"""
    p = para(indent=False, space_after=3)
    p.paragraph_format.space_before = Pt(6)
    p.paragraph_format.keep_with_next = True
    font(p.add_run(text), cn=HEAD_CN, en=HEAD_CN, size=BODY_PT)


def items(lines):
    for i, t in enumerate(lines, 1):
        p = para(indent=False)
        p.paragraph_format.left_indent = Pt(BODY_PT * 2)
        p.paragraph_format.first_line_indent = Pt(-BODY_PT * 1.5)
        font(p.add_run(f"{i}）{t}"))


def code(text):
    lines = text.rstrip().splitlines()
    for i, line in enumerate(lines):
        p = para(indent=False, space_after=4 if i == len(lines) - 1 else 0)
        p.paragraph_format.line_spacing = 1.0
        p.paragraph_format.left_indent = Cm(0.4)
        p.alignment = WD_ALIGN_PARAGRAPH.LEFT
        font(p.add_run(line), cn=BODY_CN, en=CODE_EN, size=CODE_PT)


def borders(tbl):
    tblPr = tbl._tbl.tblPr
    b = OxmlElement("w:tblBorders")
    for edge in ("top", "left", "bottom", "right", "insideH", "insideV"):
        e = OxmlElement(f"w:{edge}")
        e.set(qn("w:val"), "single")
        e.set(qn("w:sz"), "4")
        e.set(qn("w:color"), "000000")
        b.append(e)
    tblPr.append(b)


def table(rows, widths, caption=None):
    if caption:
        cap = para(indent=False, align=WD_ALIGN_PARAGRAPH.CENTER, space_after=2)
        cap.paragraph_format.keep_with_next = True
        font(cap.add_run(caption), size=SMALL_PT)
    t = cur.add_table(rows=len(rows), cols=len(rows[0]))
    t.alignment = WD_TABLE_ALIGNMENT.CENTER
    borders(t)
    # WPS 按 tblGrid 和 tblW 排版，只设单元格宽度会被忽略（列宽平均、表格左移出框），
    # 所以总宽、固定布局、网格列宽都要写上
    tblPr = t._tbl.tblPr
    tw = OxmlElement("w:tblW")
    tw.set(qn("w:w"), str(int(sum(widths) * 567)))
    tw.set(qn("w:type"), "dxa")
    lay = OxmlElement("w:tblLayout")
    lay.set(qn("w:type"), "fixed")
    for old in tblPr.findall(qn("w:tblW")):
        tblPr.remove(old)
    tblPr.append(tw)
    tblPr.append(lay)
    for gc, w in zip(t._tbl.tblGrid.findall(qn("w:gridCol")), widths):
        gc.set(qn("w:w"), str(int(w * 567)))
    order = ["tblStyle", "tblpPr", "tblOverlap", "bidiVisual", "tblStyleRowBandSize", "tblStyleColBandSize", "tblW",
             "jc", "tblCellSpacing", "tblInd", "tblBorders", "shd", "tblLayout", "tblCellMar", "tblLook"]
    for el in sorted(tblPr, key=lambda e: order.index(e.tag.split("}")[1])):  # 子元素按 schema 顺序排
        tblPr.append(el)
    for i, row in enumerate(rows):
        # 行不拆开跨页；表头行标记为重复标题行
        trPr = t.rows[i]._tr.get_or_add_trPr()
        trPr.append(OxmlElement("w:cantSplit"))
        if i == 0:
            trPr.append(OxmlElement("w:tblHeader"))
        for j, val in enumerate(row):
            c = t.cell(i, j)
            c.width = Cm(widths[j])
            lines = str(val).split("\n")
            for k, line in enumerate(lines):
                p = c.paragraphs[0] if k == 0 else c.add_paragraph()
                p.paragraph_format.line_spacing = 1.15
                p.paragraph_format.space_after = Pt(0)
                p.alignment = WD_ALIGN_PARAGRAPH.CENTER if i == 0 else WD_ALIGN_PARAGRAPH.LEFT
                if i == 0:
                    font(p.add_run(line), cn=HEAD_CN, en=HEAD_CN, size=SMALL_PT)
                else:
                    font(p.add_run(line), size=SMALL_PT)
    para(indent=False, space_after=0).paragraph_format.line_spacing = 0.8  # 表后留一点空


n_fig = 0


def img(name, caption, width=IMG_W, crops=None):
    """crops：[(左, 上, 右, 下), ...]，裁出几块竖直拼接，只保留长截图里的关键部分"""
    global n_fig
    n_fig += 1
    p = para(indent=False, align=WD_ALIGN_PARAGRAPH.CENTER, space_after=0)
    p.paragraph_format.line_spacing = 1.0
    p.paragraph_format.keep_with_next = True
    im = Image.open(IMG / f"{name}.png").convert("RGB")
    parts = [im.crop(b) for b in crops] if crops else [im]
    out = Image.new("RGB", (max(x.width for x in parts), sum(x.height for x in parts)), "white")
    y = 0
    for x in parts:
        out.paste(x, (0, y))
        y += x.height
    # 截图按固定窗口高度拍，页面内容短时底部是大片白底，裁掉只留 20px
    bbox = ImageChops.difference(out, Image.new("RGB", out.size, "white")).getbbox()
    if bbox:
        out = out.crop((0, 0, out.width, min(out.height, bbox[3] + 20)))
    buf = io.BytesIO()
    out.save(buf, "PNG")
    buf.seek(0)
    p.add_run().add_picture(buf, width=Cm(width))
    font(para(indent=False, align=WD_ALIGN_PARAGRAPH.CENTER, space_after=6).add_run(f"图 {n_fig}  {caption}"), size=SMALL_PT)


# ======================= 一、实验目的 =======================
section(5, "一、实验目的")
items([
    "在本机 Docker 中搭建 Hadoop 3.3.6 伪分布式环境，理解 NameNode、DataNode、ResourceManager、NodeManager、JobHistory 各守护进程的分工。",
    "掌握 HDFS Shell 的增删改查命令，以及不依赖 Hadoop 客户端、通过 WebHDFS REST 接口读写 HDFS 的方法。",
    "分别用自带示例 jar 和 Hadoop Streaming（Python）实现 WordCount，比较两种方式的差异。",
    "通过大数据量对比实验，定量理解 Combiner 对 Shuffle 数据量和作业耗时的影响。",
    "设计一个比 WordCount 更复杂的进阶案例：多作业串联、Map 端与 Reduce 端两种 Join、自定义 Writable、Combiner、二次排序求 Top-N，并独立验证结果正确性。",
    "掌握 YARN 作业的提交、查看、日志收集与终止，并实现一个网页管理台完成这些操作。",
])

# ======================= 二、实验环境与项目 =======================
section(6, "二、实验环境与项目")
sub("1. 实验环境")
# 写成列表而不是表格：单元格里的表格在 WPS/Word 中都没法设“不跨页”，放在页底时会被拆开
items([
    "宿主机：Windows 11，Docker Desktop（WSL2 引擎）。",
    "容器：Ubuntu 22.04，OpenJDK 8，Python 3.10。",
    "Hadoop：3.3.6 伪分布式，单节点，副本数 1，块大小 128 MB。",
    "YARN 资源：NodeManager 4096 MB 内存、2 vCore，开启日志聚合。",
    "Web 界面：9870 HDFS、8088 YARN、19888 JobHistory、8042 NodeManager、9864 DataNode、8090 自制管理台，均只绑定 127.0.0.1。",
])
sub("2. 实验项目")
para("实验指南要求完成环境搭建、HDFS 操作、WordCount 两种实现和 YARN 作业管理。在此基础上补充了 Combiner 对比、WebHDFS、"
     "进阶案例、网页管理台和自动化脚本，共 9 个实验，全部写成脚本，一条命令即可依次复现：")
table([
    ["编号", "实验内容", "来源"],
    ["01", "集群状态：jps、dfsadmin -report、YARN 节点、端口", "指南"],
    ["02", "HDFS 增删改查、getmerge、setrep、fsck 查看块与副本", "指南，课程实验一"],
    ["03", "自带 jar 运行 WordCount（指南数据 + 课程数据）", "指南，课程实验二"],
    ["04", "Python Streaming 版 WordCount，与 jar 结果比对；自定义分隔符统计人名", "指南"],
    ["05", "300 MB 语料、3 个 Map，对比有无 Combiner 的 Shuffle 数据量和耗时", "扩展"],
    ["06", "pi 蒙特卡洛估算、grep 正则统计（两个作业串联）", "扩展"],
    ["07", "用 Python 标准库调用 WebHDFS REST 接口读写 HDFS", "扩展"],
    ["08", "yarn application 列表、状态、日志、终止正在运行的作业", "指南"],
    ["09", "进阶案例：500 万条订单，三段 Java 作业链求每省销售额 Top-3 品类", "老师进阶要求"],
    ["—", "Flask 网页管理台：HDFS 浏览/上传/下载/删除，提交与终止作业", "指南要求 + 功能扩展"],
    ["—", "hadoop.ps1 一键管理、run_all.sh 全量运行、shot.py 截图、make_report.py 生成本报告", "扩展"],
], [1.2, 9.6, 3.2], "表 1  实验项目清单")

# ======================= 三、实验内容与步骤 =======================
section(7, "三、实验内容与步骤")
sub("1. 环境搭建")
para("Dockerfile 基于 Ubuntu 22.04 安装 JDK 8、SSH、Python3 和 Flask，docker-compose.yml 负责端口映射和数据卷。"
     "主要配置如下，其中后三项是单容器环境特有的，不加会导致宿主机读不到 HDFS 数据、残留僵尸进程、出现副本不足的块：")
items([
    "core-site.xml：fs.defaultFS = hdfs://localhost:9000；hdfs-site.xml：dfs.replication = 1。",
    "yarn-site.xml：启用 mapreduce_shuffle，关闭虚拟内存检查，开启日志聚合；mapred-site.xml：框架设为 yarn。",
    "hdfs-site.xml：dfs.datanode.hostname = localhost，并映射 9864 端口，宿主机可以直接通过 WebHDFS 读写。",
    "mapred-site.xml：mapreduce.client.submit.file.replication = 1，避免单节点出现副本不足的块。",
    "docker-compose.yml：init: true，用 tini 作为 1 号进程回收孤儿进程。",
    "启动脚本：首次启动格式化 NameNode → start-dfs → start-yarn → JobHistory → 等待退出安全模式 → 建常用目录 → 启动管理台；启动前清理旧 pid 文件，容器重启后不会因“进程已在运行”而拒绝启动。",
])
para("和指南相比还做了几处加固：端口只映射到 127.0.0.1，局域网中的其他机器访问不到；Hadoop 安装包依次尝试华为云、清华、Apache 归档三个源，"
     "下载后对照官方 SHA-512 校验；Flask 在构建镜像时装好，不在每次启动时联网安装。")

sub("2. HDFS 操作与 WebHDFS")
para("02_hdfs_ops.sh 依次演示：mkdir/put/copyFromLocal/appendToFile/touchz（增），ls -R/cat/tail/count/du/stat（查），"
     "cp/mv/chmod/setrep（改），get/getmerge（下载），fsck（查看块与副本），rm（删）。")
para("07_webhdfs_api.py 只用 Python 标准库 urllib 调用 WebHDFS，完成建目录、写文件、读文件、查状态、重命名、列目录。"
     "写文件分两步：先向 NameNode 发 PUT，NameNode 返回 307 重定向到 DataNode；再把数据发给 DataNode，返回 201。")

sub("3. WordCount 的两种实现")
para("方式一直接运行 hadoop-mapreduce-examples 中的 wordcount。方式二用 Hadoop Streaming：mapper.py 逐词输出“词\\t1”；"
     "reducer.py 利用 Shuffle 后同一个键的记录相邻的特点，流式累加，不把数据读进内存，因此可以直接兼作 Combiner。"
     "mapper 还支持用 -cmdenv WC_SEP=, 指定额外分隔符。提交命令要注意 -files 是通用选项，必须写在 -cmdenv 前面：")
code("""mapred streaming -files /shared/mapper.py,/shared/reducer.py \\
    -cmdenv WC_SEP=, -mapper "python3 mapper.py" -reducer "python3 reducer.py" \\
    -input /input/playerinfo.txt -output /output/streaming-sep""")

sub("4. Combiner 对比实验")
para("gen_corpus.py 以固定随机种子生成 300 MB、服从 Zipf 分布的英文语料，上传后切成 3 个 128 MB 的块，对应 3 个 Map 任务。"
     "同一份数据分别以“不加 Combiner”和“reducer.py 兼作 Combiner”运行 Streaming WordCount，比较计数器和耗时，最后用 cmp 比较两次输出。")

sub("5. 其他示例作业")
para("06 运行自带的 pi（10 个 Map、每个 Map 投 10 万个点）和 grep（统计首字母大写的单词）。grep 内部是 search 和 sort 两个作业串联，"
     "可以作为进阶案例作业链的预习。")

sub("6. 进阶案例：电商订单分析")
para("WordCount 只有“一个 Map + 一个 Reduce + 求和”，不涉及多数据源、作业依赖、自定义排序这些实际开发中最常见的问题。"
     "为此设计了电商订单分析案例：求每个省份销售额最高的 3 个商品品类。数据如表 2 所示，由 gen_data.py 以固定种子生成，"
     "故意混入格式错误、未支付、商品不存在、用户不存在四类脏数据。")
table([
    ["文件", "规模", "字段", "说明"],
    ["orders.log", "500 万行，207 MB", "订单号,用户,商品,数量,时间戳,状态", "混入四类脏数据"],
    ["users.csv", "20 万行，3.8 MB", "用户,性别,年龄,省份", "31 个省份按人口加权"],
    ["products.csv", "3000 行，0.1 MB", "商品,品类,单价(分)", "12 个品类"],
], [2.4, 3.2, 4.8, 3.6], "表 2  进阶案例数据")
para("用 Java 编写三个串联的作业，用到了 WordCount 中没有的 7 项技术：")
table([
    ["作业", "输入 → 输出", "使用的技术"],
    ["1 清洗 + Join", "订单、用户 → 每笔有效订单的省份、品类、金额",
     "① 分布式缓存 + Map 端 Join（商品表小，装进每个 Map 的内存）\n② MultipleInputs + Reduce 端 Join（用户表较大，按 user_id 汇合）\n③ 自定义计数器统计 6 类数据质量指标"],
    ["2 聚合", "作业 1 输出 → 省份×品类的金额和订单数",
     "④ 自定义 Writable（一次传金额和订单数）\n⑤ Combiner（求和满足结合律，直接复用 Reducer）\n金额用 long 存“分”，避免浮点累加误差"],
    ["3 Top-N", "作业 2 输出 → 每省前 3 品类",
     "⑥ 组合键：省份升序、金额降序\n⑦ 自定义 Partitioner + 分组比较器（二次排序），Reducer 只取前 N 个"],
], [2.2, 3.8, 8.0], "表 3  作业链设计")
para("驱动程序 EcomDriver 实现 Tool 接口，前一个作业成功后才提交下一个，上一段的输出目录就是下一段的输入。二次排序的核心代码：")
code('''// 组合键排序：省份升序，同省金额降序
public int compareTo(ProvinceAmountKey o) {
    int c = province.compareTo(o.province);
    return c != 0 ? c : Long.compare(o.cents, cents);
}
// 分区：只按省份，保证同省进同一个 Reducer
public int getPartition(ProvinceAmountKey k, Text v, int n) {
    return (k.province.hashCode() & Integer.MAX_VALUE) % n;
}
// 分组：只按省份，同省记录在一次 reduce 调用中按金额降序到达
public int compare(WritableComparable a, WritableComparable b) {
    return ((ProvinceAmountKey) a).province
            .compareTo(((ProvinceAmountKey) b).province);
}''')
para("MapReduce 程序出错时往往不报错，只是悄悄算错。为此另写 verify.py，不经过 MapReduce，用单机 Python 从原始数据按同样的规则独立重算计数器和 Top-N，与作业链结果逐行比对。")

sub("7. 作业管理与网页管理台")
para("08_job_mgmt.sh 提交一个长时间运行的 pi 作业，演示 yarn application -list/-status/-kill、yarn logs 和 mapred job -list。")
para("用 Flask 写了一个管理台（端口 8090），功能包括：集群概览；HDFS 浏览、上传、下载、建目录、删除；在网页上提交 WordCount、Streaming、Grep、Pi 作业；"
     "查看作业详情与日志、终止作业。所有外部命令都以参数列表方式调用，不经过 shell，避免命令注入；目录名、作业 ID 和数字参数都做了校验。")

sub("8. 自动化脚本")
para("hadoop.ps1 封装了 up/status/shell/test/logs/down/restart/reset 八个命令；run_all.sh 依次运行全部 9 个实验并把输出保存到“结果”目录；"
     "shot.py 用无头浏览器截取各 Web 界面；make_report.py 从结果文件读取数据生成本报告，报告中的数字都来自实际运行输出。")

# ======================= 四、实验结果与分析 =======================
section(8, "四、实验结果与分析")
sub("1. 环境启动")
para("jps 显示 6 个守护进程全部运行，HDFS 有 1 个存活的 DataNode，副本不足的块为 0：")
code(section_of(res("01"), "守护进程（jps）", "HDFS 集群报告"))
img("01-HDFS概览", "HDFS NameNode 概览（节选 Summary 部分）", 11, [(0, 0, 1300, 1290)])
img("05-YARN节点", "YARN 节点列表（1 个 NodeManager，4 GB / 2 vCore）")

sub("2. HDFS 与 WebHDFS")
para("fsck 结果显示 playerinfo.txt 占 1 个块、1 个副本：")
fsck = section_of(res("02"), "块与副本：fsck", "删：文件、目录").splitlines()[:12]
code("\n".join(re.sub(r"\s+\[DatanodeInfo.*", "", l) for l in fsck
               if l.startswith(("/exp", "0. BP", "Status", " Number of data"))))
para("WebHDFS 写文件时先收到 NameNode 的 307，再由 DataNode 返回 201，读、查状态、重命名、列目录均返回 200。"
     "这说明 HDFS 中“元数据走 NameNode、数据走 DataNode”：NameNode 只告诉客户端去哪个 DataNode，本身不经手数据。")
img("03-HDFS文件浏览", "NameNode 文件浏览器中的 /output 目录")

sub("3. WordCount")
para("自带 jar 对指南测试数据 test.txt 的统计结果：")
code(section_of(res("03"), "$ hdfs dfs -cat /output/wordcount/part-r-00000", "3.2 课程实验二"))
para("Streaming 版与 jar 版对同一输入的结果用 diff 比较，完全一致：")
code(section_of(res("04"), "4.2 结果一致性校验", "4.3 Streaming 自定义分隔符"))
para("对课程实验一的 playerinfo.txt（逗号分隔的人名），自带 wordcount 只按空白分词，整行被当成一个词，统计的是“相同行出现次数”。"
     "Streaming 版加上 WC_SEP=, 后能正确统计每个人名，出现次数最多的前 6 名：")
code("\n".join(section_of(res("04"), "4.3 Streaming 自定义分隔符").splitlines()[-12:-6]))

sub("4. Combiner 对比")
t5 = res("05")


def counter(job, name):
    seg = t5.split(f"作业 {job}", 1)[1]
    return int(re.search(rf"{name}=(\d+)", seg).group(1))


def secs(job):
    return int(re.search(rf"作业 {job} 返回码=0 耗时=(\d+) 秒", t5).group(1))


a, b = "corpus-no-combiner", "corpus-with-combiner"
table([
    ["指标", "不加 Combiner", "加 Combiner", "变化"],
    ["Map 输出记录数", f"{counter(a, 'Map output records'):,}", f"{counter(b, 'Map output records'):,}", "相同"],
    ["Combiner 输出记录数", "0", f"{counter(b, 'Combine output records'):,}", "—"],
    ["Reduce 输入记录数", f"{counter(a, 'Reduce input records'):,}", f"{counter(b, 'Reduce input records'):,}",
     f"减少 {1 - counter(b, 'Reduce input records') / counter(a, 'Reduce input records'):.2%}"],
    ["Shuffle 字节数", f"{counter(a, 'Reduce shuffle bytes'):,}", f"{counter(b, 'Reduce shuffle bytes'):,}",
     f"约为原来的 1/{counter(a, 'Reduce shuffle bytes') // counter(b, 'Reduce shuffle bytes')}"],
    ["溢写记录数", f"{counter(a, 'Spilled Records'):,}", f"{counter(b, 'Spilled Records'):,}", "大幅减少"],
    ["作业耗时", f"{secs(a)} 秒", f"{secs(b)} 秒", f"缩短 {secs(a) - secs(b)} 秒"],
], [3.6, 3.4, 3.4, 3.6], "表 4  有无 Combiner 的计数器对比")
para("两次输出逐字节比较完全一致。词频统计中高频词占比很大，Combiner 在 Map 端先合并，把 Shuffle 数据量压缩了两个数量级。"
     "伪分布式环境下 Shuffle 走本机回环，所以耗时只缩短约 20%；真实集群中 Shuffle 要走网络，收益会更明显。")
img("07-JobHistory-Combiner作业计数器", "JobHistory 中加 Combiner 作业的计数器（节选 Map-Reduce Framework 组）", 13,
    [(0, 0, 1400, 100), (0, 1015, 1400, 1905)])

sub("5. pi 与 grep")
t6 = res("06")
pi = re.search(r"Estimated value of Pi is ([\d.]+)", t6).group(1)
grep_out = section_of(t6, "$ hdfs dfs -cat /output/grep/part-r-00000")
para(f"pi 作业共投 100 万个点，估算值为 {float(pi):.6f}，与 π 相差约 {abs(float(pi) - 3.14159265):.5f}。"
     f"grep 统计出的首字母大写单词：{'、'.join(l.split(chr(9))[1] + '（' + l.split(chr(9))[0] + ' 次）' for l in grep_out.splitlines())}。")

sub("6. 进阶案例")
t9 = res("09")
jobs9 = re.findall(r">>> (ecom-\S+) SUCCEEDED in ([\d.]+) s", t9)
cnt9 = dict(re.findall(r"COUNTER (\w+) (\d+)", t9))
para(f"三个作业依次成功，耗时分别为 {'、'.join(s + ' 秒' for _, s in jobs9)}。作业 1 的数据质量计数器如表 5：")
label = {"MALFORMED": "格式错误（字段数不对、数量非法）", "NOT_PAID": "未支付（退款/取消）", "UNKNOWN_PRODUCT": "商品表中不存在",
         "VALID_ORDER": "有效订单（进入 Join）", "ORPHAN_ORDER": "用户表中不存在（Join 不上）", "JOINED_ORDER": "Join 成功"}
table([["计数器", "含义", "数量"]] + [[k, label[k], f"{int(v):,}"] for k, v in cnt9.items()], [4.2, 6.8, 3.0],
      "表 5  作业 1 数据质量计数器")
para(f"有效订单 = Join 成功 + Join 不上（{int(cnt9['JOINED_ORDER']):,} + {int(cnt9['ORPHAN_ORDER']):,} = {int(cnt9['VALID_ORDER']):,}），"
     f"计数器之间能对上。作业 2 中 Combiner 把 {int(cnt9['JOINED_ORDER']):,} 条 Map 输出合并成 "
     f"{re.findall(r'Combine output records=(\d+)', t9)[1]} 条，Shuffle 数据只有几十 KB。")
top = [l.split("\t") for l in section_of(t9, "9.5 最终结果", "9.6 独立复算").splitlines() if l.count("\t") == 4]
big = ["广东", "山东", "河南", "江苏", "四川", "河北"]
table([["省份", "名次", "品类", "销售额（元）", "订单数"]]
      + [[r[0], r[1], r[2], f"{float(r[3]):,.2f}", f"{int(r[4]):,}"] for r in top if r[0] in big], [2.4, 1.8, 3.2, 3.8, 2.8],
      "表 6  人口最多的 6 个省的销售额 Top-3 品类")
para("单价高的“电脑办公”“手机数码”在多数省份排在前列，“珠宝首饰”“家用电器”次之；河南的第一名是珠宝首饰，体现了各省偏好的差异。"
     "verify.py 独立复算的结果与作业链完全一致：")
code(section_of(t9, "9.6 独立复算核对").split("$ python3", 1)[1].split("\n", 1)[1])
img("12-进阶案例-作业1计数器", "作业 1 的计数器（节选自定义计数器组 ecom.Jobs$Quality）", 13,
    [(0, 0, 1400, 100), (0, 2155, 1400, 2410)])
img("13-进阶案例-HDFS输出目录", "作业链在 HDFS 上的三段输出目录", 12)

sub("7. 作业管理与管理台")
para("pi 作业运行中被终止，状态由 RUNNING 变为 KILLED：")
killed = res("08").split("Killed application ", 1)[1]  # 只看被终止那个作业，去掉日志前缀
code("$ yarn application -kill " + killed.split("\n", 1)[0] + "\n"
     + "\n".join(l.strip() for l in killed.splitlines() if "State :" in l))
img("04-YARN作业列表", "ResourceManager 作业列表")
img("08-管理台概览", "自制管理台概览页")
img("11-管理台作业列表", "自制管理台作业列表")

# ======================= 五、实验总结 =======================
section(9, "五、实验总结")
for t in [
    "通过 WebHDFS 的 307 重定向，直观地看到了 HDFS 的读写路径：NameNode 只管理元数据并告诉客户端去哪个 DataNode，数据本身由客户端和 DataNode 直接传输，这正是 NameNode 不会成为数据传输瓶颈的原因。",
    "Combiner 对比实验说明 Shuffle 是 MapReduce 中开销最大的环节。Combiner 能把 Shuffle 数据量压缩两个数量级，但前提是运算满足结合律和交换律，求和可以，求平均值就不能直接复用 Reducer。",
    "进阶案例让我体会到实际业务往往要多个作业串联。Join 要按表的大小选策略：小表用分布式缓存做 Map 端 Join，省掉一次 Shuffle；大表只能做 Reduce 端 Join。二次排序则把排序交给框架，Reducer 只取前 N 个，不必把整组数据读进内存。",
    "分布式程序出错常常表现为“结果不对”而不是报错。这次 ORPHAN_ORDER 为 0 的问题，就是靠计数器和独立复算发现的。以后写数据处理程序，要用计数器监控每一类数据的去向，并用独立实现交叉验证结果。",
    "单机容器里跑 Hadoop 会遇到很多真实集群没有的问题，比如容器主机名解析、1 号进程不回收子进程、默认副本数大于节点数。排查这些问题让我对 Hadoop 的配置项和 Docker 的进程模型都有了更具体的认识。",
]:
    para(t)

out = ROOT / "实验报告.docx"
doc.save(out)
print(out)
