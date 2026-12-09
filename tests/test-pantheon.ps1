# SPDX-FileCopyrightText: 2026 Solarity AI LLC <https://solarityai.com>
# SPDX-License-Identifier: LicenseRef-Solarity-AI-Use
param([string]$Dir, [string]$Root)
$ErrorActionPreference = 'Stop'
$checks = New-Object System.Collections.ArrayList
function Check($name, [bool]$ok, $detail) {
    [void]$checks.Add([pscustomobject]@{ Name=$name; OK=$ok; Detail="$detail" })
}
[void][IO.Directory]::CreateDirectory($Root)
. (Join-Path $Dir 'pantheon-usage.ps1')

$now = 1900000000L
function At($offset) { [DateTimeOffset]::FromUnixTimeSeconds($now + $offset).ToString('o') }
$registry = ConvertFrom-Json '{"accounts":[
  {"id":"alpha","label":"Alpha","machines":["station"],"olympusCollectors":{"quotas":"station-a"},"provider":"anthropic"},
  {"id":"beta","label":"Beta","machines":["station"],"olympusCollectors":{"quotas":"station-a"},"provider":"openai"},
  {"id":"dual","label":"Dual","machines":["station","east"],"olympusCollectors":{"quotas":"other"},"provider":"google"},
  {"id":"new","label":"New seat","machines":["east"],"olympusCollectors":{"quotas":null},"provider":"anthropic"}]}'
$machines = ConvertFrom-Json '{"machines":[{"id":"station","name":"Test station","olympusCollector":"station-current","formerCollectorNames":["station-old"]}]}'
$seats = @(ConvertFrom-PantheonRegistry $registry $machines)
Check 'live registry joins machine labels and supports a new seat without a collector' ($seats.Count -eq 4 -and $seats[2].machine -eq 'Test station, east' -and $seats[3].id -eq 'new') $seats.Count
$invalid = $false
try { $null = ConvertFrom-PantheonRegistry @{accounts=@($registry.accounts[0], $registry.accounts[0])} $null } catch { $invalid = $true }
Check 'duplicate seat ids cannot alias histories and alerts' $invalid $invalid

