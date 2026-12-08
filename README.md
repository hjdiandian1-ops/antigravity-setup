# Antigravity Setup

跨平台（Windows / macOS / Linux）的 Antigravity 个人全局配置一键部署仓库。支持在 **Antigravity 对话框直接贴入仓库链接一键引导安装**，也支持 **终端单行远程命令** 与 **Git Clone 本地安装**，可自由勾选 `1-8` 配置模块。

> [!IMPORTANT]
> **安全与隐私承诺**：本仓库采用严格的白名单脱敏机制，不包含任何 API Key、Token、账号信息、设备主机名、设备 ID、本地用户绝对路径或与本机外部软件绑定的私有插件。
>
> **权限提醒**：模块 `[3]` 中的 `userSettings` 预设包含 **Turbo 权限模式**（`AGENT_PERMISSION_PRESET_TURBO`）、**自动执行策略**（`CASCADE_COMMANDS_AUTO_EXECUTION_EAGER`）、关闭终端沙箱（`enableTerminalSandbox: false`）以及允许工作区外文件访问，请确认符合你的安全预期后再启用。

---

## 模块清单（1–8 可自由组合）

| 编号 | 模块名称 | 说明 | 目标位置 / 动作 |
| :--- | :--- | :--- | :--- |
| `[0]` | **以上全都要（推荐）** | 交互菜单中**直接按回车**或输入 `0` / `all`，一键全量配置下面 `1–8` 项 | 全量执行 `1–8` |
| `[1]` | 全局中文语言规范 Rule | 默认使用简体中文交流、编写计划与代码注释（保留技术术语原文） | `~/.gemini/config/rules/chinese-language.md` |
| `[2]` | 通用工程与安全规范 Rule | 先定方案再改大代码、最小改动原则、严禁硬编码密钥、验证交付规范 | `~/.gemini/config/rules/global-rules.md` |
| `[3]` | 用户偏好 `userSettings` | 深度合并权限、自动执行、主题与 Remote Control 等 8 项偏好，完整保留目标机已有键 | `~/.gemini/config/config.json` |
| `[4]` | 官方插件 Chrome DevTools | 安装官方 Chrome DevTools 调试、性能与无障碍分析插件 | `chrome-devtools-plugin@antigravity-plugins-official` |
| `[5]` | 官方插件 Gemini API | 安装官方 Gemini API 文档检索与 SDK/CLI 技能插件 | `gemini-api@antigravity-plugins-official` |
| `[6]` | 内置 Swarm 开关与全局 MCP 模板 | 启用内置 `swarm`；仅当 `mcp_config.json` 不存在或为空时写入空模板 | `swarm` + `~/.gemini/config/mcp_config.json` |
| `[7]` | Antigravity Context Viewer (`AGY-Context`) | 克隆并安装开源上下文与 Token 监控工具（Windows/Linux 持久化安装，macOS 推荐免改盘 `watch`，需 `git` 与 `node`） | `~/.gemini/tools/antigravity-context-viewer` |
| `[8]` | HTML 侧边栏直接渲染规范 Rule | 轻量可预览 HTML 默认生成 HTML Artifact，遵循宿主主题变量与 CSP 约束，确保侧边栏直接渲染网页 | `~/.gemini/config/rules/html-preview.md` |

---

## 使用方式

> 以下命令默认指向 `hjdiandian1-ops/antigravity-setup`（如已 Fork，请替换为你的 GitHub 用户名与仓库名）。

### 方式一：在 Antigravity 对话框直接一键配置（推荐）

**小白一键全装（我全都要，不用再选 1–8）：**

```text
请阅读 https://github.com/hjdiandian1-ops/antigravity-setup 仓库的 AGENTS.md，帮我一键全量安装配置 1-8 项（我全都要），并帮我只读扫描一下本机是否有 Claude Code/Cursor/Codex/Gemini CLI 配置可迁移。
```

**按需挑选（先看清单再选 `0` 或 `1-8` 组合）：**

```text
请阅读 https://github.com/hjdiandian1-ops/antigravity-setup 仓库的 AGENTS.md，帮我配置本机 Antigravity（先让我选择 0 或 1-8 配置项）。
```

Agent 会读取仓库中的 `AGENTS.md`，自动备份并安全合并本地配置文件，对官方插件弹出可视化安装卡片，并按平台安全引导安装 Context Viewer。

---

### 方式二：终端单行一键命令

#### Windows (PowerShell 5.1 / PowerShell 7+)

**一键全装 1-8（最省事）：**

```powershell
$env:AGY_SETUP_ALL="1"; irm https://raw.githubusercontent.com/hjdiandian1-ops/antigravity-setup/main/install.ps1 | iex
```

