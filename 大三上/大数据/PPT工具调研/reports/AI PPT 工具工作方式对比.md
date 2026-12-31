# 交 pptx 靠模板，要精修靠现场画

结论先说：只用 WPS、又经常交课堂汇报，**日常主力继续用 gorden-ppt-skill，内容复杂或模板里找不到合适的页时，再换 ppt-master**。这次看了 15 个热门工具，按"怎么生成幻灯片"能分成五类：AI 从零画 HTML/SVG 再转成 pptx、AI 写代码直接生成 pptx、套现成模板只换文字、写 Markdown 再转换、图像模型整页出图。对 WPS 用户来说，比生成方式更要紧的是**输出格式**。2026 年星数最高的一批技能（frontend-slides、guizang、html-ppt）输出的是网页（HTML），WPS 打不开也改不了。整页出图的工具（banana-slides、Paper2Slides）默认输出图片型 pptx，文字改不动。剩下能产出"WPS 里能改的原生 pptx"的工具里，只有 gorden 同时满足三条：中文模板现成、智能图形现成、模板本身多半就是从 WPS 和稻壳儿来的。ppt-master 的优势是能按内容现场设计、能一页页细调，但它没有成品的智能图形库，图示要靠 AI 用基本形状一点点拼，所以你看到的"图形像方框"不是偶然，是这条路线的固有特点。所有工具的官方文档里都没有 WPS 实测记录，交作业前一律要在 WPS 里打开检查一遍。星数和更新日期均为 2026-11-02 查询。

## 15 个工具一表看完：先看输出格式，再看生成方式

几个术语先解释一下。**Skill（技能）**是装进 Claude Code 的一套说明书加脚本，你在对话里说"做个 PPT"，它就按固定流程跑。**MCP**（模型上下文协议）是给 AI 接的"外接工具箱"，AI 通过它调用别的程序或在线服务。**SVG** 是一种用坐标描述形状的矢量图格式；**DrawingML** 是 pptx 文件内部描述形状的格式，转成它，形状在 PowerPoint 或 WPS 里就能直接选中修改。**python-pptx** 和 **PptxGenJS** 是分别用 Python 和 JavaScript 写 pptx 文件的代码库。

