# Release file leases taken with claim.ps1.
#
# Usage: release.ps1 [-Session <name>] [file...]   (no files = release ALL
# leases held by the session)
[CmdletBinding()]
param(
    [Parameter()][string]$Session = $(if ($env:GIT_SYNC_SESSION) { $env:GIT_SYNC_SESSION } else { "$env:USERNAME@$env:COMPUTERNAME" }),
    [Parameter(Position = 0, ValueFromRemainingArguments = $true)][string[]]$Files
)
$ErrorActionPreference = "SilentlyContinue"

$gitDir = git rev-parse --git-dir 2>$null
if (-not $gitDir) { Write-Output "not a git repo"; exit 1 }
if (-not [System.IO.Path]::IsPathRooted($gitDir)) { $gitDir = Join-Path (Get-Location).Path $gitDir }
$leasesFile = Join-Path $gitDir "sync-leases"
if (-not (Test-Path $leasesFile)) { Write-Output "[git-sync] no leases recorded"; exit 0 }

$now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$lines = @(Get-Content $leasesFile | Where-Object {
    $p = $_ -split "`t"
    $p.Count -eq 3 -and [long]$p[0] -gt $now
})
if (-not $Files -or $Files.Count -eq 0) {
    $lines = @($lines | Where-Object { ($_ -split "`t")[1] -ne $Session })
    Write-Output "[git-sync] released all leases held by '$Session'"
} else {
    foreach ($f in $Files) {
        $lines = @($lines | Where-Object { $p = $_ -split "`t"; -not ($p[1] -eq $Session -and $p[2] -eq $f) })
    }
    Write-Output "[git-sync] released $($Files.Count) file(s) from '$Session'"
}
# BOM-less UTF-8 so the bash twin can read the same file
[System.IO.File]::WriteAllLines($leasesFile, [string[]]$lines, (New-Object System.Text.UTF8Encoding($false)))
