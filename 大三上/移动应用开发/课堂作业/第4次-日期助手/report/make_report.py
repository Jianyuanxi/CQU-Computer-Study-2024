# 生成实验报告 docx：python make_report.py
import os
from docx import Document
from docx.shared import Pt, Cm, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.oxml.ns import qn
from docx.oxml import OxmlElement

ROOT = r"E:\date"
IMG = os.path.join(ROOT, "report", "img")
OUT = os.path.join(ROOT, "report", "课堂作业4-学号姓名.docx")
SRC = os.path.join(ROOT, "entry", "src", "main")

doc = Document()
sec = doc.sections[0]
sec.page_width, sec.page_height = Cm(21), Cm(29.7)
sec.left_margin = sec.right_margin = Cm(2.5)
sec.top_margin = sec.bottom_margin = Cm(2.5)
CONTENT_W = 16.0  # cm


def set_font(run, cn="宋体", en="Times New Roman", size=12, bold=False, color=None):
    run.font.name = en
    run.font.size = Pt(size)
    run.bold = bold
    run._element.get_or_add_rPr().get_or_add_rFonts().set(qn("w:eastAsia"), cn)
    if color:
        run.font.color.rgb = RGBColor.from_string(color)


def heading(text, level):
    p = doc.add_paragraph()
    size = {0: 18, 1: 15, 2: 13, 3: 12}[level]
    if level == 0:
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.space_before = Pt(12 if level <= 1 else 8)
    p.paragraph_format.space_after = Pt(6)
    p.paragraph_format.keep_with_next = True
    if level > 0:
        p.paragraph_format.outline_level = level - 1
    set_font(p.add_run(text), "黑体", "黑体", size)
    return p


def para(text, indent=True, size=12):
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.JUSTIFY
    pf = p.paragraph_format
    pf.line_spacing = 1.3
    pf.space_after = Pt(3)
    if indent:
        pf.first_line_indent = Pt(size * 2)
    set_font(p.add_run(text), size=size)
    return p


def bullet(text, label=None):
    p = doc.add_paragraph()
    pf = p.paragraph_format
    pf.left_indent = Cm(0.74)
    pf.first_line_indent = Cm(-0.5)
    pf.line_spacing = 1.3
    pf.space_after = Pt(2)
    set_font(p.add_run("• "))
    if label:
        set_font(p.add_run(label), "黑体", "黑体")
    set_font(p.add_run(text))


def code(text):
    for line in text.rstrip("\n").split("\n"):
        p = doc.add_paragraph()
        pf = p.paragraph_format
        pf.line_spacing = 1.0
        pf.space_after = Pt(0)
        pf.space_before = Pt(0)
        ppr = p._p.get_or_add_pPr()
        shd = OxmlElement("w:shd")
        shd.set(qn("w:val"), "clear")
        shd.set(qn("w:fill"), "F3F4F6")
        ppr.append(shd)
        set_font(p.add_run(line if line else " "), "宋体", "Consolas", 8)
    doc.add_paragraph().paragraph_format.space_after = Pt(2)


