# 开源 AI PPT 项目与主流商业 AI PPT 产品：工作方式对比（截至 2026-11-02）

> 数据核对时间：2026-11-02。GitHub 星数与推送时间均用 `gh api repos/OWNER/REPO` 当天实测；最新 release 用 `gh api repos/OWNER/REPO/releases?per_page=1` 实测。README 内容来自当天 `gh api .../readme` 拉取的原文。

## 问题 6（先列总表）：项目链接、星数、最近活跃度

### Takeaway
按星数排，2026-11 最热的开源 AI PPT 项目是 Slidev（4.9 万，但它本身是 Markdown 幻灯片框架，AI 能力靠 Skill/MCP）、ppt-master（7.2 万，2026 年爆发的 Agent Skill）、guizang-ppt-skill（2.9 万）、banana-slides（1.6 万）、Marp（1.27 万）、presenton（1.16 万）；PPTAgent、LandPPT、Paper2Slides、presentation-ai 在 3000～5200 星区间。

### Cited Findings
| 项目 | 链接 | Stars（2026-11-02） | 最近推送 | 最新 release | 许可证 |
|---|---|---|---|---|---|
| ppt-master | https://github.com/hugohe3/ppt-master | 72,262 | 2026-10-30 | 未查（README 未列） | MIT |
| Slidev | https://github.com/slidevjs/slidev | 49,323 | 2026-10-23 | v53.0.0（2026-09-16） | MIT |
| guizang-ppt-skill | https://github.com/op7418/guizang-ppt-skill | 29,108 | 2026-10-30 | — | AGPL-3.0 |
| banana-slides | https://github.com/Anionex/banana-slides | 15,931 | 2026-11-01 | v0.9.0-rc.7（2026-09-05） | AGPL-3.0 |
| Marp（入口仓库） | https://github.com/marp-team/marp | 12,709 | 2026-07-29 | — | MIT |
| Marp CLI | https://github.com/marp-team/marp-cli | 3,901 | 2026-09-08 | v4.5.1（2026-09-06） | MIT |
| presenton | https://github.com/presenton/presenton | 11,622 | 2026-11-01 | v0.9.12-beta（2026-10-26） | Apache-2.0 |
| PPTAgent / DeepPresenter | https://github.com/icip-cas/PPTAgent | 5,186 | 2026-10-26 | v1.1.38（2026-09-20） | MIT |
| Paper2Slides | https://github.com/HKUDS/Paper2Slides | 3,852 | 2026-05-20 | 无 release | MIT |
| LandPPT | https://github.com/sligter/LandPPT | 3,636 | 2026-11-01 | v0.5.1（2026-10-25） | GitHub API 返回 NOASSERTION；README 徽章写 Apache 2.0 |
| ALLWEONE presentation-ai | https://github.com/allweonedev/presentation-ai | 3,071 | 2026-06-05 | 无 release | MIT |

- 其他按 topic 搜到的高星项目（未展开）：chuspeeism/dashi-ppt-skill 10,256 星、ningzimu/codex-ppt-skill 7,535 星、pipipi-pikachu/PPTist 9,452 星（网页版 PPT 编辑器，非 AI 生成为主）、arcsin1/oh-my-ppt 2,260 星 — 来源：`gh api search/repositories?q=topic:ppt` / `topic:ai-ppt`，2026-11-02 实测。

### Inferences
- 2026 年的明显趋势：高星项目从“Web 应用 + 自带后端”（presenton、LandPPT、presentation-ai）转向“给 Claude Code / Codex 用的 Skill”（ppt-master、guizang、dashi、codex-ppt-skill，PPTAgent 也在 2026-09 推出 Skill 版）。星数前列一半以上是 Skill。
- Paper2Slides（2026-05 后无推送）和 presentation-ai（2026-06 后无推送）活跃度明显下降。

### Gaps
- ppt-master、guizang 的 release 时间未单独查；星数增长曲线（近 30 天新增）未取。

## 问题 1：各工具怎么生成幻灯片（生成方式）

### Takeaway
大致四条路线：①LLM 写 HTML/SVG 再转成原生 PPTX 形状（ppt-master、presenton、PPTAgent/DeepPresenter、LandPPT）；②模板/版式填充（presenton Standard、LandPPT 快速模式、Kimi 经典模板、AiPPT）；③Markdown→幻灯片（Slidev、Marp，AI 只负责写 Markdown）；④图像模型整页出图（banana-slides、Paper2Slides，每页本质是一张 AI 生成的图片，再靠 OCR/抠图转“可编辑”）。

