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
$machines = ConvertFrom-Json '{"machines":[{"id":"station","name":"Test station"}]}'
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
Check '30 minutes plus one second is unknown with original last-read time' ($old.stale -and $old.scoped.Count -eq 0 -and $old.lastRead -eq $now-1800 -and $null -eq $old.weekly) $old.lastRead
$readings[2].errorCode = 'provider_closed'
$errors = @(Get-PantheonRows $seats $readings $rows $now $false | Where-Object seatId -eq 'dual')
Check 'cached percentages in an unreadable push cannot show either pool as current' (@($errors | Where-Object { -not $_.stale -or $null -ne $_.weekly -or $null -ne $_.fiveHour }).Count -eq 0) $errors.Count
$offline = @(Get-PantheonRows $seats @() $rows $now $true)
$lost = $offline | Where-Object id -eq 'beta'
Check 'failed transport keeps prior last-read times and historical measurements' ($lost.stale -and $null -eq $lost.weekly -and $lost.lastRead -eq $now-60 -and $lost.history.Count -eq 1) $lost.lastRead
$expired = @(Get-PantheonRows $seats @() $rows ($now + 7200) $true | Where-Object id -eq 'beta')[0]
Check 'at the reset an offline seat discards its previous week chart' ($expired.history.Count -eq 0 -and $expired.stale) $expired.history.Count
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
    $snapshot = Get-PantheonSnapshot $true
    Check 'collector entry point reads local registry and builds both pools' ($snapshot.status -eq 'ok' -and $snapshot.seats.Count -eq 5) $snapshot.status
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
    } finally { $process.Dispose() }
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
