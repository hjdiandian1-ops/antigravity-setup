<#
.SYNOPSIS
    Antigravity cross-platform one-click setup installer (Windows PowerShell 5.1 / PowerShell 7+).
.DESCRIPTION
    Supports both local repository execution and remote one-liner (irm ... | iex).
    Supports interactive or parameterized selection of modules 1-8, automatic backup,
    and lossless deep merge into config.json.
#>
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
    # Ignore TLS configuration errors in restricted environments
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
    if ($trimmed.ToLowerInvariant() -eq "all" -or $trimmed -eq "0") {
        return @("1", "2", "3", "4", "5", "6", "7", "8")
    }
    $tokens = $trimmed -split '[\s,;]+' | Where-Object { $_ -ne "" }
    $selected = New-Object System.Collections.Generic.List[string]
    foreach ($t in $tokens) {
        if ($t -eq "0") {
            return @("1", "2", "3", "4", "5", "6", "7", "8")
        }
        if ($t -notin @("1", "2", "3", "4", "5", "6", "7", "8")) {
            throw "Invalid module id: '$t' (only 0, 1-8, or all are supported)"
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
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        try {
            Invoke-WebRequest -Uri $uri -OutFile $DestPath -DisableKeepAlive -UseBasicParsing
            return
        } catch {
            if ($attempt -eq 3) { throw }
            Write-Warn "Download failed (attempt $attempt/3), retrying: $RelativePath"
            Start-Sleep -Seconds $attempt
        }
    }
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
        Write-Info "Downloading: $RelativePath"
        Download-RemoteFile -RepoSlug $RepoSlug -BranchRef $BranchRef -RelativePath $RelativePath -DestPath $localPath
    }
    if (-not (Test-Path -LiteralPath $localPath)) {
        throw "Source file not found: $localPath"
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
            Write-Err "Remote mode requires a valid GitHub repository slug."
            Write-Err "Set `$env:AGY_SETUP_REPO = '<owner>/<repo>' or clone the repository and run .\install.ps1."
            exit 1
        }
        $tempSourceDir = Join-Path ([System.IO.Path]::GetTempPath()) ("agy-setup-" + [guid]::NewGuid().ToString("N"))
        New-Item -ItemType Directory -Path $tempSourceDir -Force | Out-Null
        $sourceRoot = $tempSourceDir
        Write-Info "Remote mode: fetching manifest.json from $Repo ($Ref)..."
        Download-RemoteFile -RepoSlug $Repo -BranchRef $Ref -RelativePath "manifest.json" -DestPath (Join-Path $sourceRoot "manifest.json")
    }

    $manifestPath = Join-Path $sourceRoot "manifest.json"
    $manifest = Read-JsonAsMap -FilePath $manifestPath

    $selectedIds = @()
    if ($All) {
        $selectedIds = @("1", "2", "3", "4", "5", "6", "7", "8")
    } elseif (-not [string]::IsNullOrWhiteSpace($Modules)) {
        $selectedIds = Parse-ModuleSelection -InputText $Modules
    } else {
        Write-Host ""
        Write-Host "================ Antigravity One-Click Setup ================" -ForegroundColor White
        Write-Host "Target directory: $TargetDir"
        Write-Host "Select modules to install (press Enter or 0 for all, or e.g. 1,2,3):"
        Write-Host "  [0] ALL OF THE ABOVE (Recommended: install modules 1-8)" -ForegroundColor Green
        foreach ($id in @("1", "2", "3", "4", "5", "6", "7", "8")) {
            $m = $manifest["modules"][$id]
            Write-Host ("  [{0}] {1} - {2}" -f $id, $m["name"], $m["description"])
        }
        Write-Host "=============================================================" -ForegroundColor White

        while ($true) {
            $answer = Read-Host "Enter selection [Default: 0 (All 1-8), or e.g. 1,2,3, q to quit]"
            if ($null -ne $answer -and $answer.Trim().ToLowerInvariant() -eq "q") {
                Write-Warn "Installation cancelled."
                exit 0
            }
            if ([string]::IsNullOrWhiteSpace($answer)) {
                $selectedIds = @("1", "2", "3", "4", "5", "6", "7", "8")
                break
            }
            try {
                $parsed = Parse-ModuleSelection -InputText $answer
                if ($null -ne $parsed) {
                    $selectedIds = $parsed
                    break
                }
                Write-Warn "Enter 0 (all), 1-8 combination, or press Enter for all."
            } catch {
                Write-Warn $_.Exception.Message
            }
        }
    }

    if ($DryRun) {
        Write-Warn "DryRun mode enabled: no target files will be modified."
    }
    Write-Info ("Selected modules: " + ($selectedIds -join ", "))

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
        Write-Info ("Processing module [{0}] {1}..." -f $id, $mod["id"])

        switch ($modType) {
            "file" {
                $srcPath = Ensure-SourceFile -SourceRoot $sourceRoot -IsRemote $isRemote -RepoSlug $Repo -BranchRef $Ref -RelativePath $mod["source"]
                $destPath = Join-Path $TargetDir ($mod["target"] -replace '/', '\')
                if ($DryRun) {
                    Write-Info "[DryRun] Would deploy file: $destPath"
                    $appliedItems.Add("[$id] $($mod['id']) (DryRun)")
                } else {
                    if (Backup-TargetFile -TargetRoot $TargetDir -FilePath $destPath -BackupRoot $backupRoot -IsDryRun:$DryRun -DisableBackup:$NoBackup) {
                        $backedUpFiles.Add($destPath)
                    }
                    $content = [System.IO.File]::ReadAllText($srcPath, [System.Text.Encoding]::UTF8)
                    Write-Utf8NoBomLf -FilePath $destPath -Content $content
                    Write-Ok "Deployed: $destPath"
                    $appliedItems.Add("[$id] $($mod['id']) -> $destPath")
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
                        throw "Failed to parse existing config.json, aborting to avoid corruption: $configPath ($($_.Exception.Message))"
                    }
                } else {
                    $configData = [ordered]@{}
                }

                if ($DryRun) {
                    Write-Info "[DryRun] Would deep-merge $($templateSettings.Keys.Count) userSettings keys into: $configPath"
                    $appliedItems.Add("[$id] $($mod['id']) (DryRun)")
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
                    Write-Ok "Merged userSettings into: $configPath"
                    $appliedItems.Add("[$id] $($mod['id']) -> $configPath")
                }
            }

            "marketplacePlugin" {
                $cliTarget = $mod["cliTarget"]
                $catalogId = $mod["catalogId"]
                if ($SkipPlugins) {
                    Write-Warn "Skipping plugin install (-SkipPlugins): $cliTarget"
                    $pendingManualHints.Add("Plugin $($mod['pluginName']): install in client via catalog-id '$catalogId' or run 'agy plugin install $cliTarget'")
                } elseif ($DryRun) {
                    Write-Info "[DryRun] Would run: agy plugin install $cliTarget"
                    $appliedItems.Add("[$id] $($mod['id']) (DryRun)")
                } elseif ($null -ne $agyCmd) {
                    Write-Info "Installing plugin via agy CLI: $cliTarget"
                    & $agyCmd.Source plugin install $cliTarget
                    if ($LASTEXITCODE -eq 0) {
                        Write-Ok "Installed plugin: $cliTarget"
                        $appliedItems.Add("[$id] $($mod['id'])")
                    } else {
                        Write-Warn "agy plugin install exited with $LASTEXITCODE. Install manually in client ($catalogId)."
                        $pendingManualHints.Add("Plugin $($mod['pluginName']): install manually in Antigravity (catalog-id: $catalogId)")
                    }
                } else {
                    Write-Warn "agy CLI not found, skipping auto-install for $cliTarget."
                    $pendingManualHints.Add("Plugin $($mod['pluginName']): install in Antigravity client (catalog-id: $catalogId)")
                }
            }

            "swarmAndMcp" {
                $configPath = Join-Path $TargetDir "config.json"
                $builtinName = $mod["builtinPlugin"]

                if (-not $SkipPlugins -and $null -ne $agyCmd) {
                    if ($DryRun) {
                        Write-Info "[DryRun] Would run: agy plugin enable $builtinName"
                    } else {
                        Write-Info "Enabling built-in plugin: $builtinName"
                        & $agyCmd.Source plugin enable $builtinName
                        if ($LASTEXITCODE -eq 0) {
                            Write-Ok "Enabled built-in plugin: $builtinName"
                            $appliedItems.Add("[$id] builtin $builtinName")
                        } else {
                            Write-Warn "agy plugin enable $builtinName exited with $LASTEXITCODE, falling back to config.json."
                        }
                    }
                } else {
                    if ($DryRun) {
                        Write-Info "[DryRun] Would set plugins.$builtinName.enabled = true in $configPath"
                    } else {
                        if (Test-Path -LiteralPath $configPath) {
                            try {
                                $configData = Read-JsonAsMap -FilePath $configPath
                            } catch {
                                throw "Failed to parse existing config.json, aborting to avoid corruption: $configPath ($($_.Exception.Message))"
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
                            Write-Ok "Enabled built-in plugin in config.json: $builtinName"
                        } else {
                            Write-Info "Built-in plugin $builtinName is already enabled."
                        }
                        $appliedItems.Add("[$id] builtin $builtinName")
                    }
                }

                # Initialize mcp_config.json only when missing or whitespace-only
                $mcpSrc = Ensure-SourceFile -SourceRoot $sourceRoot -IsRemote $isRemote -RepoSlug $Repo -BranchRef $Ref -RelativePath $mod["source"]
                $mcpDest = Join-Path $TargetDir ($mod["target"] -replace '/', '\')
                $needWriteMcp = $true
                if (Test-Path -LiteralPath $mcpDest) {
                    $existingMcp = [System.IO.File]::ReadAllText($mcpDest, [System.Text.Encoding]::UTF8)
                    if (-not [string]::IsNullOrWhiteSpace($existingMcp)) {
                        $needWriteMcp = $false
                        Write-Info "Existing non-empty mcp_config.json preserved: $mcpDest"
                        $appliedItems.Add("[$id] mcp_config.json (existing preserved)")
                    }
                }
                if ($needWriteMcp) {
                    if ($DryRun) {
                        Write-Info "[DryRun] Would initialize MCP template: $mcpDest"
                        $appliedItems.Add("[$id] mcp_config.json (DryRun)")
                    } else {
                        if (Backup-TargetFile -TargetRoot $TargetDir -FilePath $mcpDest -BackupRoot $backupRoot -IsDryRun:$DryRun -DisableBackup:$NoBackup) {
                            $backedUpFiles.Add($mcpDest)
                        }
                        $mcpContent = [System.IO.File]::ReadAllText($mcpSrc, [System.Text.Encoding]::UTF8)
                        Write-Utf8NoBomLf -FilePath $mcpDest -Content $mcpContent
                        Write-Ok "Initialized MCP template: $mcpDest"
                        $appliedItems.Add("[$id] mcp_config.json -> $mcpDest")
                    }
                }
            }

            "externalTool" {
                $repoUrl = $mod["repository"]
                $installSubdir = $mod["installSubdir"]
                $parentBase = Split-Path -Parent $TargetDir
                if ([string]::IsNullOrWhiteSpace($parentBase)) { $parentBase = $TargetDir }
                $toolDir = Join-Path $parentBase ($installSubdir -replace '/', '\')

                if ($SkipPlugins) {
                    Write-Warn "Skipping external tool install (-SkipPlugins): $($mod['id'])"
                    $pendingManualHints.Add("Context Viewer: git clone --depth 1 $repoUrl `"$toolDir`" && cd `"$toolDir`" && node cli.js install")
                } elseif ($DryRun) {
                    Write-Info "[DryRun] Would clone $repoUrl into $toolDir and run 'node cli.js install'"
                    $appliedItems.Add("[$id] $($mod['id']) (DryRun)")
                } else {
                    $gitCmd = Get-Command "git" -ErrorAction SilentlyContinue
                    $nodeCmd = Get-Command "node" -ErrorAction SilentlyContinue
                    if ($null -eq $gitCmd -or $null -eq $nodeCmd) {
                        Write-Warn "git or node not found, skipping auto-install for $($mod['id'])."
                        $pendingManualHints.Add("Context Viewer (requires git and node): git clone --depth 1 $repoUrl `"$toolDir`" && cd `"$toolDir`" && node cli.js install")
                    } else {
                        $toolParent = Split-Path -Parent $toolDir
                        if ($toolParent -and -not (Test-Path -LiteralPath $toolParent)) {
                            New-Item -ItemType Directory -Path $toolParent -Force | Out-Null
                        }
                        $syncOk = $true
                        if (Test-Path -LiteralPath (Join-Path $toolDir ".git")) {
                            Write-Info "Updating existing $($mod['id']) in $toolDir..."
                            & $gitCmd.Source -C $toolDir pull --ff-only
                            if ($LASTEXITCODE -ne 0) { $syncOk = $false }
                        } else {
                            Write-Info "Cloning $repoUrl into $toolDir..."
                            & $gitCmd.Source clone --depth 1 $repoUrl $toolDir
                            if ($LASTEXITCODE -ne 0) { $syncOk = $false }
                        }
                        if (-not $syncOk) {
                            Write-Warn "Failed to clone/update $repoUrl."
                            $pendingManualHints.Add("Context Viewer: clone $repoUrl into `"$toolDir`" and run 'node cli.js install'")
                        } else {
                            Write-Info "Running 'node cli.js install' in $toolDir (will not kill running Antigravity)..."
                            Push-Location $toolDir
                            try {
                                & $nodeCmd.Source cli.js install
                                $installCode = $LASTEXITCODE
                            } finally {
                                Pop-Location
                            }
                            if ($installCode -eq 0) {
                                Write-Ok "Installed $($mod['id']) from $toolDir"
                                $appliedItems.Add("[$id] $($mod['id']) -> $toolDir")
                                $pendingManualHints.Add("Context Viewer: completely quit Antigravity (including system tray) and reopen, then verify with 'node cli.js status' in `"$toolDir`"")
                            } else {
                                Write-Warn "'node cli.js install' exited with $installCode."
                                $pendingManualHints.Add("Context Viewer: run 'node cli.js check' and 'node cli.js install' manually in `"$toolDir`"")
                            }
                        }
                    }
                }
            }
        }
    }

    Write-Host ""
    Write-Host "================ Setup Summary ================" -ForegroundColor White
    if ($appliedItems.Count -gt 0) {
        foreach ($item in $appliedItems) {
            Write-Host "  * $item" -ForegroundColor Green
        }
    }
    if ($backedUpFiles.Count -gt 0) {
        Write-Host "Backup directory: $backupRoot" -ForegroundColor Cyan
    }
    if ($pendingManualHints.Count -gt 0) {
        Write-Host "Manual follow-up hints:" -ForegroundColor Yellow
        foreach ($hint in $pendingManualHints) {
            Write-Host "  - $hint" -ForegroundColor Yellow
        }
    }
    if ($touchedUserSettings -and -not $DryRun) {
        Write-Warn "Note: Restart Antigravity desktop app if running so userSettings take effect."
    }
    Write-Host "===============================================" -ForegroundColor White
} finally {
    if ($tempSourceDir -and (Test-Path -LiteralPath $tempSourceDir)) {
        Remove-Item -LiteralPath $tempSourceDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
