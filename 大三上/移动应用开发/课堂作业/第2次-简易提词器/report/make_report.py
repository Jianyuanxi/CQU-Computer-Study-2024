# -*- coding: utf-8 -*-
"""生成《课堂作业2》实验报告 docx。代码片段直接从工程源文件按行号读取，保证与源码一致。"""
import os
import sys
from docx import Document
from docx.enum.style import WD_STYLE_TYPE
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Pt, RGBColor

ROOT = r"E:\ticiqi"
SHOTS = os.path.join(ROOT, "report", "shots")
OUT = os.path.join(ROOT, "report", "课堂作业2-20241212简沅晞.docx")
OLD_OUT = os.path.join(ROOT, "report", "课堂作业2-学号姓名.docx")

SRC = {
    "settings": ("entry/src/main/ets/common/Settings.ets", os.path.join(ROOT, r"entry\src\main\ets\common\Settings.ets")),
    "index": ("entry/src/main/ets/pages/Index.ets", os.path.join(ROOT, r"entry\src\main\ets\pages\Index.ets")),
    "prompter": ("entry/src/main/ets/pages/Prompter.ets", os.path.join(ROOT, r"entry\src\main\ets\pages\Prompter.ets")),
    "ability": ("entry/src/main/ets/entryability/EntryAbility.ets", os.path.join(ROOT, r"entry\src\main\ets\entryability\EntryAbility.ets")),
    "module": ("entry/src/main/module.json5", os.path.join(ROOT, r"entry\src\main\module.json5")),
    "pages": ("entry/src/main/resources/base/profile/main_pages.json", os.path.join(ROOT, r"entry\src\main\resources\base\profile\main_pages.json")),
}
LINES = {}
for k, (_, p) in SRC.items():
    with open(p, encoding="utf-8") as f:
        LINES[k] = f.read().splitlines()
USED = {k: set() for k in SRC}


def code_of(key, a, b, track=True):
    """取源文件第 a~b 行（含），原样返回。"""
    if track:
        USED[key].update(range(a, b + 1))
    return "\n".join(LINES[key][a - 1:b])


# ---------------------------------------------------------------- 文档与样式
doc = Document()
sec = doc.sections[0]
sec.page_width, sec.page_height = Cm(21), Cm(29.7)
sec.left_margin = sec.right_margin = Cm(2.2)
sec.top_margin = sec.bottom_margin = Cm(2.2)


def set_rfonts(element, ascii_font, east_font):
    rpr = element.get_or_add_rPr()
    rf = rpr.find(qn("w:rFonts"))
    if rf is None:
        rf = OxmlElement("w:rFonts")
        rpr.insert(0, rf)
    for a in ("w:asciiTheme", "w:hAnsiTheme", "w:eastAsiaTheme", "w:cstheme"):
        if rf.get(qn(a)) is not None:
            del rf.attrib[qn(a)]
    rf.set(qn("w:ascii"), ascii_font)
    rf.set(qn("w:hAnsi"), ascii_font)
    rf.set(qn("w:cs"), ascii_font)
    rf.set(qn("w:eastAsia"), east_font)


normal = doc.styles["Normal"]
normal.font.name = "Times New Roman"
normal.font.size = Pt(12)  # 小四
set_rfonts(normal.element, "Times New Roman", "宋体")
normal.paragraph_format.line_spacing = 1.25
normal.paragraph_format.space_after = Pt(3)

for name, size in (("Heading 1", 16), ("Heading 2", 14), ("Heading 3", 12)):
    st = doc.styles[name]
    st.font.size = Pt(size)
    st.font.bold = True
    st.font.italic = False
    st.font.color.rgb = RGBColor(0, 0, 0)
    set_rfonts(st.element, "Times New Roman", "黑体")
    st.paragraph_format.space_before = Pt(14 if name == "Heading 1" else 10)
    st.paragraph_format.space_after = Pt(6)
    st.paragraph_format.line_spacing = 1.2

for name in ("List Bullet",):
    set_rfonts(doc.styles[name].element, "Times New Roman", "宋体")

# 代码样式：Consolas 小五(9pt)、浅灰底色
code_style = doc.styles.add_style("CodeBlock", WD_STYLE_TYPE.PARAGRAPH)
code_style.base_style = normal
_ppr = code_style.element.get_or_add_pPr()
_shd = OxmlElement("w:shd")
_shd.set(qn("w:val"), "clear")
_shd.set(qn("w:color"), "auto")
_shd.set(qn("w:fill"), "F2F2F2")
_ppr.append(_shd)
code_style.font.name = "Consolas"
code_style.font.size = Pt(9)
set_rfonts(code_style.element, "Consolas", "宋体")
code_style.paragraph_format.line_spacing = 1.0
code_style.paragraph_format.space_before = Pt(2)
code_style.paragraph_format.space_after = Pt(8)
code_style.paragraph_format.left_indent = Cm(0.15)
code_style.paragraph_format.right_indent = Cm(0.15)

INDENT = Pt(24)  # 首行缩进 2 个字


def H1(t):
    return doc.add_heading(t, level=1)


def H2(t):
    return doc.add_heading(t, level=2)


def H3(t):
    return doc.add_heading(t, level=3)


def P(text, indent=True, bold=False, align=None, size=None):
    p = doc.add_paragraph()
    if indent:
        p.paragraph_format.first_line_indent = INDENT
    r = p.add_run(text)
    r.bold = bold
    if size:
        r.font.size = Pt(size)
    if align is not None:
        p.alignment = align
    return p


def LP(label, text):
    """加粗标签 + 正文。"""
    p = doc.add_paragraph()
    p.paragraph_format.first_line_indent = INDENT
    p.add_run(label).bold = True
    p.add_run(text)
    return p


def BUL(items):
    for it in items:
        doc.add_paragraph(it, style="List Bullet")


def CODE(key, a, b, track=True):
    p = doc.add_paragraph(style="CodeBlock")
    p.add_run(code_of(key, a, b, track))
    return p


def CODE_FILE_LABEL(key):
    p = doc.add_paragraph()
    p.paragraph_format.space_after = Pt(0)
    p.paragraph_format.keep_with_next = True
    r = p.add_run("代码文件：" + SRC[key][0])
    r.font.size = Pt(10.5)
    r.italic = True
    return p


def shade(cell, fill):
    tcpr = cell._tc.get_or_add_tcPr()
    shd = OxmlElement("w:shd")
    shd.set(qn("w:val"), "clear")
    shd.set(qn("w:color"), "auto")
    shd.set(qn("w:fill"), fill)
    tcpr.append(shd)


def cell_text(cell, text, bold=False, size=10.5, align=None):
    cell.text = ""
    p = cell.paragraphs[0]
    p.paragraph_format.space_after = Pt(0)
    p.paragraph_format.line_spacing = 1.1
    if align is not None:
        p.alignment = align
    r = p.add_run(text)
    r.bold = bold
    r.font.size = Pt(size)


def TABLE(headers, rows, widths):
    t = doc.add_table(rows=1, cols=len(headers))
    t.style = "Table Grid"
    t.alignment = WD_TABLE_ALIGNMENT.CENTER
    t.autofit = False
    for i, h in enumerate(headers):
        c = t.rows[0].cells[i]
        cell_text(c, h, bold=True, align=WD_ALIGN_PARAGRAPH.CENTER)
        shade(c, "D9D9D9")
    trpr = t.rows[0]._tr.get_or_add_trPr()
    th = OxmlElement("w:tblHeader")
    th.set(qn("w:val"), "true")
    trpr.append(th)
    for row in rows:
        cells = t.add_row().cells
        for i, v in enumerate(row):
            cell_text(cells[i], v)
    for row in t.rows:
        for i, w in enumerate(widths):
            row.cells[i].width = Cm(w)
    doc.add_paragraph().paragraph_format.space_after = Pt(2)
    return t


_fig_no = 0
FIGNO = {}


def FIGS(items):
    """一行放若干张图（文件不存在则跳过）。items: [(文件名, 图注, 宽度cm)]"""
    global _fig_no
    present = [it for it in items if os.path.exists(os.path.join(SHOTS, it[0]))]
    if not present:
        return
    t = doc.add_table(rows=2, cols=len(present))
    t.alignment = WD_TABLE_ALIGNMENT.CENTER
    t.autofit = False
    for j, (fn, cap, w) in enumerate(present):
        c0, c1 = t.cell(0, j), t.cell(1, j)
        c0.width = c1.width = Cm(w + 0.6)
        p = c0.paragraphs[0]
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.space_after = Pt(2)
        p.add_run().add_picture(os.path.join(SHOTS, fn), width=Cm(w))
        _fig_no += 1
        FIGNO[fn] = _fig_no
        cell_text(c1, "图%d  %s" % (_fig_no, cap), size=10.5, align=WD_ALIGN_PARAGRAPH.CENTER)
    doc.add_paragraph().paragraph_format.space_after = Pt(2)


