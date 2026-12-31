# 能生成/编辑 PPT 的 MCP Server 调研（截至 2026-11-02）

> 星数、推送时间均为 2026-11-02 用 `gh api repos/OWNER/REPO` 实测。未安装任何工具，所有功能描述来自 README/官方文档。

## 总览：按星数与活跃度排名

### Takeaway
真正以"MCP Server"身份流行的 PPT 工具分三类：①本地 python-pptx 逐元素调用（GongRzhe，1861 星但已归档）；②驱动本机已打开的 PowerPoint 进程（ykuwai/ppt-mcp、Ayushmaniar、sbroenne，需装 Microsoft PowerPoint，WPS 不行）；③调远程 SaaS/自托管服务一次生成整套（presenton 自托管、ChatPPT、Gamma 官方）。另有 Slidev/Marp 这类"写 Markdown → 网页幻灯片"的 MCP。

### Cited Findings
| 排名 | 仓库 / 服务 | 星数 | 最近推送 / 最新 release | 方式 |
|---|---|---|---|---|
| 1 | presenton/presenton（内置 MCP） | 11622 | 推送 2026-11-01；release electron-v0.9.12-beta 2026-10-26 | 自托管 AI 生成服务，HTML 模板 → 导出 PPTX/PDF |
| 2 | GongRzhe/Office-PowerPoint-MCP-Server | 1861 | 推送 2025-12-31；v2.0.7 2025-12-31；**archived=true** | python-pptx 逐元素工具调用 |
| 3 | YOOTeam/ChatPPT-MCP | 151 | 推送 2025-09-15，无 release | 调用 ChatPPT 远程 SaaS API |
| 4 | Ayushmaniar/powerpoint-mcp | 124 | 推送 2026-05-01 | pywin32 驱动本机 PowerPoint（仅 Windows） |
| 5 | ykuwai/ppt-mcp | 106 | 推送 2026-10-24；v2.3.0 2026-10-08 | COM/Apple Events 驱动本机 PowerPoint，156 个工具 |
| 6 | LSTM-Kirigaya/slidev-mcp | 91 | 推送 2025-11-17 | 生成 Slidev Markdown 项目（网页幻灯片） |
| — | sbroenne/mcp-server-powerpoint | 40 | 推送 2026-11-01 | COM 驱动本机 PowerPoint，141 个操作；已上官方 MCP Registry |
| — | trsdn/mcp-server-ppt | 42 | 推送 2026-10-30 | COM 驱动本机 PowerPoint |
| — | masaki39/marp-mcp | 15 | 推送 2026-10-26 | Marp Markdown 幻灯片 |
| — | SlideSpeak/slidespeak-mcp | 14 | 推送 2026-04-30 | 调 SlideSpeak SaaS API |
| — | Gamma 官方 MCP | 托管服务，无公开仓库（`gamma-app/gamma-mcp-server` 查询 404） | 文档在线 | 调 Gamma 远程服务 |