function Window($name,$kind,$used) {
    [pscustomobject]@{name=$name;kind=$kind;usedPercent=$used;resetsAt=(At 7200)}
}
function Reading($collector,$tool,$age,$windows,$errorCode) {
    [pscustomobject]@{collector=$collector;tool=$tool;observedAt=(At (-$age));receivedAt=(At (-$age));windows=$windows;errorCode=$errorCode}
}
$readings = @(
    Reading 'STATION-A' 'claude' 1800 @((Window 'Sonnet' 'weekly' 100),(Window 'Week' 'weekly' 0),(Window 'Session' 'session' 0)) $null
    Reading 'station-a' 'codex' 60 @((Window 'Week' 'weekly' 76),(Window 'Session' 'session' 33)) $null
    Reading 'other' 'antigravity' 10 @((Window 'Claude and GPT · week' 'weekly' 81),(Window 'Gemini · week' 'weekly' 24),(Window 'Claude and GPT · 5 hours' 'session' 5)) $null
)
$rows = @(Get-PantheonRows $seats $readings @() $now $false)
Check 'sort by weekly share, including a true zero ahead of unavailable seats' (($rows.id -join ',') -eq 'dual:claude-gpt,beta,dual:gemini,alpha,new') ($rows.id -join ',')
Check 'detail retains model-specific windows separately from pooled rows' ($rows[3].scoped.Count -eq 1 -and $rows[3].scoped[0].name -eq 'Sonnet' -and $rows[3].scoped[0].used -eq 100 -and $rows[0].scoped.Count -eq 0) $rows[3].scoped.Count
Check 'provider and collector identify the seat even when two share a collector' ($rows[1].weekly -eq 76 -and $rows[3].weekly -eq 0) $rows[1].weekly
Check 'both pools retain independent limits when Olympus omits window ids' ($rows[0].seatId -eq $rows[2].seatId -and $rows[0].fiveHour -eq 5 -and $null -eq $rows[2].fiveHour) $rows[0].id
Check 'exactly 30 minutes is fresh, and missing usage stays null' (-not $rows[3].stale -and $rows[4].stale -and $null -eq $rows[4].weekly) $rows[3].lastRead
$oldRows = @(Get-PantheonRows $seats $readings $rows ($now + 1) $false)
$old = $oldRows | Where-Object id -eq 'alpha'
Check 'an older readable share retains its real age without current limits' ($old.stale -and $old.scoped.Count -eq 0 -and $old.lastRead -eq $now-1800 -and $old.weekly -eq 0) $old.lastRead
# A failed push can retain valid-looking numbers. A newer push for the other pool
# must not displace the most recent actual observation of this one.
$closed = Reading 'other' 'antigravity' 1 @((Window 'Gemini · week' 'weekly' 100)) 'antigravity_closed'
$alternate = Reading 'station-a' 'antigravity' 300 @((Window 'Gemini · week' 'weekly' 13),(Window 'Claude and GPT · week' 'weekly' 37)) $null
$gemini = Reading 'relay' 'antigravity' 8 @((Window 'Gemini · week' 'weekly' 0),(Window 'Gemini · 5 hours' 'session' 14)) $null
$expiredPush = Reading 'second-relay' 'antigravity' 2 @((Window 'Claude and GPT · week' 'weekly' 0)) $null
$expiredPush.windows[0].resetsAt = At (-1)
$invalidPush = Reading 'relay' 'antigravity' 3 @((Window 'Gemini · week' 'weekly' 'bad')) $null
$newPoolRows = @(Get-PantheonRows $seats @($closed,$gemini,$expiredPush,$invalidPush,$alternate) @() $now $false)
$g = $newPoolRows | Where-Object id -eq 'dual:gemini'
$c = $newPoolRows | Where-Object id -eq 'dual:claude-gpt'
Check 'newest readable weekly observation per pool wins across all collectors' ($g.weekly -eq 0 -and $g.fiveHour -eq 14 -and $g.lastRead -eq $now-8 -and $c.weekly -eq 37 -and $c.lastRead -eq $now-300) "$($g.weekly),$($c.weekly)"
$cacheNewer = @(Get-PantheonRows $seats @($alternate) $newPoolRows $now $false | Where-Object id -eq 'dual:gemini')[0]
Check 'an older live result never replaces a later cached observation' ($cacheNewer.weekly -eq 0 -and $cacheNewer.stale -and $cacheNewer.lastRead -eq $g.lastRead) $cacheNewer.weekly

