#!/usr/bin/env bash
set -euo pipefail

# 静态隐私与密钥泄露扫描脚本 (macOS / Linux)

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCAN_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

while [ $# -gt 0 ]; do
  case "$1" in
    --path)
      [ $# -ge 2 ] || { echo "[ERR] --path 缺少参数" >&2; exit 1; }
      SCAN_ROOT="$2"
      shift 2
      ;;
    -h|--help)
      echo "用法: check-privacy.sh [--path <dir>]"
      exit 0
      ;;
    *)
      echo "[ERR] 未知参数: $1" >&2
      exit 1
      ;;
  esac
done

if [ ! -d "$SCAN_ROOT" ]; then
  echo "[ERR] 扫描路径不存在: $SCAN_ROOT" >&2
  exit 1
fi

PY_BIN=""
if command -v python3 >/dev/null 2>&1 && python3 -c "import os,re,sys" >/dev/null 2>&1; then
  PY_BIN="python3"
elif command -v python >/dev/null 2>&1 && python -c "import os,re,sys" >/dev/null 2>&1; then
  PY_BIN="python"
fi

if [ -n "$PY_BIN" ]; then
  "$PY_BIN" - "$SCAN_ROOT" <<'PYEOF'
import os, re, sys

scan_root = os.path.abspath(sys.argv[1])
findings = []

sensitive_file_res = [
    re.compile(r'^\.env(\..+)?$', re.I),
    re.compile(r'\.(pem|key|secret|db|sqlite|sqlite3)$', re.I),
    re.compile(r'(secret|credential)', re.I),
    re.compile(r'^installation_id$', re.I),
]

content_rules = [
    ("Google API Key", re.compile(r'AIza[0-9A-Za-z_-]{30,}')),
    ("GitHub Token", re.compile(r'(ghp|gho|ghu|ghs|ghr)_[0-9A-Za-z]{20,}|github_pat_[0-9A-Za-z_]{20,}')),
    ("Generic sk- Secret Key", re.compile(r'\bsk-[0-9A-Za-z_-]{20,}')),
    ("AWS Access Key", re.compile(r'AKIA[0-9A-Z]{16}')),
    ("PEM Private Key", re.compile(r'-----BEGIN [A-Z ]*PRIVATE KEY-----')),
    ("Bearer Token", re.compile(r'Bearer\s+[0-9A-Za-z._-]{24,}')),
    ("Device or Excluded Identifier", re.compile(r'(remoteControlHostname|installation_id|projectId|xyq-|Doubao|pippit|context-meter)')),
]

path_re = re.compile(r'(?:[A-Za-z]:[\\/]Users[\\/]|/Users/|/home/)([A-Za-z0-9._-]+)')
email_re = re.compile(r'[A-Za-z0-9._%+-]+@([A-Za-z0-9.-]+\.[A-Za-z]{2,})')
placeholder_users = {'user', 'username', 'your-user', 'your_user', 'placeholder', 'example', 'demo-user'}
allowed_emails = {'example.com', 'example.org', 'users.noreply.github.com'}

checked = 0
for root, dirs, files in os.walk(scan_root):
    dirs[:] = [d for d in dirs if d not in ('.git', '.backups')]
    for name in files:
        full = os.path.join(root, name)
        rel = os.path.relpath(full, scan_root).replace('\\', '/')
        if rel in ('scripts/check-privacy.ps1', 'scripts/check-privacy.sh'):
            continue
        checked += 1
        for rx in sensitive_file_res:
            if rx.search(name):
                findings.append(f"{rel}:0 [敏感文件名]")
                break
        if os.path.getsize(full) > 2 * 1024 * 1024:
            continue
        try:
            with open(full, 'r', encoding='utf-8') as f:
                lines = f.readlines()
        except UnicodeDecodeError:
            continue
        for idx, line in enumerate(lines, 1):
            for rname, rx in content_rules:
                if rx.search(line):
                    findings.append(f"{rel}:{idx} [{rname}]")
            for m in path_re.finditer(line):
                if m.group(1).lower() not in placeholder_users:
                    findings.append(f"{rel}:{idx} [本机绝对用户路径]")
            for m in email_re.finditer(line):
                if m.group(1).lower() not in allowed_emails:
                    findings.append(f"{rel}:{idx} [疑似真实邮箱地址]")

if findings:
    print(f"[FAIL] 隐私扫描发现 {len(findings)} 处风险：", file=sys.stderr)
    for item in findings:
        print(f"  - {item}", file=sys.stderr)
    sys.exit(1)

print(f"[PASS] 隐私与密钥静态扫描通过，未发现敏感信息 ({checked} 个文件已检查)。")
PYEOF
  exit $?
fi

# 无 python3 时的 grep 基础兜底扫描
FAIL=0
while IFS= read -r file; do
  rel="${file#${SCAN_ROOT}/}"
  case "$rel" in
    scripts/check-privacy.ps1|scripts/check-privacy.sh) continue ;;
  esac
  if grep -nE 'AIza[0-9A-Za-z_-]{30,}|(ghp|gho|ghu|ghs|ghr)_[0-9A-Za-z]{20,}|github_pat_[0-9A-Za-z_]{20,}|AKIA[0-9A-Z]{16}|-----BEGIN [A-Z ]*PRIVATE KEY-----|remoteControlHostname|installation_id|projectId|xyq-|Doubao|pippit|context-meter' "$file" >/dev/null 2>&1; then
    echo "[FAIL] $rel 命中敏感模式" >&2
    FAIL=1
  fi
done < <(find "$SCAN_ROOT" -type f ! -path '*/.git/*' ! -path '*/.backups/*')

[ "$FAIL" -eq 0 ] || exit 1
echo "[PASS] 隐私与密钥静态扫描通过。"