def table(headers, rows, widths, title=None):
    if title:
        p = doc.add_paragraph()
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.keep_with_next = True
        set_font(p.add_run(title), size=9)
    t = doc.add_table(rows=1 + len(rows), cols=len(headers))
    t.style = "Table Grid"
    t.alignment = WD_TABLE_ALIGNMENT.CENTER
    tblPr = t._tbl.tblPr
    total = sum(widths)
    tblW = tblPr.find(qn("w:tblW"))
    if tblW is None:
        tblW = OxmlElement("w:tblW")
        tblPr.append(tblW)
    tblW.set(qn("w:w"), str(int(total * 567)))
    tblW.set(qn("w:type"), "dxa")
    layout = OxmlElement("w:tblLayout")
    layout.set(qn("w:type"), "fixed")
    # tblLayout 必须排在 tblW/jc 之后、tblLook 之前
    look = tblPr.find(qn("w:tblLook"))
    if look is not None:
        look.addprevious(layout)
    else:
        tblPr.append(layout)
    grid = t._tbl.tblGrid
    for i, gc in enumerate(grid.findall(qn("w:gridCol"))):
        gc.set(qn("w:w"), str(int(widths[i] * 567)))
    for r_i, row in enumerate([headers] + rows):
        tr = t.rows[r_i]
        if r_i == 0:
            trPr = tr._tr.get_or_add_trPr()
            th = OxmlElement("w:tblHeader")
            trPr.append(th)
        cs = OxmlElement("w:cantSplit")
        tr._tr.get_or_add_trPr().append(cs)
        for c_i, val in enumerate(row):
            cell = tr.cells[c_i]
            cell.width = Cm(widths[c_i])
            p = cell.paragraphs[0]
            p.paragraph_format.space_after = Pt(0)
            if r_i == 0:
                p.alignment = WD_ALIGN_PARAGRAPH.CENTER
                set_font(p.add_run(val), "黑体", "黑体", 9)
            else:
                p.alignment = WD_ALIGN_PARAGRAPH.LEFT
                set_font(p.add_run(val), size=9)
    doc.add_paragraph().paragraph_format.space_after = Pt(0)


def images(files, width_cm, caption):
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.keep_with_next = True
    for i, f in enumerate(files):
        p.add_run().add_picture(os.path.join(IMG, f), width=Cm(width_cm))
        if i < len(files) - 1:
            p.add_run("  ")
    c = doc.add_paragraph()
    c.alignment = WD_ALIGN_PARAGRAPH.CENTER
    set_font(c.add_run(caption), size=9)


def src(rel):
    with open(os.path.join(SRC, rel), encoding="utf-8") as f:
        return f.read()


# ================= 正文 =================
heading("日期助手 HarmonyOS 应用实验报告", 0)

heading("一、项目概述", 1)
para("“日期助手”是一款基于华为鸿蒙（HarmonyOS 6.1，API 24）开发的轻量化日期计算应用，"
     "采用 ArkTS 声明式 UI 框架编写。应用由“倒计时、计算、工具、历史”四个页签组成，"
     "提供日期差值计算、日期推算、纪念日/节假日/重要日子的倒计时管理和历史记录，"
     "并通过服务卡片（Form Widget）在桌面直接展示最近一个倒计时。"
     "在基础功能之外，应用加入了农历显示、纪念日里程碑、倒计时进度环、"
     "工作日计算器和年/月/周时间进度等特色功能。数据通过首选项（Preferences）持久化，"
     "重启应用后不会丢失。")
para("界面采用沉浸式布局：背景渐变延伸到状态栏和导航条，底部是悬浮的毛玻璃导航栏；"
     "按钮有按压缩放反馈，新建面板从底部弹簧滑入，进度环打开页面时从 0 增长到目标值，"
     "删除、清空等操作有轻提示或二次确认。")
para("下图是应用在 DevEco 模拟器（Pura 90 Pro）上的运行效果。")
images(["1_countdown.jpeg", "2_calc.jpeg", "3_tool.jpeg"], 4.9,
       "图1  倒计时首页（左）、日期计算页（中）、特色工具页（右）")
images(["4_history.jpeg", "5_add.jpeg", "6_picker.jpeg"], 4.9,
       "图2  历史记录页（左）、新建面板（中）、农历日期选择器（右）")
images(["7_widget.jpeg"], 4.9,
       "图3  桌面服务卡片：新建“期末考试”后自动刷新为最近倒计时")