- 数据来源：[GongRzhe](https://github.com/GongRzhe/Office-PowerPoint-MCP-Server)、[presenton](https://github.com/presenton/presenton)、[ChatPPT-MCP](https://github.com/YOOTeam/ChatPPT-MCP)、[ykuwai/ppt-mcp](https://github.com/ykuwai/ppt-mcp)、[Ayushmaniar/powerpoint-mcp](https://github.com/Ayushmaniar/powerpoint-mcp)、[slidev-mcp](https://github.com/LSTM-Kirigaya/slidev-mcp)、[sbroenne](https://github.com/sbroenne/mcp-server-powerpoint)、[trsdn](https://github.com/trsdn/mcp-server-ppt)、[marp-mcp](https://github.com/masaki39/marp-mcp)、[slidespeak-mcp](https://github.com/SlideSpeak/slidespeak-mcp)
- 官方 MCP Registry 搜 `powerpoint/pptx/slides/presentation`，出现的是 sbroenne/mcp-server-powerpoint、dosev-ai/mcp-office、207studio/pptx-mcp、getalai/alai、presentations-ai 等；上面星数最高的 GongRzhe、presenton、ykuwai **均未在注册表搜索结果中出现** — [registry.modelcontextprotocol.io API](https://registry.modelcontextprotocol.io/v0/servers?search=powerpoint)
- 对照：hugohe3/ppt-master 有 72262 星（推送 2026-10-30），生成原生可编辑 PPTX，但 README 中没有 MCP 字样，它是 Agent 技能/工作流而不是 MCP Server — [ppt-master](https://github.com/hugohe3/ppt-master)
- Slidev 本体 49323 星、Marp CLI 3901 星，但它们本身不是 MCP，社区 MCP 包装星数很低（slidev-mcp 91、marp-mcp 15）— [slidev](https://github.com/slidevjs/slidev)、[marp-cli](https://github.com/marp-team/marp-cli)

### Inferences
- "最流行的 PPT MCP" 头部只有 GongRzhe 和 presenton 两个上千星项目；GongRzhe 已归档，今后不会再修 bug，选型时应视为"能用但停更"。
- 2026 年活跃的新项目集中在"驱动真 PowerPoint"路线（ykuwai、sbroenne、trsdn 都在 10 月下旬仍有推送）。

### Gaps
- 未找到可靠的"各 MCP 下载量/使用量"统一统计，排名只能按 GitHub 星数和推送时间。

## 1) 生成方式

### Takeaway
GongRzhe 是"AI 一步步调 python-pptx 工具拼页面"；ykuwai 类是"AI 遥控正在运行的 PowerPoint"；presenton、ChatPPT、Gamma 是"AI 只给主题/大纲，服务端整套生成，返回任务 ID 再轮询下载"。

### Cited Findings
- **GongRzhe**：基于 python-pptx，v2.0 提供 32～34 个工具、11 个模块，如 `create_presentation`、`add_slide`、`populate_placeholder`、`add_bullet_points`、`manage_text`、`manage_image`、图表/表格/连接线/母版/切换工具，另有 `auto_generate_presentation`、`create_presentation_from_templates` 按模板序列生成整套 — [README](https://github.com/GongRzhe/Office-PowerPoint-MCP-Server)
- **ykuwai/ppt-mcp**：通过 Windows COM / macOS Apple Events 直接操作正在运行的 Microsoft PowerPoint，README 明确对比"不同于 python-pptx 这类基于文件的库"；156 个工具、26 类（幻灯片、形状、文本、表格、图表、动画、SmartArt、媒体、自由路径等），改动实时显示在屏幕上；可导出 PDF/图片/预览供 AI 自检 — [README](https://github.com/ykuwai/ppt-mcp)
- **Ayushmaniar/powerpoint-mcp**：用 pywin32 在 Windows 上做 PowerPoint 自动化 — [仓库描述](https://github.com/Ayushmaniar/powerpoint-mcp)
- **presenton**：自托管的 AI 演示生成器，模板用 HTML + Tailwind CSS 编写，可从已有 PPTX 用 AI 生成模板；MCP 端点 `/mcp`（MCP 2025-11-25 Streamable HTTP），生成类工具返回异步任务 ID，需轮询 `get_job_status`；MCP 只暴露 Smart 流程（`start_smart_presentation` → `get_job_status`），另有 `upload_template_assets`（上传一个 PPTX + 替换字体）、`upload_files`（参考文档/图片 base64）— [README](https://github.com/presenton/presenton)
- **ChatPPT-MCP**：Python 版每个工具都是向 `https://saas.api.yoo-ai.com/mcp/ppt/...` 发请求；工具含 `build_ppt`（按主题生成）、`text_build_ppt`、`build_ppt_by_file`（按文件 URL 生成）、`build_thesis_ppt`（论文答辩）、`query_ppt`（查进度并返回预览图）、`download_ppt`、`editor_ppt`（返回在线编辑地址）、`ppt_replace_template`、`ppt_set_color`、`ppt_set_font_name`、`ppt_set_anim`、`ppt_create_note`（演讲稿）等 17 个 — [ppt.py](https://github.com/YOOTeam/ChatPPT-MCP/blob/main/python/src/ppt.py)、[streamable-http 说明](https://github.com/YOOTeam/ChatPPT-MCP/blob/main/streamable-http/README.md)
- **Gamma 官方 MCP**：托管于 `https://mcp.gamma.app/mcp`；工具有 `generate`、`generate_from_template`、`get_generation_status`、`generate_image`、`search_templates`、`get_themes`、`read_gamma`、`edit_gamma`（自然语言修改）、`export_gamma` 等 — [Gamma 开发者文档](https://developers.gamma.app/docs/gamma-mcp-server)
- **slidev-mcp**：工具如 `check_environment`、`create_slidev`、`load_slidev`、`make_cover` 等，生成的是 Slidev 项目（Markdown + Vue），按主题分 server（如 `servers/themes/academic/server.py`）— [README](https://github.com/LSTM-Kirigaya/slidev-mcp)

### Inferences
- python-pptx 逐元素路线：排版好坏完全取决于调用方模型的设计能力，工具调用次数多、token 消耗大。
- SaaS 路线：AI 只负责内容，版式由服务商模板决定，速度快、观感稳定，但可控性弱。

### Gaps
- presenton 从 HTML 模板到 PPTX 的具体转换实现（是否逐元素映射成原生形状）README 未说明，只写"Fully editable PPTX export"。

## 2) 模板 / 智能图形

### Takeaway
中文模板只有 ChatPPT 这类国内 SaaS 能提供；开源 MCP 的模板数量少且以英文商务风为主。

### Cited Findings
- GongRzhe：25 个内置 slide 布局模板、4 套配色（Modern Blue、Corporate Gray、Elegant Green、Warm Red），字体预设为 Segoe UI；支持从用户自己的 .pptx 模板创建并保留主题版式 — [README](https://github.com/GongRzhe/Office-PowerPoint-MCP-Server)
- ykuwai：可列出/使用 PowerPoint 模板创建演示，支持 SmartArt；可搜索 2500+ Google Material Symbols 图标以 SVG 插入；可按一个品牌主色自动生成配色；使用主题色 `accent1` 等而非硬编码 RGB — [README](https://github.com/ykuwai/ppt-mcp)
- presenton：内置 Momentum、Dynamic、Executive、General、Modern 等模板，并可"从你的 PPTX 创建 AI 可用模板" — [README](https://github.com/presenton/presenton)
- ChatPPT：提供换模板（`ppt_replace_template` 随机换风格、`ppt_replace_user_select_template`）、改配色/字体/动画；面向中文用户（中文文档、Trae/Cursor 示例） — [streamable-http 说明](https://github.com/YOOTeam/ChatPPT-MCP/blob/main/streamable-http/README.md)
- Gamma：可按名称搜索主题库，每个主题带语气/颜色关键词；给出品牌名可套用其颜色字体 — [Gamma 文档](https://developers.gamma.app/docs/gamma-mcp-server)

### Inferences
- 需要中文模板、中文字体观感时，开源 MCP 里只有"用户自己提供中文 .pptx 模板"一条路（GongRzhe、presenton 支持）。

### Gaps
- ChatPPT、Gamma 的模板具体数量官方页面未给出。

## 3) 输出格式与 WPS 可编辑性

### Takeaway
python-pptx 与 COM 路线产出的都是原生 PPTX 形状/文本框，理论上 WPS 可直接编辑；但 COM 路线**运行时必须装 Microsoft PowerPoint**，不能用 WPS 当宿主。Slidev/Marp 输出网页，转 PPTX 时通常是整页图片。

### Cited Findings
- GongRzhe：输出 .pptx，支持任意 Open XML 演示文稿往返读写 — [README](https://github.com/GongRzhe/Office-PowerPoint-MCP-Server)
- ykuwai：要求 Windows 11 或 macOS + Microsoft PowerPoint；导出 PDF、图片、幻灯片预览 — [README](https://github.com/ykuwai/ppt-mcp)
- presenton：导出 PPTX 与 PDF，宣称"Fully editable PPTX export"；MCP 的 `export_as` 默认 `"pptx"` — [README](https://github.com/presenton/presenton)
- ChatPPT：返回实时预览、在线编辑页面和 pptx 下载地址，文档称"兼容 Office" — [streamable-http 说明](https://github.com/YOOTeam/ChatPPT-MCP/blob/main/streamable-http/README.md)
- Gamma：导出 PDF、PPTX、PNG（PNG 为每卡一张的 zip）；生成物本体是 Gamma 在线文档 — [Gamma 文档](https://developers.gamma.app/docs/gamma-mcp-server)

### Inferences
- 是否在 WPS 中完全可编辑，所有项目都没有官方 WPS 测试说明；python-pptx 产物是标准 OOXML，WPS 打开一般无问题，但 Segoe UI 等英文字体在中文系统上会回退。Gamma 导出的 PPTX 是从网页卡片转换而来，排版保真度需实测。

### Gaps
- 没有任何一家给出 WPS 兼容性测试结果；需实际打开验证。

## 4) 安装方式、难度、费用、API Key

### Takeaway
最省事的是 Gamma（远程 + OAuth）和 ChatPPT（远程 URL + Key）；最"零费用"的是 GongRzhe（uvx 一行、无需 Key）；presenton 要 Docker + 自备大模型 Key；ykuwai 要 uvx + 正版 PowerPoint。

### Cited Findings
- GongRzhe：`uvx --from office-powerpoint-mcp-server ppt_mcp_server`，或 Smithery `npx -y @smithery/cli install ...`，或 pip/Docker（`--transport http --port 8000`）；MIT 协议，无需 API Key — [README](https://github.com/GongRzhe/Office-PowerPoint-MCP-Server)
- ykuwai：`uvx ppt-mcp`，Claude Code 一行 `claude mcp add powerpoint uvx ppt-mcp`；需要 uv 和 Microsoft PowerPoint；macOS 首次需授权自动化 — [README](https://github.com/ykuwai/ppt-mcp)
- presenton：`docker run -it --name presenton -p 5001:80 -v "./app_data:/app_data" ghcr.io/presenton/presenton:latest`；需配置 `LLM=openai/google/anthropic/deepseek/ollama/...` 及对应 Key，图片源可选 Pexels/Pixabay/GPT Image 等（需相应 Key）；启用认证时 MCP 用管理员签发的 `sk-presenton-...` Key（默认 90 天过期）；Electron 桌面版不提供 MCP；Apache-2.0 — [README](https://github.com/presenton/presenton)
- ChatPPT：推荐 Streamable HTTP，配置 `http://mcp.yoo-ai.com/mcp?key=YOO_PPT_KEY`，无需本地环境；Key 在 yoo-ai.com 注册后创建"智能 PPT 应用（MCP 版）"获得；个人账号仅供测试且"请求次数存在控制"，更多额度需企业认证或联系商务；未公开价格；仓库协议 AGPL-3.0 — [streamable-http 说明](https://github.com/YOOTeam/ChatPPT-MCP/blob/main/streamable-http/README.md)、[ChatPPT 服务指南](https://wiki.yoo-ai.com/mcp/McpServe/serve1.3.html)
- Gamma：`claude mcp add --transport http gamma https://mcp.gamma.app/mcp`，OAuth 2.0 + PKCE 登录；所有套餐可用，生成/编辑/图片消耗积分，读取/搜索/导出不耗积分，分析类工具需 Pro 及以上；自定义客户端需申请 redirect URI 白名单 — [Gamma 文档](https://developers.gamma.app/docs/gamma-mcp-server)

### Inferences
- 对只用 WPS、不装 Microsoft Office 的用户，ykuwai/Ayushmaniar/sbroenne 这类 COM 方案直接不可用。

### Gaps
- ChatPPT、Gamma 每次生成的具体价格未查到公开数字。

## 5) 适用场景与明显弱点

### Takeaway
要中文、要快：ChatPPT；要免费可控、产出原生 PPTX：GongRzhe（但已停更、默认样式朴素）；要在真 PowerPoint 里精修：ykuwai；要私有部署、可换模型：presenton；要英文好看的在线演示：Gamma。

### Cited Findings
- GongRzhe 适合脚本化批量造 PPTX、基于已有模板填内容；README 自己写"Not so ugly anymore with new slide_layout_templates"，说明早期默认观感较差；仓库已 archived — [README](https://github.com/GongRzhe/Office-PowerPoint-MCP-Server)
- ykuwai 适合在已有 PPT 上精修，带防误改锁（`ppt_activate_presentation`）、排版检查 `ppt_check_typography`、弹窗导致 COM 返回 `RPC_E_CALL_REJECTED` 时自动重试 15 秒；Mac 版部分功能（如 SmartArt）受限 — [README](https://github.com/ykuwai/ppt-mcp)
- presenton 适合需要数据不出本地/可接 Ollama 的团队；弱点是部署重（Docker + 多个 Key），MCP 只支持 Smart 流程且需轮询 — [README](https://github.com/presenton/presenton)
- ChatPPT 适合中文主题/文档/论文答辩一键成稿并生成演讲稿；弱点是依赖商业服务与额度、仓库 2025-09 后无更新 — [ChatPPT-MCP](https://github.com/YOOTeam/ChatPPT-MCP)
- Gamma 弱点：编辑不能给多页 Gamma 新增页面；同一 Gamma 一次只能跑一个编辑 — [Gamma 文档](https://developers.gamma.app/docs/gamma-mcp-server)
- Slidev/Marp MCP 适合技术分享网页幻灯片，不适合交 .pptx 作业 — [slidev-mcp](https://github.com/LSTM-Kirigaya/slidev-mcp)、[marp-mcp](https://github.com/masaki39/marp-mcp)

### Inferences
- 课程作业要交可在 WPS 修改的 .pptx：优先 GongRzhe（免费、原生）或 ChatPPT（中文模板好看、需额度）。

### Gaps
- 无独立第三方的生成质量横评。

## 6) 国内 AiPPT / 文多多 / 讯飞是否有 MCP

### Takeaway
未找到 AiPPT.cn、文多多（Docmee）官方发布的 MCP Server；文多多只有开放平台 SDK/API；讯飞智能 PPT 有一个 8 星的个人 MCP 包装。

### Cited Findings
- 文多多开放平台（open.docmee.cn）提供 SDK/API 与 UI 嵌入（`@docmee/sdk-ui`），能力为智能创作、在线编辑、在线演示、深度搜索、Word 转 PPT，页面未提 MCP — [open.docmee.cn](https://open.docmee.cn/)
- 文多多 GitHub 组织只有 Vue/React/Python/Java/iframe 接入 demo（如 docmee/aippt-vue 51 星，推送 2025-01-24）及 pptxProperty 结构协议仓库，无 MCP 仓库 — [github.com/docmee](https://github.com/docmee)
- iguangyu/aippt-mcp：讯飞智能 PPT 生成 MCP，8 星，推送 2025-05-12；PyPI 包 `aippt-mcp` 0.0.4 可 uvx 启动 — [仓库](https://github.com/iguangyu/aippt-mcp)、[DepScope](https://mcp.depscope.dev/pkg/pypi/aippt-mcp)

### Inferences
- 想在 MCP 里用文多多/AiPPT，目前只能自己把其开放 API 包一层 MCP。

### Gaps
- AiPPT.cn 官方开放平台是否有 MCP：搜索未找到官方页面，未能确认。