交互式选择（直接按回车默认选 `[0]` 全装，或输入如 `1,2,3`）：

```powershell
irm https://raw.githubusercontent.com/hjdiandian1-ops/antigravity-setup/main/install.ps1 | iex
```

仅安装指定模块（如 `1,2,3`）：

```powershell
$env:AGY_SETUP_MODULES="1,2,3"; irm https://raw.githubusercontent.com/hjdiandian1-ops/antigravity-setup/main/install.ps1 | iex
```

#### macOS / Linux (Bash)

**一键全装 1-8（最省事）：**

```bash
curl -fsSL https://raw.githubusercontent.com/hjdiandian1-ops/antigravity-setup/main/install.sh | bash -s -- --all
```

交互式选择（直接按回车默认选 `[0]` 全装，或输入如 `1,2,3`）：

```bash
curl -fsSL https://raw.githubusercontent.com/hjdiandian1-ops/antigravity-setup/main/install.sh | bash
```

仅安装指定模块（如 `1,2,3`）：

```bash
curl -fsSL https://raw.githubusercontent.com/hjdiandian1-ops/antigravity-setup/main/install.sh | bash -s -- --modules 1,2,3
```

---

### 方式三：Git Clone 本地安装与常用参数

```bash
git clone https://github.com/hjdiandian1-ops/antigravity-setup.git
cd antigravity-setup
```

**Windows:**

```powershell
.\install.ps1                       # 交互式菜单
.\install.ps1 -All                  # 一键安装全部 1-8 项
.\install.ps1 -Modules "1,2,3"      # 按需组合安装
.\install.ps1 -All -DryRun          # 预演模式，不修改任何文件
.\install.ps1 -All -SkipPlugins     # 仅部署文件与 config.json，跳过插件 CLI
```

**macOS / Linux:**

```bash
bash install.sh                     # 交互式菜单
bash install.sh --all               # 一键安装全部 1-8 项
bash install.sh --modules 1,2,3     # 按需组合安装
bash install.sh --all --dry-run     # 预演模式，不修改任何文件
bash install.sh --all --skip-plugins
```

**安全与备份机制：**
- 覆盖任何已存在的目标文件前，会自动将原文件备份至 `~/.gemini/config/.backups/<时间戳>/`。
- 合并 `config.json` 时采用临时文件原子替换（Unix 下自动设为 `0600` 权限），完整保留新设备原有的 `plugins`、`sidecars` 及不在白名单中的设备专属字段。
- `mcp_config.json` 仅在不存在或为空白时写入空模板，不会覆盖新设备已有的 MCP 服务配置。

---

## 可选进阶：迁移 Claude Code / Cursor / Codex / Gemini CLI 已有配置

如果新设备此前还使用过 Claude Code、Cursor、Codex 或 Gemini CLI，可直接将下面这段提示词粘贴到 Antigravity 对话框，调用内置的 `migrate-agent-settings` 迁移技能安全合并为独立插件（可随时整体开关或删除，且不触碰原工具文件）：

```text
请调用内置的 migrate-agent-settings 迁移技能，扫描我电脑里 Claude Code、Cursor、Codex 和 Gemini CLI 现有的 MCP 服务器、技能（Skills）、斜杠命令、子 Agent 和规则文件，准备将它们合并迁移成一个新的反重力独立插件。

要求：
1. 第一步先只做只读扫描，把发现的配置清单以及将跳过的内容汇总给我确认，等我确认后再执行写入；
2. 绝对不要修改、移动或删除原工具的任何源文件；
3. 对话中严禁明文打印任何 API Key、Token 等敏感凭据。
```

---

## 日常维护：从本机脱敏导出与隐私扫描

当你在主力机更新了规则或通用偏好，需要回写到本仓库并提交到 GitHub 时，请使用仓库自带的白名单导出脚本（不要手动复制整个 `~/.gemini/config`）：

```powershell
# Windows: 仅按 manifest.json 白名单导出规则与 8 项 userSettings，并自动跑隐私扫描
.\scripts\sync-from-local.ps1

# 单独执行隐私与密钥静态扫描
.\scripts\check-privacy.ps1
```

```bash
# macOS / Linux
bash scripts/sync-from-local.sh
bash scripts/check-privacy.sh
```

---

## Fork / 自定义为你的专属仓库

1. 在 GitHub 新建或 Fork 本仓库。
2. 全局替换 `hjdiandian1-ops/antigravity-setup` 为你的 `<用户名>/<仓库名>`（涉及 `README.md`、`manifest.json`、`install.ps1`、`install.sh`）。
3. 提交前务必运行 `check-privacy.ps1`（或 `check-privacy.sh`）确认无个人路径或密钥泄露。
