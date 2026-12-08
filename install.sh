#!/usr/bin/env bash
set -euo pipefail

# Antigravity 跨平台一键配置安装脚本 (macOS Bash 3.2+ / Linux Bash)

MODULES="${AGY_SETUP_MODULES:-}"
ALL_FLAG="${AGY_SETUP_ALL:-0}"
DRY_RUN="${AGY_SETUP_DRY_RUN:-0}"
TARGET_DIR="${AGY_SETUP_TARGET_DIR:-$HOME/.gemini/config}"
REPO="${AGY_SETUP_REPO:-hjdiandian1-ops/antigravity-setup}"
REF="${AGY_SETUP_REF:-main}"
SKIP_PLUGINS="${AGY_SETUP_SKIP_PLUGINS:-0}"
NO_BACKUP="${AGY_SETUP_NO_BACKUP:-0}"

TEMP_SOURCE_DIR=""

cleanup() {
  if [ -n "$TEMP_SOURCE_DIR" ] && [ -d "$TEMP_SOURCE_DIR" ]; then
    rm -rf "$TEMP_SOURCE_DIR"
  fi
}
trap cleanup EXIT

info()  { printf '\033[36m[INFO]\033[0m %s\n' "$1"; }
ok()    { printf '\033[32m[OK]\033[0m   %s\n' "$1"; }
warn()  { printf '\033[33m[WARN]\033[0m %s\n' "$1"; }
err()   { printf '\033[31m[ERR]\033[0m  %s\n' "$1" >&2; }

usage() {
  cat <<'EOF'
用法: install.sh [选项]

选项:
  --modules <list>      指定要安装的模块编号，如 "0"(全选)、"1,2,3" 或 "all"
  --all                 安装全部 1-8 模块
  --dry-run             仅预演，不修改任何目标文件
  --target-dir <dir>    指定目标配置目录 (默认: ~/.gemini/config)
  --repo <owner/repo>   远程模式 GitHub 仓库 (默认读取 AGY_SETUP_REPO)
  --ref <branch/tag>    远程模式分支或标签 (默认: main)
  --skip-plugins        跳过调用 agy CLI 安装/启用插件
  --no-backup           覆盖文件前不生成备份
  -h, --help            显示帮助信息
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --modules)
      [ $# -ge 2 ] || { err "--modules 缺少参数"; exit 1; }
      MODULES="$2"
      shift 2
      ;;
    --all)
      ALL_FLAG="1"
      shift
      ;;
    --dry-run)
      DRY_RUN="1"
      shift
      ;;
    --target-dir)
      [ $# -ge 2 ] || { err "--target-dir 缺少参数"; exit 1; }
      TARGET_DIR="$2"
      shift 2
      ;;
    --repo)
      [ $# -ge 2 ] || { err "--repo 缺少参数"; exit 1; }
      REPO="$2"
      shift 2
      ;;
    --ref)
      [ $# -ge 2 ] || { err "--ref 缺少参数"; exit 1; }
      REF="$2"
      shift 2
      ;;
    --skip-plugins)
      SKIP_PLUGINS="1"
      shift
      ;;
    --no-backup)
      NO_BACKUP="1"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      err "未知参数: $1"
      usage
      exit 1
      ;;
  esac
done

download_file() {
  local rel_path="$1"
  local dest_path="$2"
  local url="https://raw.githubusercontent.com/${REPO}/${REF}/${rel_path}"
  mkdir -p "$(dirname "$dest_path")"
  local attempt=1
  while [ "$attempt" -le 3 ]; do
    if command -v curl >/dev/null 2>&1; then
      if curl -fsSL --connect-timeout 15 "$url" -o "$dest_path"; then
        return 0
      fi
    elif command -v wget >/dev/null 2>&1; then
      if wget -qO "$dest_path" "$url"; then
        return 0
      fi
    else
      err "远程下载需要 curl 或 wget，请先安装其中之一。"
      exit 1
    fi
    if [ "$attempt" -eq 3 ]; then
      err "下载失败: $url"
      return 1
    fi
    warn "下载失败 (第 ${attempt}/3 次)，即将重试: $rel_path"
    sleep "$attempt"
    attempt=$((attempt + 1))
  done
}

