<#
  Copies the addon (SpicyLootRolls\) into your WoW AddOns folder, to try changes in game before
  a release. The folder comes from WOW_ADDONS_DIR in .env (copy .env.example to .env first).

    .\scripts\sync-local.ps1          copy it
    .\scripts\sync-local.ps1 -WhatIf  show what would be copied, change nothing

  Then /reload in game. New files (sounds, icons, a new .lua) need a full game restart.
  The installed folder is made an exact copy: files that aren't in the repo are removed from it.
#>
param([switch]$WhatIf)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$envFile = Join-Path $root '.env'

if (-not (Test-Path $envFile)) {
    Write-Host "No .env file. Copy .env.example to .env and set WOW_ADDONS_DIR." -ForegroundColor Red
    exit 1
}

# KEY=VALUE lines; # starts a comment
$settings = @{}
foreach ($line in Get-Content $envFile) {
    $text = $line.Trim()
    if ($text -eq '' -or $text.StartsWith('#')) { continue }
    $eq = $text.IndexOf('=')
    if ($eq -lt 1) { continue }
    $settings[$text.Substring(0, $eq).Trim()] = $text.Substring($eq + 1).Trim().Trim('"')
}

$addons = $settings['WOW_ADDONS_DIR']
if (-not $addons) {
    Write-Host "WOW_ADDONS_DIR isn't set in .env." -ForegroundColor Red
    exit 1
}
if (-not (Test-Path $addons)) {
    Write-Host "WOW_ADDONS_DIR doesn't exist: $addons" -ForegroundColor Red
    exit 1
}

$source = Join-Path $root 'SpicyLootRolls'
$target = Join-Path $addons 'SpicyLootRolls'

# Files the game hasn't seen yet: those need a restart, not just a /reload
$newFiles = @()
if (Test-Path $target) {
    $newFiles = @(Get-ChildItem $source -Recurse -File | Where-Object {
        -not (Test-Path (Join-Path $target $_.FullName.Substring($source.Length + 1)))
    })
}

if ($WhatIf) {
    Write-Host "Would copy $source"
    Write-Host "       to $target"
    foreach ($f in $newFiles) { Write-Host ("  new: " + $f.FullName.Substring($source.Length + 1)) }
    exit 0
}

if (Get-Command robocopy -ErrorAction SilentlyContinue) {
    # /MIR: an exact copy. Exit codes below 8 mean it worked.
    robocopy $source $target /MIR /NJH /NJS /NDL /NFL /NP | Out-Null
    if ($LASTEXITCODE -ge 8) {
        Write-Host "robocopy failed (exit code $LASTEXITCODE). Is the game holding a file open?" -ForegroundColor Red
        exit 1
    }
} else {
    if (Test-Path $target) { Remove-Item $target -Recurse -Force }
    Copy-Item $source $target -Recurse
}

$version = (Select-String -Path (Join-Path $source 'SpicyLootRolls.toc') -Pattern '^## Version:\s*(.+)$').Matches[0].Groups[1].Value.Trim()
Write-Host "Copied Spicy Loot Rolls $version to $target" -ForegroundColor Green
if ($newFiles.Count -gt 0) {
    Write-Host ("{0} new file(s): restart the game (a /reload won't load them)." -f $newFiles.Count) -ForegroundColor Yellow
} else {
    Write-Host "Type /reload in game."
}
