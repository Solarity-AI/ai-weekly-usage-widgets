# SPDX-FileCopyrightText: 2026 Solarity AI LLC <https://solarityai.com>
# SPDX-License-Identifier: LicenseRef-Solarity-AI-Use
<#
.SYNOPSIS
    Builds the release downloads in dist\ and checks that the version is the same everywhere.
.DESCRIPTION
    dist\ai-usage-taskbar-widgets.zip   the Pantheon widget, "Install Pantheon widget.cmd" and the README
    dist\SHA256SUMS.txt                 checksum of the zip
    dist\release-notes.md               this version's section of CHANGELOG.md

    The version comes from $script:Version in the widget. It must match the newest CHANGELOG.md heading and, when
    -Version is given (the release workflow passes the tag without its "v"), that value too.
.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File tools\package.ps1
#>
param([string]$Version)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$root = Split-Path -Parent $PSScriptRoot
$dist = Join-Path $root 'dist'

$widgetSrc = [IO.File]::ReadAllText((Join-Path $root 'pantheon-widget\pantheon-widget.ps1'))
$m = [regex]::Match($widgetSrc, "(?m)^\`$script:Version\s*=\s*'([0-9]+\.[0-9]+\.[0-9]+)'")
if (-not $m.Success) { throw 'No $script:Version found in pantheon-widget.ps1' }
$ver = $m.Groups[1].Value
$changelog = [IO.File]::ReadAllText((Join-Path $root 'CHANGELOG.md'))
$h = [regex]::Match($changelog, '(?m)^## \[?([0-9]+\.[0-9]+\.[0-9]+)\]?')
if (-not $h.Success -or $h.Groups[1].Value -ne $ver) { throw "CHANGELOG.md's newest entry ($($h.Groups[1].Value)) is not the widget version ($ver)" }
if ($Version -and $Version -ne $ver) { throw "Tag version $Version does not match the widget version $ver" }

# This version's notes: from its heading to the next "## " heading.
$start = $h.Index + $h.Length
$next = [regex]::Match($changelog.Substring($start), '(?m)^## ')
$notes = $(if ($next.Success) { $changelog.Substring($start, $next.Index) } else { $changelog.Substring($start) })
$notes = ($notes -replace '^[^\n]*\n', '').Trim()

if (Test-Path -LiteralPath $dist) { Remove-Item -LiteralPath $dist -Recurse -Force }
[void](New-Item -ItemType Directory -Path $dist)
$widgets = @{ 'pantheon-widget' = @('pantheon-widget.ps1', 'pantheon-usage.ps1', 'pantheon-credentials.ps1', 'pantheon-alerts.ps1', 'pantheon-view.ps1', 'install.ps1', 'uninstall.ps1', 'watchdog.ps1', 'widget-release-update.ps1') }
$launchers = @{ 'pantheon-widget' = 'Install Pantheon widget.cmd' }
foreach ($l in $launchers.Values) { if (-not (Test-Path -LiteralPath (Join-Path $root $l))) { throw "Missing $l" } }

function ConvertTo-ZipReadme([string]$Text, [string]$Version) {
    $repo = 'Solarity-AI/pantheon-ai-weekly-usage-widgets'
    $isLocal = { param($u) $u -and $u -notmatch '^(?:[a-z][a-z0-9+.-]*:|#|/)' }
    $Text = [regex]::Replace($Text, '(src|href)="([^"]+)"', { param($m) if (& $isLocal $m.Groups[2].Value) { '{0}="https://raw.githubusercontent.com/{1}/v{2}/{3}"' -f $m.Groups[1].Value, $repo, $Version, $m.Groups[2].Value } else { $m.Value } })
    $Text = [regex]::Replace($Text, '\]\(([^)\s]+)\)', { param($m)
        $u = $m.Groups[1].Value
        if (-not (& $isLocal $u)) { return $m.Value }
        $base = $(if ($u -match '\.(png|jpe?g|gif|svg|webp)$') { "https://raw.githubusercontent.com/$repo/v$Version/" } else { "https://github.com/$repo/blob/v$Version/" })
        return '](' + $base + $u + ')' })
    return $Text
}

function New-Zip([string]$Path, [string[]]$Folders, [bool]$WithReadme) {
    # Each widget folder comes with its double-click installer ("Install <Name> widget.cmd") at the zip root.
    # Entries use forward slashes and sit at the zip's root, so "Extract All" gives a folder holding the widget folders.
    $zip = [IO.Compression.ZipFile]::Open($Path, 'Create')
    try {
        foreach ($folder in $Folders) {
            foreach ($file in $widgets[$folder]) {
                [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, (Join-Path $root "$folder\$file"), "$folder/$file", 'Optimal')
            }
        }
        foreach ($folder in $Folders) {
            $launcher = $launchers[$folder]
            [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, (Join-Path $root $launcher), $launcher, 'Optimal')
        }
        if ($WithReadme) {
            # The zip has no docs\ or macos\ folder: point the README's relative links and images at this release on GitHub.
            $entry = $zip.CreateEntry('README.md', 'Optimal')
            $w = New-Object IO.StreamWriter($entry.Open(), (New-Object Text.UTF8Encoding($false)))
            try { $w.Write((ConvertTo-ZipReadme ([IO.File]::ReadAllText((Join-Path $root 'README.md'))) $ver)) } finally { $w.Dispose() }
        }
    } finally { $zip.Dispose() }
}
New-Zip (Join-Path $dist 'ai-usage-taskbar-widgets.zip') @('pantheon-widget') $true

$sums = Get-ChildItem -LiteralPath $dist -Filter *.zip | Sort-Object Name | ForEach-Object { '{0}  {1}' -f (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant(), $_.Name }
[IO.File]::WriteAllText((Join-Path $dist 'SHA256SUMS.txt'), (($sums -join "`n") + "`n"), (New-Object Text.UTF8Encoding($false)))
$verify = "Verify a download in PowerShell: ``Get-FileHash .\ai-usage-taskbar-widgets.zip`` and compare with ``SHA256SUMS.txt``."
[IO.File]::WriteAllText((Join-Path $dist 'release-notes.md'), ($notes + "`n`n" + $verify + "`n"), (New-Object Text.UTF8Encoding($false)))

"Packaged version $ver into dist\:"
Get-ChildItem -LiteralPath $dist | ForEach-Object { '  {0,-32} {1,8:N0} bytes' -f $_.Name, $_.Length }
