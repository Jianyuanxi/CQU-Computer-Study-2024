# Claude Code 做 PPT 的技能与插件：工作方式对比（截至 2026-11-02）

> 数据核对时间：2026-11-02，星数和最后推送时间（pushed_at）都由 `gh api repos/OWNER/REPO` 实时查得。本地两个技能只读了 SKILL.md、README、脚本源码和目录结构，没有运行也没有修改。
> 用户背景：中国大学生，只用 WPS，做课堂汇报 PPT。

## 问题 1：本地已装的两个基线技能是怎么工作的

### Takeaway
ppt-master 先让 AI 逐页画出 SVG 设计稿，再由脚本把 SVG 编译成 PowerPoint 原生 DrawingML 形状，所以文字和形状都能编辑。gorden-ppt-skill 不画图：从 21 套中文成品模板里挑页，用 python-pptx 按 run 替换文字，版式、配色、智能图形保持原样。

### Cited Findings

**ppt-master（hugohe3/ppt-master）**
- 本地是指向 `D:\16228\desktop\大赛资源\ICT创新赛2026\ppt仓库\ppt-master\skills\ppt-master` 的软链接；SKILL.md 写的是版本 6.8.0、MIT 许可，官方仓库 https://github.com/hugohe3/ppt-master — 本地 `C:\Users\16228\.claude\skills\ppt-master\SKILL.md`
- GitHub：72,264 星，5,663 fork，最后推送 2026-10-30 — [GitHub API](https://api.github.com/repos/hugohe3/ppt-master)
- 核心流程是"AI 生成 SVG → 后处理转换为 DrawingML（PPTX）"，分三个阶段：①内容理解与设计规划（Strategist 角色输出 design_spec）；②Executor 角色逐页生成 SVG 设计稿；③后处理脚本把受支持的 SVG 向量元素转成 DrawingML，文本和向量形状保持为原生对象，位图作为 picture media 复制进去，"而不是把整页压平成一张图片" — [technical-design.md](https://github.com/hugohe3/ppt-master/blob/main/docs/zh/technical-design.md)
- 不支持任意 SVG，只支持"项目规范化 SVG 中间语言"，转换时查注册表映射；选 SVG 当中间格式，是因为它和 DrawingML 都是绝对坐标的二维矢量格式 — 同上
- 输出 `exports/<name>_<timestamp>.pptx`，是"可直接编辑的原生 DrawingML"。图表和表格默认导出为可逐个形状编辑的对象；加 `--native-charts-and-tables` 参数会另存一份带数据源、能"编辑数据"的原生 Chart/Table 版本；公式编译为 OMML — [README_CN](https://github.com/hugohe3/ppt-master/blob/main/README_CN.md)
- 关于 WPS：FAQ 说原生 Chart/Table 在 PowerPoint、Keynote、LibreOffice、WPS 之间"可能略有差异"，所以视觉稳定性默认走形状路线；公式在 WPS 等非 PowerPoint 客户端里只显示兜底形状，不能当公式编辑 — [faq.md](https://github.com/hugohe3/ppt-master/blob/main/docs/zh/faq.md)、[powerpoint-svg-mapping.md](https://github.com/hugohe3/ppt-master/blob/main/docs/zh/powerpoint-svg-mapping.md)
- 模板分层（按本地目录数）：`templates/styles` 14 套风格（academic-research、workshop-teaching、science-explainer、technical-deepdive 等）；`templates/layouts` 7 套版式（presentation_core 16:9、presentation_core_43、report_core、xiaohongshu_post 等）；`templates/brands` 21 个品牌（麦肯锡、BCG、华为、腾讯、中国电信等）；`templates/decks` 2 套成品 deck（中国电信、中汽研）；另有 `charts`、`icons`（tabler、phosphor、simple-icons 等图标库）、`tables` — 本地 `templates/` 目录
- 路由有 6 条：普通生成（Default / Quick）、图片转 PPTX、美化已有 PPTX、创建模板、编辑原生 PPTX（保留原设计，只改选中页）— 本地 SKILL.md
- 成本与密钥：工具免费开源，成本只有模型用量；作者推荐大上下文模型（约 100 万 token）加 AI 生图。生图走宿主自带工具，或者配 `IMAGE_BACKEND` 和供应商 API Key；网络图片搜索不配也能用，配了 `PEXELS_API_KEY` / `PIXABAY_API_KEY` 效果更好 — [README_CN](https://github.com/hugohe3/ppt-master/blob/main/README_CN.md)
- 作者提醒：一次生成拿不到完美成品，"模型越便宜，要补的人工就越多" — 同上

**gorden-ppt-skill（GordenSun/GordenPPTSkill）**
- 本地 VERSION 是 1.0.20；SKILL.md 写的更新源是 `git+https://github.com/GordenSun/GordenPPTSkill.git#main`，启用时第一步要跑 `apply_update.py` 自动增量更新 — 本地 SKILL.md
- GitHub：3,858 星，373 fork，最后推送 2026-06-22。仓库描述还写着"17 hand-polished Chinese PPTX templates"，本地 INDEX.md 是 21 套（v1.0.2 把一套 118 页合辑拆成了 3 套）— [GitHub API](https://api.github.com/repos/GordenSun/GordenPPTSkill)；本地 `templates/INDEX.md`
- 已核实模板数是 21 套（`templates/` 下 21 个目录），每套 16 到 59 页不等。场景分类有：商务总结、党政红色、教学（含 cute-orange-class 卡通课件）、开题答辩（thesis-novice、thesis-formula、top-thesis）、咨询（mckinsey-style）、架构图、数据可视化（data-viz-deck 有 20 多页原生 chart）、运营、竞聘述职、思维模型（SWOT/PDCA/鱼骨图）。每套模板固定 4 个文件：template.pptx、intro.md、detail.json（每个文本槽位的寻址和容量）、preview.png — 本地 `templates/INDEX.md`
- 模板来源：稻壳儿、WPS 在线模板、党政机关公开模板等公开渠道，版权归原设计者，"仅供个人学习和研究，严禁商业用途"；脚本和元数据用 MIT 许可 — 本地 NOTICE.md
- 生成方式（模式 A）：AI 读 detail.json，选页后写 edits.json（`selected_slides` 加 `edits`），`build_pptx.py` 只做两件事：按 `<p:sldIdLst>` 保留并重排选中的页（`prune_slides`）；按 `{shape_id, paragraph, run}` 定位到 run，只改 `run.text`，保留 run 0 的格式。位置、字体、颜色、动画都不动 — 本地 `scripts/build_pptx.py`
- 出框检测：`compute_capacity.py` 按文本框宽高减去内边距，再除以字号，算出每行字数和行数，乘 1.2 容差，写进 detail.json 的 `max_chars`、`chars_per_line`、`max_lines`。`build_pptx.py` 按"视觉宽度"计算（中文 1、ASCII 0.5、空格 0.35），超过容量时给提示，不阻断保存；设了 autofit 的文本框视为能容下；只有加 `--strict` 才会拒绝保存 — 本地 `scripts/compute_capacity.py`、`scripts/build_pptx.py`
- 编辑铁律：同一级标题字号必须一致（detail.json 有 `type_scale`），禁止用省略号截断；装饰性进度条、圆环这类"图形不会随数字变化"；只有原生 chart 能用 `--chart-data` 同步数据 — 本地 SKILL.md
- 另外两种模式：B 用用户自带的 .pptx（先渲染 PNG，再探查 shape 结构）；C 用 python-pptx 原创极简版式 — 本地 SKILL.md
- 依赖：python-pptx 1.0 以上；渲染预览需要 LibreOffice 和 poppler；模板大量使用微软雅黑 — 本地 README.md

### Inferences
- 对只用 WPS 的用户，gorden 风险最低：输出就是原模板（大多本来就来自 WPS 和稻壳儿），只换文字，WPS 兼容性好，智能图形页保持原样。代价是图形不会随内容变化，选不到合适的页就只能硬套。
- ppt-master 的输出也是原生形状，能在 WPS 里编辑，但它是按 PowerPoint 对齐开发的。原生图表、公式、动画在 WPS 里可能有差异，交付前要用 WPS 打开检查一遍。它的流程长、角色多，对模型和 token 的要求高，课堂汇报用 Quick 模式更合适。

### Gaps
- 没有在 WPS 里实测两个技能的成品（按要求没有运行）。
- ppt-master 的 charts 目录有 36 个条目（含索引文件），没有逐个核对实际可用的图表模板数。

## 问题 2：Anthropic 官方 pptx 技能怎么生成

### Takeaway
官方 `skills/pptx` 现在分两条路：新建 deck 时由 AI 写 PptxGenJS（Node.js）脚本直接生成原生 pptx；套模板或改已有 deck 时解压 OOXML，直接改 `slideN.xml` 再打包。不带任何模板库，只给配色表和设计建议。旧版的 html2pptx 依赖已在 2026-02 删除。

### Cited Findings
- 仓库 anthropics/skills：186,466 星，最后推送 2026-10-28；`skills/pptx` 最近一次提交在 2026-07-17（"Update docx, pptx, and xlsx skills"，新增 .potx 等模板格式支持）；2026-02-04 的提交"Delete legacy html2pptx.tgz dependency" — [GitHub API](https://api.github.com/repos/anthropics/skills)、[commits](https://github.com/anthropics/skills/commits/main/skills/pptx)
- 任务分流：新建 deck 写 `pptxgenjs` 脚本；编辑已有 deck 或基于模板时"unzip → edit `ppt/slides/slideN.xml` → zip"；读取用 `markitdown` — [SKILL.md](https://github.com/anthropics/skills/blob/main/skills/pptx/SKILL.md)
- 配套脚本：`thumbnail.py`（生成带标号的缩略图网格，方便挑模板版式）、`add_slide.py`（复制幻灯片并补齐包内登记）、`clean.py`（清掉孤立的页和媒体）、`office/validate.py`（做 schema、关系和图表检查）、`office/soffice.py`（调 LibreOffice 转 PDF 或图片做视觉 QA）— 同上
- 要点：图表用 `addChart()` 保持原生、可编辑；不支持渐变填充；图标用 react-icons 渲染成 SVG，再用 sharp 转成 PNG 插入（所以图标是图片）；用 python-pptx 时要改 `run.text`，不能改 `text_frame.text`，否则格式会丢 — 同上
- 设计部分只有 10 组配色表、版式建议（双栏、图标行、2x2 网格、大数字）和字体安全清单（Arial、Calibri 等），并特别提醒"Never default to Aptos" — 同上
- 许可：Proprietary（见 LICENSE.txt）；在 Claude Code 里以 `anthropic-skills:pptx` 提供，不用另装 — 同上；本机技能列表

### Inferences
- 官方技能是"代码直出原生对象"，输出在 WPS 里能编辑，但没有中文模板，也没有智能图形库，效果全看模型临场设计，中文字体也得自己指定。适合"已有一份 WPS 模板，让 AI 往里填"，或者做格式简单的 deck。

### Gaps
- 本机装的 `anthropic-skills:pptx` 是否和 GitHub 上的最新版逐字一致，没有比对。

## 问题 3：GitHub 和插件市场上的其他 PPT 技能及插件（按星数排）

### Takeaway
最受欢迎的第三方方案大多不直接出 pptx：frontend-slides、guizang、html-ppt 输出单文件 HTML 网页幻灯片。少数能转成可编辑 pptx：dashi（DOM 逐节点转换）和 huashu-design（html2pptx.js 读 computedStyle）。学术类的 ArcDeck 用 PptxGenJS。插件目录里的几个小插件星数都在两位数以内。

### Cited Findings

**星数排名（2026-11-02 实查）**

| 仓库 | 星数 | 最后推送 | 输出 | 许可 |
|---|---|---|---|---|
| anthropics/skills（pptx） | 186,466 | 2026-10-28 | 原生 pptx | Proprietary |
| hugohe3/ppt-master | 72,264 | 2026-10-30 | 原生 pptx（SVG→DrawingML） | MIT |
| zarazhangrui/frontend-slides | 31,719 | 2026-06-23 | 单文件 HTML（可导 PDF） | — |
| op7418/guizang-ppt-skill | 29,108 | 2026-10-30 | 单文件 HTML | AGPL-3.0 |
| alchaincyf/huashu-design | 28,431 | 2026-10-30 | HTML，可导出可编辑 pptx | MIT |
| chuspeeism/dashi-ppt-skill | 10,256 | 2026-09-12 | HTML 编辑器，导出可编辑 pptx/PDF | AGPL-3.0 |
| lewislulu/html-ppt-skill | 8,941 | 2026-09-14 | HTML | MIT |
| GordenSun/GordenPPTSkill | 3,858 | 2026-06-22 | 原生 pptx（模板换字） | MIT（脚本）/模板禁商用 |
| Gabberflast/academic-pptx-skill | 1,428 | 2026-07-14 | pptx（学术） | MIT |
| RehgLab/ArcDeck | 54 | 2026-08-28 | pptx（PptxGenJS） | MIT |
| FluidForm-ai/fluiddocs-deck-builder | 33 | 2026-06-10 | 单文件 HTML | MIT |
| seulee26/pptx-deck-plugin | 5 | 2026-04-24 | 原生 pptx（模板复制换字） | 未声明 |
| uchimata2/htmldeck | 2 | 2026-09-15 | 单文件 HTML | MIT |

来源：各仓库的 GitHub API，例如 [frontend-slides](https://api.github.com/repos/zarazhangrui/frontend-slides)、[guizang](https://api.github.com/repos/op7418/guizang-ppt-skill)、[dashi](https://api.github.com/repos/chuspeeism/dashi-ppt-skill)；搜索命令 `gh api search/repositories?q=ppt+skill`。

**frontend-slides**
- 输出零依赖的单文件 HTML（CSS 和 JS 内联）。先生成 3 张风格预览让用户挑（"show, don't tell"），再生成整份；可以把 .pptx 转成网页（`extract-pptx.py`，依赖 python-pptx）；用 Playwright 按 1920×1080 逐页截图合成 PDF。内置 12 个风格预设，外加 34 套"bold template"设计系统 — [README](https://github.com/zarazhangrui/frontend-slides)
- 安装：`/plugin marketplace add https://github.com/zarazhangrui/frontend-slides`，再 `/plugin install frontend-slides@frontend-slides` — 同上

**guizang-ppt-skill（歸藏，中文）**
- 输出单文件 HTML 横向翻页 PPT，自带演讲者模式。两套视觉系统：Style A 电子杂志风（10 种版式骨架、5 套主题色）和 Style B 瑞士国际主义（22 种锁定版式 S01–S22、4 套锚点色）。流程是先问 7 个澄清问题，再拷贝 `template.html`，从版式骨架里挑页、改文案；Codex 下可以接 GPT-Image 配图；用 `validate-swiss-deck.mjs` 和 Playwright 校验溢出 — [README](https://github.com/op7418/guizang-ppt-skill)
- 安装：`npx skills add https://github.com/op7418/guizang-ppt-skill --skill guizang-ppt-skill` — 同上
- README 里没有导出 pptx 的说明（全文搜 pptx 无结果）— 同上

**dashi-ppt-skill（中文）**
- 12 套主题、1020 个版式页面、20 种页面角色。有雷达、瀑布、桑基、甘特等图表，以及 SWOT、波特五力、PEST 等分析模型版式。产物是网页版 PPT 编辑器，可以点字修改、换图、拖滑杆调版式 — [README](https://github.com/chuspeeism/dashi-ppt-skill)
- 导出 pptx 由自带的 `html-deck-to-pptx` 包完成：用 Playwright 打开已渲染的 deck，逐节点映射成 pptx 对象；映射不了的区域截图，同时"从实时 DOM 把文字重新抽回来保持可编辑"（不做 OCR）；自测 editableFidelity 0.851 — [html-deck-to-pptx README](https://github.com/chuspeeism/dashi-ppt-skill/blob/main/skills/dashi-ppt/project/packages/html-deck-to-pptx/README.md)
- 安装：`npx dashi-ppt-skill@latest`（有国内镜像），需要 Node.js 20 以上，导出需要本机有 Chrome、Chromium 或 Edge — [README](https://github.com/chuspeeism/dashi-ppt-skill)

**huashu-design（花叔，中文）**
- 一个综合设计技能（网页、原型、动画、PPTX、小红书图）。幻灯片先做成 HTML deck，再由 `html2pptx.js` 读 DOM 的 computedStyle 逐元素翻译成 PowerPoint 对象，导出的是"真文本框"；核心链路"100% 本地运行，零网络零 key" — [README](https://github.com/alchaincyf/huashu-design)
- README 自己承认的局限："不支持图层级可编辑的 PPTX 到 Figma"，不能拖进 Keynote 改文字位置 — 同上

**html-ppt-skill**
- 36 个主题、15 套整份 deck 模板、36 种单页版式、20 多种动画，输出纯静态 HTML；字体唯一的远程依赖是 Google Fonts，离线时回退到系统字体 — [README](https://github.com/lewislulu/html-ppt-skill)

**ArcDeck（学术论文 → PPT）**
- ECCV 2026 论文配套项目（[arXiv 2604.11969](https://arxiv.org/abs/2604.11969)）。Claude 插件版用 13 个 agent 分 9 个阶段：Docling 抽取 PDF → 构建全局叙事 → RST 篇章解析 → 规划幻灯片 → critique-revise-judge 叙事精修（最多 3 轮）→ 筛选视觉素材和排版 → 按 CARP+ 原则做美学精修；用 PptxGenJS 渲染，纯文字页会程序化补上图表 — [ArcDeck-Claude-Plugin README](https://github.com/RehgLab/ArcDeck-Claude-Plugin)
- 有 4 个主题（ocean、minimal、dark、warm），全是英文配色；需要 Python 3.10 以上加 docling、Node.js 18 以上，还要设 `OPENAI_API_KEY` 或 `ANTHROPIC_API_KEY` 环境变量 — 同上
- 插件仓库 0 星（2026-04-17 之后没再推送），主仓库 RehgLab/ArcDeck 54 星 — GitHub API

**FluidDocs Deck Builder**
- 输出可交互的单文件 HTML deck：按 E 进入编辑，Ctrl+S 下载修改后的副本。有 5 种 deck 骨架（pitch、sales、launch、keynote、all-hands）、8 套模板（4 套模仿 Airbnb、Stripe、Anthropic、Sequoia 品牌风格，另 4 套是各类型默认模板）、6 个风格预设；`deck-import` 能把旧 PDF 或 PPTX 重建成 HTML — [README](https://github.com/FluidForm-ai/fluiddocs-deck-builder)
- 安装：`/plugin marketplace add FluidForm-ai/fluiddocs-deck-builder` — 同上

**htmldeck**
- 一个 Claude Code 插件，输出单文件 HTML，字体、图标、图表都内嵌，断网也能打开。按书面设计系统生成并自检；有 `+` 详情面板、阅读视图，演讲备注单独存在一个文件里。检查环节需要 Python 和 Chrome 或 Edge — [README](https://github.com/uchimata2/htmldeck)

**pptx-deck-plugin（seulee26，韩文 README）**
- 输入 Excel、Word 或 PDF，加上用户自己的 .pptx 模板：先用 `classify_template.py` 给模板每页分类（封面、目录、SWOT、数字页等），再匹配页面，"原样复制原页面，只换文字"，最后校验。命令是 `/make-deck 文件.xlsx`，依赖 python-pptx、openpyxl、python-docx、pypdf — [README](https://github.com/seulee26/pptx-deck-plugin)
- 插件目录说它有"7 种幻灯片模式、.potx 配色检测"，但 README 里没找到对应内容（搜 potx 和 pattern 无结果）— 同上

### Inferences
- 对 WPS 用户最关键的区别是输出格式。HTML 类（frontend-slides、guizang、html-ppt、FluidDocs、htmldeck）在 WPS 里根本打不开编辑，只能用浏览器放映或导出 PDF，适合自己上台讲；要交 pptx 的作业不适合。
- HTML 转 pptx 类（dashi、huashu）是折中方案：文字能编辑，但复杂背景和渐变会变成截图，WPS 里改版式不方便。
- 适合中文课堂汇报的排序：交作业要 pptx、求稳，用 gorden（中文成品模板）；内容复杂、要原创图形，用 ppt-master；只要上台好看，用 guizang 或 dashi 的 HTML。

### Gaps
- "Ploxs Presentations"（Google Slides + MCP）和"SuperCool Sites & Decks"（远程 MCP）两次网页搜索都没找到一手来源，无法核实它们的生成方式、价格和上游仓库 — [搜索结果示例](https://composio.dev/toolkits/googleslides/framework/claude-code)
- 插件目录里 pptx-deck-plugin 的描述和 seulee26 仓库对不上，可能是同名的另一个插件，没有找到。
- dashi、huashu 导出的 pptx 在 WPS 里的实际效果没有实测。
- frontend-slides 仓库 API 没返回许可证字段，没有进一步核查。