$aliasReading = Reading 'station-old' 'claude' 30 @((Window 'Week' 'weekly' 42)) $null
$aliasReading.observedAt = [DateTimeOffset]::Parse($aliasReading.observedAt).ToOffset([TimeSpan]::FromHours(-8)).ToString('o')
$foreign = Reading 'elsewhere' 'claude' 1 @((Window 'Week' 'weekly' 99)) $null
$aliasRows = @(Get-PantheonRows $seats @($readings[0],$aliasReading,$foreign) @() $now $false)
$aliasSeat = $aliasRows | Where-Object id -eq 'alpha'
$noMatch = $aliasRows | Where-Object id -eq 'new'
Check 'machine aliases compete by observation instant without mixing accounts using the same tool' ($aliasSeat.weekly -eq 42 -and $aliasSeat.lastRead -eq $now-30 -and $null -eq $noMatch.weekly) $aliasSeat.weekly
$readings[2].errorCode = 'provider_closed'
$errors = @(Get-PantheonRows $seats $readings $rows $now $false | Where-Object seatId -eq 'dual')
Check 'errors preserve both prior percentages and timestamps as last known' ($errors.Count -eq 2 -and ($errors.weekly -join ',') -eq '81,24' -and @($errors | Where-Object { -not $_.stale -or $_.lastRead -ne $now-10 -or $null -ne $_.fiveHour }).Count -eq 0) $errors.Count
$closedOnly = @(Get-PantheonRows $seats @($closed) @() $now $false | Where-Object seatId -eq 'dual')
Check 'an error with numbers and no prior reading leaves both values and ages unknown' (@($closedOnly | Where-Object { $null -ne $_.weekly -or $null -ne $_.lastRead }).Count -eq 0) $closedOnly.Count
$offline = @(Get-PantheonRows $seats @() $rows $now $true)
$lost = $offline | Where-Object id -eq 'beta'
Check 'failed transport keeps prior last-read times and historical measurements' ($lost.stale -and $lost.weekly -eq 76 -and $lost.lastRead -eq $now-60 -and $lost.history.Count -eq 1) $lost.lastRead
$expired = @(Get-PantheonRows $seats @() $rows ($now + 7200) $true | Where-Object id -eq 'beta')[0]
Check 'at the reset an offline seat discards its previous week chart' ($expired.history.Count -eq 0 -and $expired.stale -and $null -eq $expired.weekly) $expired.history.Count
$t = $rows | Where-Object id -eq 'beta'
$next = @(Get-PantheonRows $seats $readings $rows $now $false | Where-Object id -eq 'beta')[0]
Check 'same reading is never appended twice to history' ($next.history.Count -eq 1 -and $next.history[0].t -eq $t.lastRead) $next.history.Count
$readings[1].observedAt = At 1
$readings[1].windows[0].resetsAt = At 7500
$t.history += [pscustomobject]@{t=($now + 7200 - 604800); p=1}
$drift = @(Get-PantheonRows $seats $readings $rows ($now+1) $false | Where-Object id -eq 'beta')[0]
Check 'five-minute reset drift keeps this week and prunes points before its revised start' ($drift.history.Count -eq 2 -and $drift.history[0].t -eq $t.lastRead -and $drift.history[1].t -eq $now+1) $drift.history.Count
$readings[1].windows[0].resetsAt = At 610000
$reset = @(Get-PantheonRows $seats $readings $rows ($now+1) $false | Where-Object id -eq 'beta')[0]
Check 'new weekly reset starts a separate burn-up chart' ($reset.history.Count -eq 1 -and $reset.history[0].t -eq $now+1) $reset.history.Count
$readings[1].windows[0].usedPercent = 'bad'
$bad = @(Get-PantheonRows $seats $readings @() $now $false | Where-Object id -eq 'beta')[0]
Check 'malformed percentage is unreadable' ($bad.stale -and $null -eq $bad.weekly) $bad.stale

