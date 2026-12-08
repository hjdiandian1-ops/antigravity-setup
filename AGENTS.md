# AGENTS.md — Antigravity 一键配置安装指引

当用户在新设备的 Antigravity 对话框中贴入本仓库链接并要求“一键安装 / 同步配置”时，请严格按以下步骤执行：

## 1. 向用户展示 1–6 模块清单并确认选择

不要未经询问直接全量覆盖本机配置。先列出以下 6 个可选配置项，请用户回复要安装的编号（支持 `all` 全选或如 `1,2,3` 组合）：

1. **全局中文语言规范 Rule** (`config/rules/chinese-language.md` → `~/.gemini/config/rules/chinese-language.md`)
2. **通用工程与安全规范 Rule** (`config/rules/global-rules.md` → `~/.gemini/config/rules/global-rules.md`)
3. **用户偏好 `userSettings`**（深度合并至 `~/.gemini/config/config.json`，含 Turbo 权限、自动执行策略、浅色主题与 Remote Control，保留目标设备已有字段）
4. **官方插件 Chrome DevTools** (`antigravity-plugins-official/plugin/chrome-devtools-plugin`)
5. **官方插件 Gemini API** (`antigravity-plugins-official/plugin/gemini-api`)
6. **内置 Swarm 开关与全局 MCP 模板**（启用内置 `swarm`；若 `~/.gemini/config/mcp_config.json` 不存在或为空则写入空模板，已有非空配置则原样保留）

## 2. 部署文件类与配置类模块（1、2、3、6 中的 MCP）

1. 若本机已将仓库克隆到本地，直接进入仓库根目录执行对应平台脚本；否则从仓库 `raw` 地址下载并执行安装脚本（文件类优先交由脚本完成备份与无损合并，避免直接覆盖用户原有的 `config.json`）：
   - **Windows (PowerShell)**：
     ```powershell
     .\install.ps1 -Modules "<用户选择的编号或all>" -SkipPlugins
     ```
     （远程方式：设置 `$env:AGY_SETUP_REPO = "<owner>/<repo>"` 与 `$env:AGY_SETUP_MODULES = "<选择>"`，然后通过 `irm ... | iex` 执行，可追加 `$env:AGY_SETUP_SKIP_PLUGINS = "1"`。）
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

## 4. 安全与隐私红线

- **严禁**将本机真实的 `config.json` 原文件、API Key、Token、账号凭据、设备主机名、设备 ID 或本地用户绝对路径提交到本仓库。
- 若需从老设备回写更新仓库配置，必须使用 `scripts/sync-from-local.ps1` 或 `scripts/sync-from-local.sh`（按 `manifest.json` 白名单脱敏导出并自动运行隐私扫描）。