heading("二、功能列表", 1)
table(["模块", "功能", "说明", "类型"], [
    ["倒计时", "倒计时管理", "添加目标日，显示还剩多少天，例如“距离毕业还有 250 天”", "基础"],
    ["倒计时", "纪念日", "从某天起累计天数，例如“在一起已经 522 天”", "基础"],
    ["倒计时", "节假日 / 每年重复", "生日、节日按年重复，自动换算到下一次", "基础"],
    ["倒计时", "新建 / 左滑删除", "弹窗录入名称、类型、日期；列表项左滑可删除", "基础"],
    ["计算", "日期差值", "两个日期相差的天数、周数、年月日，以及其中的工作日数", "基础"],
    ["计算", "日期推算", "基准日加减 N 天，结果给出星期和农历；提供快捷天数按钮", "基础"],
    ["历史", "历史记录", "自动记录每次计算和新建操作，最多 50 条，可一键清空", "基础"],
    ["服务卡片", "桌面卡片", "2×2 卡片显示最近一个未到期的倒计时，点击打开应用", "基础"],
    ["特色", "农历显示", "所有日期旁显示干支年和农历月日，日期选择器支持农历切换", "特色"],
    ["特色", "纪念日里程碑", "自动提示下一个第 100/520/666/1000… 天的日期和剩余天数", "特色"],
    ["特色", "倒计时进度环", "按“起点到目标日”的已过比例绘制环形进度", "特色"],
    ["特色", "工作日计算器", "扣除周末和 2026 年法定节假日，计入调休上班日", "特色"],
    ["特色", "时间进度", "今年、本月、本周已过去的百分比，用三个进度环显示", "特色"],
    ["数据", "持久化", "事件和历史保存在 Preferences，重启不丢失，示例数据首启自动写入", "基础"],
    ["界面", "沉浸式与毛玻璃", "全屏布局，背景铺满状态栏和导航条；悬浮毛玻璃底栏，滑块随页签移动", "特色"],
    ["界面", "动效与反馈", "按钮按压缩放、面板弹簧滑入、进度环增长动画、操作轻提示、清空二次确认", "特色"],
    ["界面", "返回键处理", "新建面板打开时按返回键只关闭面板，不退出应用", "特色"],
], [2.0, 2.8, 9.2, 1.4], "表1  功能列表")

heading("三、实验任务描述", 1)
para("使用 DevEco Studio 和 ArkTS 语言，开发一个名为“日期助手”的鸿蒙手机应用，要求如下：")
bullet("能计算两个日期之间的差值，能从某个日期向前或向后推算 N 天。", "日期计算：")
bullet("能新建、展示、删除倒计时，支持纪念日（累计天数）和每年重复的日子，例如生日和节日。", "倒计时管理：")
bullet("自动记录用户的计算操作，并持久化保存。", "历史记录：")
bullet("在桌面添加服务卡片，显示最近一个倒计时。", "服务卡片：")
bullet("在基础功能上增加有特色的功能。本项目实现了农历、里程碑、进度环、工作日计算和时间进度。", "特色功能：")

heading("四、实验学习目标", 1)
bullet("掌握 ArkTS 声明式 UI 的基本写法：@Entry、@Component、@State、@Builder，以及 Tabs、List、Progress 等组件。")
bullet("掌握 Date 对象和 Intl 国际化接口，能正确处理日期差值、跨月、跨年、闰年和农历。")
bullet("掌握 @ohos.data.preferences 轻量级持久化，以及 JSON 序列化与反序列化。")
bullet("掌握服务卡片的开发流程：FormExtensionAbility、form_config.json、卡片页面、LocalStorageProp 数据绑定和 formProvider.updateForm 主动刷新。")
bullet("学会用 hvigor 在命令行编译，用 hdc 安装、启动和截图，形成“编码-构建-运行-验证”的闭环。")

heading("五、引导问题与答案", 1)
heading("问题 1：为什么计算两个日期相差天数时，不能直接用两个 Date 的毫秒差除以 86400000？", 3)
para("答：Date 对象带有时分秒和时区。如果两个日期的时刻不同，或者中间跨过夏令时切换，"
     "毫秒差就不是整天数，取整后可能多一天或少一天。正确做法是先把两个日期都归一到当天 0 点，"
     "再用 Date.UTC(年, 月, 日) 换成 UTC 毫秒相减，最后用 Math.round 取整。"
     "本项目的 DateUtil.diffDays 就是这样实现的。")
