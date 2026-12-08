<#
.SYNOPSIS
    Antigravity 跨平台一键配置安装脚本 (Windows PowerShell / PowerShell 7+)
.DESCRIPTION
    支持本地仓库运行与远程单行命令 (irm ... | iex) 执行。
    支持 1-6 模块交互勾选或参数指定，覆盖前自动备份，并对 config.json 执行无损深度合并。
#>
[CmdletBinding()]
param(
    [string]$Modules = $(if ($env:AGY_SETUP_MODULES) { $env:AGY_SETUP_MODULES } else { "" }),
    [switch]$All,
    [switch]$DryRun,
    [string]$TargetDir = $(if ($env:AGY_SETUP_TARGET_DIR) { $env:AGY_SETUP_TARGET_DIR } else { (Join-Path $HOME ".gemini\config") }),
    [string]$Repo = $(if ($env:AGY_SETUP_REPO) { $env:AGY_SETUP_REPO } else { "hjdiandian1-ops/antigravity-setup" }),
    [string]$Ref = $(if ($env:AGY_SETUP_REF) { $env:AGY_SETUP_REF } else { "main" }),
    [switch]$SkipPlugins,
    [switch]$NoBackup
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if (-not $All -and $env:AGY_SETUP_ALL -eq "1") { $All = $true }
if (-not $DryRun -and $env:AGY_SETUP_DRY_RUN -eq "1") { $DryRun = $true }
if (-not $SkipPlugins -and $env:AGY_SETUP_SKIP_PLUGINS -eq "1") { $SkipPlugins = $true }
if (-not $NoBackup -and $env:AGY_SETUP_NO_BACKUP -eq "1") { $NoBackup = $true }

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
} catch {
    # 忽略受限环境下的 TLS 设置异常
}

function Write-Info { param([string]$Message) Write-Host "[INFO] $Message" -ForegroundColor Cyan }
function Write-Ok { param([string]$Message) Write-Host "[OK]   $Message" -ForegroundColor Green }
function Write-Warn { param([string]$Message) Write-Host "[WARN] $Message" -ForegroundColor Yellow }
function Write-Err { param([string]$Message) Write-Host "[ERR]  $Message" -ForegroundColor Red }

function ConvertTo-OrderedMap {
    param($InputObject)
    if ($null -eq $InputObject) { return $null }
    if ($InputObject -is [System.Collections.IDictionary]) {
        $map = [ordered]@{}
        foreach ($key in $InputObject.Keys) {
            $map[$key] = ConvertTo-OrderedMap $InputObject[$key]
        }
        return $map
    }
    if ($InputObject -is [PSCustomObject]) {
        $map = [ordered]@{}
        foreach ($prop in $InputObject.PSObject.Properties) {
            $map[$prop.Name] = ConvertTo-OrderedMap $prop.Value
        }
        return $map
    }
    if ($InputObject -is [System.Collections.IEnumerable] -and -not ($InputObject -is [string])) {
        $list = @()
        foreach ($item in $InputObject) {
            $list += ,(ConvertTo-OrderedMap $item)
        }
        return ,$list
    }
    return $InputObject
}

function Read-JsonAsMap {
    param([string]$FilePath)
    $raw = [System.IO.File]::ReadAllText($FilePath, [System.Text.Encoding]::UTF8)
    if ([string]::IsNullOrWhiteSpace($raw)) {
        return [ordered]@{}
    }
    $parsed = $raw | ConvertFrom-Json
    $result = ConvertTo-OrderedMap $parsed
    if ($null -eq $result) { return [ordered]@{} }
    return $result
}

function Write-Utf8NoBomLf {
    param(
        [string]$FilePath,
        [string]$Content
    )
    $parent = Split-Path -Parent $FilePath
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    $normalized = ($Content -replace "`r`n", "`n") -replace "`r", "`n"
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($FilePath, $normalized, $utf8NoBom)
}

function Write-JsonAtomic {
    param(
        [string]$FilePath,
        $Data
    )
    $parent = Split-Path -Parent $FilePath
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    $json = $Data | ConvertTo-Json -Depth 20
    $normalized = (($json -replace "`r`n", "`n") -replace "`r", "`n").TrimEnd() + "`n"
    $tmpFile = Join-Path $parent (".tmp-" + [guid]::NewGuid().ToString("N") + ".json")
    try {
        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($tmpFile, $normalized, $utf8NoBom)
        Move-Item -LiteralPath $tmpFile -Destination $FilePath -Force
    } finally {
        if (Test-Path -LiteralPath $tmpFile) {
            Remove-Item -LiteralPath $tmpFile -Force -ErrorAction SilentlyContinue
        }
    }
}