def STEP(title, paras, points, code=None):
    """code: [(key, a, b), ...]，每项一个代码块。"""
    H3(title)
    for t in paras:
        P(t)
    if code:
        for key, a, b in code:
            CODE_FILE_LABEL(key)
            CODE(key, a, b)
    p = doc.add_paragraph()
    p.paragraph_format.space_after = Pt(0)
    p.paragraph_format.keep_with_next = True
    p.add_run("步骤要点：").bold = True
    BUL(points)


# ================================================================ 正文
tp = P("HarmonyOS 简易提词器 实验报告", indent=False, bold=True, align=WD_ALIGN_PARAGRAPH.CENTER, size=18)
tp.paragraph_format.space_after = Pt(6)
P("课堂作业2        学号：20241212        姓名：简沅晞", indent=False, align=WD_ALIGN_PARAGRAPH.CENTER)

# ---------------------------------------------------------------- 1 项目概述
H1("一、项目概述")
H2("1.1 项目简介")
P("本项目是一款基于 HarmonyOS 的“简易提词器”应用，面向录制视频、课堂汇报和现场发言等场景。用户可以在应用中直接输入或粘贴演讲稿，也可以从手机中导入 .txt、.md 文本文件；"
  "随后按需要设置字号、滚动速度、配色方案、镜像翻转以及提词时的屏幕方向；点击“开始提词”后进入全屏提词页，文字按设定速度自动向上滚动，"
  "轻触屏幕即可暂停或继续，演讲者的视线始终停留在屏幕上的阅读参考线附近。")
P("应用由两个页面组成：编辑页（Index）负责稿件编辑与参数设置，提词页（Prompter）负责全屏滚动播放；两页通过公共模块 Settings 共享数据，设置与稿件在退出后自动保存，下次启动时恢复。")

H2("1.2 开发环境")
TABLE(["项目", "内容"], [
    ["开发工具", "DevEco Studio"],
    ["操作系统 / SDK", "HarmonyOS 6.1.1，API 24"],
    ["开发语言", "ArkTS"],
    ["应用模型", "Stage 模型（UIAbility + 页面）"],
    ["UI 框架", "ArkUI 声明式开发范式"],
    ["构建与安装", "hvigor（assembleHap）构建 HAP，hdc 安装到设备"],
    ["运行环境", "DevEco Studio 自带的手机模拟器"],
], [4.5, 12])

H2("1.3 横竖屏工作方式")
P("应用对横屏和竖屏都做了支持，编辑页与提词页的处理方式不同：")
BUL([
    "编辑页：在 module.json5 中将 Ability 的 orientation 配置为 auto_rotation_restricted，页面跟随系统旋转。页面根节点通过 onAreaChange 监听尺寸，宽度大于高度即判定为横屏："
    "横屏时编辑区与设置面板左右并排，竖屏时上下排列。顶栏还提供“切横屏 / 切竖屏”按钮，调用窗口的 setPreferredOrientation 手动切换，不必等待设备旋转。",
    "提词页：进入时按设置中的“提词方向”（跟随系统 / 竖屏 / 横屏）锁定窗口方向，跟随系统则保持自动旋转；退出提词页时恢复为跟随系统旋转。控制栏的位置也会根据横竖屏调整。",
])
H2("1.4 运行效果")
P("下面是应用在模拟器上的运行截图，依次为竖屏编辑页、效果预览、横屏编辑页、竖屏提词、导入文件选择器、导入完成后的编辑页、横屏提词控制栏，以及镜像翻转预览和重启后恢复设置的效果。")
FIGS([("01_edit_portrait.png", "竖屏编辑页（上方为稿件输入区，下方为设置面板）", 6.0),
      ("02_preview_portrait.png", "竖屏效果预览（按所选配色、字号显示稿件）", 6.0)])
FIGS([("03_edit_landscape.png", "横屏编辑页（左侧编辑区，右侧设置面板）", 13.0)])
FIGS([("04_prompter_portrait.png", "竖屏提词页（全屏滚动中，带阅读参考线与顶部进度条）", 6.0),
      ("06_import_picker.png", "导入文件：系统文件选择器", 6.0)])
FIGS([("07_import_done.png", "导入 speech.txt 后编辑页显示导入的内容（135 字）", 6.0)])
FIGS([("05_prompter_landscape.png", "横屏提词页（暂停时显示控制栏）", 13.0)])
FIGS([("08_mirror_preview.png", "开启镜像翻转后的效果预览，文字水平翻转", 6.0),
      ("09_restore_after_restart.png", "强制结束并重启应用后，稿件、黑底黄字配色、镜像开关、横屏方向均被恢复", 6.0)])

# ---------------------------------------------------------------- 2 功能列表
H1("二、详细功能列表")
feat = [
    ["稿件编辑", "文本输入", "在文本框中输入、粘贴、修改提词内容", "TextArea 组件，$$ 双向绑定 @StorageLink 变量"],
    ["稿件编辑", "导入文件", "从手机选择 .txt / .md 文件，读取内容填入文本框", "DocumentViewPicker、fileIo、util.TextDecoder"],
    ["稿件编辑", "示例与清空", "一键填入示例稿件，或清空稿件", "Button 点击事件、常量 SAMPLE_TEXT"],
    ["稿件编辑", "字数与时长估算", "显示字数（不含空白）和约需分钟数（按 200 字/分钟）", "字符串 replace 正则、Math.ceil、模板字符串"],
    ["稿件编辑", "效果预览", "在编辑页按当前字号、配色、镜像直接预览文字效果", "@State 状态切换、if/else 条件渲染、Scroll、Text"],
    ["参数设置", "字号", "20~80 可调，步长 2", "Slider 组件"],
    ["参数设置", "滚动速度", "10~200（vp/秒）可调，步长 5", "Slider 组件"],
    ["参数设置", "配色方案", "黑底白字、黑底黄字、白底黑字、蓝底白字四种", "ThemeItem 接口、ForEach、Flex 换行布局"],
    ["参数设置", "镜像翻转", "文字水平翻转，配合提词器玻璃使用", "Toggle 开关、scale({ x: -1 })"],
    ["参数设置", "提词方向", "跟随系统 / 竖屏 / 横屏三选一", "Button 选中态、AppStorage 中的 orient 状态"],
    ["数据存储", "设置与稿件持久化", "稿件及 5 项设置在退出后自动保存，启动时恢复", "ArkData preferences、AppStorage、@StorageLink、UIAbility 生命周期"],
    ["横竖屏", "编辑页自适应", "横屏左右分栏、竖屏上下排列，随旋转实时切换", "onAreaChange、条件渲染、Row / Column、layoutWeight"],
    ["横竖屏", "手动切换横竖屏", "顶栏按钮一键切换屏幕方向", "window.getLastWindow、setPreferredOrientation"],
    ["横竖屏", "跟随系统旋转", "应用整体允许随设备旋转", "module.json5 orientation: auto_rotation_restricted"],
    ["横竖屏", "提词页方向锁定", "进入提词页按设置锁定方向，退出恢复", "window.Orientation 枚举、setPreferredOrientation"],
    ["页面跳转", "编辑页与提词页路由", "点击“开始提词”进入提词页，“返回”回到编辑页", "router.pushUrl / back、main_pages.json"],
    ["全屏提词", "全屏沉浸", "隐藏状态栏和导航条，内容铺满屏幕", "setWindowLayoutFullScreen、setSpecificSystemBarEnabled"],
    ["全屏提词", "屏幕常亮", "提词期间屏幕不自动熄灭", "setWindowKeepScreenOn"],
    ["全屏提词", "开始倒计时", "进入后显示 3、2、1 倒计时再开始滚动", "setInterval / clearInterval、@State"],
    ["全屏提词", "自动滚动", "按设定速度逐帧向上滚动，到达末尾自动停止", "Scroller.scrollBy、isAtEnd、setInterval"],
    ["全屏提词", "阅读参考线", "在屏幕约 35% 高度处显示红色参考线，首行文字从此处开始", "Row、position 绝对定位、hitTestBehavior"],
    ["全屏提词", "进度条", "顶部细进度条显示已读比例", "Progress 组件、onDidScroll、Scroller.currentOffset"],
    ["提词控制", "轻触暂停 / 继续", "点击屏幕任意位置切换播放状态，暂停时显示控制栏", "Scroll 的 onClick、@State playing"],
    ["提词控制", "加速 / 减速", "每次 ±10，范围 10~200，滚动中实时生效", "@StorageLink speed、Math.min / Math.max"],
    ["提词控制", "字号 A- / A+", "每次 ±4，范围 20~80", "@StorageLink fontSize"],
    ["提词控制", "镜像与重来", "提词中切换镜像；重来回到开头并重新倒计时", "scale、Scroller.scrollTo"],
]
TABLE(["序号", "功能模块", "功能点", "说明", "实现技术"],
      [[str(i + 1)] + r for i, r in enumerate(feat)], [1.1, 2.0, 2.7, 5.6, 5.4])