| 工具 | 类别 | 生成方式 | 模板与智能图形（数量、是否中文） | 输出格式 | WPS 能否编辑 | 安装与费用/API Key | Star / 最近更新 |
|---|---|---|---|---|---|---|---|
| ppt-master | Skill | 从零画 SVG → pptx | 14 套风格、7 套版式、21 个品牌、2 套成品 deck，带图标库；没有成品智能图形；有中文说明和示例 | 原生 pptx | 能改文字和形状；公式在 WPS 里只显示成普通形状 | Python 3.10+；免费，只付模型费；生图、图库 Key 可选 | 72,264 / 2026-10-30 |
| gorden-ppt-skill | Skill | 套模板换字 | 21 套中文成品模板，每套 16～59 页，含 SWOT、PDCA、鱼骨图、原生图表页 | 原生 pptx | 能，模板多来自 WPS、稻壳儿 | python-pptx；免费，无需 Key；模板禁止商用 | 3,858 / 2026-06-22 |
| Anthropic 官方 pptx 技能 | 官方 Skill | 代码生成（PptxGenJS），或直接改 pptx 内部 XML | 没有模板，只有 10 组配色建议；英文 | 原生 pptx（图标是图片） | 能 | Claude Code 自带 | 186,466（整个 skills 仓库）/ 2026-10-28 |
| dashi-ppt-skill | Skill | 从零画 HTML → pptx | 12 套主题、1020 个版式页面，含 SWOT、波特五力、雷达、桑基、甘特图；中文 | 网页编辑器，可导出 pptx、PDF | 文字能改；转不了的区域是截图 | Node.js 20+，要有 Chrome 或 Edge；免费 | 10,256 / 2026-09-12 |
| huashu-design | Skill | 从零画 HTML → pptx | 综合设计技能，没列模板数；中文 | HTML，可导出带真文本框的 pptx | 文字能改 | 本地运行，不需要 Key | 28,431 / 2026-10-30 |
| guizang-ppt-skill | Skill | 从零画 HTML（网页幻灯片） | 电子杂志风 10 种版式 + 瑞士风 22 种版式；中文 | 单文件 HTML | 不能 | 一行 npx 安装；免费 | 29,108 / 2026-10-30 |
| frontend-slides | 插件 | 从零画 HTML（网页幻灯片） | 12 个风格预设 + 34 套设计系统；英文 | 单文件 HTML，可导 PDF | 不能 | 插件市场安装；免费 | 31,719 / 2026-06-23 |
| Office-PowerPoint-MCP-Server（GongRzhe） | MCP | 代码生成（AI 逐个调用 python-pptx 工具） | 25 种布局、4 套配色，默认英文字体；可套自己的 pptx | 原生 pptx | 能 | uvx 一行；免费，无需 Key；**已停更归档** | 1,861 / 2025-12-31 |
| ppt-mcp（ykuwai） | MCP | 遥控本机 PowerPoint | PowerPoint 自带模板、SmartArt、2500+ 图标 | 原生 pptx | 文件能改，但运行时必须装微软 PowerPoint，WPS 不能代替 | uvx + 正版 PowerPoint | 106 / 2026-10-24 |
| ChatPPT-MCP | MCP（调商业服务） | 云端套模板 | 可换模板、配色、字体，数量没公开；中文 | pptx 下载 + 在线编辑 | 官方称"兼容 Office" | 远程地址 + Key；个人账号限次数 | 151 / 2025-09-15 |
| presenton | 开源应用（带 MCP） | HTML 模板 → pptx | 6 套内置英文模板，可从自己的 pptx 生成模板 | pptx、PDF | 官方称完全可编辑 | Docker 或桌面版；自备大模型 Key | 11,622 / 2026-11-01 |
| PPTAgent / DeepPresenter | 开源 Skill | 从零画 HTML → pptx，再看图复审 | 没给数字 | pptx + HTML 源文件 + 预览图 | 能 | 只支持 Linux、WSL、macOS；要 LibreOffice 和模型 Key | 5,186 / 2026-10-26 |
| LandPPT | 开源应用 | 大纲 → HTML；快速模式填 SVG 模板包 | 通用、旅游、教育等场景模板，可从 pptx 建模板包；中文 | PDF、HTML、pptx 等 | 默认是图片型 pptx；要可编辑得买商业许可 | Docker；AI Key | 3,636 / 2026-11-01 |
| banana-slides | 开源应用 | 整页出图 | 可上传任意模板图片或 PDF；中文 | PDF、图片型 pptx、可编辑 pptx（测试版） | 默认只能换图 | Docker 或桌面版；生图费用高 | 15,931 / 2026-11-01 |
| Slidev / Marp | 开源框架（有官方 Skill、社区 MCP） | Markdown 转换 | 社区主题；英文为主 | HTML、PDF、pptx（默认每页是一张图） | 默认不能；可编辑导出是实验功能 | npm 安装；免费 | Slidev 49,323 / 2026-10-23；Marp 12,709 / 2026-07-29 |