heading("问题 2：服务卡片运行在独立进程中，应用里修改了倒计时，卡片怎样同步更新？", 3)
para("答：卡片进程不能直接读取应用页面的状态。本项目分三步解决："
     "① 在 FormExtensionAbility.onAddForm 中记录 formId，并返回由 formBindingData.createFormBindingData "
     "生成的初始数据；② 应用和卡片扩展共用同一个 Preferences 文件，应用保存事件时，"
     "顺带调用 formProvider.updateForm(formId, data) 主动推送；③ 卡片页面用 @LocalStorageProp "
     "接收字段，数据一变界面就自动刷新。另外在 form_config.json 中配置 scheduledUpdateTime "
     "为 00:01，跨天后由系统触发 onUpdateForm 重算剩余天数。")
heading("问题 3：@State、@Builder 和普通成员方法在 ArkTS 中分别起什么作用？", 3)
para("答：@State 修饰的变量是组件的状态，值变化后会触发相关 UI 重新渲染，例如 events、history、"
     "diffResult。@Builder 用来封装可复用的 UI 片段，例如 EventCard、DateField、Ring，"
     "只能在 build 或其他 @Builder 中调用。普通私有方法用于纯计算，例如 daysText、progressOf，"
     "它们返回数据而不是 UI。另外要注意，成员名不能和组件基类的属性重名："
     "开发中曾把状态变量命名为 tabIndex，与 CustomComponent 的同名属性冲突导致编译失败，改名为 curTab 后解决。")

heading("六、实验步骤（分阶段实现）", 1)
para("实验分四个阶段完成，每个阶段结束后都能编译运行，看到一部分新功能。")

heading("阶段 1：创建工程并实现日期工具类", 2)
heading("任务 1.1  创建工程", 3)
bullet("掌握 DevEco Studio 新建工程的流程和工程目录结构。", "训练要点：")
bullet("新建 Empty Ability 工程，包名 com.frank.date，设备类型选 phone，SDK 选 6.1.1(24)。", "需求说明：")
para("步骤 1：DevEco Studio → File → New → Create Project → Empty Ability，填写工程名和包名。")
para("步骤 2：修改 AppScope/resources/base/element/string.json，把 app_name 改为“日期助手”。")
para("步骤 3：在 entry/src/main/ets 下新建 common 目录，用来存放工具类和数据类。")
heading("任务 1.2  实现 DateUtil 日期工具类", 3)
bullet("Date 对象、UTC 计算、字符串格式化、Intl.DateTimeFormat 农历、正则表达式。", "训练要点：")
bullet("提供日期解析与格式化、差值、推算、星期、年月日差、工作日、农历、每年重复、里程碑等静态方法。", "需求说明：")
para("步骤 1：日期统一用 yyyy-MM-dd 字符串存储，parse/format 负责与 Date 对象互转，避免时区带来的偏差。")
para("步骤 2：diffDays 用 Date.UTC 计算自然日差；diffYMD 先算年月日差，再向前借位。")
para("步骤 3：工作日计算用节假日表和调休表判断：先看是否调休上班，再看是否法定假日，最后看是否周末。")
para("步骤 4：农历用 Intl.DateTimeFormat('zh-CN-u-ca-chinese') 获取，再用正则把日期数字转成“初一、十五、廿三”等汉字。")
para("步骤 5：里程碑在固定数组 [100, 200, 365, 520, 1000 …] 中找第一个不小于已过天数的值。")
para("完整代码（entry/src/main/ets/common/DateUtil.ets）：", indent=False)
code(src(r"ets\common\DateUtil.ets"))

heading("阶段 2：数据持久化", 2)
heading("任务 2.1  实现 Store 数据层", 3)
bullet("@ohos.data.preferences 同步接口、JSON 序列化、数据模型类。", "训练要点：")
bullet("定义 DateEvent（事件）、HistoryItem（历史）、CardData（卡片）三个数据类；实现事件读写、历史追加（最多 50 条）与清空、最近倒计时计算、卡片 formId 管理和刷新。", "需求说明：")
para("步骤 1：用 preferences.getPreferencesSync 获取实例，键 events、history、form_ids 分别以 JSON 字符串保存。")
para("步骤 2：每次写入后调用 flushSync 落盘，保证进程被杀后数据不丢。")
para("步骤 3：nearest 遍历非纪念日事件，取剩余天数最小且大于等于 0 的事件作为卡片内容。")
para("步骤 4：saveEvents 写入后调用 refreshForms，把新数据推送到所有已添加的卡片；推送失败的 formId 视为已删除，从列表中移除。")
para("完整代码（entry/src/main/ets/common/Store.ets）：", indent=False)
code(src(r"ets\common\Store.ets"))