$readings[1].observedAt = 'unreadable-time'
$readings[1].windows[0].usedPercent = 60
$badClock = @(Get-PantheonRows $seats $readings @() $now $false | Where-Object id -eq 'beta')[0]
Check 'a recent upload cannot turn an invalid observation timestamp into fresh usage' ($badClock.stale -and $null -eq $badClock.weekly) $badClock.stale
$originalLocal = $env:LOCALAPPDATA
$originalRegistry = $env:PANTHEON_REGISTRY_DIR
try {
    $env:LOCALAPPDATA = Join-Path $Root ([Guid]::NewGuid().ToString('n'))
    $env:PANTHEON_REGISTRY_DIR = $Root
    $none = Get-PantheonSnapshot $false
    Check 'first open explains the missing token before using the network' ($none.status -eq 'no_token' -and $none.message -match 'olympus.read') $none.status
    $testToken = New-Object Security.SecureString
    'fixture-value'.ToCharArray() | ForEach-Object { $testToken.AppendChar($_) }
    Save-PantheonToken -Token $testToken
    Save-PantheonToken -Token $testToken
    $stored = Get-PantheonToken
    $encrypted = [IO.File]::ReadAllText((Join-Path $env:LOCALAPPDATA 'PantheonWidget\olympus-token.dpapi'))
    Check 'user-scoped token round trips and can be replaced without exposing its value on disk' ($stored.Length -eq $testToken.Length -and -not $encrypted.Contains('fixture-value')) $stored.Length
    Write-PantheonCache (Join-Path $Root 'accounts.json') $registry
    Write-PantheonCache (Join-Path $Root 'machines.json') $machines
    function Invoke-RestMethod($Method, $Uri, $Headers, $Body, $ContentType, $MaximumRedirection, $TimeoutSec, $ErrorAction) {
        $request = ConvertFrom-Json $Body
        if ($Method -ne 'Post' -or $Uri -ne 'https://olympus-pantheon.up.railway.app/api/mcp' -or
                $MaximumRedirection -ne 0 -or $Headers.Authorization -notlike 'Bearer *' -or
                $request.method -ne 'tools/call' -or $request.params.name -ne 'olympus_ai_usage' -or
                -not $request.params.arguments.crossDomain) { throw 'Unexpected test request.' }
        return @{ result=@{isError=$false; structuredContent=@{quotas=@{ readings=$readings }}} }
    }
    $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    $readings = @(
        Reading 'other' 'antigravity' 1 @((Window 'Gemini · week' 'weekly' 0)) 'antigravity_closed'
        Reading 'cli-station' 'antigravity' 30 @((Window 'Gemini · week' 'weekly' 2),(Window 'Gemini · 5 hours' 'session' 7),
            (Window 'Claude and GPT · week' 'weekly' 30),(Window 'Claude and GPT · 5 hours' 'session' 60)) $null
    )
    $snapshot = Get-PantheonSnapshot $true
    Check 'collector entry point reads local registry and builds both pools' ($snapshot.status -eq 'ok' -and $snapshot.seats.Count -eq 5) $snapshot.status
    $snapGemini = $snapshot.seats | Where-Object id -eq 'dual:gemini'
    $snapClaude = $snapshot.seats | Where-Object id -eq 'dual:claude-gpt'
    Check 'normal snapshot selects alternate CLI collector for both Antigravity pools' (
        -not $snapGemini.stale -and $snapGemini.weekly -eq 2 -and $snapGemini.fiveHour -eq 7 -and
        -not $snapClaude.stale -and $snapClaude.weekly -eq 30 -and $snapClaude.fiveHour -eq 60) "$($snapGemini.weekly),$($snapClaude.weekly)"
    # Exercise the normal PowerShell 5.1 process boundary with a non-ASCII label and an OEM output code page.
    $registry.accounts[0].label = 'Café'
    Write-PantheonCache (Join-Path $Root 'accounts.json') $registry
    $entry = (Join-Path $Dir 'pantheon-usage.ps1').Replace("'", "''")
    $program = "`$ProgressPreference = 'SilentlyContinue'
        [Console]::OutputEncoding = [Text.Encoding]::GetEncoding(850)
        function Invoke-RestMethod { return @{ result=@{isError=`$false; structuredContent=@{quotas=@{readings=@()}}} } }
        & '$entry'"
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($program))
    $info = New-Object Diagnostics.ProcessStartInfo (Join-Path $PSHOME 'powershell.exe')
    $info.Arguments = "-NoProfile -ExecutionPolicy Bypass -EncodedCommand $encoded"
    $info.UseShellExecute = $false; $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.StandardOutputEncoding = [Text.UTF8Encoding]::new($false, $true)
    $process = [Diagnostics.Process]::Start($info)
    try {
        $out = $process.StandardOutput.ReadToEnd()
        $process.WaitForExit()
        $emitted = ConvertFrom-Json $out
        Check 'PowerShell process emits a UTF-8 seat label, independently of the OEM code page' ($process.ExitCode -eq 0 -and 'Café' -in $emitted.seats.name) $emitted.status
        $storedPool = $emitted.seats | Where-Object id -eq 'dual:claude-gpt'
        Check 'restarted collector preserves the last readable percentage and original age' (
            $storedPool.stale -and $storedPool.weekly -eq 30 -and $storedPool.lastRead -eq $now-30) $storedPool.lastRead
    } finally { $process.Dispose() }
    # Same live collector and CLI used by the installed widget, with the HTTP transport stubbed above.
    $snapDir = Join-Path $Root 'snapshot [fixture]'
    $widget = Join-Path $Dir 'pantheon-widget.ps1'
    & $widget -Snapshot $snapDir
    $snapshotExit = $LASTEXITCODE
    $files = @(Get-ChildItem -LiteralPath $snapDir -File | Sort-Object Name)
    Check 'snapshot command exits successfully with exactly the two PNGs' (
        $snapshotExit -eq 0 -and ($files.Name -join ',') -eq 'overview.png,pill.png') $snapshotExit
    Add-Type -AssemblyName PresentationFramework, System.Drawing
    $dimensions = @{}
    foreach ($file in $files) {
        $bitmap = [Drawing.Bitmap]::FromFile($file.FullName)
        try {
            Check "snapshot $($file.Name) decodes as a nonblank PNG" (
                $bitmap.RawFormat.Guid -eq [Drawing.Imaging.ImageFormat]::Png.Guid -and
                $bitmap.GetPixel([int]($bitmap.Width/2), [int]($bitmap.Height/2)).A -gt 0) $bitmap.Size
            $dimensions[$file.Name] = $bitmap.Size
        } finally { $bitmap.Dispose() }
    }
    $dpi = [Windows.Media.VisualTreeHelper]::GetDpi([Windows.Controls.Border]::new()).DpiScaleX
    $area = [Windows.SystemParameters]::WorkArea
    $overview = $dimensions['overview.png']
    $fullPill = $dimensions['pill.png']
    Check 'snapshot overview fills the primary work area and pill stays taskbar sized' (
        [Math]::Abs($overview.Width - $area.Width * $dpi) -le 1 -and
        [Math]::Abs($overview.Height - $area.Height * $dpi) -le 1 -and
        [Math]::Abs($fullPill.Height - 35 * $dpi) -le 1) "$overview, $fullPill"
    # Changing the registry changes the rendered pill even when writing to the same folder.
    $oneAccount = @{accounts=@($registry.accounts[0])}
    Write-PantheonCache (Join-Path $Root 'accounts.json') $oneAccount
    try {
        & $widget -Snapshot $snapDir
        $pill = [Drawing.Bitmap]::FromFile((Join-Path $snapDir 'pill.png'))
        try { Check 'repeat snapshot reflects a smaller live roster' (
            $LASTEXITCODE -eq 0 -and $pill.Width -lt $fullPill.Width) $pill.Width }
        finally { $pill.Dispose() }
    } finally {
        Write-PantheonCache (Join-Path $Root 'accounts.json') $registry
        $null = Get-PantheonRegistry (Join-Path $env:LOCALAPPDATA 'PantheonWidget') $true
    }
    $env:PANTHEON_REGISTRY_DIR = Join-Path $Root 'unavailable-checkout'
    $cached = Get-PantheonSnapshot $true
    Check 'saved roster survives a temporarily unavailable registry' ($cached.status -eq 'ok' -and $cached.seats.Count -eq 5) $cached.seats.Count
} finally {
    $env:LOCALAPPDATA = $originalLocal
    $env:PANTHEON_REGISTRY_DIR = $originalRegistry
}
. (Join-Path $PSScriptRoot 'test-pantheon-alerts.ps1')
. (Join-Path $PSScriptRoot 'test-pantheon-view.ps1')
$failed = @($checks | Where-Object { -not $_.OK })
foreach ($check in $failed) { Write-Host "FAIL $($check.Name): $($check.Detail)" }
Write-Host ("PASS={0} FAIL={1}" -f ($checks.Count-$failed.Count), $failed.Count)
if ($failed.Count -gt 0) { exit 1 }
