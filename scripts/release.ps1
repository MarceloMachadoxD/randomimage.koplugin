<#
.SYNOPSIS
  Builds the release zip of the RandomImage plugin for the Kindle.

.DESCRIPTION
  Reads the version from _meta.lua, runs the busted tests (unless -SkipTests),
  and writes dist/randomimage.koplugin-v<version>.zip plus a .sha256 file.
  The zip holds a single top-level folder, randomimage.koplugin, so the user
  only has to extract it into /mnt/us/koreader/plugins/ on the Kindle.

  Only the files the plugin needs at run time are included. Tests, docs,
  steering and git files are left out.

  Works on Windows PowerShell 5.1 and PowerShell 7. Entry names use forward
  slashes, because Compress-Archive on 5.1 writes backslashes that break on
  the Kindle.

.EXAMPLE
  .\scripts\release.ps1
  .\scripts\release.ps1 -SkipTests
#>
[CmdletBinding()]
param(
    [switch]$SkipTests
)

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$pluginDir = 'randomimage.koplugin'

# Files and folders shipped to the Kindle (whitelist).
$files = @(
    '_meta.lua', 'main.lua',
    'ri_core.lua', 'ri_cycle.lua', 'ri_i18n.lua', 'ri_menu.lua',
    'ri_pet.lua', 'ri_scheduler.lua', 'ri_screensaver.lua', 'ri_settings.lua',
    'ri_strip.lua', 'ri_strip_widget.lua',
    'LICENSE', 'README.md', 'README.pt-BR.md'
)
$folders = @('l10n')

# Version from _meta.lua: version = "x.y.z"
$meta = Get-Content -Raw -LiteralPath (Join-Path $root '_meta.lua')
if ($meta -notmatch 'version\s*=\s*"([^"]+)"') {
    throw 'Could not read the version from _meta.lua.'
}
$version = $Matches[1]
Write-Host "Version: $version"

# Make sure every file to ship exists.
foreach ($f in $files) {
    if (-not (Test-Path -LiteralPath (Join-Path $root $f) -PathType Leaf)) {
        throw "Missing file: $f"
    }
}
foreach ($d in $folders) {
    if (-not (Test-Path -LiteralPath (Join-Path $root $d) -PathType Container)) {
        throw "Missing folder: $d"
    }
}

# Warn when the working tree has uncommitted changes (the zip would not match a tag).
$git = Get-Command git -ErrorAction SilentlyContinue
if ($git) {
    $dirty = & git -C $root status --porcelain
    if ($dirty) {
        Write-Warning 'The working tree has uncommitted changes. Commit them before publishing.'
    }
}

if (-not $SkipTests) {
    $busted = Get-Command busted -ErrorAction SilentlyContinue
    if (-not $busted) {
        throw 'busted not found. Install it, or run with -SkipTests.'
    }
    Write-Host 'Running tests...'
    Push-Location $root
    try {
        & busted
        if ($LASTEXITCODE -ne 0) { throw 'Tests failed. Release not built.' }
    } finally {
        Pop-Location
    }
}

# Collect (source path, entry name) pairs.
$entries = New-Object System.Collections.Generic.List[object]
foreach ($f in $files) {
    $entries.Add(@{ Path = (Join-Path $root $f); Name = "$pluginDir/$f" })
}
foreach ($d in $folders) {
    $base = (Join-Path $root $d)
    Get-ChildItem -LiteralPath $base -Recurse -File | ForEach-Object {
        $rel = $_.FullName.Substring($root.Length).TrimStart('\', '/') -replace '\\', '/'
        $entries.Add(@{ Path = $_.FullName; Name = "$pluginDir/$rel" })
    }
}

$dist = Join-Path $root 'dist'
New-Item -ItemType Directory -Force -Path $dist | Out-Null
$zipPath = Join-Path $dist "randomimage.koplugin-v$version.zip"
if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$zip = [System.IO.Compression.ZipFile]::Open($zipPath, [System.IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($e in ($entries | Sort-Object { $_.Name })) {
        [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $zip, $e.Path, $e.Name, [System.IO.Compression.CompressionLevel]::Optimal)
    }
} finally {
    $zip.Dispose()
}

$hash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLower()
$hashPath = "$zipPath.sha256"
# One line, "<hash>  <file>", readable by sha256sum -c.
[System.IO.File]::WriteAllText($hashPath, "$hash  $(Split-Path -Leaf $zipPath)`n")

Write-Host ''
Write-Host "Built:  $zipPath"
Write-Host "SHA256: $hash"
Write-Host "Files:  $($entries.Count)"
Write-Host ''
Write-Host 'To publish (GitHub CLI):'
Write-Host "  git tag v$version; git push origin v$version"
Write-Host "  gh release create v$version `"$zipPath`" `"$hashPath`" --title `"v$version`" --generate-notes"