heading("阶段 3：主界面与特色功能", 2)
heading("任务 3.1  搭建四页签框架与倒计时页", 3)
bullet("Tabs/TabContent、悬浮自定义导航栏、List + ForEach、swipeAction 左滑删除、Stack 叠加面板、animateTo 与 transition 动效。", "训练要点：")
bullet("底部四个页签；倒计时页顶部渐变卡显示今天的农历和最近倒计时，下方以卡片列表展示事件，按类型显示不同颜色的标签、剩余或已过天数、进度环和里程碑。", "需求说明：")
para("步骤 1：build 中用 Stack 叠放渐变背景、Tabs（barHeight 为 0）、悬浮毛玻璃导航栏、状态栏遮罩和新建面板，用 showAdd 控制面板显隐。")
para("步骤 2：aboutToAppear 读取事件；首次运行时写入“距离毕业、元旦、春节、我的生日、在一起”五条示例数据。")
para("步骤 3：EventCard 根据 type 计算展示内容：倒计时显示剩余天数和进度环，纪念日显示已过天数和下一个里程碑，每年重复的日子显示到下一次的天数。天数列固定宽度，使各卡片的进度环上下对齐。")
para("步骤 4：新建面板中，日期通过 showDatePickerDialog 选择，并打开 lunarSwitch 支持农历；保存时校验名称不能为空。面板打开时重写 onBackPress，返回键只关闭面板。")
para("步骤 5：顶部“最近倒计时”直接由内存中的 events 计算（Store.nearestOf），新增或删除后立即刷新，不必等待写盘。")
heading("任务 3.2  计算页、工具页与历史页", 3)
bullet("TextInput 数字输入、按钮事件、条件渲染、Progress 环形进度、Scroll 滚动。", "需求说明：")
para("步骤 1：计算页提供“日期差值”和“日期推算”两张卡片，结果以多行文本显示，同时写入历史。")
para("步骤 2：工具页提供工作日计算器，以及今年、本月、本周三个时间进度环。")
para("步骤 3：历史页以列表展示记录，提供清空按钮；没有记录时显示提示文字。")
para("完整代码（entry/src/main/ets/pages/Index.ets）：", indent=False)
code(src(r"ets\pages\Index.ets"))
heading("任务 3.3  沉浸式窗口", 3)
bullet("window 模块、setWindowLayoutFullScreen、getWindowAvoidArea、AppStorage、expandSafeArea。", "训练要点：")
bullet("页面背景延伸到状态栏和底部导航条，颜色上下一致；内容按系统避让高度自动留白，不被状态栏遮挡。", "需求说明：")
para("步骤 1：在 EntryAbility 加载页面成功后，获取主窗口并开启全屏布局。")
para("步骤 2：读取状态栏和导航条的避让高度，换算成 vp 后存入 AppStorage 的 topH、bottomH。")
para("步骤 3：页面用 @StorageProp 读取这两个高度作为上下留白，根容器设置 expandSafeArea；"
     "顶部再叠一条与背景同色、向下渐隐的遮罩，滚动时内容不会与时钟重叠。")
para("完整代码（entry/src/main/ets/entryability/EntryAbility.ets）：", indent=False)
code(src(r"ets\entryability\EntryAbility.ets"))

