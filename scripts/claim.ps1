# Claim files you are about to edit so parallel sessions route around them.
# Leases live in .git/sync-leases (one per line: expires<TAB>session<TAB>path),
# expire automatically (default 30m) and are advisory — preflight.ps1 shows
# them to every session before each turn.
#
# Usage: claim.ps1 [-Session <name>] [-Ttl <seconds>] file...
[CmdletBinding()]
param(
    [Parameter()][string]$Session = $(if ($env:GIT_SYNC_SESSION) { $env:GIT_SYNC_SESSION } else { "$env:USERNAME@$env:COMPUTERNAME" }),
    [Parameter()][int]$Ttl = $(if ($env:GIT_SYNC_LEASE_TTL) { [int]$env:GIT_SYNC_LEASE_TTL } else { 1800 }),
    [Parameter(Position = 0, ValueFromRemainingArguments = $true)][string[]]$Files
)
$ErrorActionPreference = "SilentlyContinue"
if (-not $Files -or $Files.Count -eq 0) { Write-Output "usage: claim.ps1 [-Session name] [-Ttl seconds] file..."; exit 1 }

$gitDir = git rev-parse --git-dir 2>$null
if (-not $gitDir) { Write-Output "not a git repo"; exit 1 }
if (-not [System.IO.Path]::IsPathRooted($gitDir)) { $gitDir = Join-Path (Get-Location).Path $gitDir }
$leasesFile = Join-Path $gitDir "sync-leases"

$now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$lines = @()
if (Test-Path $leasesFile) {
    $lines = @(Get-Content $leasesFile | Where-Object {
        $p = $_ -split "`t"
        $p.Count -eq 3 -and [long]$p[0] -gt $now
    })
}
foreach ($f in $Files) {
    $lines = @($lines | Where-Object { $p = $_ -split "`t"; -not ($p[1] -eq $Session -and $p[2] -eq $f) })
    $lines += "$($now + $Ttl)`t$Session`t$f"
}
# BOM-less UTF-8 so the bash twin can read the same file
[System.IO.File]::WriteAllLines($leasesFile, [string[]]$lines, (New-Object System.Text.UTF8Encoding($false)))
Write-Output "[git-sync] leased $($Files.Count) file(s) to '$Session' for $([int]($Ttl / 60))m"
