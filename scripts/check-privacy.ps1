<#
.SYNOPSIS
    静态隐私与密钥泄露扫描脚本，防止个人路径、设备标识或密钥被提交到公开仓库。
#>
[CmdletBinding()]
param(
    [string]$Path = (Split-Path -Parent $PSScriptRoot)
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$scanRoot = [System.IO.Path]::GetFullPath($Path)
if (-not (Test-Path -LiteralPath $scanRoot)) {
    Write-Host "[ERR]  扫描路径不存在: $scanRoot" -ForegroundColor Red
    exit 1
}

$findings = New-Object System.Collections.Generic.List[string]

$sensitiveFilePatterns = @(
    '^\.env(\..+)?$',
    '\.pem$',
    '\.key$',
    '\.secret$',
    'secret',
    'credential',
    '^installation_id$',
    '\.db$',
    '\.sqlite3?$'
)

$placeholderUsers = @('user', 'username', 'your-user', 'your_user', 'placeholder', 'example', 'demo-user')
$allowedEmails = @('example.com', 'example.org', 'users.noreply.github.com')

$contentRules = @(
    @{ Name = 'Google API Key'; Pattern = 'AIza[0-9A-Za-z_-]{30,}' },
    @{ Name = 'GitHub Token'; Pattern = '(ghp|gho|ghu|ghs|ghr)_[0-9A-Za-z]{20,}|github_pat_[0-9A-Za-z_]{20,}' },
    @{ Name = 'Generic sk- Secret Key'; Pattern = '\bsk-[0-9A-Za-z_-]{20,}' },
    @{ Name = 'AWS Access Key'; Pattern = 'AKIA[0-9A-Z]{16}' },
    @{ Name = 'PEM Private Key'; Pattern = '-----BEGIN [A-Z ]*PRIVATE KEY-----' },
    @{ Name = 'Bearer Token'; Pattern = 'Bearer\s+[0-9A-Za-z._-]{24,}' },
    @{ Name = 'Device or Excluded Identifier'; Pattern = '(remoteControlHostname|installation_id|projectId|xyq-|Doubao|pippit|context-meter)' }
)

$allFiles = Get-ChildItem -LiteralPath $scanRoot -Recurse -File -Force | Where-Object {
    $full = $_.FullName
    if ($full -match '([\\/])\.git([\\/]|$)') { return $false }
    if ($full -match '([\\/])\.backups([\\/]|$)') { return $false }
    if ($full -match '([\\/])scripts([\\/])check-privacy\.(ps1|sh)$') { return $false }
    return $true
}

foreach ($file in $allFiles) {
    $rel = $file.FullName.Substring($scanRoot.Length).TrimStart('\', '/')
    $fname = $file.Name

    foreach ($fp in $sensitiveFilePatterns) {
        if ($fname -imatch $fp) {
            $findings.Add("${rel}:0 [敏感文件名] 命中规则 '$fp'")
        }
    }

    # 跳过较大二进制文件检查
    if ($file.Length -gt 2MB) { continue }

    $lines = [System.IO.File]::ReadAllLines($file.FullName, [System.Text.Encoding]::UTF8)
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $lineNum = $i + 1
        $line = $lines[$i]

        foreach ($rule in $contentRules) {
            if ($line -match $rule.Pattern) {
                $findings.Add("${rel}:${lineNum} [$($rule.Name)]")
            }
        }

        # 检查绝对用户路径 (Windows / macOS / Linux)
        foreach ($m in ([regex]::Matches($line, '(?:[A-Za-z]:[\\/]Users[\\/]|/Users/|/home/)([A-Za-z0-9._-]+)'))) {
            $u = $m.Groups[1].Value.ToLowerInvariant()
            if ($u -notin $placeholderUsers) {
                $findings.Add("${rel}:${lineNum} [本机绝对用户路径]")
            }
        }

        # 检查真实邮箱地址
        foreach ($m in ([regex]::Matches($line, '[A-Za-z0-9._%+-]+@([A-Za-z0-9.-]+\.[A-Za-z]{2,})'))) {
            $domain = $m.Groups[1].Value.ToLowerInvariant()
            if ($domain -notin $allowedEmails) {
                $findings.Add("${rel}:${lineNum} [疑似真实邮箱地址]")
            }
        }
    }
}

if ($findings.Count -gt 0) {
    Write-Host "[FAIL] 隐私扫描发现 $($findings.Count) 处风险，请清理后再提交：" -ForegroundColor Red
    foreach ($f in $findings) {
        Write-Host "  - $f" -ForegroundColor Red
    }
    exit 1
}

Write-Host "[PASS] 隐私与密钥静态扫描通过，未发现敏感信息 ($($allFiles.Count) 个文件已检查)。" -ForegroundColor Green
exit 0