heading("阶段 4：服务卡片", 2)
heading("任务 4.1  实现桌面卡片", 3)
bullet("FormExtensionAbility 生命周期、form_config.json 配置、@Entry(LocalStorage) 卡片页、postCardAction 跳转。", "训练要点：")
bullet("2×2 卡片显示最近一个倒计时的名称、剩余天数和目标日期，点击后打开应用；每天 00:01 自动刷新。", "需求说明：")
para("步骤 1：新建 EntryFormAbility，在 onAddForm 中保存 formId 并返回初始数据，在 onRemoveForm 中删除 formId。")
para("步骤 2：新建卡片页 WidgetCard.ets，用 @LocalStorageProp 绑定 title、days、date 三个字段，背景使用渐变色。")
para("步骤 3：在 resources/base/profile 下新建 form_config.json，并在 module.json5 的 extensionAbilities 中注册 type 为 form 的扩展。")
para("步骤 4：编译运行后，在桌面长按应用图标 → 服务卡片，即可把“最近倒计时”卡片添加到桌面。")
para("EntryFormAbility.ets：", indent=False)
code(src(r"ets\entryformability\EntryFormAbility.ets"))
para("widget/pages/WidgetCard.ets：", indent=False)
code(src(r"ets\widget\pages\WidgetCard.ets"))
para("resources/base/profile/form_config.json：", indent=False)
code(src(r"resources\base\profile\form_config.json"))
para("module.json5 中新增的扩展声明：", indent=False)
code('''{
  "name": "EntryFormAbility",
  "srcEntry": "./ets/entryformability/EntryFormAbility.ets",
  "label": "$string:widget_display_name",
  "description": "$string:widget_desc",
  "type": "form",
  "metadata": [
    { "name": "ohos.extension.form", "resource": "$profile:form_config" }
  ]
}''')
heading("任务 4.2  构建与运行验证", 3)
para("步骤 1：命令行构建：hvigorw --mode module -p module=entry@default -p product=default assembleHap，输出 BUILD SUCCESSFUL。")
para("步骤 2：hdc install -r entry-default-unsigned.hap 安装到模拟器，hdc shell aa start -a EntryAbility -b com.frank.date 启动应用。")
para("步骤 3：用 hdc shell uitest uiInput 模拟点击、滑动、输入和按键，逐项走查功能，"
     "并用 snapshot_display 截图（见图 1～图 3）。走查结果如下：")
table(["测试项", "操作", "结果"], [
    ["新建倒计时", "输入“期末考试”，日期选 2026-11-22，保存", "列表新增该项，显示还有 30 天，提示“已添加”"],
    ["空名称校验", "名称留空直接保存", "提示“请输入名称”，不保存"],
    ["返回键", "面板打开时按返回键", "面板关闭，应用仍在前台"],
    ["农历日期选择", "点击日期栏", "弹出日期选择器，可切换农历"],
    ["服务卡片刷新", "保存后回到桌面", "卡片由“元旦 70 天”变为“期末考试 30 天”"],
    ["卡片跳转", "点击桌面卡片", "打开日期助手首页"],
    ["左滑删除", "左滑“期末考试”，点删除", "该项消失，顶部最近倒计时变回元旦"],
    ["日期差值", "2026-10-23 → 2027-01-31", "100 天，3 个月 8 天，工作日 71 天"],
    ["日期推算", "2026-10-23 加 365 天", "2027-10-23 星期六，农历丁未年九月廿四"],
    ["工作日计算", "2026-10-23 ~ 2026-12-31", "共 70 天，工作日 50 天，休息日 20 天"],
    ["历史记录", "进行上述计算后打开历史页", "按时间倒序记录各次操作"],
    ["清空历史", "点清空 → 确认", "弹出二次确认，确认后显示空状态"],
], [3.0, 5.6, 6.8], "表2  功能走查结果")
para("工作日计算结果经人工核对：2026-10-23 至 2026-12-31 共 50 个工作日，与应用输出一致。")

heading("七、实验总结与任务拓展", 1)
heading("实验总结", 2)
para("本实验完成了日期助手的全部基础功能，包括日期差值、日期推算、倒计时与纪念日管理、"
     "历史记录、数据持久化和桌面服务卡片，并实现了农历、里程碑、进度环、工作日计算器和时间进度五项特色功能。"
     "开发中体会到：日期计算一定要统一到“自然日”再运算，否则容易出现差一天的错误；"
     "ArkTS 的类型检查比 TypeScript 严格，对象要用类声明，不能使用 any；"
     "服务卡片和应用不在同一个进程，要靠共享存储加主动刷新来同步数据；"
     "界面上用沉浸式窗口、毛玻璃和弹簧动画提升了质感，"
     "走查中还发现并修复了“新建后顶部最近倒计时不刷新”和“滚动内容与状态栏重叠”两个问题，"
     "说明功能写完之后逐项实际操作一遍很有必要。")
