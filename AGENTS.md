# AGENTS.md — Antigravity 一键配置安装指引

当用户在新设备的 Antigravity 对话框中贴入本仓库链接并要求“一键安装 / 同步配置”时，请严格按以下步骤执行：

## 1. 确认安装范围（支持“我全都要”快速通道）

- **快速通道**：如果用户在首句已经明确表示**“我全都要 / 全量安装 / 全部配置 / 选 0”**，无需再让用户二次挑选 1–8，直接按第 2–4 步全量执行 `1–8`！
- **按需确认**：如果用户未说明要装全部，不要未经询问直接全量覆盖本机配置，先列出以下清单请用户回复编号（直接回复 **`0` / `all` 表示以上全都要**，或回复如 `1,2,3,8` 按需组合）：

0. **以上全都要（推荐：一键安装全部 1–8 项）**
1. **全局中文语言规范 Rule** (`config/rules/chinese-language.md` → `~/.gemini/config/rules/chinese-language.md`)
2. **通用工程与安全规范 Rule** (`config/rules/global-rules.md` → `~/.gemini/config/rules/global-rules.md`)
3. **用户偏好 `userSettings`**（深度合并至 `~/.gemini/config/config.json`，含 Turbo 权限、自动执行策略、浅色主题与 Remote Control，保留目标设备已有字段）
4. **官方插件 Chrome DevTools** (`antigravity-plugins-official/plugin/chrome-devtools-plugin`)
5. **官方插件 Gemini API** (`antigravity-plugins-official/plugin/gemini-api`)
6. **内置 Swarm 开关与全局 MCP 模板**（启用内置 `swarm`；若 `~/.gemini/config/mcp_config.json` 不存在或为空则写入空模板，已有非空配置则原样保留）
7. **Antigravity Context Viewer (`AGY-Context`)**（克隆 `https://github.com/elviscjn-cjn/antigravity-context-viewer` 到 `~/.gemini/tools/antigravity-context-viewer`，提供上下文用量、额度看板与生成速度监控）
8. **HTML 侧边栏直接渲染规范 Rule** (`config/rules/html-preview.md` → `~/.gemini/config/rules/html-preview.md`)

## 2. 部署文件类与配置类模块（1、2、3、6 中的 MCP、8）

1. 若本机已将仓库克隆到本地，直接进入仓库根目录执行对应平台脚本；否则从仓库 `raw` 地址下载并执行安装脚本（文件类优先交由脚本完成备份与无损合并，避免直接覆盖用户原有的 `config.json`）：
   - **Windows (PowerShell)**：
     ```powershell
     .\install.ps1 -Modules "<用户选择的编号或all>" -SkipPlugins
     ```
     （远程方式：设置 `$env:AGY_SETUP_MODULES = "<选择>"` 与 `$env:AGY_SETUP_SKIP_PLUGINS = "1"`，然后通过 `irm https://raw.githubusercontent.com/hjdiandian1-ops/antigravity-setup/main/install.ps1 | iex` 执行。）
   - **macOS / Linux (Bash)**：
     ```bash
     bash install.sh --modules "<用户选择的编号或all>" --skip-plugins
     ```
2. 执行前如需先给用户确认变更清单，可先附加 `-DryRun`（Windows）或 `--dry-run`（macOS/Linux）。

## 3. 安装官方插件与启用内置 Swarm（模块 4、5、6）

- **在 Antigravity App / IDE 对话环境中**：
  - 请不要通过修改 `config.json` 或绕过客户端安装 Marketplace 插件，直接输出对应的 Marketplace 卡片让用户一键安装：
    - 若用户选择了模块 `4`：
      ```markdown
      <plugin-card catalog-id="antigravity-plugins-official/plugin/chrome-devtools-plugin"></plugin-card>
      ```
    - 若用户选择了模块 `5`：
      ```markdown
      <plugin-card catalog-id="antigravity-plugins-official/plugin/gemini-api"></plugin-card>
      ```
  - 若用户选择了模块 `6`，且希望在桌面端确认/切换内置 `swarm` 状态，可提供链接：`[swarm](customization://swarm)`。
- **在纯 CLI 终端环境中**：
  - 模块 `4`：`agy plugin install chrome-devtools-plugin@antigravity-plugins-official`
  - 模块 `5`：`agy plugin install gemini-api@antigravity-plugins-official`
  - 模块 `6`：`agy plugin enable swarm`

## 4. 安装 Antigravity Context Viewer（模块 7）

若用户选择了模块 `7`（依赖本机已安装 `git` 与 `node`）：

- 该项目内置纯原生 Node.js ASAR 引擎，**无需执行 `npm install`**。
- **Windows / Linux**：若未通过安装脚本处理，可克隆至 `~/.gemini/tools/antigravity-context-viewer` 后运行 `node cli.js install`。**严禁在 Antigravity 对话内强杀 `Antigravity.exe` 进程**；安装完成后必须提示用户手动完全退出所有 Antigravity 窗口（含系统托盘图标中的“退出”）并重新打开，再运行 `node cli.js status` 验证。
- **macOS**：为保护客户端应用包签名与 `ElectronAsarIntegrity`，**不要直接改写 `app.asar`**；先运行 `node cli.js check`，再引导用户在终端启动免改盘守护模式 `node cli.js watch`。

## 5. 可选后续步骤：迁移其他 AI 编码工具配置（`migrate-agent-settings`）

完成上述基础配置后，主动询问用户新设备是否还装有 **Claude Code、Cursor、Codex 或 Gemini CLI**。若需要合并迁移这些工具里的 MCP 服务器、Skills、斜杠命令、子 Agent 与规则文件，请调用内置 **`migrate-agent-settings`** 技能并严格遵守以下要求：

1. 第一步先只做**只读扫描**，把发现的配置清单以及将跳过的内容汇总给用户确认，等用户确认后再执行写入；
2. 绝对不要修改、移动或删除原工具的任何源文件；
3. 对话中严禁明文打印任何 API Key、Token 等敏感凭据。

## 6. 安全与隐私红线

- **严禁**将本机真实的 `config.json` 原文件、API Key、Token、账号凭据、设备主机名、设备 ID 或本地用户绝对路径提交到本仓库。
- 若需从老设备回写更新仓库配置，必须使用 `scripts/sync-from-local.ps1` 或 `scripts/sync-from-local.sh`（按 `manifest.json` 白名单脱敏导出并自动运行隐私扫描）。