SCRIPT_DIR=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi

IS_REMOTE="1"
SOURCE_ROOT=""
if [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/manifest.json" ]; then
  IS_REMOTE="0"
  SOURCE_ROOT="$SCRIPT_DIR"
else
  case "$REPO" in
    *"<YOUR_GITHUB_USERNAME>"*)
      err "远程执行模式未指定有效的 GitHub 仓库地址。"
      err "请设置 AGY_SETUP_REPO='你的用户名/antigravity-setup' 或通过 --repo 传入，或先 git clone 到本地运行。"
      exit 1
      ;;
  esac
  TEMP_SOURCE_DIR="$(mktemp -d 2>/dev/null || mktemp -d -t 'agy-setup')"
  SOURCE_ROOT="$TEMP_SOURCE_DIR"
  info "远程模式: 从 ${REPO} (${REF}) 拉取 manifest.json..."
  download_file "manifest.json" "${SOURCE_ROOT}/manifest.json"
fi

ensure_source_file() {
  local rel_path="$1"
  local full_path="${SOURCE_ROOT}/${rel_path}"
  if [ "$IS_REMOTE" = "1" ] && [ ! -f "$full_path" ]; then
    info "下载文件: $rel_path"
    download_file "$rel_path" "$full_path"
  fi
  if [ ! -f "$full_path" ]; then
    err "找不到源文件: $full_path"
    exit 1
  fi
}

parse_selection() {
  local raw="$1"
  local lower
  lower="$(printf '%s' "$raw" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')"
  if [ -z "$lower" ]; then
    return 1
  fi
  if [ "$lower" = "all" ] || [ "$lower" = "0" ]; then
    printf '1 2 3 4 5 6 7 8\n'
    return 0
  fi
  local normalized
  normalized="$(printf '%s' "$raw" | tr ',;' '  ')"
  local out=""
  local tok
  for tok in $normalized; do
    case "$tok" in
      0)
        printf '1 2 3 4 5 6 7 8\n'
        return 0
        ;;
      1|2|3|4|5|6|7|8)
        case " $out " in
          *" $tok "*) ;;
          *) out="${out}${out:+ }$tok" ;;
        esac
        ;;
      *)
        err "无效的模块编号: '$tok'（仅支持 0、1-8 或 all）"
        return 1
        ;;
    esac
  done
  [ -n "$out" ] || return 1
  printf '%s\n' "$out"
}

SELECTED_LIST=""
if [ "$ALL_FLAG" = "1" ]; then
  SELECTED_LIST="1 2 3 4 5 6 7 8"
elif [ -n "$MODULES" ]; then
  SELECTED_LIST="$(parse_selection "$MODULES")"
else
  printf '\n================ Antigravity 一键配置安装 ================\n'
  printf '目标配置目录: %s\n' "$TARGET_DIR"
  printf '请选择要安装的配置项（直接回车或输入 0/all 全选，也可输入如 1,2,3）：\n'
  printf '  [0] 以上全都要（推荐，一键安装全部 1-8 项）\n'
  printf '  [1] 全局中文语言规范 Rule\n'
  printf '  [2] 通用工程与安全规范 Rule\n'
  printf '  [3] 用户偏好 userSettings（深度合并，保留已有键）\n'
  printf '  [4] 官方插件 Chrome DevTools\n'
  printf '  [5] 官方插件 Gemini API\n'
  printf '  [6] 内置 Swarm 开关与全局 MCP 模板\n'
  printf '  [7] Antigravity Context Viewer (AGY-Context 上下文监控)\n'
  printf '  [8] HTML 侧边栏直接渲染规范 Rule\n'
  printf '==========================================================\n'

  if [ ! -r /dev/tty ] && [ ! -t 0 ]; then
    err "当前非交互终端，无法读取菜单输入。请追加 --all 或 --modules 1,2,3 参数。"
    exit 1
  fi

  while true; do
    printf '请输入选择 [直接回车默认全选 0，或输入 1,2,3，输入 q 退出]: '
    if [ -r /dev/tty ]; then
      IFS= read -r answer </dev/tty
    else
      IFS= read -r answer
    fi
    answer_trim="$(printf '%s' "$answer" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')"
    if [ "$answer_trim" = "q" ]; then
      warn "已取消安装。"
      exit 0
    fi
    if [ -z "$answer_trim" ]; then
      SELECTED_LIST="1 2 3 4 5 6 7 8"
      break
    fi
    if SELECTED_LIST="$(parse_selection "$answer")"; then
      break
    fi
  done