function Backup-TargetFile {
    param(
        [string]$TargetRoot,
        [string]$FilePath,
        [string]$BackupRoot,
        [switch]$IsDryRun,
        [switch]$DisableBackup
    )
    if ($IsDryRun -or $DisableBackup) { return $false }
    if (-not (Test-Path -LiteralPath $FilePath)) { return $false }

    $resolvedRoot = [System.IO.Path]::GetFullPath($TargetRoot).TrimEnd('\', '/')
    $resolvedFile = [System.IO.Path]::GetFullPath($FilePath)
    if ($resolvedFile.StartsWith($resolvedRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
        $rel = $resolvedFile.Substring($resolvedRoot.Length).TrimStart('\', '/')
    } else {
        $rel = Split-Path -Leaf $FilePath
    }
    $dest = Join-Path $BackupRoot $rel
    $destParent = Split-Path -Parent $dest
    if ($destParent -and -not (Test-Path -LiteralPath $destParent)) {
        New-Item -ItemType Directory -Path $destParent -Force | Out-Null
    }
    Copy-Item -LiteralPath $FilePath -Destination $dest -Force
    return $true
}

function Parse-ModuleSelection {
    param([string]$InputText)
    $trimmed = $InputText.Trim()
    if ([string]::IsNullOrWhiteSpace($trimmed)) {
        return $null
    }
    if ($trimmed.ToLowerInvariant() -eq "all") {
        return @("1", "2", "3", "4", "5", "6")
    }
    $tokens = $trimmed -split '[\s,;]+' | Where-Object { $_ -ne "" }
    $selected = New-Object System.Collections.Generic.List[string]
    foreach ($t in $tokens) {
        if ($t -notin @("1", "2", "3", "4", "5", "6")) {
            throw "无效的模块编号: '$t'（仅支持 1-6 或 all）"
        }
        if (-not $selected.Contains($t)) {
            $selected.Add($t)
        }
    }
    if ($selected.Count -eq 0) {
        return $null
    }
    return $selected.ToArray()
}

function Download-RemoteFile {
    param(
        [string]$RepoSlug,
        [string]$BranchRef,
        [string]$RelativePath,
        [string]$DestPath
    )
    $uri = "https://raw.githubusercontent.com/$RepoSlug/$BranchRef/$RelativePath"
    $parent = Split-Path -Parent $DestPath
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    Invoke-WebRequest -Uri $uri -OutFile $DestPath -UseBasicParsing
}

function Ensure-SourceFile {
    param(
        [string]$SourceRoot,
        [bool]$IsRemote,
        [string]$RepoSlug,
        [string]$BranchRef,
        [string]$RelativePath
    )
    $localPath = Join-Path $SourceRoot ($RelativePath -replace '/', '\')
    if ($IsRemote -and -not (Test-Path -LiteralPath $localPath)) {
        Write-Info "下载文件: $RelativePath"
        Download-RemoteFile -RepoSlug $RepoSlug -BranchRef $BranchRef -RelativePath $RelativePath -DestPath $localPath
    }
    if (-not (Test-Path -LiteralPath $localPath)) {
        throw "找不到源文件: $localPath"
    }
    return $localPath
}

$tempSourceDir = $null
try {
    $isRemote = $true
    $sourceRoot = $null
    if ($PSScriptRoot -and (Test-Path -LiteralPath (Join-Path $PSScriptRoot "manifest.json"))) {
        $isRemote = $false
        $sourceRoot = $PSScriptRoot
    } else {
        if ($Repo -like "*<YOUR_GITHUB_USERNAME>*") {
            Write-Err "远程执行模式未指定有效的 GitHub 仓库地址。"
            Write-Err "请先设置 `$env:AGY_SETUP_REPO = '你的用户名/antigravity-setup'，或先 git clone 到本地再运行 install.ps1。"
            exit 1
        }
        $tempSourceDir = Join-Path ([System.IO.Path]::GetTempPath()) ("agy-setup-" + [guid]::NewGuid().ToString("N"))
        New-Item -ItemType Directory -Path $tempSourceDir -Force | Out-Null
        $sourceRoot = $tempSourceDir
        Write-Info "远程模式: 从 $Repo ($Ref) 拉取 manifest.json..."
        Download-RemoteFile -RepoSlug $Repo -BranchRef $Ref -RelativePath "manifest.json" -DestPath (Join-Path $sourceRoot "manifest.json")
    }

    $manifestPath = Join-Path $sourceRoot "manifest.json"
    $manifest = Read-JsonAsMap -FilePath $manifestPath

    $selectedIds = @()
    if ($All) {
        $selectedIds = @("1", "2", "3", "4", "5", "6")
    } elseif (-not [string]::IsNullOrWhiteSpace($Modules)) {
        $selectedIds = Parse-ModuleSelection -InputText $Modules
    } else {
        Write-Host ""
        Write-Host "================ Antigravity 一键配置安装 ================" -ForegroundColor White
        Write-Host "目标配置目录: $TargetDir"
        Write-Host "请选择要安装的配置项（输入编号如 1,2,3 或输入 all 全选）："
        foreach ($id in @("1", "2", "3", "4", "5", "6")) {
            $m = $manifest["modules"][$id]
            Write-Host ("  [{0}] {1} - {2}" -f $id, $m["name"], $m["description"])
        }
        Write-Host "==========================================================" -ForegroundColor White

        while ($true) {
            $answer = Read-Host "请输入选择 (如 all 或 1,2,3，输入 q 退出)"
            if ($null -eq $answer -or $answer.Trim().ToLowerInvariant() -eq "q") {
                Write-Warn "已取消安装。"
                exit 0
            }
            try {
                $parsed = Parse-ModuleSelection -InputText $answer
                if ($null -ne $parsed) {
                    $selectedIds = $parsed
                    break
                }
                Write-Warn "输入不能为空，请输入 1-6 的编号组合或 all。"
            } catch {
                Write-Warn $_.Exception.Message
            }
        }
    }

    if ($DryRun) {
        Write-Warn "当前为 DryRun 预演模式，不会写入或修改任何目标文件。"
    }
    Write-Info ("已选择模块: " + ($selectedIds -join ", "))

    $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $backupRoot = Join-Path $TargetDir (".backups\" + $timestamp)
    $backedUpFiles = New-Object System.Collections.Generic.List[string]
    $appliedItems = New-Object System.Collections.Generic.List[string]
    $pendingManualHints = New-Object System.Collections.Generic.List[string]
    $touchedUserSettings = $false

    if (-not $DryRun -and -not (Test-Path -LiteralPath $TargetDir)) {
        New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
    }

    $agyCmd = Get-Command "agy" -ErrorAction SilentlyContinue

    foreach ($id in $selectedIds) {
        $mod = $manifest["modules"][$id]
        $modType = $mod["type"]
        Write-Info ("处理模块 [{0}] {1}..." -f $id, $mod["name"])

        switch ($modType) {
            "file" {
                $srcPath = Ensure-SourceFile -SourceRoot $sourceRoot -IsRemote $isRemote -RepoSlug $Repo -BranchRef $Ref -RelativePath $mod["source"]
                $destPath = Join-Path $TargetDir ($mod["target"] -replace '/', '\')
                if ($DryRun) {
                    Write-Info "[DryRun] 将部署文件: $destPath"
                    $appliedItems.Add("[$id] $($mod['name']) (DryRun)")
                } else {
                    if (Backup-TargetFile -TargetRoot $TargetDir -FilePath $destPath -BackupRoot $backupRoot -IsDryRun:$DryRun -DisableBackup:$NoBackup) {
                        $backedUpFiles.Add($destPath)
                    }
                    $content = [System.IO.File]::ReadAllText($srcPath, [System.Text.Encoding]::UTF8)
                    Write-Utf8NoBomLf -FilePath $destPath -Content $content
                    Write-Ok "已部署: $destPath"
                    $appliedItems.Add("[$id] $($mod['name']) -> $destPath")
                }
            }

            "userSettings" {
                $srcPath = Ensure-SourceFile -SourceRoot $sourceRoot -IsRemote $isRemote -RepoSlug $Repo -BranchRef $Ref -RelativePath $mod["source"]
                $templateSettings = Read-JsonAsMap -FilePath $srcPath
                $configPath = Join-Path $TargetDir "config.json"

                if (Test-Path -LiteralPath $configPath) {
                    try {
                        $configData = Read-JsonAsMap -FilePath $configPath
                    } catch {
                        throw "目标 config.json 解析失败，已中止以免覆盖损坏: $configPath ($($_.Exception.Message))"
                    }
                } else {
                    $configData = [ordered]@{}
                }

                if ($DryRun) {
                    Write-Info "[DryRun] 将深度合并 $($templateSettings.Keys.Count) 项 userSettings 到: $configPath"
                    $appliedItems.Add("[$id] $($mod['name']) (DryRun)")
                } else {
                    if (Backup-TargetFile -TargetRoot $TargetDir -FilePath $configPath -BackupRoot $backupRoot -IsDryRun:$DryRun -DisableBackup:$NoBackup) {
                        $backedUpFiles.Add($configPath)
                    }
                    if (-not $configData.Contains("userSettings") -or -not ($configData["userSettings"] -is [System.Collections.IDictionary])) {
                        $configData["userSettings"] = [ordered]@{}
                    }
                    foreach ($k in $templateSettings.Keys) {
                        $configData["userSettings"][$k] = $templateSettings[$k]
                    }
                    Write-JsonAtomic -FilePath $configPath -Data $configData
                    $touchedUserSettings = $true
                    Write-Ok "已深度合并 userSettings 到: $configPath"
                    $appliedItems.Add("[$id] $($mod['name']) -> $configPath")
                }
            }

            "marketplacePlugin" {
                $cliTarget = $mod["cliTarget"]
                $catalogId = $mod["catalogId"]
                if ($SkipPlugins) {
                    Write-Warn "已指定 -SkipPlugins，跳过安装插件 $cliTarget"
                    $pendingManualHints.Add("插件 $($mod['name']): 可在客户端通过 catalog-id '$catalogId' 安装，或运行 'agy plugin install $cliTarget'")
                } elseif ($DryRun) {
                    Write-Info "[DryRun] 将调用 agy plugin install $cliTarget"
                    $appliedItems.Add("[$id] $($mod['name']) (DryRun)")
                } elseif ($null -ne $agyCmd) {
                    Write-Info "正在通过 agy CLI 安装插件: $cliTarget"
                    & $agyCmd.Source plugin install $cliTarget
                    if ($LASTEXITCODE -eq 0) {
                        Write-Ok "插件安装完成: $cliTarget"
                        $appliedItems.Add("[$id] $($mod['name'])")
                    } else {
                        Write-Warn "agy plugin install 返回非零状态 ($LASTEXITCODE)，请稍后在客户端手动安装 ($catalogId)。"
                        $pendingManualHints.Add("插件 $($mod['name']): 请在 Antigravity 中手动安装 (catalog-id: $catalogId)")
                    }
                } else {
                    Write-Warn "未检测到 agy 命令，跳过 CLI 自动安装 $cliTarget。"
                    $pendingManualHints.Add("插件 $($mod['name']): 请在 Antigravity 客户端一键安装 (catalog-id: $catalogId)")
                }
            }

            "swarmAndMcp" {
                $configPath = Join-Path $TargetDir "config.json"
                $builtinName = $mod["builtinPlugin"]

                if (-not $SkipPlugins -and $null -ne $agyCmd) {
                    if ($DryRun) {
                        Write-Info "[DryRun] 将执行 agy plugin enable $builtinName"
                    } else {
                        Write-Info "正在启用内置插件: $builtinName"
                        & $agyCmd.Source plugin enable $builtinName
                        if ($LASTEXITCODE -eq 0) {
                            Write-Ok "已启用内置插件: $builtinName"
                            $appliedItems.Add("[$id] 内置插件 $builtinName")
                        } else {
                            Write-Warn "agy plugin enable $builtinName 返回状态 $LASTEXITCODE，回退写入 config.json。"
                        }
                    }
                } else {
                    if ($DryRun) {
                        Write-Info "[DryRun] 将在 $configPath 中启用 plugins.$builtinName.enabled = true"
                    } else {
                        if (Test-Path -LiteralPath $configPath) {
                            try {
                                $configData = Read-JsonAsMap -FilePath $configPath
                            } catch {
                                throw "目标 config.json 解析失败，已中止以免覆盖损坏: $configPath ($($_.Exception.Message))"
                            }
                        } else {
                            $configData = [ordered]@{}
                        }

                        if (-not $configData.Contains("plugins") -or -not ($configData["plugins"] -is [System.Collections.IDictionary])) {
                            $configData["plugins"] = [ordered]@{}
                        }
                        if (-not $configData["plugins"].Contains($builtinName) -or -not ($configData["plugins"][$builtinName] -is [System.Collections.IDictionary])) {
                            $configData["plugins"][$builtinName] = [ordered]@{}
                        }
                        if ($configData["plugins"][$builtinName]["enabled"] -ne $true) {
                            if (Backup-TargetFile -TargetRoot $TargetDir -FilePath $configPath -BackupRoot $backupRoot -IsDryRun:$DryRun -DisableBackup:$NoBackup) {
                                if (-not $backedUpFiles.Contains($configPath)) { $backedUpFiles.Add($configPath) }
                            }
                            $configData["plugins"][$builtinName]["enabled"] = $true
                            Write-JsonAtomic -FilePath $configPath -Data $configData
                            Write-Ok "已在 config.json 中启用内置插件: $builtinName"
                        } else {
                            Write-Info "内置插件 $builtinName 已处于启用状态。"
                        }
                        $appliedItems.Add("[$id] 内置插件 $builtinName")
                    }
                }

                # 处理 mcp_config.json 模板（仅在不存在或为空白时写入）
                $mcpSrc = Ensure-SourceFile -SourceRoot $sourceRoot -IsRemote $isRemote -RepoSlug $Repo -BranchRef $Ref -RelativePath $mod["source"]
                $mcpDest = Join-Path $TargetDir ($mod["target"] -replace '/', '\')
                $needWriteMcp = $true
                if (Test-Path -LiteralPath $mcpDest) {
                    $existingMcp = [System.IO.File]::ReadAllText($mcpDest, [System.Text.Encoding]::UTF8)
                    if (-not [string]::IsNullOrWhiteSpace($existingMcp)) {
                        $needWriteMcp = $false
                        Write-Info "检测到已有非空 mcp_config.json，保留原配置不覆盖: $mcpDest"
                        $appliedItems.Add("[$id] mcp_config.json (已保留现有配置)")
                    }
                }
                if ($needWriteMcp) {
                    if ($DryRun) {
                        Write-Info "[DryRun] 将初始化 MCP 模板: $mcpDest"
                        $appliedItems.Add("[$id] mcp_config.json (DryRun)")
                    } else {
                        if (Backup-TargetFile -TargetRoot $TargetDir -FilePath $mcpDest -BackupRoot $backupRoot -IsDryRun:$DryRun -DisableBackup:$NoBackup) {
                            $backedUpFiles.Add($mcpDest)
                        }
                        $mcpContent = [System.IO.File]::ReadAllText($mcpSrc, [System.Text.Encoding]::UTF8)
                        Write-Utf8NoBomLf -FilePath $mcpDest -Content $mcpContent
                        Write-Ok "已初始化 MCP 模板: $mcpDest"
                        $appliedItems.Add("[$id] mcp_config.json -> $mcpDest")
                    }
                }
            }
        }
    }

    Write-Host ""
    Write-Host "================ 安装汇总 ================" -ForegroundColor White
    if ($appliedItems.Count -gt 0) {
        foreach ($item in $appliedItems) {
            Write-Host "  * $item" -ForegroundColor Green
        }
    }
    if ($backedUpFiles.Count -gt 0) {
        Write-Host "备份目录: $backupRoot" -ForegroundColor Cyan
    }
    if ($pendingManualHints.Count -gt 0) {
        Write-Host "后续手动操作提示:" -ForegroundColor Yellow
        foreach ($hint in $pendingManualHints) {
            Write-Host "  - $hint" -ForegroundColor Yellow
        }
    }
    if ($touchedUserSettings -and -not $DryRun) {
        Write-Warn "提示: 如 Antigravity 桌面端正在运行，建议重启客户端以使 userSettings 生效。"
    }
    Write-Host "==========================================" -ForegroundColor White
} finally {
    if ($tempSourceDir -and (Test-Path -LiteralPath $tempSourceDir)) {
        Remove-Item -LiteralPath $tempSourceDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