# ---------------------------------------------------------------- 3 实验任务描述
H1("三、实验任务描述")
P("使用 DevEco Studio 开发一款运行在 HarmonyOS 手机上的“简易提词器”应用，综合运用 ArkTS 与 ArkUI 声明式开发、Stage 模型、窗口管理、文件选择与读取、轻量数据存储等技术。具体要求如下：")
BUL([
    "应用包含编辑页与提词页两个页面，二者之间可以跳转；",
    "编辑页支持输入文本、从手机导入文本文件、效果预览；",
    "支持设置字号、滚动速度、配色方案、镜像翻转和提词方向，设置与稿件可持久保存；",
    "应用同时适配横屏与竖屏：编辑页随屏幕方向自适应布局，并可手动切换横竖屏；提词页可指定横屏或竖屏；",
    "提词页全屏显示、屏幕常亮，倒计时后自动滚动，支持暂停 / 继续、加减速、字号调整、镜像和重来；",
    "在模拟器上运行验证，提交含运行截图、代码、步骤说明在内的完整实验报告。",
])

# ---------------------------------------------------------------- 4 学习目标
H1("四、实验的学习目标")
LP("知识目标：", "")
BUL([
    "理解 Stage 模型中 UIAbility、窗口（WindowStage）与页面的关系，掌握 module.json5 与 main_pages.json 的配置方法；",
    "掌握 ArkUI 声明式开发的基本写法：@Entry / @Component / struct、build、@Builder、@State、@StorageLink / @StorageProp；",
    "掌握 Column、Row、Stack、Flex、Scroll、TextArea、Slider、Toggle、Progress 等常用组件的使用；",
    "掌握窗口管理接口：沉浸式全屏、隐藏系统栏、屏幕常亮、设置显示方向；",
    "掌握文件选择器 DocumentViewPicker 与 fileIo 读取文本文件的流程，以及 preferences 数据持久化。",
])
LP("能力目标：", "")
BUL([
    "能够根据屏幕宽高比实现横竖屏自适应布局；",
    "能够用定时器与 Scroller 实现匀速自动滚动，并处理暂停、继续和结束等状态；",
    "能够把一个完整应用按“数据 → 页面 → 交互 → 扩展”的顺序拆分为任务逐步实现，并在模拟器上运行验证。",
])

# ---------------------------------------------------------------- 5 引导问题
H1("五、围绕核心技术的引导问题")
H2("引导问题 1：如何实现横竖屏切换与自适应布局？")
LP("答：", "涉及三个层面。")
BUL([
    "声明允许旋转：在 module.json5 的 Ability 中设置 \"orientation\": \"auto_rotation_restricted\"，应用跟随系统的自动旋转开关与传感器切换横竖屏 [7]。",
    "判断当前方向：编辑页根节点注册 onAreaChange，回调中用“宽度 > 高度”设置状态变量 isLandscape。旋转后窗口尺寸变化，回调自动触发，界面随之刷新。",
    "按方向重排布局：build 中使用 if (this.isLandscape) 分支，横屏用 Row 把编辑区和宽度 45% 的设置面板并排，竖屏用 Column 上下排列；编辑区与设置面板抽成 @Builder，两种布局复用同一份代码。",
    "手动切换：调用 window.getLastWindow 取得当前窗口，再用 setPreferredOrientation 传入 LANDSCAPE 或 PORTRAIT。提词页进入时同样用这个接口，按设置锁定方向 [1]。",
])
CODE_FILE_LABEL("index")
CODE("index", 57, 66, track=False)
H2("引导问题 2：如何从手机导入文件内容？")
LP("答：", "使用系统文件选择器，应用不需要申请文件读写权限，用户选中的文件由系统授权访问。流程为：")
BUL([
    "创建 picker.DocumentSelectOptions，设置 maxSelectNumber 为 1，fileSuffixFilters 设为“文本文件|.txt,.md” [2]；",
    "用页面的宿主上下文创建 picker.DocumentViewPicker 并调用 select，得到所选文件的 uri 数组；",
    "用 fileIo.openSync 以只读方式打开，statSync 取得文件大小，创建同样大小的 ArrayBuffer，readSync 读入后 closeSync 关闭 [3]；",
    "用 util.TextDecoder 按 UTF-8 解码成字符串 [9]，赋给绑定了文本框的 script 变量，并用 Toast 提示导入的字数。",
])
CODE_FILE_LABEL("index")
CODE("index", 31, 55, track=False)
H2("引导问题 3：如何实现全屏与自动滚动？")
LP("答：", "全屏靠窗口接口，滚动靠定时器加 Scroller。")
BUL([
    "全屏：进入提词页时依次调用 setWindowLayoutFullScreen(true) 启用沉浸式布局，setSpecificSystemBarEnabled 隐藏状态栏和导航条，setWindowKeepScreenOn(true) 保持常亮 [1]；页面销毁时全部恢复。",
    "自动滚动：给 Scroll 绑定 Scroller 对象，每 20 毫秒执行一次 scrollBy(0, speed × 20 / 1000)，即每秒前进 speed 个 vp；每次滚动后用 isAtEnd 判断是否到达末尾，到达则清除定时器 [5]。",
    "暂停 / 继续：暂停就是清除定时器，继续就是重新创建定时器，滚动位置由 Scroller 保存，不会丢失。",
    "起始位置：文字上方留出 35% 屏幕高度的空白，下方留出 65%，使首行从参考线处开始、末行也能滚到参考线。",
])
CODE_FILE_LABEL("prompter")
CODE("prompter", 85, 106, track=False)

# ---------------------------------------------------------------- 6 任务分解
H1("六、实验任务分解")
P("下面从“假设由人来写”的角度，按照先搭骨架、再做数据、再做页面、最后做提词的顺序，把项目拆成 7 个任务，每个任务再拆成若干步骤。各步骤给出的代码均取自工程源文件，按顺序实现全部步骤即得到完整应用。")
H2("6.0 开发过程")
P("一个人独立开发这款应用，大致按下面六个阶段推进，后面的任务 1~7 对应其中“按任务编码”阶段的具体展开。")
TABLE(["阶段", "做什么", "产出"], [
    ["需求分析", "阅读作业要求，明确要有编辑页和提词页两个页面；列出需要持久化的 6 项数据（稿件、字号、速度、配色、镜像、方向）；确定横竖屏策略：编辑页自适应、提词页按设置锁定。", "第二章功能列表、页面划分"],
    ["界面与数据设计", "画出编辑页竖屏（上下）与横屏（左右）两种布局，以及提词页的叠放层次（滚动文字层、参考线、进度条、倒计时、控制栏）；确定 AppStorage 键名与默认值，约定方向和配色都用下标保存。", "界面草图、数据项与键名约定"],
    ["按任务编码", "依次完成任务1~7：工程与路由 → 数据与持久化 → 编辑页 → 设置面板 → 横竖屏自适应 → 全屏滚动 → 控制与扩展，每完成一个任务先检查再做下一个。", "Settings.ets、EntryAbility.ets、Index.ets、Prompter.ets 及路由、方向配置"],
    ["构建与调试", "用 hvigor assembleHap 构建。首次构建报错“Property 'rotate' in type 'Index' is not assignable…”：编辑页中手动切换横竖屏的方法起名 rotate，与 ArkUI 组件通用属性方法 rotate 同名冲突，类型不兼容。把方法改名为 switchOrientation，同时更新按钮的调用处，重新构建通过。", "可安装的 HAP 包"],
    ["运行测试", "用 hdc 把 HAP 安装到模拟器，用 uitest 模拟点击，对照功能列表逐项操作并截图，覆盖编辑、预览、横竖屏、导入、全屏滚动、镜像和重启恢复。", "第 7.3 节功能测试表与运行截图"],
    ["撰写报告", "整理截图与功能列表，代码片段直接从源文件引用，按作业要求的 10 个部分编写实验报告。", "本实验报告"],
], [2.6, 10.0, 4.0])

# ---- 任务1
H2("任务1  工程创建与页面路由")
LP("训练要点：", "DevEco Studio 创建 Stage 模型工程；main_pages.json 页面注册；module.json5 中 Ability 的方向配置。")
LP("需求说明：", "创建空模板工程，工程中包含编辑页 pages/Index 与提词页 pages/Prompter 两个页面，页面已注册可以通过路由跳转，应用允许随系统旋转。")
STEP("步骤 1.1  创建工程", [
    "打开 DevEco Studio，选择 File → New → Create Project，模板选择 Empty Ability，在配置界面填写项目名称与 Bundle name，Compile SDK 选 API 24，Model 选 Stage，Device type 选 Phone。"
    "点击 Finish 后得到 entry 模块，模块中已有入口 EntryAbility 和首页 pages/Index.ets。本步骤只需在向导中选择，不需要编写代码。",
    "之后在 pages 目录下新建 Prompter.ets 作为提词页，在 common 目录下新建 Settings.ets 作为公共模块。",
], [
    "选 Stage 模型：UIAbility 负责应用生命周期，页面承载 UI；",
    "页面文件放在 ets/pages，公共代码放在 ets/common，目录清晰便于后续拆分。",
])
STEP("步骤 1.2  注册页面路由", [
    "页面要能被 router 跳转，必须先在 main_pages.json 的 src 数组中登记页面路径。路径相对于 ets 目录，不带扩展名。把编辑页放在第一位。",
], [
    "未登记的页面不能被 pushUrl 打开；",
    "页面路径写作 pages/Index，对应 ets/pages/Index.ets。",
], code=[("pages", 1, 6)])
STEP("步骤 1.3  配置 Ability 与屏幕方向", [
    "打开 module.json5。deviceTypes 只保留 phone；pages 指向上一步的 main_pages；EntryAbility 的 orientation 设为 auto_rotation_restricted，让应用跟随系统旋转，编辑页的横竖屏自适应就建立在此之上。"
    "其余字段（图标、标签、skills、备份扩展）沿用模板默认值。",
], [
    "orientation 取值决定窗口默认方向：portrait 固定竖屏，landscape 固定横屏，auto_rotation_restricted 在系统“自动旋转”开启时随传感器切换；",
    "mainElement 指向入口 Ability，srcEntry 指向其源码。",
], code=[("module", 1, 51)])