heading("任务拓展", 2)
bullet("用 reminderAgentManager 在倒计时到期前一天发系统通知。", "到期提醒：")
bullet("节假日表改为联网获取，覆盖往后各年份，不必写死 2026 年。", "节假日联网更新：")
bullet("纪念日支持按农历每年重复，比如农历生日。", "农历纪念日：")
bullet("用 componentSnapshot 把倒计时生成图片，保存到相册或分享。", "分享海报：")
bullet("增加 4×2 卡片，同时显示多个倒计时，并适配深色模式。", "多尺寸卡片：")

heading("八、知识模块与知识点梳理", 1)
table(["知识模块", "知识点", "在本项目中的应用"], [
    ["ArkTS 语言", "类与接口、强类型、静态方法", "DateUtil、Store、DateEvent 等类"],
    ["ArkTS 语言", "数组高阶函数、正则表达式", "filter、forEach、农历日期转换"],
    ["声明式 UI", "@Entry、@Component、build", "Index 主页面、WidgetCard 卡片页"],
    ["声明式 UI", "@State 状态管理", "events、history、计算结果等状态驱动刷新"],
    ["声明式 UI", "@Builder 自定义构建函数", "EventCard、DateField、Ring 等复用片段"],
    ["UI 组件", "Tabs、List、ListItem、swipeAction", "四页签导航、事件列表、左滑删除"],
    ["UI 组件", "Progress（Ring）、Stack、Scroll", "进度环、弹窗叠加、页面滚动"],
    ["UI 组件", "TextInput、Button、DatePickerDialog", "名称和天数输入，农历日期选择"],
    ["数据管理", "Preferences 首选项", "事件、历史、formId 持久化"],
    ["国际化", "Intl.DateTimeFormat 中国农历", "农历干支年和月日显示"],
    ["服务卡片", "FormExtensionAbility", "onAddForm、onUpdateForm、onRemoveForm"],
    ["服务卡片", "formBindingData、formProvider", "卡片数据绑定与主动刷新"],
    ["服务卡片", "LocalStorageProp、postCardAction", "卡片字段绑定、点击跳转应用"],
    ["工程与调试", "module.json5、form_config.json", "扩展能力注册、卡片配置"],
    ["窗口管理", "setWindowLayoutFullScreen、getWindowAvoidArea", "沉浸式全屏，按避让高度留白"],
    ["窗口管理", "AppStorage、@StorageProp、expandSafeArea", "应用级共享避让高度，背景铺满安全区"],
    ["动画与交互", "animateTo、curves.springMotion、transition", "面板弹簧滑入、导航滑块、进度环增长"],
    ["动画与交互", "clickEffect、promptAction、showAlertDialog", "按压反馈、轻提示、清空二次确认"],
    ["动画与交互", "onBackPress、AttributeModifier", "返回键关闭面板、卡片样式复用"],
    ["工程与调试", "hvigor、hdc、uitest", "命令行构建、安装、启动、截图、模拟操作走查"],
], [3.0, 5.4, 7.0], "表3  知识模块与知识点")
para("本项目用到的鸿蒙特性：")
bullet("ArkTS 声明式 UI 和状态驱动渲染，代码量少，界面与数据自动同步。")
bullet("服务卡片（Form Kit），不打开应用就能在桌面查看信息，体现“服务直达”。")
bullet("Stage 模型：UIAbility 与 ExtensionAbility 分离，卡片扩展独立运行。")
bullet("ArkData 首选项提供轻量级键值存储，可跨 Ability 共享。")
bullet("系统日期选择器内置农历切换，适合中文用户。")
bullet("沉浸式窗口与安全区扩展，配合系统毛玻璃材质和弹簧曲线动画，界面观感与系统一致。")