表里的星数和推送时间来自各仓库的 GitHub API，查询日期 2026-11-02（例如 [ppt-master](https://api.github.com/repos/hugohe3/ppt-master)、[GordenPPTSkill](https://api.github.com/repos/GordenSun/GordenPPTSkill)、[presenton](https://github.com/presenton/presenton)）。从这张表能看出 2026 年的走向：**高星项目正从"自带后端的网页应用"转向"给 Claude Code、Codex 用的技能"**，星数前列一半以上是技能。但技能星数高不等于适合你，因为其中大半输出的是网页。

## 两个基准：ppt-master 靠画，gorden 靠套

### ppt-master：AI 先画设计稿，脚本再翻译成 PowerPoint 形状

**工作方式。** 你给它一份资料，比如一个 PDF，它分三步走。第一步，"策划"角色读懂内容，写出一份设计规范 design_spec，定下配色、字体、每页放什么。第二步，"执行"角色逐页画出 SVG 设计稿。第三步，后处理脚本把 SVG 里的文字和矢量形状逐个翻译成 DrawingML，图片作为图片素材塞进去，"而不是把整页压平成一张图片"（[technical-design.md](https://github.com/hugohe3/ppt-master/blob/main/docs/zh/technical-design.md)）。它并不接受任意 SVG，只认项目自己规定的一套"规范化 SVG"，转换时按对照表一一映射。之所以选 SVG 当中间格式，是因为 SVG 和 DrawingML 都是用绝对坐标描述二维形状的格式，翻译起来几乎是一对一（同上）。除了普通生成，它还有图片转 pptx、美化已有 pptx、创建模板、只改已有 pptx 中选中的页等几条路线（本机 `C:\Users\16228\.claude\skills\ppt-master\SKILL.md`，版本 6.8.0）。

**模板。** 本机 `templates/` 下有 14 套风格（如 academic-research、workshop-teaching）、7 套版式、21 个品牌配色（麦肯锡、华为、腾讯等）、2 套成品 deck，外加图表、图标、表格素材。注意这些主要是"风格和版式规则"，不是能直接用的成品智能图形。

**输出与 WPS。** 输出 `exports/<名字>_<时间>.pptx`，文字和形状都是原生对象。图表和表格默认导出成一个个可编辑的形状；加 `--native-charts-and-tables` 参数会另存一份带数据源、能"编辑数据"的原生图表版本；公式转成 Office 公式格式（[README_CN](https://github.com/hugohe3/ppt-master/blob/main/README_CN.md)）。官方 FAQ 自己写明，原生图表和表格在 PowerPoint、WPS 等软件之间"可能略有差异"，所以默认走形状路线求稳；公式在 WPS 里只显示成普通形状，不能当公式改（[faq.md](https://github.com/hugohe3/ppt-master/blob/main/docs/zh/faq.md)、[powerpoint-svg-mapping.md](https://github.com/hugohe3/ppt-master/blob/main/docs/zh/powerpoint-svg-mapping.md)）。

**安装与费用。** 只要 Python 3.10 以上和 `pip install -r requirements.txt`，工具免费开源，成本只有模型用量。作者推荐上下文约 100 万 token 的大模型，再配 AI 生图；Pexels、Pixabay 图库 Key 可选（[README_CN](https://github.com/hugohe3/ppt-master/blob/main/README_CN.md)）。

**和你的体验对上。** 你觉得"能细调，但图形像方框"，原因就在工作方式里：每张图示都是 AI 当场用矩形、圆、线、文字拼出来的，没有一个现成的、设计师打磨过的智能图形库可以调用，所以默认画出来的流程图、对比图多半是"方框加文字"。作者也明说一次生成拿不到完美成品，"模型越便宜，要补的人工就越多"（[README_CN](https://github.com/hugohe3/ppt-master/blob/main/README_CN.md)）。反过来，正因为每个形状都是原生对象，你才能在 WPS 里逐个改，这就是"能细调"的来源。它的流程长、角色多，比较费 token；课堂汇报用 Quick 模式就够了。

**适合与短板。** 适合内容复杂、需要按内容定制图示、或者要往学校固定模板里填内容的场合。短板是图示观感取决于模型，想要"设计感"得自己多轮修改。

### gorden-ppt-skill：从 21 套中文成品里挑页，只换文字

**工作方式。** 它不画图。第一步，AI 读每套模板的 `detail.json`，这个文件记录了每个文本框的位置编号和能装多少字。第二步，AI 挑出要用的页，写一份 `edits.json`，说明保留哪几页、每个文本框换成什么字。第三步，`build_pptx.py` 只做两件事：按顺序保留并重排选中的页；按"形状编号、段落、文字段"定位，只替换文字内容，沿用原来的格式，位置、字体、颜色、动画一概不动（本机 `scripts/build_pptx.py`）。另外还有两种模式：用你自带的 .pptx 当模板，或者用 python-pptx 原创极简版式。

**出框检测。** `compute_capacity.py` 先按文本框宽高减去边距、除以字号，算出每行能放几个字、能放几行，再乘 1.2 的宽限；生成时按"视觉宽度"计数（中文算 1、英文字母算 0.5、空格算 0.35），超出容量只给提示，不阻止保存，加 `--strict` 参数才会拒绝保存（本机 `scripts/compute_capacity.py`）。

**模板。** 本机核实是 21 套，每套 16 到 59 页，覆盖商务总结、党政红色、教学课件、开题答辩（thesis-novice、thesis-formula、top-thesis）、咨询、架构图、数据可视化（data-viz-deck 有 20 多页原生图表）、竞聘述职、思维模型（SWOT、PDCA、鱼骨图）等场景（本机 `templates/INDEX.md`）。GitHub 仓库简介还写着 17 套，那是旧说法，v1.0.2 把一套 118 页的合辑拆成了 3 套。模板来自稻壳儿、WPS 在线模板等公开渠道，版权归原设计者，只能个人学习研究，禁止商用；脚本是 MIT 许可（本机 `NOTICE.md`）。

**输出与 WPS。** 输出就是原模板本身换了字，原模板大多本来就是在 WPS 生态里做的，所以在 WPS 里打开、修改的风险是这 15 个工具里最低的。

**安装与费用。** 依赖 python-pptx 1.0 以上，免费，不需要任何 Key；启用时会先跑 `apply_update.py` 自动更新（本机 SKILL.md，版本 1.0.20）。

**和你的体验对上。** "只换文字、有现成智能图形"正是它的设计原则。代价也写在它自己的规则里：装饰性的进度条、圆环"不会随数字变化"，你写"完成率 30%"，圆环还是原来画的样子；只有原生图表能用 `--chart-data` 同步数据；同级标题字号必须一致，不许用省略号截断（本机 SKILL.md）。所以内容和模板页对不上的时候，只能硬套或者换页。

**适合与短板。** 适合"下周要交、要在 WPS 里改"的常规汇报、开题、述职。短板是只有 21 套风格可选，图形不会随内容变；仓库最后推送是 2026-06-22，更新比 ppt-master 慢。

## 另外五个技能：只有一个不需要转格式

**Anthropic 官方 pptx 技能**分两条路走。新建 deck 时，AI 写一段 PptxGenJS 脚本，运行后直接生成原生 pptx；基于模板或修改已有文件时，把 pptx 解压（pptx 本质是一个压缩包），直接改里面每页的 `slideN.xml`，再打包回去（[SKILL.md](https://github.com/anthropics/skills/blob/main/skills/pptx/SKILL.md)）。配套脚本能生成带编号的缩略图方便挑版式，能检查文件结构，还能调 LibreOffice 转图片做视觉检查。图表用 `addChart()` 保持原生可编辑，但不支持渐变填充；图标先渲染成 SVG 再转 PNG 插入，所以**图标是图片**。设计方面只给 10 组配色、几种版式建议和安全字体清单，没有任何模板（同上）。`skills/pptx` 最近一次提交在 2026-07-17，旧的 html2pptx 依赖已在 2026-02 删除（[commits](https://github.com/anthropics/skills/commits/main/skills/pptx)）。它在本机以 `anthropic-skills:pptx` 提供，不用另装。对你来说，它适合"手上已有一份 WPS 模板，让 AI 往里填"，中文字体要自己指定。

**dashi-ppt-skill** 是中文技能里设计储备最多的：12 套主题、1020 个版式页面、20 种页面角色，有雷达、瀑布、桑基、甘特等图表，以及 SWOT、波特五力、PEST 等分析模型版式；产物是一个网页版 PPT 编辑器，可以点字修改、换图、拖滑杆调版式（[README](https://github.com/chuspeeism/dashi-ppt-skill)）。导出 pptx 时，它用 Playwright（一个自动操作浏览器的工具）打开渲染好的页面，把每个网页元素映射成 pptx 对象；映射不了的区域截成图片，同时从网页里把文字重新抽出来，保证文字仍能编辑；作者自测的"可编辑保真度"是 0.851（[html-deck-to-pptx README](https://github.com/chuspeeism/dashi-ppt-skill/blob/main/skills/dashi-ppt/project/packages/html-deck-to-pptx/README.md)）。安装用 `npx dashi-ppt-skill@latest`，需要 Node.js 20 以上和本机的 Chrome 或 Edge（[README](https://github.com/chuspeeism/dashi-ppt-skill)）。

**huashu-design** 是一个综合设计技能，幻灯片先做成 HTML，再由 `html2pptx.js` 读取每个网页元素最终显示出来的样式，翻译成 PowerPoint 对象，导出的是"真文本框"，全程本地运行、不需要 Key；作者自己承认导出的 pptx 不是图层级可编辑（[README](https://github.com/alchaincyf/huashu-design)）。

**guizang-ppt-skill**（作者歸藏）先问你 7 个问题，再复制一份 `template.html`，从版式骨架里挑页、改文案，最后用脚本检查有没有溢出；有电子杂志风（10 种版式、5 套主题色）和瑞士国际主义风（22 种锁定版式、4 套主色）两套视觉系统，自带演讲者模式（[README](https://github.com/op7418/guizang-ppt-skill)）。它的 README 里搜不到导出 pptx 的说明，作者自己列的不合适场景包括培训课件和需要多人协作编辑的场合（同上）。

**frontend-slides** 先生成 3 张风格预览让你挑，再生成整份单文件 HTML；能把已有 .pptx 转成网页，也能用 Playwright 按 1920×1080 逐页截图合成 PDF；内置 12 个风格预设和 34 套设计系统（[README](https://github.com/zarazhangrui/frontend-slides)）。

这五个里，**只有官方 pptx 技能直接产出原生 pptx**；dashi 和 huashu 要经过"网页转 pptx"这一步，复杂背景和渐变会变成截图，在 WPS 里改版式不方便；guizang 和 frontend-slides 只能在浏览器里放映或导出 PDF，适合自己上台讲，不适合要交 pptx 的作业。

## 三个 MCP：逐个拼、遥控软件、交给云端

**Office-PowerPoint-MCP-Server（GongRzhe）**让 AI 一步步调用 python-pptx 工具拼页面，v2.0 有 32～34 个工具，比如新建演示、加页、填占位符、加项目符号、管图片、加图表和连接线（[README](https://github.com/GongRzhe/Office-PowerPoint-MCP-Server)）。它内置 25 种布局和 4 套配色，默认字体是 Segoe UI，在中文系统上会被替换；README 自己写着加了新布局后"不再那么丑"，说明早期默认观感较差。安装用 `uvx --from office-powerpoint-mcp-server ppt_mcp_server`，免费、不需要 Key，但**仓库已经归档**，以后不会再修问题（同上）。排版好坏全看调用它的模型，调用次数多、费 token。

**ppt-mcp（ykuwai）**走另一条路：通过 Windows 的 COM 接口（一种让程序遥控另一个程序的机制）直接操作正在运行的微软 PowerPoint，156 个工具覆盖形状、表格、图表、动画、SmartArt，改动实时显示在屏幕上（[README](https://github.com/ykuwai/ppt-mcp)）。它要求必须装 Microsoft PowerPoint，WPS 不能当宿主，所以对你来说**直接不可用**。同类的 sbroenne/mcp-server-powerpoint、Ayushmaniar/powerpoint-mcp 也一样。

**ChatPPT-MCP** 本身只是一层转接：每个工具都向 ChatPPT 的云端接口发请求，有按主题生成、按文件生成、论文答辩、查进度、下载、换模板、改配色字体、生成演讲稿等 17 个工具（[ppt.py](https://github.com/YOOTeam/ChatPPT-MCP/blob/main/python/src/ppt.py)）。配置一个带 Key 的远程地址就能用，本地不用装环境；但个人账号仅供测试、请求次数受限，价格没公开，仓库 2025-09 之后没更新（[streamable-http 说明](https://github.com/YOOTeam/ChatPPT-MCP/blob/main/streamable-http/README.md)、[服务指南](https://wiki.yoo-ai.com/mcp/McpServe/serve1.3.html)）。它是开源 MCP 里少有的中文模板来源。

## 开源应用：一键成稿，但部署重或默认出图

**presenton** 是自托管的 AI 演示生成器，有两种模式：Standard 用预定义的固定版式，先让你审大纲再生成；Smart 让版式跟着内容自适应，直接生成到编辑器里（[generation modes](https://github.com/presenton/presenton/blob/main/docs/presentation-generation-modes.md)）。模板用 HTML 和 Tailwind CSS 写，也能用 AI 从你的 pptx 生成模板；内置 MCP，AI 调用后拿到一个任务编号，再反复查询进度直到完成（[README](https://github.com/presenton/presenton)）。它宣称"Fully editable PPTX export"，但 README 没说 HTML 是怎么转成 pptx 的。部署要 Docker 或桌面版，再配一个大模型 Key（同上）。

**PPTAgent / DeepPresenter** 来自中科院团队，有 EMNLP 2025 和 ACL 2026 两篇论文支撑（[arXiv 2501.03936](https://arxiv.org/abs/2501.03936)、[arXiv 2602.22839](https://arxiv.org/abs/2602.22839)）。现在的主分支是给 Claude Code、Codex 用的技能：AI 写出 HTML 源文件，导出 `answer.pptx`，再让一个能看图的模型对渲染出的页面做视觉复审（[README](https://github.com/icip-cas/PPTAgent)）。这个"看图复审"恰好是 ppt-master 和 gorden 都缺的一步。但它不支持原生 Windows，要 Linux、WSL 或 macOS，还依赖 LibreOffice（同上）。

**LandPPT** 的流程是"主题或文档 → 大纲 → HTML PPT → 讲稿、配音、导出"；快速模式下，AI 生成内容后自动匹配模板包里的版式，填进 SVG 组件，也能从参考 pptx 抽取版式建模板包（[README](https://github.com/sligter/LandPPT)）。关键限制是：**标准可编辑 pptx 需要商业的 Apryse 许可**，不配就是图片型 pptx，页内元素通常改不了（同上）。

**banana-slides** 用图像模型（nano banana pro 或 gpt-image）直接把每一页生成成一张高清图，还能框选区域口头要求重画（[README](https://github.com/Anionex/banana-slides)）。好看、风格统一，但每页本质是图片；"可编辑 pptx"要靠识别文字和抠图反向拆层，仍是测试版，精确分层还"进行中"；作者自己提醒 nano banana pro 接口费用较高（同上）。同类的 Paper2Slides 最终输出 `slides.pdf`，2026-05 后没再更新（[README](https://github.com/HKUDS/Paper2Slides)）。

**Slidev 和 Marp** 是"写 Markdown，转成幻灯片"的框架，AI 只负责写 Markdown。Slidev 有官方技能（`npx skills add slidevjs/slidev`）和内置 MCP（[work-with-ai.md](https://github.com/slidevjs/slidev/blob/main/docs/guide/work-with-ai.md)），但导出 pptx 时"所有页面都导出成图片，文字不能选中"，`--format pptx-editable` 能重建形状，图表、公式等仍是图片（[Slidev Exporting](https://sli.dev/guide/exporting)）。Marp CLI 默认 pptx 也由背景图组成，可编辑导出是实验功能，要额外装 LibreOffice，复杂主题可能出错（[marp-cli README](https://github.com/marp-team/marp-cli)）。它们适合技术分享，不适合交作业。

## 商业产品对照：零门槛，但受会员和额度限制

**AiPPT.cn** 有专业、极速、创意、自由四种模式，宣称 20 万+ 签约设计师模板，可一键换模板；免费版每天 2 次 AI 生成，标准版、专业版价格官网没直接显示；官网没写明导出的 pptx 是否完全可编辑（[aippt.cn](https://www.aippt.cn/)）。**Kimi PPT** 有两种模式："智能版式"由 AI 设计版式（约 5～10 分钟），"经典模板"是模板库加 AI 填内容（约 3～5 分钟），能上传自己的 pptx 模板（[Kimi 帮助](https://www.kimi.com/en/help/ppt/ppt-creation-mode)）。**WPS 灵犀**直接在 WPS 里对话生成，媒体报道称 2026-07 推出的个人专业版"深度调用 WPS 原生 API"，产出原生可编辑 PPT（[爱范儿](https://www.ifanr.com/1672252)），从原理上讲它在 WPS 里的兼容性最好；但 AI 生成 PPT 已从超级会员调整到大会员权益，用户有不满（[36氪](https://www.36kr.com/p/3905208092476551)）。**Gamma** 是卡片式在线文档，有官方 MCP（`https://mcp.gamma.app/mcp`，OAuth 登录，生成消耗积分）（[Gamma 开发者文档](https://developers.gamma.app/docs/gamma-mcp-server)）；导出 pptx 时渐变标题可能变单色、母版在 PowerPoint 里显示为空白、来自 Google Sheets 的图表变成静态图片，免费版导出带"Made by Gamma"标识（[Gamma 帮助中心](https://help.gamma.app/en/articles/8022861-how-do-i-export-my-gamma)）。

## WPS 兼容性提醒

**这 15 个工具和 4 个商业产品，官方文档里没有一个给出 WPS 实测结果**，README 里提到的都是 PowerPoint，ppt-master 是唯一在 FAQ 里专门写了 WPS 差异的。据此有四条实用提醒。第一，HTML 类输出（guizang、frontend-slides、html-ppt、Slidev 和 Marp 的默认网页）在 WPS 里根本不能编辑，只能用浏览器放映或导出 PDF。第二，"图片型 pptx"（banana-slides、LandPPT 未配许可时、Slidev 和 Marp 的默认 pptx）在 WPS 里能打开，但每页是一张图，改字只能整张换图。第三，网页转 pptx 的工具（dashi、huashu）文字能改，复杂背景、渐变通常是截图，挪版式不方便。第四，即使是原生 pptx（ppt-master、gorden、官方 pptx 技能、GongRzhe、presenton），原生图表、公式、动画、渐变阴影和非系统字体在 WPS 里也可能和 PowerPoint 显示不同，英文默认字体（如 Segoe UI）在中文系统上会被替换。所以无论用哪个，**交作业前都要在 WPS 里打开逐页翻一遍**，重点看字体、图表和有没有文字溢出文本框。

## 三种需求怎么选

| 需求 | 首选 | 备选 | 一句理由 |
|---|---|---|---|
| 做课堂汇报（要交 pptx、在 WPS 里改） | gorden-ppt-skill | ppt-master（Quick 模式） | gorden 输出的就是 WPS、稻壳儿来源的原模板换了字，中文排版和智能图形现成、WPS 风险最低；模板里找不到合适的页、或者内容需要专门设计图示时，再换 ppt-master。 |
| 要好看的设计感模板 | dashi-ppt-skill | guizang-ppt-skill | dashi 有 12 套主题、1020 个中文版式，还能导出文字可编辑的 pptx；如果只是自己上台放映、不用交 pptx，guizang 的网页幻灯片观感更强。 |
| 要精细可控 | ppt-master | Anthropic 官方 pptx 技能 | ppt-master 每个形状都是原生对象，还能只改已有 pptx 里选中的页；官方技能适合往一份现成 WPS 模板里精确填内容，图表保持原生。 |

## 结论

这次调研最重要的发现是：**"能不能在 WPS 里改"由输出格式决定，和工具火不火无关**。2026 年涨星最快的几个技能都押注网页幻灯片，理由是网页对 AI 来说好写、好检查，但这恰好和"交 pptx、在 WPS 里改"的课堂需求相反。你手上的两个工具正好代表了能在 WPS 里改的两个极端：gorden 是"设计师已经画好，AI 只填字"，ppt-master 是"AI 自己当设计师"。前者的上限是模板库，后者的上限是模型能力，所以 ppt-master 图形像方框，不是用法错了，而是因为没有设计师打磨过的图形可以调用。

一个值得试的组合是把两者接起来：ppt-master 有"编辑原生 pptx、保留原设计、只改选中页"的路线，理论上可以拿 gorden 挑好的模板页当底，让 ppt-master 只重画那一两页需要定制的图示。这个组合这次没有实际运行过，效果要你自己试一次才知道。PPTAgent 的"生成后让视觉模型看图复审"也值得借鉴，不管用哪个工具，生成后让 AI 看一遍渲染图找溢出和错位，都比直接交更稳。

## 未核实

Ploxs Presentations（Google Slides + MCP）和 SuperCool Sites & Decks（远程 MCP）两次搜索都没找到一手来源，生成方式、价格和仓库都没法确认；插件目录里 pptx-deck-plugin 的描述（"7 种幻灯片模式、.potx 配色检测"）和 seulee26 仓库 README 对不上，可能是同名的另一个插件；dashi、huashu、presenton 导出的 pptx 在 WPS 里的实际效果、以及 ppt-master 和 gorden 成品的 WPS 实测，这次都没有运行验证。