# ---- 任务2
H2("任务2  数据模型与设置持久化")
LP("训练要点：", "interface 与常量建模；ArkData preferences 的读写；AppStorage 全局状态；UIAbility 生命周期钩子。")
LP("需求说明：", "稿件、字号、滚动速度、配色、镜像、提词方向共 6 项数据在应用启动时读入，各页面能共享并双向修改，应用进入后台或离开编辑页时保存。")
STEP("步骤 2.1  定义配色、方向常量与示例文本", [
    "先把“不变的数据”整理出来。配色用一个接口 ThemeItem 描述（名称、文字色、背景色），THEMES 数组列出四种方案；提词方向用字符串数组 ORIENT_NAMES 表示，下标 0、1、2 分别对应跟随系统、竖屏、横屏；"
    "再准备一段 SAMPLE_TEXT 作为示例稿件，首次启动或点击“示例”时使用。文件顶部引入 preferences 与 common，供后面使用。",
], [
    "用 export 导出，编辑页和提词页都可以直接 import；",
    "方向和配色都只存下标（数字），存储简单，界面用下标查表取值；",
    "长字符串用 + 分行拼接，源码更易读。",
], code=[("settings", 1, 30)])
STEP("步骤 2.2  编写 SettingStore.init：读取并放入 AppStorage", [
    "新建 SettingStore 类，用静态属性 pref 保存 preferences 对象，文件名 STORE_NAME 为 prompter_store。init 在应用启动时调用：先用 getPreferencesSync 打开存储，失败则置为 undefined（此时全部使用默认值）；"
    "然后对 6 个键各调用一次 AppStorage.setOrCreate，值取存储中的内容，没有就取默认值。这样页面里的 @StorageLink 一开始就拿到了正确的数据。",
], [
    "getSync(key, 默认值) 在键不存在时返回默认值；",
    "setOrCreate 保证键不存在时创建，已存在时更新；",
    "try/catch 保证存储打开失败时应用仍然可用。",
], code=[("settings", 32, 51)])
STEP("步骤 2.3  编写 SettingStore.save：写回并落盘", [
    "save 把 AppStorage 中的 6 个值用 putSync 写入 preferences，最后调用 flush 持久化到文件。AppStorage.get 可能返回 undefined，所以用 ?? 补默认值。flush 返回 Promise，这里不关心结果，用空的 catch 吃掉异常。",
], [
    "putSync 只写入内存缓存，flush 才真正落盘；",
    "pref 为空时直接返回，避免空指针；",
    "save 做成静态方法，页面和 Ability 都能调用。",
], code=[("settings", 53, 67)])
STEP("步骤 2.4  在 EntryAbility 生命周期中接入", [
    "打开 EntryAbility.ets，在 onWindowStageCreate 中先调用 SettingStore.init(this.context)，再 loadContent('pages/Index') 加载首页，确保页面创建前数据已就绪；"
    "在 onBackground 中调用 SettingStore.save()，应用切到后台时保存。onCreate 中设置颜色模式及各生命周期里的 hilog 日志是模板自带的内容，保持不变。",
], [
    "先 init 后 loadContent，顺序不能反；",
    "onBackground 保存可以覆盖用户直接切走或退出应用的情况；",
    "hilog 用于输出调试日志，便于在 DevEco 中排错。",
], code=[("ability", 1, 51)])

# ---- 任务3
H2("任务3  编辑页：输入、导入与预览")
LP("训练要点：", "@Entry 与 @Component 页面结构；@StorageLink 与 AppStorage 双向同步；TextArea 双向绑定；DocumentViewPicker 与 fileIo 读取文件；条件渲染；页面路由。")
LP("需求说明：", "编辑页提供文本输入框，可导入 .txt / .md 文件，可在输入与预览两种模式间切换，并能统计字数；点击“开始提词”保存数据并跳转到提词页。")
STEP("步骤 3.1  搭建页面骨架与状态变量", [
    "新建 @Entry 页面 Index。顶部引入文件选择、文本解码、窗口和上下文等模块，以及上一任务中的常量与 SettingStore。"
    "6 项共享数据用 @StorageLink 声明，键名与 init 中的保持一致；页面自己的临时状态 isLandscape、previewMode 用 @State。"
    "页面隐藏时（跳转到提词页或退出）调用 SettingStore.save 保存。再封装一个 toast 方法，后面的提示都通过它显示。",
], [
    "@StorageLink 与 AppStorage 双向同步，修改即同步到其他页面；",
    "@State 只在本组件内有效；",
    "onPageHide 是页面生命周期回调；getUIContext().getPromptAction() 取得提示接口。",
], code=[("index", 1, 25)])
STEP("步骤 3.2  字数统计", [
    "wordCount 用正则 /\\s/g 去掉所有空白字符后统计长度，作为字数。顶栏会基于它显示“约几分钟”：按 200 字/分钟估算，向上取整，至少 1 分钟。",
], [
    "统计字数时不含空格、换行；",
    "时长 = Math.ceil(字数 / 200)，200 字/分钟是本应用估算时长使用的设定参数，在步骤 5.2 的顶栏中使用。",
], code=[("index", 27, 29)])
STEP("步骤 3.3  导入文件", [
    "importFile 是异步方法。先创建 DocumentSelectOptions，限定只选 1 个、只显示 .txt 和 .md；用宿主上下文创建 DocumentViewPicker 并 await select，用户取消时 uris 为空直接返回。"
    "选中后用 fileIo 读取：openSync 以只读打开，statSync 取文件大小，按大小创建 ArrayBuffer，readSync 读入，closeSync 关闭。"
    "最后用 TextDecoder 按 UTF-8 解码，赋给 script（文本框自动刷新），退出预览模式并提示字数。整个过程包在 try/catch 中，出错时弹出失败提示。",
], [
    "系统文件选择器无需额外申请权限；",
    "读取文件按“打开 → 取大小 → 读入缓冲区 → 关闭”四步；",
    "解码后直接赋值给 @StorageLink 变量，界面和存储同步更新。",
], code=[("index", 31, 55)])
STEP("步骤 3.4  编辑区与预览区", [
    "用 @Builder 封装 EditorArea。上方一行放标题和切换按钮：标题与按钮文字由 previewMode 决定，点击取反。下方用 if / else 条件渲染：预览模式下用 Scroll 包裹 Text，"
    "套用当前字号、文字颜色、背景色，行高为字号的 1.6 倍，镜像开启时用 scale({ x: -1 }) 翻转；编辑模式下是 TextArea，通过 $$this.script 与稿件双向绑定，layoutWeight(1) 让它占满剩余高度。",
], [
    "$$ 实现组件与变量的双向绑定，输入即改变 script；",
    "THEMES[this.themeIdx] 通过下标取当前配色；",
    "layoutWeight(1) 使编辑区在竖屏、横屏下都能自动占满空间。",
], code=[("index", 77, 117)])
STEP("步骤 3.5  开始提词：保存并跳转", [
    "start 先判断稿件去掉首尾空白后是否为空，为空则提示并返回；否则先保存数据，再用 router.pushUrl 跳转到 pages/Prompter。提词页的路径正是任务1中注册的那一项。",
], [
    "跳转前保存，保证提词页读到最新内容；",
    "空稿件不允许进入提词页。",
], code=[("index", 68, 75)])

