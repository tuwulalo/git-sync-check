# git-sync pre-flight for Claude Code UserPromptSubmit hooks (Windows).
# Prints a compact repo status that the harness injects into model context.
# Throttles `git fetch` to once per 60s so prompts stay fast.
#
# Usage: preflight.ps1 [-Repo <path>]   (defaults to current directory)
param(
    [string]$Repo = (Get-Location).Path
)
$ErrorActionPreference = "SilentlyContinue"

git -C $Repo rev-parse --git-dir *> $null
if ($LASTEXITCODE -ne 0) { exit 0 }

$gitDir = git -C $Repo rev-parse --git-dir 2>$null
if (-not [System.IO.Path]::IsPathRooted($gitDir)) { $gitDir = Join-Path $Repo $gitDir }
$fetchHead = Join-Path $gitDir "FETCH_HEAD"

$needFetch = $true
if (Test-Path $fetchHead) {
    $ageSec = ((Get-Date) - (Get-Item $fetchHead).LastWriteTime).TotalSeconds
    if ($ageSec -lt 60) { $needFetch = $false }
}
if ($needFetch) { git -C $Repo fetch origin --quiet 2>$null | Out-Null }

$branch = (git -C $Repo symbolic-ref --short refs/remotes/origin/HEAD 2>$null) -replace "^origin/", ""
if (-not $branch) { $branch = "main" }

# --ignore-submodules=none so a dirty submodule working tree shows up too
$status = git -C $Repo status --short --ignore-submodules=none 2>$null
$counts = git -C $Repo rev-list --left-right --count "HEAD...origin/$branch" 2>$null
$ahead = 0; $behind = 0
if ($counts -match "(\d+)\s+(\d+)") { $ahead = [int]$Matches[1]; $behind = [int]$Matches[2] }
$dirtyLines = @()
if ($status) { $dirtyLines = @($status) }

if ($dirtyLines.Count -eq 0 -and $ahead -eq 0 -and $behind -eq 0) {
    Write-Output "[git-sync] clean, synced with origin/$branch"
} else {
    Write-Output "[git-sync] ahead:$ahead behind:$behind dirty:$($dirtyLines.Count)"
    $dirtyLines | Select-Object -First 12 | ForEach-Object { Write-Output "  $_" }
    if ($dirtyLines.Count -gt 12) { Write-Output "  ... and $($dirtyLines.Count - 12) more" }
    Write-Output "[git-sync] before editing: classify foreign uncommitted files (a parallel session may be mid-work); rebase if behind; commit only your own files, never 'git add -A'"
}

# Active file leases (claim.ps1 / release.ps1) — advisory multi-session locks
$leasesFile = Join-Path $gitDir "sync-leases"
if (Test-Path $leasesFile) {
    $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    $active = @(Get-Content $leasesFile | ForEach-Object {
        $p = $_ -split "`t"
        if ($p.Count -eq 3 -and [long]$p[0] -gt $now) {
            $mins = [int](([long]$p[0] - $now) / 60) + 1
            "  $($p[2])  (leased by $($p[1]), ${mins}m left)"
        }
    } | Where-Object { $_ })
    if ($active.Count -gt 0) {
        Write-Output "[git-sync] active file leases - do not edit files leased by OTHER sessions:"
        $active | ForEach-Object { Write-Output $_ }
    }
}

# Multiple worktrees = parallel writers may be isolated already; good signal
$wt = @(git -C $Repo worktree list 2>$null)
if ($wt.Count -gt 1) { Write-Output "[git-sync] $($wt.Count) worktrees of this repo exist (git worktree list)" }

exit 0