fi

if [ "$DRY_RUN" = "1" ]; then
  warn "当前为 DryRun 预演模式，不会写入或修改任何目标文件。"
fi
info "已选择模块: $SELECTED_LIST"

TIMESTAMP="$(date '+%Y%m%d-%H%M%S')"
BACKUP_ROOT="${TARGET_DIR}/.backups/${TIMESTAMP}"
HAS_BACKUP="0"
TOUCHED_USER_SETTINGS="0"
SUMMARY_ITEMS=""
MANUAL_HINTS=""

NL='
'

append_summary() {
  if [ -z "$SUMMARY_ITEMS" ]; then
    SUMMARY_ITEMS="  * $1"
  else
    SUMMARY_ITEMS="${SUMMARY_ITEMS}${NL}  * $1"
  fi
}

append_hint() {
  if [ -z "$MANUAL_HINTS" ]; then
    MANUAL_HINTS="  - $1"
  else
    MANUAL_HINTS="${MANUAL_HINTS}${NL}  - $1"
  fi
}

backup_file() {
  local file_path="$1"
  local rel_path="$2"
  if [ "$DRY_RUN" = "1" ] || [ "$NO_BACKUP" = "1" ]; then
    return 0
  fi
  if [ -f "$file_path" ]; then
    local dest="${BACKUP_ROOT}/${rel_path}"
    mkdir -p "$(dirname "$dest")"
    cp -p "$file_path" "$dest"
    HAS_BACKUP="1"
  fi
}

deploy_file() {
  local rel_src="$1"
  local rel_dst="$2"
  local label="$3"
  ensure_source_file "$rel_src"
  local dst="${TARGET_DIR}/${rel_dst}"
  if [ "$DRY_RUN" = "1" ]; then
    info "[DryRun] 将部署文件: $dst"
    append_summary "$label (DryRun)"
    return 0
  fi
  backup_file "$dst" "$rel_dst"
  mkdir -p "$(dirname "$dst")"
  tr -d '\r' < "${SOURCE_ROOT}/${rel_src}" > "$dst"
  ok "已部署: $dst"
  append_summary "$label -> $dst"
}

find_python() {
  if command -v python3 >/dev/null 2>&1 && python3 -c "import json,sys" >/dev/null 2>&1; then
    printf 'python3\n'
    return 0
  fi
  if command -v python >/dev/null 2>&1 && python -c "import json,sys" >/dev/null 2>&1; then
    printf 'python\n'
    return 0
  fi
  return 1
}