# ---- 任务4
H2("任务4  设置面板")
LP("训练要点：", "Slider、Toggle、Button 的使用；ForEach 渲染列表；用状态变量表示选中态；@Builder 复用 UI。")
LP("需求说明：", "设置面板包含字号、滚动速度、配色、镜像翻转和提词方向 5 项设置，所有设置改变后立即写入共享状态，预览和提词页同步生效。")
STEP("步骤 4.1  字号与滚动速度滑块", [
    "用 @Builder 封装 SettingsPanel，内部是一个 Column，每个设置项一个 Row：左边固定宽度的文字标签，中间 Slider 用 layoutWeight(1) 撑满，右边显示当前数值。"
    "字号范围 20~80、步长 2；滚动速度范围 10~200、步长 5。onChange 回调中用 Math.round 取整后写回 @StorageLink 变量。",
], [
    "Slider 的 value / min / max / step 四个参数决定范围和步长；",
    "标签宽度固定、滑块自适应宽度，使各行对齐；",
    "这里先写面板的前两行，Column 在步骤 4.3 中结束。",
], code=[("index", 119, 140)])
STEP("步骤 4.2  配色选择", [
    "第三行是配色：Flex 开启换行，ForEach 遍历 THEMES，每种方案渲染成一个带自身文字色和背景色的小标签，让用户直接看到效果。"
    "当前选中的标签边框加粗并显示为橙色，否则为灰色细边框；点击时把下标写入 themeIdx。",
], [
    "ForEach 的回调参数为（元素，下标）；",
    "用 i === this.themeIdx 判断选中态；",
    "FlexWrap.Wrap 保证窄屏时标签自动换行。",
], code=[("index", 142, 159)])
STEP("步骤 4.3  镜像开关与提词方向", [
    "镜像用 Toggle（Switch 类型）实现，onChange 写入 mirror。提词方向用三个按钮并排，由 ORIENT_NAMES 通过 ForEach 生成，选中项蓝底白字、其余灰底黑字，点击把下标写入 orient。"
    "最后补全 Column 的宽度、内边距、背景色和圆角，并结束 SettingsPanel。",
], [
    "Blank() 把开关推到行尾；",
    "orient 保存的是下标，提词页用它选取窗口方向；",
    "整个面板的样式集中在最外层 Column 的几行链式属性上。",
], code=[("index", 161, 188)])

# ---- 任务5
H2("任务5  横竖屏自适应")
LP("训练要点：", "onAreaChange 监听尺寸；条件渲染切换布局；@Builder 复用；窗口 setPreferredOrientation 手动设置方向。")
LP("需求说明：", "编辑页在竖屏时编辑区在上、设置面板在下，横屏时左右并排；顶栏按钮可手动在横竖屏间切换；底部提供导入、示例、清空、开始提词四个操作按钮。")
STEP("步骤 5.1  手动切换横竖屏", [
    "switchOrientation 先取得当前窗口：用宿主上下文调用 window.getLastWindow，然后根据 isLandscape 判断：当前是横屏就设置为 PORTRAIT，否则设置为 LANDSCAPE。失败时给出提示。"
    "注意方法名要避开 ArkUI 组件已有的通用属性方法名，例如 rotate，否则编译报错（见实验总结）。",
], [
    "getLastWindow 取得当前应用窗口；",
    "setPreferredOrientation 设定窗口显示方向，传入 window.Orientation 枚举；",
    "方向改变后页面尺寸变化，步骤 5.3 的 onAreaChange 自动更新 isLandscape。",
], code=[("index", 57, 66)])
STEP("步骤 5.2  顶栏与横竖屏布局分支", [
    "build 中最外层是 Column。第一行是顶栏：左边应用标题，Blank 撑开，右边是字数与时长文字，以及手动切换按钮，按钮文字随 isLandscape 在“切横屏”和“切竖屏”间变化。"
    "之后是布局分支：横屏时用 Row 把 EditorArea 与宽度 45% 的设置面板并排，设置面板外加 Scroll，内容多时可滚动；竖屏时 EditorArea 和 SettingsPanel 直接上下排列。",
], [
    "两种布局使用同一对 @Builder，只是外层容器不同；",
    "横屏下设置面板放进 Scroll，避免高度不够时内容被截断；",
    "字数、时长调用任务3中的 wordCount。",
], code=[("index", 190, 221)])
STEP("步骤 5.3  底部操作按钮与方向判定", [
    "最后是底部一行按钮：“导入文件”调用 importFile；“示例”把 script 置为 SAMPLE_TEXT；“清空”置为空串；“开始提词”占满剩余宽度，调用 start。"
    "最外层 Column 设置宽高 100% 与内边距，并注册 onAreaChange：当新的宽度大于高度时 isLandscape 为 true，这是整个横竖屏自适应的触发点。到此编辑页完成。",
], [
    "layoutWeight(1) 让主按钮占满剩余空间；",
    "onAreaChange 参数的宽高是 Length 类型，需用 Number() 转换后再比较；",
    "旋转设备、手动切换都会触发该回调，布局无需额外处理。",
], code=[("index", 223, 245)])

# ---- 任务6
H2("任务6  全屏提词与自动滚动")
LP("训练要点：", "页面生命周期；窗口沉浸式全屏、隐藏系统栏、屏幕常亮、方向锁定；setInterval 定时器；Scroller 控制滚动；Scroll 组件。")
LP("需求说明：", "进入提词页后全屏显示并保持常亮，方向按设置锁定；先显示 3 秒倒计时，然后文字按设置的速度自动向上滚动，滚到末尾自动停止；离开页面时恢复窗口状态。")
STEP("步骤 6.1  提词页骨架与生命周期", [
    "新建 @Entry 页面 Prompter。常量 TICK_MS 为 20，表示滚动定时器的间隔毫秒数。共享数据中，script、fontSize、speed、themeIdx、mirror 用 @StorageLink（提词页会修改），orient 用 @StorageProp（只读取）。"
    "再声明运行状态：playing 是否在滚动，countdown 倒计时剩余秒数，progress 进度，viewW / viewH 视口宽高；以及不参与渲染的 contentH、Scroller、两个定时器和窗口对象。"
    "aboutToAppear 在页面出现时进入全屏并开始倒计时；aboutToDisappear 在页面销毁时停止滚动、清除倒计时并退出全屏。",
], [
    "@StorageProp 是单向同步，适合只读的 orient；",
    "定时器句柄初值 -1 表示未启动；",
    "进入与退出必须成对，否则返回编辑页后仍是全屏状态。",
], code=[("prompter", 1, 36)])
STEP("步骤 6.2  进入与退出全屏", [
    "enterFullScreen 依次执行：取得窗口；setWindowLayoutFullScreen(true) 开启沉浸式布局；用 setSpecificSystemBarEnabled 把 status（状态栏）和 navigationIndicator（导航条）都隐藏；setWindowKeepScreenOn(true) 保持常亮；"
    "最后用 orient 作下标从数组中取出方向：0 跟随系统（AUTO_ROTATION_RESTRICTED）、1 竖屏、2 横屏，调用 setPreferredOrientation 锁定。"
    "exitFullScreen 做相反的事情：关闭沉浸式、显示系统栏、取消常亮，并把方向恢复为跟随系统旋转。两个方法都用 try/catch 保护，出错只打印日志。",
], [
    "窗口接口都是异步的，需要 await；",
    "进入时保存 win 对象，退出时复用；",
    "方向用枚举数组按设置下标取值，一行代码覆盖三种选项。",
], code=[("prompter", 38, 70)])
STEP("步骤 6.3  倒计时与自动滚动", [
    "startCountdown 先停止滚动，把 countdown 置为 3，用 setInterval 每秒减 1，减到 0 时清除定时器并调用 startScroll。"
    "startScroll 先 stopScroll 防止重复启动；如果内容已在末尾，先 scrollTo 回到顶部；把 playing 置为 true，然后每 TICK_MS 毫秒执行一次 scrollBy(0, speed × TICK_MS / 1000)，"
    "即速度单位为 vp/秒；每次滚动后检查 isAtEnd，到达末尾则停止。stopScroll 清除定时器并把 playing 置为 false。",
], [
    "setInterval 返回句柄，必须用 clearInterval 清除；",
    "speed 每次从状态读取，所以滚动中调速立即生效；",
    "滚到末尾自动停止，再次点击会从头开始。",
], code=[("prompter", 72, 106)])
STEP("步骤 6.4  可滚动的文字区", [
    "开始写 build。最外层用 Stack，使参考线、进度条、倒计时等能叠放在文字上方。第一层是 Scroll(this.scroller)，里面的 Column 放一个 Text：字号、颜色、行高与预览一致；"
    "上内边距为视口高度的 35%，下内边距为 65%，使首行从参考线位置开始、末行也能滚到参考线；镜像开启时对 Column 做 scale 翻转。"
    "Column 的 onAreaChange 记录内容总高度 contentH，用于计算进度。Scroll 隐藏滚动条、关闭边缘回弹效果，滚动时刷新进度，点击时切换播放状态。",
], [
    "Stack 子组件后写的显示在上层；",
    "上下留白用视口高度的比例计算，横竖屏都适用；",
    "scrollBar(BarState.Off) 与 edgeEffect(EdgeEffect.None) 避免干扰阅读。",
], code=[("prompter", 142, 163)])