### Cited Findings
**ppt-master（SVG → 原生 DrawingML）**
- 以“Skill”形式运行在任意支持 Agent 的 AI 工具中，对话里说“用这个 PDF 做个 deck”即在本机跑流程并导出原生可编辑 `.pptx` — [README](https://github.com/hugohe3/ppt-master)
- “The AI handles everything — content analysis, visual design, SVG generation, and PPTX export.”；产物为 `exports/<name>_<timestamp>.pptx`，是“natively editable DrawingML”，同时在 `svg_final/` 写页面预览 — [README](https://github.com/hugohe3/ppt-master)
- 强调交付 PowerPoint 原生对象：母版、原生形状与连接线、数据驱动的图表和表格，“not flat text boxes, and not a filled-in template”；也可从参考资料提炼品牌/风格/版式模板，或往已有 `.pptx` 里填新内容并保留设计 — [README](https://github.com/hugohe3/ppt-master)
- 作者原话“harness + model = agent”，工具只管流程，效果上限看模型 — [README](https://github.com/hugohe3/ppt-master)

**presenton（HTML/Tailwind 版式 → PPTX；两种模式）**
- Standard 模式用预定义固定版式，有大纲审阅步骤，支持内置和自定义模板；Smart 模式用随内容自适应的版式，直接流式生成到编辑器，不走模板流程 — [presentation-generation-modes.md](https://github.com/presenton/presenton/blob/main/docs/presentation-generation-modes.md)
- 自定义模板与主题用 HTML 和 Tailwind CSS 编写；可从现有 PowerPoint 文件用 AI 生成模板 — [README](https://github.com/presenton/presenton)

**PPTAgent / DeepPresenter（Agent + HTML 源 → 可编辑 PPTX + 视觉复审）**
- 当前主分支是给 Claude Code / Codex / OpenCode 用的 Skill：“Create, revise, and visually review editable PowerPoint decks”；任务目录保留 `answer.pptx`、可编辑的 HTML 源文件、预览图和审阅报告 — [README](https://github.com/icip-cas/PPTAgent)
- 用一个多模态视觉模型对渲染出的图片做复审（推荐 `deepseek-v4-flash-vision`） — [README](https://github.com/icip-cas/PPTAgent)
- 2025-12 发布 DeepPresenter：深度调研、自由式视觉设计、自主素材生成、文生图、带沙箱和 20+ 工具的 Agent 环境；2026-01 自由式和模板式生成都支持 PPTX 导出 — [README News](https://github.com/icip-cas/PPTAgent)
- 两篇论文：PPTAgent（EMNLP 2025，[arXiv 2501.03936](https://arxiv.org/abs/2501.03936)，代码 v0.2.0）、DeepPresenter（ACL 2026，[arXiv 2602.22839](https://arxiv.org/abs/2602.22839)，代码 v1.1.38） — [README](https://github.com/icip-cas/PPTAgent)

**LandPPT（大纲 → HTML PPT；快速模式填 SVG 模板包）**
- 流程：“主题 / 文档 → 大纲 → HTML PPT → 讲稿 / 配音 / 导出”；并行产出 HTML 幻灯片，支持模板与 AI 自适应布局 — [README](https://github.com/sligter/LandPPT)
- 快速模式：AI 生成内容后自动匹配可复用模板包版式并填充 SVG 组件；模板包含封面、目录、正文、图文、总结等版式；可从 PPTX 创建模板包（“视觉复刻”或“保留原稿底图”） — [README](https://github.com/sligter/LandPPT)

**ALLWEONE presentation-ai（Gamma 式网页编辑器）**
- 定位“open-source alternative to Gamma.app”；先生成可编辑大纲，再生成幻灯片；富文本编辑基于 Plate Editor；支持导出 `.pptx` — [README](https://github.com/allweonedev/presentation-ai)

**banana-slides（图像模型整页生成）**
- 作者说明出发点：用 nano banana pro 生成 PPT 页面，“质量、美感还是一致性”都很好；“整页优化：基于 nano banana pro🍌 生成高清、风格统一的页面”；支持框选区域口头局部重绘 — [README](https://github.com/Anionex/banana-slides)
- 仓库描述：“An AI-native slides generator based on nano banana/gpt-image” — [GitHub API 仓库描述](https://github.com/Anionex/banana-slides)
- 可编辑 PPTX 导出仍标“Beta迭代中”：“导出图像为高还原度、背景干净的、可自由编辑图像和文字的PPT页面”；“多层次、精确抠图的可编辑pptx导出”在开发计划中为“进行中” — [README](https://github.com/Anionex/banana-slides)
- 更新日志提到可编辑 PPTX 依赖 MinerU，背景可选“生成式获取” — [README 更新日志 2026-04-23、2026-07-11](https://github.com/Anionex/banana-slides)

**Paper2Slides（论文 → 图像式幻灯片/海报）**
- 4 阶段流水线：RAG 解析建索引 → 分析结构与图表 → 规划版式 → 渲染出图；`--fast` 跳过 RAG — [README](https://github.com/HKUDS/Paper2Slides)
- 默认图像模型 `gemini-3-pro-image-preview`（经 OpenRouter）；为保证一致性采用“iterative single-image generation”逐页生成；最终输出 `slides.pdf` — [README](https://github.com/HKUDS/Paper2Slides)

**guizang-ppt-skill（单文件 HTML 网页 PPT）**
- 生成“单文件 HTML 横向翻页 PPT”，不需要构建和服务器，浏览器直接打开；Style A 10 种布局，Style B 22 种锁定版式；可在 Codex 中用 GPT-Image 生成配图 — [README](https://github.com/op7418/guizang-ppt-skill)
- 理由：“HTML / CSS 是文本，Agent 能直接读、改、验证” — [README](https://github.com/op7418/guizang-ppt-skill)

**Slidev / Marp（Markdown → 幻灯片，AI 只写 Markdown）**
- Slidev 官方文档“Work with AI”：因为基于 Markdown，很适合 AI 编码 Agent；内置 MCP Server（dev server 的 `/__mcp`，或 `slidev mcp slides.md`），并提供官方 Skill（`npx skills add slidevjs/slidev`） — [work-with-ai.md](https://github.com/slidevjs/slidev/blob/main/docs/guide/work-with-ai.md)
- Marp CLI 把 Markdown 转成 HTML/PDF/PPTX/图片，需要本机装 Chrome/Edge/Firefox — [marp-cli README](https://github.com/marp-team/marp-cli)；Marp 本身没有内置 AI 功能（README 未见 AI 相关内容）。

**商业产品（对照）**
- AiPPT.cn：专业模式（AI Agent 规划结构并设计页面）、极速模式、创意模式（AI 视觉与生图）、自由模式；有 20 万+ 签约设计师模板库、可一键换模板 — [aippt.cn 官网](https://www.aippt.cn/)
- Kimi PPT：两种模式——“Smart Layout”由 AI 生成版式和风格（约 5～10 分钟），“Classic Templates”是模板库 + AI 填内容（约 3～5 分钟）；可上传自己的 PPTX 模板 — [Kimi 帮助：创建模式](https://www.kimi.com/en/help/ppt/ppt-creation-mode)
- WPS 灵犀：WPS AI 3.0 产品，自然语言多轮对话完成文档、演示文稿生成；2026-07 推出面向个人的灵犀专业版，“深度调用 WPS 原生 API”，产出可编辑的原生文档和 PPT — 来源为媒体报道，经搜索摘要转述 [爱范儿](https://www.ifanr.com/1672252) / [36氪](https://eu.36kr.com/zh/p/3973165784740354)（未逐篇打开核对原文）
- Gamma：卡片式文档/演示，导出时按 Present Mode 转换 — [Gamma 帮助中心](https://help.gamma.app/en/articles/8022861-how-do-i-export-my-gamma)

### Inferences
- PPTAgent 早期（v0.2.0，EMNLP 论文版）的思路据论文标题与资料为“参考已有 PPT、以编辑操作生成”，与当前 HTML 路线不同；本次未打开论文原文核对，写报告时如需引用应标注。
- “可编辑”的含义差别很大：ppt-master/presenton 是从结构化源（SVG/HTML）直接映射成形状；banana-slides 是先出图再反向拆层，可编辑性受 OCR/抠图质量限制。

### Gaps
- presenton 的 HTML→PPTX 转换具体实现（是否用 python-pptx、如何映射 Tailwind 样式）README 未说明，未读源码。
- Gamma 是否用 AI 生成版式（vs. 固定卡片版式）官方未见技术说明。
- AiPPT.cn“智能图形”（SmartArt 式）如何生成，官网未说明。

## 问题 2：模板 / 智能图形库数量，是否有中文模板

### Takeaway
商业产品模板量远大于开源：AiPPT.cn 宣称 20 万+；开源项目多是几种到几十种版式，或让用户上传自己的 PPTX/图片当模板。中文友好度：banana-slides、LandPPT、guizang、ppt-master（有中文 README 和中文示例）明显更好。

### Cited Findings
- AiPPT.cn：20 万+ PPT 模板，标准版含“个人商用授权” — [aippt.cn 官网](https://www.aippt.cn/)
- presenton：README 展示 6 个内置模板（Momentum、Dynamic、Executive、General、Modern、Standard），并可“从你的 PPTX 创建 AI 可用模板” — [README](https://github.com/presenton/presenton)；模板页 https://presenton.ai/explore
- presentation-ai：38 个内置主题，可自建主题并从 PPTX 导入主题 — [README](https://github.com/allweonedev/presentation-ai)
- guizang：Style A 10 种布局 + Style B 22 种锁定版式；中文项目，README 为中文 — [README](https://github.com/op7418/guizang-ppt-skill)
- LandPPT：全局主模板 + 场景模板（通用 / 旅游 / 教育等），快速模式模板包，可从参考 PPTX 抽取版式；中文项目 — [README](https://github.com/sligter/LandPPT)
- banana-slides：支持上传任意模板图片或 PDF 构建项目模板库，AI 解析模板风格并为每页智能匹配（2026-06-23 上线逐页模板）；中文项目 — [README](https://github.com/Anionex/banana-slides)
- ppt-master：示例含中文案例（如“China Telecom 2025 results on the company's own deck template”、中国早餐像素风）；有中文 README — [README](https://github.com/hugohe3/ppt-master)
- Paper2Slides：内置主题 + 自然语言描述风格（示例 `--style doraemon`、“minimalist with blue theme”） — [README](https://github.com/HKUDS/Paper2Slides)
- Kimi PPT：官方预设场景模板（学术研究、商业洞察、营销推广），也可上传自定义 PPTX — [Kimi 帮助](https://www.kimi.com/en/help/ppt/ppt-creation-mode)

### Inferences
- 开源项目普遍不靠“模板数量”取胜，而是靠“上传自己的模板”或让 AI 自由设计。学校/单位有固定模板时，ppt-master（填充已有 .pptx）、presenton（从 PPTX 生成模板）、LandPPT（从 PPTX 建模板包）更贴合。

### Gaps
- ppt-master 内置模板数量、PPTAgent 模板数量未在 README 中找到明确数字。
- WPS AI PPT 的模板库规模未找到官方数字。

## 问题 3：输出格式，在 WPS 里能否编辑

### Takeaway
真正以“原生可编辑 PPTX”为卖点的是 ppt-master、presenton、PPTAgent；LandPPT 的标准可编辑 PPTX 需要商业 Apryse 许可，否则是图片型；banana-slides、Paper2Slides 默认是图片（可编辑导出仍在 Beta）；Slidev/Marp 默认 PPTX 是整页图片，各有实验性 editable 选项；guizang 是 HTML。所有项目 README 都只提 PowerPoint，没有一个明确声明在 WPS 下测过。

### Cited Findings
- ppt-master：原生可编辑 DrawingML，图表和表格默认导出为可编辑形状，可传参导出原生图表/表格 — [README](https://github.com/hugohe3/ppt-master)
- presenton：“Fully editable PPTX export”，也可导出 PDF — [README](https://github.com/presenton/presenton)
- PPTAgent：交付 `answer.pptx`（可编辑）+ HTML 源 + 预览图 — [README](https://github.com/icip-cas/PPTAgent)
- LandPPT：导出 PDF / HTML / PPTX / 图片 / DOCX / Markdown；“标准可编辑 PPTX”需要 `APRYSE_LICENSE_KEY`（商业许可）；不配时为“图片型 PPTX，保真高，页内元素通常不可再编辑” — [README](https://github.com/sligter/LandPPT)
- banana-slides：PDF、图片版 PPTX、可编辑 PPTX（Beta）、讲解视频 MP4 — [README](https://github.com/Anionex/banana-slides)
- Paper2Slides：输出 `slides.pdf`（图像式页面） — [README](https://github.com/HKUDS/Paper2Slides)
- presentation-ai：导出 `.pptx` — [README](https://github.com/allweonedev/presentation-ai)
- guizang：单文件 HTML；README 自述不适合“需要多人协作编辑（静态 HTML）” — [README](https://github.com/op7418/guizang-ppt-skill)
- Slidev：导出 PDF、PPTX、PNG、Markdown；“all the slides in the PPTX file will be exported as images, so the text will not be selectable”；另有 `--format pptx-editable` 重建为原生形状，SVG、canvas、iframe、视频、KaTeX 仍是图片 — [Slidev Exporting](https://sli.dev/guide/exporting)
- Marp CLI：默认 PPTX 由预渲染背景图组成，“contents cannot to modify”；实验性 `--pptx-editable` 需要额外装 LibreOffice Impress，复杂主题“may throw an error or output the incomplete result” — [marp-cli README](https://github.com/marp-team/marp-cli)
- Gamma：导出 PDF、PNG、PPTX（可再上传 Google Slides）；表格导出为可编辑表格（所有套餐默认开启）；已知问题：渐变标题可能变单色、毛玻璃背景用回退样式、非主题字重可能不嵌入、母版在 PowerPoint 里显示为空白、来自 Google Sheets 的图表导出为静态图片 — [Gamma 帮助中心](https://help.gamma.app/en/articles/8022861-how-do-i-export-my-gamma)
- AiPPT.cn：导出 PPTX、PDF、PNG、长图、数字人视频；官网未明确写 PPTX 是否完全可编辑 — [aippt.cn 官网](https://www.aippt.cn/)
- Kimi PPT：可导出 .pptx 和图片，导出后可在其他演示软件继续编辑 — [Kimi PPT 能力页](https://www.kimi.com/capabilities/ai-ppt-maker)（经搜索摘要）
- WPS 灵犀专业版：媒体称调用 WPS 原生 API，产出“真正可编辑”的原生 PPT — [爱范儿](https://www.ifanr.com/1672252)（经搜索摘要，未打开原文）

### Inferences
- WPS 兼容性：DrawingML 原生形状（ppt-master、presenton）理论上 WPS 能编辑文字和形状，但复杂效果（渐变、阴影、自定义字体、原生图表）在 WPS 中的保真度需实测。图片型 PPTX 在 WPS 中只能当图片替换。WPS 灵犀因直接在 WPS 内生成，编辑兼容性天然最好。

### Gaps
- 没有任何一个项目的官方文档给出 WPS 兼容性测试结果；需要实际导出后在 WPS 中检查。

## 问题 4：安装方式、难度、成本、需要的 API Key

### Takeaway
开源项目本身免费，成本是模型 API 费用。Docker 一行起的有 presenton、banana-slides、LandPPT；Skill 类（ppt-master、guizang、PPTAgent、Slidev Skill）要先有 Claude Code/Codex 等 Agent；图像生成路线（banana-slides、Paper2Slides）依赖 Gemini nano banana / gpt-image，费用最高。商业产品均为网页即用、免费额度 + 订阅。

### Cited Findings
**开源**
- presenton：桌面版（macOS .dmg / Windows .exe / Linux .deb）；Docker `docker run -it --name presenton -p 5001:80 -v "./app_data:/app_data" ghcr.io/presenton/presenton:latest`；文本 LLM 支持 openai、deepseek、google、vertex、azure、bedrock、openrouter、anthropic、ollama、lmstudio、codex 等；图像 `IMAGE_PROVIDER` 支持 pexels、pixabay、gemini_flash、nanobanana_pro、gpt-image-2、comfyui 等；支持“Sign in with ChatGPT”免单独 API Key；内置 MCP Server — [README](https://github.com/presenton/presenton)
- ppt-master：只需装 Python 3.10–3.14，`pip install -r requirements.txt`；有 Windows 专用安装指南（“10 分钟从零到第一份”）；“free and open source; the only cost is your AI model usage”；推荐 Kimi K3 或 Claude（约 1M 上下文）+ `gpt-image-2.5-sunburst` 或 `gemini-nano-banana-2.1` 生图 — [README](https://github.com/hugohe3/ppt-master)
- PPTAgent Skill：需要 Claude Code / Codex CLI / OpenCode，Linux（含 WSL）或 macOS，uv、npm、LibreOffice；示例用 Atria Dawn Preview（有免费 Token Plan）写稿，`deepseek-v4-flash-vision` 做视觉复审 — [README](https://github.com/icip-cas/PPTAgent)
- banana-slides：雨云一键部署 / Docker Compose（端口 3011、5011）/ 桌面安装包；`AI_PROVIDER_FORMAT` 支持 gemini / openai / volcengine / vertex；推荐 AIHubMix 取 Key；“谷歌nano banana pro模型接口费用较高，请注意调用成本”；可用 OpenAI OAuth 绑定账号直接用 Codex 生图，作者称 Plus 账号 5 小时可生成 100+ 张 2K 图；可编辑导出需要 MinerU — [README](https://github.com/Anionex/banana-slides)
- LandPPT：Docker 单容器或 Compose（Web + Worker + PostgreSQL + Valkey + MinIO + PPTX 渲染器）；至少一个 AI Provider Key；可选 Tavily（深度研究）、生图 Key；可编辑 PPTX 需 Apryse 商业许可；讲解视频需 ffmpeg；支持 Ollama — [README](https://github.com/sligter/LandPPT)
- presentation-ai：Next.js + pnpm，需数据库（`pnpm db:push`）；Key：OpenAI、Together AI（生图）、FAL、Tavily、Unsplash；用 Ollama/LM Studio 可不填 OpenAI Key — [README](https://github.com/allweonedev/presentation-ai)
- Paper2Slides：Python 3.12+，`pip install -r requirements.txt`，`.env` 配 Key，命令行 `python -m paper2slides --input paper.pdf --output slides`；生图默认 OpenRouter 的 `gemini-3-pro-image-preview` — [README](https://github.com/HKUDS/Paper2Slides)
- guizang：`npx skills add https://github.com/op7418/guizang-ppt-skill --skill guizang-ppt-skill`，或在 Kimi work、Cola Skill 平台使用 — [README](https://github.com/op7418/guizang-ppt-skill)
- Slidev：`npx skills add slidevjs/slidev` 安装官方 Skill，或接 MCP — [work-with-ai.md](https://github.com/slidevjs/slidev/blob/main/docs/guide/work-with-ai.md)；Marp：`npx @marp-team/marp-cli@latest slide-deck.md --pptx` — [marp-cli README](https://github.com/marp-team/marp-cli)

**商业**
- AiPPT.cn：免费版 0 元/月，每天 2 次 AI 生成 PPT（共 6 次）、注册送 1000 AI 点、每月 50 张 AI 图；标准版每天 30 份、20 万模板个人商用授权、PPTX/PDF/图片导出；专业版每月 15000 AI 点、无限页数、去水印、5 分钟数字人视频；企业版咨询（API、私有化、SSO）。标准版/专业版价格官网抓取时显示为“—”（需登录或前端渲染） — [aippt.cn 官网](https://www.aippt.cn/)；开放平台 https://open.aippt.cn
- Gamma：免费版导出的 PDF/PPTX 带“Made by Gamma”标识；付费（Plus、Pro、Ultra）去除，且不追溯已导出文件；订阅过期后新导出重新带标识 — [Gamma 帮助中心](https://help.gamma.app/en/articles/8022861-how-do-i-export-my-gamma)。价格官方页 https://gamma.app/pricing 返回 403 未能抓取；第三方报价不一致：Plus 约 $8～9/月（年付）、Pro $12 或 $18/月、Ultra $90 — [eesel.ai](https://www.eesel.ai/blog/gamma-pricing)、[toolradar](https://toolradar.com/tools/gamma-app/pricing)（互相矛盾，需以官网为准）
- WPS AI：36氪 2026-07-21 报道，用户反映 AI 生成 PPT 等功能原属超级会员，现需“大会员”；WPS 称已简化为超级会员和大会员两档，大会员含核心 AI 权益，部分第三方服务和“AI办公智能体”另售；文中无价格 — [36氪](https://www.36kr.com/p/3905208092476551)。第三方教程称 AI 会员约 108 元/年、超级会员约 208 元/年 — [tixiaolu.com](https://www.tixiaolu.com/v2/posts/v2-c8ab284b.html)（非官方，且与 36氪所述的会员调整可能已不一致）
- Kimi PPT：官方帮助页未写会员/价格要求 — [Kimi 帮助](https://www.kimi.com/en/help/ppt/ppt-creation-mode)

### Inferences
- 对一般学生用户，安装难度从低到高大致是：商业网页产品 < presenton 桌面版 < Skill 类（已有 Claude Code/Codex 时很低）< Docker 类（banana-slides、LandPPT）< presentation-ai（要自己配数据库和多个 Key）。
- 成本：文本路线每份 deck 只需 LLM token；图像路线每页一张高分辨率图，页数一多费用明显上升（banana-slides 作者自己提示费用高）。

### Gaps
- Gamma、AiPPT.cn、WPS AI、Kimi 的官方当前价格均未能从官方页面直接取到（Gamma 403，AiPPT 价格前端未渲染，WPS 无公开定价页，Kimi 未写）。
- 各开源项目做一份 20 页 deck 的实际 API 花费，没有找到官方数字。

## 问题 5：适用场景与明显弱点

### Takeaway
要原生可编辑、后续还要在 PowerPoint/WPS 里改：ppt-master、presenton、PPTAgent。要“好看”且接受图片页：banana-slides、Paper2Slides、Gamma。技术分享/代码演示：Slidev、Marp。网页演示/发布会风：guizang。中文模板量大、零门槛：AiPPT.cn、WPS AI、Kimi。

### Cited Findings
- ppt-master 作者提醒：不要指望一次生成完美 deck，剩下的打磨要自己做，正因如此才输出原生可编辑文件；推荐 1M 上下文大模型 — [README](https://github.com/hugohe3/ppt-master)
- guizang 自述不合适：大段表格数据、培训课件（信息密度不够）、需要多人协作编辑（静态 HTML） — [README](https://github.com/op7418/guizang-ppt-skill)
- banana-slides 相比 NotebookLM：页数不限、可框选+口头编辑、生成后可加素材、无水印；可编辑 PPTX 仍是 Beta，精确抠图分层“进行中” — [README](https://github.com/Anionex/banana-slides)
- Paper2Slides 自述：细粒度“版式”指令模型能较好遵循，细粒度“元素样式”遵循不好；多页一次生成像故事板，所以改为逐页迭代生成 — [README](https://github.com/HKUDS/Paper2Slides)
- LandPPT 可编辑 PPTX 依赖商业 Apryse 许可 — [README](https://github.com/sligter/LandPPT)
- PPTAgent Skill 不支持原生 Windows（需 Linux/WSL/macOS），依赖 LibreOffice — [README](https://github.com/icip-cas/PPTAgent)
- Slidev / Marp 默认 PPTX 为整页图片，editable 模式有元素限制或为实验性 — [Slidev](https://sli.dev/guide/exporting)、[marp-cli](https://github.com/marp-team/marp-cli)
- Gamma PPTX 导出的保真问题（渐变、毛玻璃、字体字重、母版空白、图表成图片） — [Gamma 帮助中心](https://help.gamma.app/en/articles/8022861-how-do-i-export-my-gamma)；第三方评测称 Gamma 是卡片式可滚动格式而非传统 16:9，PPTX 导出常需整理版式 — [ppt.ai 对比文](https://ppt.ai/blog/gamma-vs-ppt-ai)（竞品撰写，有立场）
- Kimi：Smart Layout 适合有数据和图片的 deck，Classic Templates 适合文字多、需要稳定版式的 deck — [Kimi 帮助](https://www.kimi.com/en/help/ppt/ppt-creation-mode)
- WPS AI：会员体系调整，AI 生成 PPT 从超级会员移到大会员，用户有不满 — [36氪](https://www.36kr.com/p/3905208092476551)

### Inferences
- 课程汇报类（中文、要交 PPTX、可能被老师要求修改）：优先 WPS AI / AiPPT（零门槛）或 ppt-master / presenton（可编辑、可套学校模板）；图片路线的成品改字困难，不适合需要反复修改的场景。
- presentation-ai、Paper2Slides 近 5～6 个月无推送，选用时有维护风险。

### Gaps
- 没有找到对上述工具做统一基准评测（同题同模型）的一手资料；PPTAgent 论文里有评测，但未在本次打开核对。
