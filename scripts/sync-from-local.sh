#!/usr/bin/env bash
set -euo pipefail

# 从本机 ~/.gemini/config 按白名单脱敏导出配置到仓库，并自动执行隐私扫描

SOURCE_DIR="$HOME/.gemini/config"
DRY_RUN="0"
SKIP_PRIVACY="0"

while [ $# -gt 0 ]; do
  case "$1" in
    --source-dir)
      [ $# -ge 2 ] || { echo "[ERR] --source-dir 缺少参数" >&2; exit 1; }
      SOURCE_DIR="$2"
      shift 2
      ;;
    --dry-run)
      DRY_RUN="1"
      shift
      ;;
    --skip-privacy-check)
      SKIP_PRIVACY="1"
      shift
      ;;
    -h|--help)
      echo "用法: sync-from-local.sh [--source-dir <dir>] [--dry-run] [--skip-privacy-check]"
      exit 0
      ;;
    *)
      echo "[ERR] 未知参数: $1" >&2
      exit 1
      ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
MANIFEST="${REPO_ROOT}/manifest.json"

echo "[INFO] 源配置目录: $SOURCE_DIR"

for pair in \
  "rules/chinese-language.md:config/rules/chinese-language.md" \
  "rules/global-rules.md:config/rules/global-rules.md" \
  "rules/html-preview.md:config/rules/html-preview.md"
do
  src_rel="${pair%%:*}"
  dst_rel="${pair##*:}"
  src_file="${SOURCE_DIR}/${src_rel}"
  dst_file="${REPO_ROOT}/${dst_rel}"
  if [ -f "$src_file" ]; then
    if [ "$DRY_RUN" = "1" ]; then
      echo "[DryRun] 将同步规则: $src_rel -> $dst_rel"
    else
      mkdir -p "$(dirname "$dst_file")"
      tr -d '\r' < "$src_file" > "$dst_file"
      echo "[OK]   已同步规则: $dst_rel"
    fi
  else
    echo "[WARN] 本机未找到规则文件，跳过: $src_file"
  fi
done

SRC_CFG="${SOURCE_DIR}/config.json"
DST_SETTINGS="${REPO_ROOT}/config/settings/user-settings.json"
if [ -f "$SRC_CFG" ]; then
  if [ "$DRY_RUN" = "1" ]; then
    echo "[DryRun] 将按 manifest.json 白名单脱敏导出 userSettings -> config/settings/user-settings.json"
  else
    PY_BIN=""
    if command -v python3 >/dev/null 2>&1 && python3 -c "import json,sys" >/dev/null 2>&1; then
      PY_BIN="python3"
    elif command -v python >/dev/null 2>&1 && python -c "import json,sys" >/dev/null 2>&1; then
      PY_BIN="python"
    else
      echo "[ERR] 导出 userSettings 需要可用的 python3/python" >&2
      exit 1
    fi
    "$PY_BIN" - "$MANIFEST" "$SRC_CFG" "$DST_SETTINGS" <<'PYEOF'
import json, os, sys

manifest_path, src_cfg, dst_settings = sys.argv[1], sys.argv[2], sys.argv[3]
with open(manifest_path, "r", encoding="utf-8") as f:
    manifest = json.load(f)
with open(src_cfg, "r", encoding="utf-8") as f:
    cfg = json.load(f)

whitelist = sorted(manifest.get("userSettingsWhitelist", []))
us = cfg.get("userSettings", {})
if not isinstance(us, dict):
    us = {}

exported = {k: us[k] for k in whitelist if k in us}
os.makedirs(os.path.dirname(dst_settings), exist_ok=True)
with open(dst_settings, "w", encoding="utf-8", newline="\n") as f:
    json.dump(exported, f, indent=2, ensure_ascii=False)
    f.write("\n")
print(f"[OK]   已按白名单脱敏导出 userSettings ({len(exported)} 项): config/settings/user-settings.json")
PYEOF
  fi
else
  echo "[WARN] 本机未找到 config.json，跳过 userSettings 导出: $SRC_CFG"
fi

if [ "$SKIP_PRIVACY" != "1" ] && [ "$DRY_RUN" != "1" ]; then
  if [ -x "${SCRIPT_DIR}/check-privacy.sh" ] || [ -f "${SCRIPT_DIR}/check-privacy.sh" ]; then
    echo "[INFO] 自动执行隐私与密钥扫描..."
    bash "${SCRIPT_DIR}/check-privacy.sh" --path "$REPO_ROOT"
  fi
fi