# ---- 任务7
H2("任务7  提词控制与扩展功能")
LP("训练要点：", "状态驱动的 UI；@Builder 带参数；绝对定位 position；hitTestBehavior 控制点击穿透；Progress 进度条。")
LP("需求说明：", "轻触暂停 / 继续；暂停时显示控制栏，提供返回、重来、减速、播放、加速、A-、A+、镜像；显示阅读参考线、顶部进度条和开始前的倒计时数字。")
STEP("步骤 7.1  暂停 / 继续、重来与进度计算", [
    "toggle：倒计时期间不响应；正在播放则停止，否则开始。restart：滚动回顶部并重新倒计时。updateProgress：用 Scroller 的 currentOffset 取当前纵向偏移，除以可滚动总距离（内容高度减视口高度）得到 0~1 的进度，并限制在该范围内；总距离为 0 时进度为 0。",
], [
    "进度 = 当前偏移 / (内容高度 - 视口高度)；",
    "Math.min、Math.max 用于夹取范围；",
    "toggle 在 Scroll 的点击事件和控制栏的“播放”按钮中复用。",
], code=[("prompter", 108, 128)])
STEP("步骤 7.2  控制栏按钮 Builder", [
    "控制栏有 8 个外观一致的按钮，所以写一个带参数的 @Builder CtrlButton，参数为文字和点击回调。样式为半透明深灰底、白字，小号字体，方便在任何配色背景上看清。",
], [
    "@Builder 可接收参数，函数类型参数用于传入点击动作；",
    "半透明背景 #99333333 不会遮挡过多文字。",
], code=[("prompter", 130, 140)])
STEP("步骤 7.3  参考线、进度条与倒计时数字", [
    "在 Scroll 之后继续往 Stack 中添加叠放层：阅读参考线是一条高 2 的红色半透明 Row，用 position 放在视口 35% 高度处；顶部进度条是 Linear 类型的 Progress，value 取 progress × 100；"
    "倒计时大号数字仅在 countdown 大于 0 时显示。三者都设置 hitTestBehavior(HitTestMode.None)，让点击穿透到下面的 Scroll，不影响“轻触暂停”。",
], [
    "position 做绝对定位，y 值随视口高度变化；",
    "HitTestMode.None 使该组件不响应触摸；",
    "条件渲染控制倒计时数字的出现与消失。",
], code=[("prompter", 165, 185)])
STEP("步骤 7.4  暂停时的控制栏", [
    "当既不在播放又不在倒计时时，显示控制栏。第一行是状态文字：当前速度、字号和进度百分比，以及“轻触屏幕暂停/继续”的操作提示。第二行用 Flex（可换行、居中）放 8 个按钮："
    "返回调用 router.back；重来；减速（速度减 10，最低 10）；播放；加速（速度加 10，最高 200）；A-（字号减 4，最低 20）；A+（字号加 4，最高 80）；镜像取反。"
    "控制栏用 position 放在视口底部，横屏时高度较小，距底部 84，竖屏时距底部 132。",
], [
    "速度、字号、镜像都是 @StorageLink，修改后返回编辑页也保持；",
    "上下限用 Math.max / Math.min 限制；",
    "控制栏位置根据 viewW > viewH 区分横竖屏。",
], code=[("prompter", 187, 217)])
STEP("步骤 7.5  整体尺寸、背景色与视口监听", [
    "最后收尾 Stack：宽高铺满，背景色取当前配色的背景色，并注册 onAreaChange 记录视口宽高。viewW、viewH 变化会让参考线、留白、控制栏位置自动重新计算，旋转屏幕时提词页同样能正确显示。"
    "至此提词页完成，整个应用可以编译运行。",
], [
    "视口宽高来自最外层 Stack 的 onAreaChange；",
    "背景色跟随配色方案，字与背景始终对比清晰；",
    "运行验证：编辑页输入 → 设置 → 开始提词 → 倒计时 → 滚动 → 暂停 → 返回。",
], code=[("prompter", 218, 227)])

# ---------------------------------------------------------------- 7 总结与拓展
H1("七、实验总结与任务拓展")
H2("7.1 实验总结")
P("本实验完成了一款功能完整的简易提词器：编辑页支持输入、导入、预览和 5 项设置，提词页支持全屏、常亮、倒计时、自动滚动、暂停与多种实时调节，横屏与竖屏均可使用，设置与稿件可持久保存。")
BUL([
    "架构上，把数据与持久化集中在 Settings 模块，页面通过 @StorageLink / @StorageProp 与 AppStorage 绑定，两个页面共享同一份数据，没有传参和回调。",
    "横竖屏上，编辑页用 onAreaChange 加条件渲染实现自适应，提词页用窗口接口锁定方向，两种方式各有所长。",
    "滚动上，用 setInterval 配合 Scroller.scrollBy 实现匀速滚动，状态变量 playing 驱动控制栏显示，逻辑简单直接。",
    "遇到的问题：首次编译时报错“Property 'rotate' in type 'Index' is not assignable…”。原因是在 Index 结构体中把手动切换方向的方法命名为 rotate，与 ArkUI 组件通用属性方法 rotate 同名冲突；"
    "将其改名为 switchOrientation 后编译通过。这说明自定义方法名要避开组件已有的属性方法名。",
    "构建与验证：使用 hvigor assembleHap 构建 HAP，用 hdc 安装到模拟器，并逐项运行验证了各功能。",
])
H2("7.2 关键技术方案对比")
P("开发中每个关键环节都有多种可选方案，下面对比各方案的原理、优缺点，并说明本项目的取舍。")
CMP_H = ["方案", "原理", "优点", "不足", "本项目是否采用及理由"]
CMP_W = [2.4, 3.4, 3.0, 3.2, 4.6]
H3("（1）横竖屏自适应")
TABLE(CMP_H, [
    ["onAreaChange 宽高比判断", "在组件区域变化回调中比较宽度与高度，宽大于高即为横屏，用状态变量驱动布局", "随窗口尺寸实时触发，几行代码即可；系统旋转与手动切换共用同一套逻辑", "只区分横竖两种形态，不区分设备类型", "采用。本项目只需在横竖两种布局间切换，窗口的真实尺寸比屏幕方向更直接可靠。"],
    ["mediaquery 媒体查询监听 orientation", "通过媒体查询接口注册 orientation 条件的监听，方向变化时回调", "查询条件写法统一，可同时监听多个条件", "需要手动注册与注销监听，多一层回调；反映的是屏幕方向，不是组件实际尺寸", "不采用。onAreaChange 已满足需求，且无需管理监听的注册与注销。"],
    ["断点 + GridRow 栅格布局", "按窗口宽度划分断点，用 GridRow / GridCol 在不同断点下配置列数", "适合手机、折叠屏、平板等多种设备，布局规范", "配置项多；手机竖屏与横屏之间的差异需要自行设计断点", "不采用。本应用面向手机，已列入 7.4 任务拓展。"],
], CMP_W)
H3("（2）自动滚动")
TABLE(CMP_H, [
    ["setInterval + Scroller.scrollBy 逐帧推进", "每 20 毫秒按“速度 × 间隔”滚动一小段 [5]", "速度每个周期读取，滚动中调速立即生效；暂停只需清除定时器，位置保存在 Scroller 中", "定时器与屏幕刷新不同步，极端情况下有轻微抖动", "采用。逻辑简单，暂停、继续、加减速都容易实现，实测滚动流畅。"],
    ["scrollTo 带动画一次滚到末尾", "指定目标位置与动画时长，由系统完成整段滚动 [5]", "只调用一次，代码最少", "速度由“距离 / 时长”决定，调速需要重新计算并重启动画；暂停时要读取当前位置再重新发起", "不采用。提词需要随时暂停与调速，这种方式处理起来更繁琐。"],
    ["displaySync 或帧回调驱动", "与屏幕刷新率同步，每帧回调中更新滚动位置", "与屏幕刷新同步，动画更平滑", "代码更复杂，需要处理帧间隔换算与生命周期", "不采用。20 毫秒间隔的定时器已满足阅读需要，可作为后续优化方向。"],
], CMP_W)
H3("（3）数据持久化")
TABLE(CMP_H, [
    ["preferences 键值存储", "以键值对保存轻量数据，putSync 写入、flush 落盘 [4]", "接口简单，同步读写，适合少量设置项和单篇稿件", "不适合大量或结构复杂的数据，不支持条件查询", "采用。本项目只有 6 个键，键值存储最合适。"],
    ["relationalStore 关系型数据库", "以表保存数据，用 SQL 或谓词增删改查", "适合多篇稿件的管理、排序与检索", "需要建表与维护结构，对 6 个键来说过重", "不采用。多稿件管理列入 7.4 任务拓展。"],
    ["fileIo 直接写文件", "把数据序列化后自己写入应用沙箱中的文件 [3]", "格式自由，可以保存任意内容", "需要自己处理序列化、读写异常和文件路径", "不采用。preferences 已封装好这些细节。"],
], CMP_W)
H3("（4）页面导航")
TABLE(CMP_H, [
    ["router 页面路由", "在 main_pages.json 中注册页面，用 pushUrl 跳转、back 返回 [8]", "写法简单，两个页面几行代码即可完成跳转与返回", "华为官方文档已将 @ohos.router 标为“不推荐”，新项目推荐使用 Navigation [8]", "采用。本项目只有编辑页与提词页两个页面，router 足够；迁移到 Navigation 列入 7.4 任务拓展。"],
    ["Navigation 组件", "以 Navigation 作为根容器，配合 NavPathStack 管理页面栈与路由", "官方推荐方案，支持自定义转场，页面栈可编程管理", "需要引入 NavDestination 与路径栈，结构比 router 复杂", "后续迁移。作为官方推荐的导航方式，计划在 7.4 中迁移。"],
], CMP_W)
H2("7.3 功能测试")
LP("测试环境：", "DevEco Studio 模拟器（HarmonyOS 6.1.1，API 24），使用 hdc 安装应用、uitest 模拟点击操作，并截图留证。")


