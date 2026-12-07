<#
.SYNOPSIS
  將本 repo 中的所有 skill 以連結方式安裝到 AI agent 的全域 skills 目錄。
.DESCRIPTION
  支援的 agent 與目錄：
    claude      → %USERPROFILE%\.claude\skills          (Claude Code)
    codex       → %USERPROFILE%\.agents\skills          (OpenAI Codex)
    antigravity → %USERPROFILE%\.gemini\config\skills   (Google Antigravity)
  未指定 -Agent 與目錄時，安裝到所有 agent。
  掃描 skills\ 與 external\ 下所有含 SKILL.md 的資料夾，
  並清除目標目錄中指向本 repo、但已不再是 skill 的無效連結（不會動到其他來源的 skill）。
  目標目錄中已存在的同名項目若不是指向本 repo（實體資料夾或其他 repo 的連結），會略過不覆蓋。
  優先建立 symlink（需開發人員模式或系統管理員），否則改用 junction（不需權限）。
.EXAMPLE
  scripts\install.ps1                         # 安裝到所有 agent
.EXAMPLE
  scripts\install.ps1 -Agent codex,antigravity  # 只安裝到指定的 agent
.EXAMPLE
  scripts\install.ps1 D:\proj\.claude\skills  # 安裝到指定目錄
#>
param(
    [Parameter(Position = 0)][string[]]$Target,
    [ValidateSet('claude', 'codex', 'antigravity', 'all')][string[]]$Agent
)
. (Join-Path $PSScriptRoot '_common.ps1')
$root = Enter-RepoRoot

$agentDirs = [ordered]@{
    claude      = Join-Path $HOME '.claude\skills'
    codex       = Join-Path $HOME '.agents\skills'
    antigravity = Join-Path $HOME '.gemini\config\skills'
}
$targets = @()
if ($Target) { $targets += $Target }
if ($Agent) {
    foreach ($a in $Agent) {
        if ($a -eq 'all') { $targets += @($agentDirs.Values) } else { $targets += $agentDirs[$a] }
    }
}
if (-not $targets) { $targets = @($agentDirs.Values) }

Invoke-Git submodule update --init --recursive
$skillDirs = @(Get-SkillDirs $root | Sort-Object)

# 將路徑正規化為比對用的 key（反斜線、去除結尾分隔符與 \\?\ 前綴、小寫）
function ConvertTo-PathKey([string]$Path) {
    if (-not $Path) { return '' }
    $key = $Path.Replace('/', '\').TrimEnd('\')
    if ($key.StartsWith('\\?\')) { $key = $key.Substring(4) }
    return $key.ToLowerInvariant()
}
$rootKey = (ConvertTo-PathKey $root) + '\'

foreach ($dir in $targets) {
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $current = @{}
    $count = 0
    foreach ($rel in $skillDirs) {
        $name = Split-Path $rel -Leaf
        $link = Join-Path $dir $name
        if (Test-Path -LiteralPath $link) {
            if (-not (Test-ReparsePoint $link)) { Write-Host "略過 ${name}：$link 已存在且不是連結"; continue }
            $existing = @((Get-Item -LiteralPath $link -Force).Target)[0]
            if (-not (ConvertTo-PathKey $existing).StartsWith($rootKey)) {
                Write-Host "略過 ${name}：$link 已連結到其他來源（$existing）"
                continue
            }
            Remove-Link $link
        }
        $full = Join-Path $root $rel
        $kind = New-DirLink -Link $link -Target $full
        $current[(ConvertTo-PathKey $full)] = $true
        Write-Host "已連結 $name -> $rel ($kind)"
        $count++
    }
    # 清除無效連結：指向本 repo 但目標已不存在或不再是 skill
    $removed = 0
    Get-ChildItem -LiteralPath $dir -Force | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint } | ForEach-Object {
        $dest = @($_.Target)[0]
        if (-not $dest) { return }
        $key = ConvertTo-PathKey $dest
        if (-not $key.StartsWith($rootKey)) { return }
        if (-not $current.ContainsKey($key)) {
            Remove-Link $_.FullName
            Write-Host "已移除無效連結 $($_.Name) -> $($dest.Substring([Math]::Min($dest.Length, $rootKey.Length)))"
            $removed++
        }
    }

    Write-Host "完成，共安裝 $count 個 skill 到 $dir（移除 $removed 個無效連結）"
}