merge_user_settings_json() {
  local config_file="$1"
  local template_file="$2"
  local tmp_out="${config_file}.tmp.$$"
  local py_bin=""
  py_bin="$(find_python || true)"

  if [ -n "$py_bin" ]; then
    "$py_bin" - "$config_file" "$template_file" "$tmp_out" <<'PYEOF'
import json, os, sys

cfg_path, tpl_path, out_path = sys.argv[1], sys.argv[2], sys.argv[3]
with open(tpl_path, "r", encoding="utf-8") as f:
    tpl = json.load(f)

cfg = {}
if os.path.exists(cfg_path):
    with open(cfg_path, "r", encoding="utf-8") as f:
        raw = f.read()
    if raw.strip():
        cfg = json.loads(raw)
        if not isinstance(cfg, dict):
            raise ValueError("config.json 根节点必须为 JSON 对象")

us = cfg.get("userSettings")
if not isinstance(us, dict):
    us = {}
for k, v in tpl.items():
    us[k] = v
cfg["userSettings"] = us

with open(out_path, "w", encoding="utf-8", newline="\n") as f:
    json.dump(cfg, f, indent=2, ensure_ascii=False)
    f.write("\n")
PYEOF
  elif command -v node >/dev/null 2>&1; then
    node - "$config_file" "$template_file" "$tmp_out" <<'JSEOF'
const fs = require("fs");
const [cfgPath, tplPath, outPath] = process.argv.slice(2);
const tpl = JSON.parse(fs.readFileSync(tplPath, "utf8"));
let cfg = {};
if (fs.existsSync(cfgPath)) {
  const raw = fs.readFileSync(cfgPath, "utf8");
  if (raw.trim()) {
    cfg = JSON.parse(raw);
    if (!cfg || typeof cfg !== "object" || Array.isArray(cfg)) {
      throw new Error("config.json 根节点必须为 JSON 对象");
    }
  }
}
if (!cfg.userSettings || typeof cfg.userSettings !== "object" || Array.isArray(cfg.userSettings)) {
  cfg.userSettings = {};
}
for (const [k, v] of Object.entries(tpl)) {
  cfg.userSettings[k] = v;
}
fs.writeFileSync(outPath, JSON.stringify(cfg, null, 2) + "\n", "utf8");
JSEOF
  elif command -v jq >/dev/null 2>&1; then
    if [ -f "$config_file" ] && [ -s "$config_file" ]; then
      jq --slurpfile tpl "$template_file" '.userSettings = ((.userSettings // {}) + $tpl[0])' "$config_file" > "$tmp_out"
    else
      jq --slurpfile tpl "$template_file" '{userSettings: $tpl[0]}' <<< '{}' > "$tmp_out"
    fi
  else
    err "合并 config.json 需要 python3、node 或 jq，请先安装其中之一。"
    exit 1
  fi

  mv "$tmp_out" "$config_file"
  chmod 600 "$config_file" 2>/dev/null || true
}

enable_swarm_in_config_json() {
  local config_file="$1"
  local tmp_out="${config_file}.tmp.$$"
  local py_bin=""
  py_bin="$(find_python || true)"

  if [ -n "$py_bin" ]; then
    "$py_bin" - "$config_file" "$tmp_out" <<'PYEOF'
import json, os, sys

cfg_path, out_path = sys.argv[1], sys.argv[2]
cfg = {}
if os.path.exists(cfg_path):
    with open(cfg_path, "r", encoding="utf-8") as f:
        raw = f.read()
    if raw.strip():
        cfg = json.loads(raw)
        if not isinstance(cfg, dict):
            raise ValueError("config.json 根节点必须为 JSON 对象")

plugins = cfg.get("plugins")
if not isinstance(plugins, dict):
    plugins = {}
swarm = plugins.get("swarm")
if not isinstance(swarm, dict):
    swarm = {}
swarm["enabled"] = True
plugins["swarm"] = swarm
cfg["plugins"] = plugins

with open(out_path, "w", encoding="utf-8", newline="\n") as f:
    json.dump(cfg, f, indent=2, ensure_ascii=False)
    f.write("\n")
PYEOF
  elif command -v node >/dev/null 2>&1; then
    node - "$config_file" "$tmp_out" <<'JSEOF'
const fs = require("fs");
const [cfgPath, outPath] = process.argv.slice(2);
let cfg = {};
if (fs.existsSync(cfgPath)) {
  const raw = fs.readFileSync(cfgPath, "utf8");
  if (raw.trim()) {
    cfg = JSON.parse(raw);
  }
}
if (!cfg.plugins || typeof cfg.plugins !== "object" || Array.isArray(cfg.plugins)) cfg.plugins = {};
if (!cfg.plugins.swarm || typeof cfg.plugins.swarm !== "object" || Array.isArray(cfg.plugins.swarm)) cfg.plugins.swarm = {};
cfg.plugins.swarm.enabled = true;
fs.writeFileSync(outPath, JSON.stringify(cfg, null, 2) + "\n", "utf8");
JSEOF
  elif command -v jq >/dev/null 2>&1; then
    if [ -f "$config_file" ] && [ -s "$config_file" ]; then
      jq '.plugins.swarm.enabled = true' "$config_file" > "$tmp_out"
    else
      printf '{\n  "plugins": {\n    "swarm": {\n      "enabled": true\n    }\n  }\n}\n' > "$tmp_out"
    fi
  else
    err "修改 config.json 需要 python3、node 或 jq，请先安装其中之一。"
    exit 1
  fi

  mv "$tmp_out" "$config_file"
  chmod 600 "$config_file" 2>/dev/null || true
}