def FG(fn):
    return "图%d" % FIGNO[fn] if fn in FIGNO else "（缺图）"


TABLE(["编号", "测试项", "操作", "预期结果", "实际结果", "证据"], [
    ["T1", "竖屏编辑页显示", "竖屏启动应用", "显示标题、字数与时长、稿件文本框、设置面板和底部按钮", "通过", FG("01_edit_portrait.png")],
    ["T2", "效果预览", "点击“预览”", "稿件按所选配色与字号显示，按钮变为“返回编辑”", "通过", FG("02_preview_portrait.png")],
    ["T3", "横屏自适应布局", "切换到横屏", "编辑区在左、设置面板在右并排显示", "通过", FG("03_edit_landscape.png")],
    ["T4", "手动切横竖屏按钮", "点击顶栏“切横屏”", "窗口切换为横屏，按钮文字变为“切竖屏”", "通过", FG("03_edit_landscape.png")],
    ["T5", "导入 txt 文件", "点击“导入文件”，在选择器中选择 speech.txt", "稿件替换为文件内容，提示并显示 135 字", "通过", "选择器 %s，导入完成 %s（显示 135 字）" % (FG("06_import_picker.png"), FG("07_import_done.png"))],
    ["T6", "竖屏全屏自动滚动", "点击“开始提词”，等待倒计时结束", "状态栏隐藏，文字越过参考线上移，顶部进度条前进", "通过", FG("04_prompter_portrait.png") + "（状态栏已隐藏，文字越过参考线上移）"],
    ["T7", "横屏方向锁定与暂停控制栏", "将提词方向设为“横屏”后开始提词，轻触屏幕暂停", "窗口锁定为横屏，暂停后显示控制栏与进度", "通过", FG("05_prompter_landscape.png") + "（显示“进度 12%”）"],
    ["T8", "镜像翻转", "打开“镜像翻转”开关并查看预览", "预览文字水平翻转", "通过", FG("08_mirror_preview.png")],
    ["T9", "重启后恢复设置与稿件", "修改稿件、配色、镜像、方向后强制结束并重启应用", "稿件、黑底黄字配色、镜像开关、横屏方向均被恢复", "通过", FG("09_restore_after_restart.png")],
], [1.0, 2.6, 3.9, 4.2, 1.5, 3.4])
H2("7.4 任务拓展")
BUL([
    "页面导航：将 router 迁移到官方推荐的 Navigation 组件，用 NavPathStack 管理页面栈；",
    "稿件管理：支持保存多篇稿件、命名和切换，用 relationalStore 关系型数据库存储；",
    "语音跟读：接入语音识别，根据演讲者实际说到的位置自动滚动；",
    "悬浮窗提词：结合悬浮窗能力，在其他应用（如相机）之上显示提词内容；",
    "手势与外设控制：支持上下滑动手动调整位置、双击切换、蓝牙遥控器翻页；",
    "更多个性化：自定义文字颜色与背景色、行距、倒计时秒数，支持深色模式；",
    "平板与折叠屏适配：利用断点和栅格布局，在大屏上使用更舒适的双栏界面。",
])

# ---------------------------------------------------------------- 8 知识点
H1("八、知识模块与知识点梳理")
H2("8.1 知识模块与知识点")
TABLE(["知识模块", "知识点", "在本项目中的应用"], [
    ["ArkTS 语言基础", "interface 接口、const 常量、class 静态成员、async / await、try / catch、箭头函数、模板字符串、?? 空值合并", "ThemeItem、THEMES、SettingStore、importFile、enterFullScreen"],
    ["ArkUI 声明式 UI", "@Entry、@Component、struct、build 方法；链式属性；@Builder 自定义构建函数（含参数）", "Index、Prompter 页面；EditorArea、SettingsPanel、CtrlButton"],
    ["状态管理", "@State 组件内状态；@StorageLink 双向、@StorageProp 单向同步 AppStorage；$$ 双向绑定", "isLandscape、previewMode、script、fontSize、orient 等"],
    ["常用组件", "Column、Row、Stack、Flex、Scroll、Text、TextArea、Button、Slider、Toggle、Progress、Blank", "编辑页、设置面板、提词页各区域"],
    ["渲染控制", "if / else 条件渲染、ForEach 循环渲染", "横竖屏布局分支、预览 / 编辑切换、配色与方向按钮、控制栏显示"],
    ["布局与自适应", "layoutWeight、百分比宽高、onAreaChange、FlexWrap、position 绝对定位、padding / margin", "横竖屏自适应、阅读参考线、控制栏定位"],
    ["页面路由", "main_pages.json 注册页面；router.pushUrl、router.back", "编辑页跳转提词页，提词页返回"],
    ["应用与页面生命周期", "UIAbility 的 onCreate、onWindowStageCreate、onBackground；页面的 aboutToAppear、aboutToDisappear、onPageHide", "初始化存储、保存数据、进入与退出全屏"],
    ["窗口管理", "window.getLastWindow、setWindowLayoutFullScreen、setSpecificSystemBarEnabled、setWindowKeepScreenOn、setPreferredOrientation、window.Orientation", "全屏沉浸、常亮、方向锁定与手动切换"],
    ["文件导入", "picker.DocumentViewPicker、DocumentSelectOptions、fileIo 读文件、util.TextDecoder、ArrayBuffer", "importFile 导入 txt / md"],
    ["数据持久化", "preferences.getPreferencesSync、getSync、putSync、flush", "SettingStore.init / save"],
    ["定时器与滚动", "setInterval / clearInterval；Scroller 的 scrollBy、scrollTo、isAtEnd、currentOffset；onDidScroll", "倒计时、自动滚动、进度计算"],
    ["交互事件", "onClick、onChange、hitTestBehavior", "轻触暂停、滑块与开关、点击穿透"],
    ["工程配置与构建", "module.json5（orientation 等）、hvigor 构建、hdc 安装", "assembleHap 构建、模拟器安装运行"],
], [3.0, 7.2, 6.4])
H2("8.2 使用的鸿蒙特性梳理")
TABLE(["鸿蒙特性", "说明", "本项目中的使用"], [
    ["ArkUI 声明式开发", "通过描述 UI 与状态的关系构建界面，状态变化自动驱动界面刷新", "所有页面、@Builder 复用、条件渲染与 ForEach"],
    ["Stage 模型 UIAbility", "以 UIAbility 为应用入口，管理生命周期并加载窗口内容 [7]", "EntryAbility 中初始化存储、加载首页、后台保存"],
    ["窗口管理（window）", "获取窗口、设置沉浸式、系统栏显隐、常亮、方向 [1]", "提词页全屏、常亮、方向锁定；编辑页手动切换横竖屏"],
    ["Picker 文件选择", "由系统提供选择界面，用户选中即授权，应用无需申请存储权限 [2]", "DocumentViewPicker 导入稿件"],
    ["Core File Kit（fileIo）", "文件打开、读取、关闭、取大小等基础文件能力 [3]", "读取所选文件的字节内容"],
    ["ArkData preferences", "轻量级键值型持久化存储 [4]", "保存稿件与 5 项设置"],
    ["AppStorage 状态管理", "应用级全局状态，通过 @StorageLink / @StorageProp 与组件绑定 [6]", "两个页面共享稿件和设置"],
    ["自适应布局", "监听区域变化，使用比例、弹性、条件渲染适应不同尺寸和方向", "编辑页横竖屏布局；提词页留白与控制栏随视口变化"],
    ["页面路由（router）", "在多个页面间跳转与返回（@ohos.router，官方已标注为不推荐，新项目建议使用 Navigation） [8]", "编辑页与提词页之间导航"],
    ["Toast 提示", "通过 UIContext 的 PromptAction 显示轻量提示", "导入结果、错误提示、空稿件提示"],
], [3.6, 6.6, 6.4])
H2("8.3 参考资料")
P("以下资料均来自华为开发者联盟的 HarmonyOS 开发文档，正文中以 [n] 标注引用。", indent=False)
for ref in [
    "[1] @ohos.window（窗口）https://developer.huawei.com/consumer/cn/doc/harmonyos-references/js-apis-window",
    "[2] @ohos.file.picker（选择器）https://developer.huawei.com/consumer/cn/doc/harmonyos-references/js-apis-file-picker",
    "[3] @ohos.file.fs（文件管理）https://developer.huawei.com/consumer/cn/doc/harmonyos-references/js-apis-file-fs",
    "[4] @ohos.data.preferences（用户首选项）https://developer.huawei.com/consumer/cn/doc/harmonyos-references/js-apis-data-preferences",
    "[5] Scroll 组件 https://developer.huawei.com/consumer/cn/doc/harmonyos-references/ts-container-scroll",
    "[6] AppStorage：应用全局的UI状态存储 https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/arkts-appstorage",
    "[7] module.json5 配置文件 https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/module-configuration-file",
    "[8] @ohos.router（页面路由）（不推荐）https://developer.huawei.com/consumer/cn/doc/harmonyos-references/js-apis-router",
    "[9] @ohos.util（util 工具函数）https://developer.huawei.com/consumer/cn/doc/harmonyos-references/js-apis-util",
]:
    rp = doc.add_paragraph(ref)
    rp.paragraph_format.space_after = Pt(2)

