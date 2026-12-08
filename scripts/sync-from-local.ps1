<#
.SYNOPSIS
    从本机 ~/.gemini/config 按白名单脱敏导出配置到仓库，并自动执行隐私扫描。
#>
[CmdletBinding()]
param(
    [string]$SourceDir = (Join-Path $HOME ".gemini\config"),
    [switch]$DryRun,
    [switch]$SkipPrivacyCheck
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$manifestPath = Join-Path $repoRoot "manifest.json"
if (-not (Test-Path -LiteralPath $manifestPath)) {
    throw "找不到 manifest.json: $manifestPath"
}

$manifest = ([System.IO.File]::ReadAllText($manifestPath, [System.Text.Encoding]::UTF8)) | ConvertFrom-Json
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Write-Utf8NoBomLf {
    param([string]$Path, [string]$Text)
    $parent = Split-Path -Parent $Path
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    $norm = ($Text -replace "`r`n", "`n") -replace "`r", "`n"
    [System.IO.File]::WriteAllText($Path, $norm, $utf8NoBom)
}

Write-Host "[INFO] 源配置目录: $SourceDir" -ForegroundColor Cyan

# 1. 同步白名单规则文件
foreach ($ruleMap in @(
    @{ src = "rules\chinese-language.md"; dst = "config\rules\chinese-language.md" },
    @{ src = "rules\global-rules.md"; dst = "config\rules\global-rules.md" },
    @{ src = "rules\html-preview.md"; dst = "config\rules\html-preview.md" }
)) {
    $srcFile = Join-Path $SourceDir $ruleMap.src
    $dstFile = Join-Path $repoRoot $ruleMap.dst
    if (Test-Path -LiteralPath $srcFile) {
        if ($DryRun) {
            Write-Host "[DryRun] 将同步规则: $($ruleMap.src) -> $($ruleMap.dst)" -ForegroundColor Yellow
        } else {
            $content = [System.IO.File]::ReadAllText($srcFile, [System.Text.Encoding]::UTF8)
            Write-Utf8NoBomLf -Path $dstFile -Text $content
            Write-Host "[OK]   已同步规则: $($ruleMap.dst)" -ForegroundColor Green
        }
    } else {
        Write-Host "[WARN] 本机未找到规则文件，跳过: $srcFile" -ForegroundColor Yellow
    }
}

# 2. 按 userSettingsWhitelist 脱敏导出 userSettings
$srcConfig = Join-Path $SourceDir "config.json"
$dstSettings = Join-Path $repoRoot "config\settings\user-settings.json"
if (Test-Path -LiteralPath $srcConfig) {
    $cfgRaw = [System.IO.File]::ReadAllText($srcConfig, [System.Text.Encoding]::UTF8)
    $cfgObj = $cfgRaw | ConvertFrom-Json
    $exported = [ordered]@{}
    $whitelist = @($manifest.userSettingsWhitelist | Sort-Object)
    if ($null -ne $cfgObj.userSettings) {
        $existingProps = @{}
        foreach ($p in $cfgObj.userSettings.PSObject.Properties) {
            $existingProps[$p.Name] = $p.Value
        }
        foreach ($key in $whitelist) {
            if ($existingProps.ContainsKey($key)) {
                $exported[$key] = $existingProps[$key]
            }
        }
    }
    if ($DryRun) {
        Write-Host "[DryRun] 将按白名单导出 $($exported.Count) 项 userSettings -> config\settings\user-settings.json" -ForegroundColor Yellow
    } else {
        $jsonOut = ($exported | ConvertTo-Json -Depth 10)
        Write-Utf8NoBomLf -Path $dstSettings -Text ($jsonOut.TrimEnd() + "`n")
        Write-Host "[OK]   已按白名单脱敏导出 userSettings ($($exported.Count) 项): config\settings\user-settings.json" -ForegroundColor Green
    }
} else {
    Write-Host "[WARN] 本机未找到 config.json，跳过 userSettings 导出: $srcConfig" -ForegroundColor Yellow
}

# 3. 执行隐私扫描
if (-not $SkipPrivacyCheck -and -not $DryRun) {
    $privacyScript = Join-Path $PSScriptRoot "check-privacy.ps1"
    if (Test-Path -LiteralPath $privacyScript) {
        Write-Host "[INFO] 自动执行隐私与密钥扫描..." -ForegroundColor Cyan
        & $privacyScript -Path $repoRoot
        if ($LASTEXITCODE -ne 0) {
            exit $LASTEXITCODE
        }
    }
}