heading("九、测试题（选择题）", 1)
quiz = [
    ("1. 在 ArkTS 中，修饰后变量变化会触发组件重新渲染的装饰器是（  ）。",
     "A. @Builder　B. @State　C. @Entry　D. @Styles", "B"),
    ("2. 服务卡片的配置信息写在哪个文件中，并在 module.json5 中引用？（  ）",
     "A. form_config.json　B. main_pages.json　C. app.json5　D. build-profile.json5", "A"),
    ("3. 应用主动更新已添加的桌面卡片时，应调用（  ）。",
     "A. router.pushUrl　B. preferences.flush　C. formProvider.updateForm　D. postCardAction", "C"),
    ("4. 计算 2026-03-01 与 2026-03-31 相差的天数，最稳妥的做法是（  ）。",
     "A. 毫秒差 / 86400000 后向下取整　B. 用 Date.UTC 归一到自然日后相减再取整　C. 比较 getDate() 的差　D. 字符串直接相减", "B"),
    ("5. 卡片页面接收 formBindingData 中字段使用的装饰器是（  ）。",
     "A. @Prop　B. @Link　C. @LocalStorageProp　D. @Provide", "C"),
]
for q, opts, ans in quiz:
    para(q, indent=False)
    para(opts, indent=False)
p = para("参考答案：1-B　2-A　3-C　4-B　5-C", indent=False)

heading("十、AI 工具使用说明", 1)
para("本次实验使用的 AI 软件是 Claude（Anthropic，模型为 Claude Opus 5.5），工具形式为 Claude Code 桌面版；"
     "开发工具是 DevEco Studio（HarmonyOS SDK 6.1.1 API 24）、hvigor 命令行构建、hdc 设备调试工具和 DevEco 模拟器（Pura 90 Pro）。交互过程如下：")
bullet("把作业要求截图发给 AI，让它先提出特色功能方案。AI 给出农历、到点提醒、里程碑与进度环、工作日计算器、分享海报、生日档案六个方案。", "第 1 轮：")
bullet("告诉 AI 只有半小时，要求完成基础功能，尽量多加特色功能，并完成文档。AI 选定农历、里程碑、进度环、工作日计算器和时间进度这几项能快速完成的特色功能。", "第 2 轮：")
bullet("AI 读取空白工程的配置，依次编写 DateUtil、Store、Index 页面和服务卡片相关文件。", "编码：")
bullet("AI 用 hvigor 在命令行编译。第一次编译报错：状态变量 tabIndex 与基类属性重名。改名为 curTab 后编译通过。", "构建排错：")
bullet("AI 用 hdc 把应用安装到已启动的模拟器，模拟点击各页面并截图；发现农历显示为“2026丙午年九月14”，改为“丙午年九月十四”后重新截图。", "运行验证：")
bullet("指出 AI 最初预估 3～4 小时明显偏高，要求按实际工作量估时；随后要求扩展安全区、消除颜色不一致，并用 10 分钟美化材质和交互反馈。"
       "AI 改为沉浸式全屏布局，加入毛玻璃悬浮导航栏、渐变按钮、按压缩放、弹簧滑入面板、进度环动画和清空确认框。", "第 3 轮：")
bullet("要求倒计时进度环对齐，并让 AI 自己把功能跑一遍。AI 固定天数列宽度使进度环对齐，"
       "用 uitest 模拟输入、点击、滑动和返回键逐项测试，发现顶部最近倒计时在新建后不刷新、"
       "返回键会直接退出应用、滚动内容与状态栏重叠三个问题，逐一修复后重新验证。", "第 4 轮：")
bullet("AI 用 python-docx 生成本报告，代码部分直接读取工程源文件，保证与提交的源码一致；再用 WPS 导出 PDF 检查字体和排版。", "文档：")
para("体会：AI 能很快搭出完整框架，也能自己跑构建、根据报错修改；"
     "但需求取舍、节假日数据是否准确、界面效果是否满意，仍需要人来判断和核对。")

doc.save(OUT)
print("saved", OUT)