# ---------------------------------------------------------------- 9 选择题
H1("九、选择题")
quiz = [
    ("在 ArkUI 中，使用 @StorageLink('script') 声明的变量，具有下面哪种特点？",
     ["A. 只能读取 AppStorage 中的值，不能修改", "B. 与 AppStorage 中同名键双向同步，任一方修改另一方都会更新",
      "C. 只在当前组件内有效，其他页面无法访问", "D. 必须配合 @Prop 才能刷新界面"],
     "B", "@StorageLink 与 AppStorage 中的同名键建立双向绑定，修改变量会写回 AppStorage，其他绑定同一键的页面也随之刷新。"
          "A 描述的是单向的 @StorageProp 的特点；C、D 与事实不符。"),
    ("要让 Ability 在系统开启“自动旋转”时随传感器切换横竖屏，应在 module.json5 中把 orientation 设为：",
     ["A. portrait", "B. landscape", "C. auto_rotation_restricted", "D. portrait_inverted"],
     "C", "auto_rotation_restricted 表示受系统自动旋转开关控制的自动旋转；portrait 固定竖屏，landscape 固定横屏，portrait_inverted 固定为倒置竖屏。"),
    ("提词页每隔 20 毫秒调用一次，让内容相对当前位置向下滚动一小段，使用的是 Scroller 的哪个方法？",
     ["A. scrollBy(xOffset, yOffset)", "B. scrollTo(options)", "C. scrollEdge(value)", "D. scrollPage(value)"],
     "A", "scrollBy 按给定偏移量相对当前位置滚动，适合匀速滚动；scrollTo 滚动到指定位置，scrollEdge 滚动到边缘，scrollPage 按页滚动。"),
    ("从手机中选择并导入 txt 文件时，应使用下面哪个类来拉起系统文件选择器？",
     ["A. picker.PhotoViewPicker", "B. picker.AudioViewPicker", "C. fileIo.mkdirSync", "D. picker.DocumentViewPicker"],
     "D", "DocumentViewPicker 用于选择文档类文件，可通过 fileSuffixFilters 限定后缀；PhotoViewPicker 选图片视频，AudioViewPicker 选音频，fileIo.mkdirSync 是创建目录。"),
    ("使用 preferences 的 putSync 写入数据之后，要把数据真正持久化到文件，还需要调用：",
     ["A. getSync()", "B. flush()", "C. hasSync()", "D. clearSync()"],
     "B", "putSync 只修改内存中的缓存，调用 flush 才会把缓存写入文件；getSync 读取、hasSync 判断键是否存在、clearSync 清空所有数据。"),
]
for i, (q, opts, ans, why) in enumerate(quiz, 1):
    p = doc.add_paragraph()
    p.paragraph_format.keep_with_next = True
    p.add_run("第 %d 题  " % i).bold = True
    p.add_run(q)
    for o in opts:
        op = doc.add_paragraph(o)
        op.paragraph_format.left_indent = Cm(1.0)
        op.paragraph_format.space_after = Pt(0)
        op.paragraph_format.keep_with_next = True
    a = doc.add_paragraph()
    a.paragraph_format.left_indent = Cm(1.0)
    a.paragraph_format.space_after = Pt(8)
    a.add_run("答案：%s    解析：" % ans).bold = True
    a.add_run(why)

# ---------------------------------------------------------------- 10 附录
H1("十、附录：与 AI 的交互过程")
P("本项目借助 AI 编程助手 Claude Code（模型 Opus 5.5）完成，下面按对话顺序整理交互过程。")


def DIALOG(who, text_list):
    p = doc.add_paragraph()
    p.paragraph_format.space_before = Pt(6)
    p.paragraph_format.space_after = Pt(2)
    p.paragraph_format.keep_with_next = True
    p.add_run(who).bold = True
    for t in text_list:
        if isinstance(t, tuple):
            BUL(t)
        else:
            q = doc.add_paragraph(t)
            q.paragraph_format.left_indent = Cm(0.8)
            q.paragraph_format.space_after = Pt(2)


DIALOG("用户：", [
    "提交作业要求截图（即本报告的 10 项要求：项目概述、详细功能列表、实验任务描述、学习目标、引导问题、任务分解、总结与拓展、知识点梳理、选择题、AI 交互附录，以及提词器的功能要求），并提出：",
    "“根据任务要求开始规划完成方案、验收项目并开始工作，以完成任务要求为主，不额外扩展、不过多美化，多代理协同提升速度，半个小时内给成品。”",
])
DIALOG("AI（Claude Code，Opus 5.5）：", [
    "1. 检查环境：查看 E:\\ticiqi 下 DevEco Studio 创建的空模板工程（API 24），并确认模拟器正在运行。",
    "2. 规划方案：划分为“编辑页 + 提词页”两个页面和一个 Settings 公共模块，数据通过 AppStorage 共享并用 preferences 持久化；横竖屏、全屏、自动滚动等功能按任务拆分。",
    "3. 编写代码：依次完成 Settings.ets、EntryAbility.ets、Index.ets、Prompter.ets，并注册页面路由、配置 orientation。",
    "4. 构建：使用命令行 hvigor assembleHap 构建。首次编译报错“Property 'rotate' in type 'Index' is not assignable…”，原因是自定义方法名 rotate 与组件通用属性方法 rotate 冲突；改名为 switchOrientation 后构建成功。",
    "5. 验收：使用 hdc install 将未签名的 HAP 安装到模拟器，通过 uitest uiInput 模拟点击操作，用 snapshot_display 截图，共验收 7 项：竖屏编辑、预览、横屏布局、竖屏全屏滚动、横屏提词控制栏、文件选择器、文件导入。",
    "6. 并行：同时派出子代理编写本实验报告，主线继续做运行验收与截图。",
])
DIALOG("用户（第二轮）：", [
    "提供学号和姓名（20241212，简沅晞），要求报告不要封面、页眉，按中档水平完成，并检查是否满足作业图中的全部要求。",
])
DIALOG("AI（Claude Code，Opus 5.5）：", [
    "1. 逐条核对：对照作业图中的 10 项报告要求和 APP 功能要求，检查报告与应用的覆盖情况。",
    "2. 补充测试：在模拟器上补测镜像翻转和重启后恢复设置与稿件，两项均通过，补充截图 08、09。",
    "3. 核实资料：逐一核实官方文档链接，作为参考资料引用。",
    "4. 补充内容：按中档要求补充开发过程、关键技术方案对比、功能测试与参考资料，并填入学号姓名。",
])
H2("使用 AI 的体会")
P("明确的需求、清晰的验收标准能让 AI 的产出更贴近预期；把项目拆成“页面、数据、交互”几个独立部分，便于 AI 并行处理。"
  "编译错误信息直接反馈给 AI 后，问题能很快定位，本次的 rotate 命名冲突就是这样解决的。同时，AI 生成的代码仍需要自己阅读、运行和验证，"
  "理解每一段代码的作用，才能在后续修改和扩展时做到心中有数。")

# ================================================================ 校验并保存
# 覆盖校验：三份 ArkTS 源码的每一个非空行都应出现在任务分解的代码块中
missing = []
for k in ("settings", "index", "prompter", "ability", "module", "pages"):
    for n, line in enumerate(LINES[k], 1):
        if line.strip() and n not in USED[k]:
            missing.append((k, n, line))
if missing:
    print("WARN 未覆盖的源码行：", missing)
    sys.exit(1)
print("源码覆盖校验：通过（Settings / Index / Prompter / EntryAbility / module.json5 / main_pages.json 全部非空行均已引用）")

os.makedirs(os.path.dirname(OUT), exist_ok=True)
doc.save(OUT)
if os.path.exists(OLD_OUT) and os.path.abspath(OLD_OUT) != os.path.abspath(OUT):
    os.remove(OLD_OUT)
    print("已删除旧文件：", OLD_OUT)
print("已生成：", OUT)
print("段落数：", len(doc.paragraphs), "表格数：", len(doc.tables), "插入图片数：", _fig_no)
print("一级 / 二级标题：")
for p in doc.paragraphs:
    if p.style.name == "Heading 1":
        print("  ", p.text)
    elif p.style.name == "Heading 2":
        print("      ", p.text)