if [ "$DRY_RUN" != "1" ]; then
  mkdir -p "$TARGET_DIR"
fi

for id in $SELECTED_LIST; do
  case "$id" in
    1)
      info "处理模块 [1] 全局中文语言规范 Rule..."
      deploy_file "config/rules/chinese-language.md" "rules/chinese-language.md" "[1] 全局中文语言规范 Rule"
      ;;
    2)
      info "处理模块 [2] 通用工程与安全规范 Rule..."
      deploy_file "config/rules/global-rules.md" "rules/global-rules.md" "[2] 通用工程与安全规范 Rule"
      ;;
    3)
      info "处理模块 [3] 用户偏好 userSettings..."
      ensure_source_file "config/settings/user-settings.json"
      CFG_PATH="${TARGET_DIR}/config.json"
      if [ "$DRY_RUN" = "1" ]; then
        info "[DryRun] 将深度合并 userSettings 到: $CFG_PATH"
        append_summary "[3] 用户偏好 userSettings (DryRun)"
      else
        backup_file "$CFG_PATH" "config.json"
        merge_user_settings_json "$CFG_PATH" "${SOURCE_ROOT}/config/settings/user-settings.json"
        TOUCHED_USER_SETTINGS="1"
        ok "已深度合并 userSettings 到: $CFG_PATH"
        append_summary "[3] 用户偏好 userSettings -> $CFG_PATH"
      fi
      ;;
    4)
      info "处理模块 [4] 官方插件 Chrome DevTools..."
      CLI_TARGET="chrome-devtools-plugin@antigravity-plugins-official"
      CATALOG_ID="antigravity-plugins-official/plugin/chrome-devtools-plugin"
      if [ "$SKIP_PLUGINS" = "1" ]; then
        warn "已指定 --skip-plugins，跳过安装插件 $CLI_TARGET"
        append_hint "插件 Chrome DevTools: 在客户端通过 catalog-id '$CATALOG_ID' 安装，或运行 'agy plugin install $CLI_TARGET'"
      elif [ "$DRY_RUN" = "1" ]; then
        info "[DryRun] 将调用 agy plugin install $CLI_TARGET"
        append_summary "[4] 官方插件 Chrome DevTools (DryRun)"
      elif command -v agy >/dev/null 2>&1; then
        if agy plugin install "$CLI_TARGET"; then
          ok "插件安装完成: $CLI_TARGET"
          append_summary "[4] 官方插件 Chrome DevTools"
        else
          warn "agy plugin install 失败，请在客户端手动安装 ($CATALOG_ID)"
          append_hint "插件 Chrome DevTools: 请在 Antigravity 中手动安装 (catalog-id: $CATALOG_ID)"
        fi
      else
        warn "未检测到 agy 命令，跳过 CLI 自动安装 $CLI_TARGET"
        append_hint "插件 Chrome DevTools: 请在 Antigravity 客户端一键安装 (catalog-id: $CATALOG_ID)"
      fi
      ;;
    5)
      info "处理模块 [5] 官方插件 Gemini API..."
      CLI_TARGET="gemini-api@antigravity-plugins-official"
      CATALOG_ID="antigravity-plugins-official/plugin/gemini-api"
      if [ "$SKIP_PLUGINS" = "1" ]; then
        warn "已指定 --skip-plugins，跳过安装插件 $CLI_TARGET"
        append_hint "插件 Gemini API: 在客户端通过 catalog-id '$CATALOG_ID' 安装，或运行 'agy plugin install $CLI_TARGET'"
      elif [ "$DRY_RUN" = "1" ]; then
        info "[DryRun] 将调用 agy plugin install $CLI_TARGET"
        append_summary "[5] 官方插件 Gemini API (DryRun)"
      elif command -v agy >/dev/null 2>&1; then
        if agy plugin install "$CLI_TARGET"; then
          ok "插件安装完成: $CLI_TARGET"
          append_summary "[5] 官方插件 Gemini API"
        else
          warn "agy plugin install 失败，请在客户端手动安装 ($CATALOG_ID)"
          append_hint "插件 Gemini API: 请在 Antigravity 中手动安装 (catalog-id: $CATALOG_ID)"
        fi
      else
        warn "未检测到 agy 命令，跳过 CLI 自动安装 $CLI_TARGET"
        append_hint "插件 Gemini API: 请在 Antigravity 客户端一键安装 (catalog-id: $CATALOG_ID)"
      fi
      ;;
    6)
      info "处理模块 [6] 内置 Swarm 开关与全局 MCP 模板..."
      CFG_PATH="${TARGET_DIR}/config.json"
      if [ "$SKIP_PLUGINS" != "1" ] && command -v agy >/dev/null 2>&1; then
        if [ "$DRY_RUN" = "1" ]; then
          info "[DryRun] 将执行 agy plugin enable swarm"
        else
          if agy plugin enable swarm; then
            ok "已启用内置插件: swarm"
            append_summary "[6] 内置插件 swarm"
          else
            warn "agy plugin enable swarm 失败，回退写入 config.json"
            backup_file "$CFG_PATH" "config.json"
            enable_swarm_in_config_json "$CFG_PATH"
            append_summary "[6] 内置插件 swarm -> $CFG_PATH"
          fi
        fi
      else
        if [ "$DRY_RUN" = "1" ]; then
          info "[DryRun] 将在 $CFG_PATH 中启用 plugins.swarm.enabled = true"
        else
          backup_file "$CFG_PATH" "config.json"
          enable_swarm_in_config_json "$CFG_PATH"
          ok "已在 config.json 中启用内置插件: swarm"
          append_summary "[6] 内置插件 swarm -> $CFG_PATH"
        fi
      fi

      ensure_source_file "config/mcp/mcp_config.template.json"
      MCP_DST="${TARGET_DIR}/mcp_config.json"
      if [ -f "$MCP_DST" ] && grep -q '[^[:space:]]' "$MCP_DST"; then
        info "检测到已有非空 mcp_config.json，保留原配置不覆盖: $MCP_DST"
        append_summary "[6] mcp_config.json (已保留现有配置)"
      else
        if [ "$DRY_RUN" = "1" ]; then
          info "[DryRun] 将初始化 MCP 模板: $MCP_DST"
          append_summary "[6] mcp_config.json (DryRun)"
        else
          backup_file "$MCP_DST" "mcp_config.json"
          tr -d '\r' < "${SOURCE_ROOT}/config/mcp/mcp_config.template.json" > "$MCP_DST"
          ok "已初始化 MCP 模板: $MCP_DST"
          append_summary "[6] mcp_config.json -> $MCP_DST"
        fi
      fi
      ;;
    7)
      info "处理模块 [7] Antigravity Context Viewer (AGY-Context 上下文监控)..."
      CV_REPO="https://github.com/elviscjn-cjn/antigravity-context-viewer"
      TOOL_DIR="$(dirname "$TARGET_DIR")/tools/antigravity-context-viewer"
      OS_NAME="$(uname -s 2>/dev/null || echo Unknown)"
      if [ "$SKIP_PLUGINS" = "1" ]; then
        warn "已指定 --skip-plugins，跳过安装 antigravity-context-viewer"
        if [ "$OS_NAME" = "Darwin" ]; then
          append_hint "Context Viewer (macOS 推荐免改盘): git clone --depth 1 $CV_REPO \"$TOOL_DIR\" && cd \"$TOOL_DIR\" && node cli.js watch"
        else
          append_hint "Context Viewer: git clone --depth 1 $CV_REPO \"$TOOL_DIR\" && cd \"$TOOL_DIR\" && node cli.js install"
        fi
      elif [ "$DRY_RUN" = "1" ]; then
        if [ "$OS_NAME" = "Darwin" ]; then
          info "[DryRun] 将克隆 $CV_REPO 到 $TOOL_DIR 并运行 node cli.js check (macOS 推荐免改盘 watch)"
        else
          info "[DryRun] 将克隆 $CV_REPO 到 $TOOL_DIR 并运行 node cli.js install"
        fi
        append_summary "[7] Antigravity Context Viewer (DryRun)"
      elif ! command -v git >/dev/null 2>&1 || ! command -v node >/dev/null 2>&1; then
        warn "未检测到 git 或 node，跳过自动安装 antigravity-context-viewer"
        append_hint "Context Viewer (需 git 与 node): git clone --depth 1 $CV_REPO \"$TOOL_DIR\" && cd \"$TOOL_DIR\" && node cli.js check"
      else
        mkdir -p "$(dirname "$TOOL_DIR")"
        SYNC_OK="1"
        if [ -d "${TOOL_DIR}/.git" ]; then
          info "更新已有 antigravity-context-viewer: $TOOL_DIR"
          git -C "$TOOL_DIR" pull --ff-only || SYNC_OK="0"
        else
          info "克隆 $CV_REPO 到 $TOOL_DIR..."
          git clone --depth 1 "$CV_REPO" "$TOOL_DIR" || SYNC_OK="0"
        fi
        if [ "$SYNC_OK" != "1" ]; then
          warn "克隆或更新 $CV_REPO 失败"
          append_hint "Context Viewer: 手动克隆 $CV_REPO 到 \"$TOOL_DIR\" 后运行 node cli.js check"
        else
          (cd "$TOOL_DIR" && node cli.js check) || true
          if [ "$OS_NAME" = "Darwin" ]; then
            ok "已就绪 (macOS 为保护客户端签名，未自动修改 app.asar): $TOOL_DIR"
            append_summary "[7] Antigravity Context Viewer -> $TOOL_DIR (待启动 watch)"
            append_hint "Context Viewer (macOS 推荐免改盘守护): cd \"$TOOL_DIR\" && node cli.js watch（如需持久化可手动执行 node cli.js install）"
          else
            if (cd "$TOOL_DIR" && node cli.js install); then
              ok "已安装 antigravity-context-viewer: $TOOL_DIR"
              append_summary "[7] Antigravity Context Viewer -> $TOOL_DIR"
              append_hint "Context Viewer: 请完全退出所有 Antigravity 窗口并重开，随后在 \"$TOOL_DIR\" 运行 node cli.js status 验证"
            else
              warn "node cli.js install 执行失败，请手动检查"
              append_hint "Context Viewer: 进入 \"$TOOL_DIR\" 手动运行 node cli.js check 与 node cli.js install"
            fi
          fi
        fi
      fi
      ;;
    8)
      info "处理模块 [8] HTML 侧边栏直接渲染规范 Rule..."
      deploy_file "config/rules/html-preview.md" "rules/html-preview.md" "[8] HTML 侧边栏直接渲染规范 Rule"
      ;;
  esac
done

printf '\n================ 安装汇总 ================\n'
if [ -n "$SUMMARY_ITEMS" ]; then
  printf '%s\n' "$SUMMARY_ITEMS"
fi
if [ "$HAS_BACKUP" = "1" ]; then
  printf '备份目录: %s\n' "$BACKUP_ROOT"
fi
if [ -n "$MANUAL_HINTS" ]; then
  printf '后续手动操作提示:\n%s\n' "$MANUAL_HINTS"
fi
if [ "$TOUCHED_USER_SETTINGS" = "1" ] && [ "$DRY_RUN" != "1" ]; then
  warn "提示: 如 Antigravity 桌面端正在运行，建议重启客户端以使 userSettings 生效。"
fi
printf '==========================================\n'
