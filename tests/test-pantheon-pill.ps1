# SPDX-FileCopyrightText: 2026 Solarity AI LLC <https://solarityai.com>
# SPDX-License-Identifier: LicenseRef-Solarity-AI-Use
# Loaded by the offscreen Pantheon view tests with the real pill XAML, brushes and shared helpers.
& {
    $time = [DateTimeOffset]::FromUnixTimeSeconds(1900000000)
    $epoch = $time.ToUnixTimeSeconds()
    $rows = @(
        @{seatId='atlas'; name='Atlas'; weekly=0; fiveHour=99; lastRead=$epoch},
        @{seatId='atmos'; name='Atmos'; weekly=84; lastRead=$epoch},
        @{seatId='zeta'; name='Artemis'; weekly=84; lastRead=$epoch},
        @{seatId='dual'; name='Hyperion · Gemini'; weekly=19; lastRead=$epoch},
        @{seatId='dual'; name='Hyperion · Claude and GPT'; weekly=93; lastRead=$epoch},
        @{seatId='empty'; name='Elm'; weekly=$null; fiveHour=100},
        @{seatId='expired'; name='Old'; weekly=80; reset=$epoch; lastRead=$epoch},
        @{seatId='older'; name='Orion'; weekly=58; stale=$true; lastRead=$epoch-7200})
    foreach ($compact in $false,$true) {
        $script:Settings = @{compact=$compact}
        $pv = New-PillVisual
        $script:Pills = @($pv)
        Set-PantheonPillState @{} $rows $theme @{status='ok'} $time.UtcDateTime
        $metrics = $script:PillState.metrics
        $labels = $metrics.label -join ' '
        Check "weekly usage descends, name breaks ties, unknowns come last, compact=$compact" ($labels -eq 'HY AR ATM OR AT ELM OLD') $labels
        $text = $metrics.value -join ' '
        Check "weekly-only pill uses the higher pool, keeps zero, marks old data, compact=$compact" ($text -eq '93% 84% 84% 58%* 0% — —') $text
        $colors = $metrics.level -join ' '
        Check "pill colours only for meaning: neutral below 90%, amber at 90-99%, red only at 100%, compact=$compact" ($colors -eq 'amber neutral neutral neutral neutral gray gray') $colors
        $desc = [Windows.Automation.AutomationProperties]::GetName($pv.UI.Pill)
        Check "accessible pill gives full names and reading age, compact=$compact" ($desc -like '*Hyperion 93% weekly*Orion 58% weekly, last read 2h 0m ago*' -and $desc -notlike '*99%*') $desc
        $cells = @($pv.UI.PillContent.Children | Where-Object { $_ -is [Windows.Controls.Border] })
        $hairlines = @($pv.UI.PillContent.Children | Where-Object { $_ -is [Windows.Shapes.Rectangle] })
        $actualText = @($cells | ForEach-Object { $_.Child.Child.Children[1].Text }) -join ' '
        Check "visible pill cells render all weekly values with the level brush, compact=$compact" (
            $actualText -eq $text -and $cells[0].Child.Child.Children[1].Foreground -eq (Get-PantheonFrame $theme.name).amber -and
            $cells[1].Child.Child.Children[1].Foreground -eq (Get-PantheonFrame $theme.name).fg) $actualText
        Check "a 1 DIP inset hairline sits between cells and the side padding is even, compact=$compact" (
            $hairlines.Count -eq $cells.Count - 1 -and @($hairlines | Where-Object { $_.Width -ne 1 -or $_.Height -ge 35 }).Count -eq 0 -and
            @($cells | Where-Object { $_.Padding.Left -ne $_.Padding.Right -or $_.Padding.Left -lt 8 }).Count -eq 0) "$($hairlines.Count) hairlines"
        $scoredRows = @($rows | ForEach-Object { $copy = @{} + $_; $copy.score = [pscustomobject]@{score=12; band='red'; parts=@()}; $copy })
        Set-PantheonPillState @{} $scoredRows $theme @{status='ok'; scoresStatus='ok'} $time.UtcDateTime
        $scoredMetrics = $script:PillState.metrics
        $scoredDesc = [Windows.Automation.AutomationProperties]::GetName($pv.UI.Pill)
        Check "the pill stays weekly-only when scores arrive, compact=$compact" (
            ($scoredMetrics.value -join ' ') -eq $text -and ($scoredMetrics.level -join ' ') -eq $colors -and
            ($scoredMetrics.label -join ' ') -eq $labels -and $scoredDesc -eq $desc) ($scoredMetrics.value -join ' ')
        $pv.UI.Pill.Measure([Windows.Size]::new([double]::PositiveInfinity,35))
        Check "pill expands to its measured cells, compact=$compact" ($pv.UI.Pill.DesiredSize.Width -ge $cells.Count * 36) $pv.UI.Pill.DesiredSize.Width
        Set-PantheonPillState @{} @() $theme @{status='no_token'} $time.UtcDateTime
        Check "token setup replaces the previous account cells, compact=$compact" (
            $pv.UI.PillContent.Children.Count -eq 1 -and $pv.UI.PillContent.Children[0].Text -eq 'Pantheon · Add token') $pv.UI.PillContent.Children[0].Text
        $pv.Win.Close()
    }
    # Pace risk (#464): a seat whose overview pace word is amber shows its weekly share in the 1 amber on the pill;
    # an on-pace seat stays neutral, an old reading never warns, and red stays for 100% only.
    $paceClock = [DateTime]::UtcNow
    $paceRows = @((New-PantheonRenderData 'sample' $paceClock).seats)
    $paceMetrics = @(Get-PantheonPillMetrics $paceRows $paceClock)
    $paceOf = @{}; foreach ($m in $paceMetrics) { $paceOf[$m.name] = $m }
    $risky = @($paceRows | Where-Object { Test-PantheonPaceRisk (Get-PantheonPace $_ $paceClock) } | ForEach-Object { $_.name })
    Check 'a seat marked Too fast on the overview shows its weekly share in amber on the pill' (
        $risky -contains 'Atlas' -and
        @($risky | Where-Object { $paceOf[$_].level -ne 'amber' -or $paceOf[$_].description -notlike '*too fast*' }).Count -eq 0 -and
        @($paceMetrics | Where-Object { $_.name -notin $risky -and $_.level -ne 'neutral' }).Count -eq 0) (($paceMetrics | ForEach-Object { "$($_.name) $($_.level)" }) -join ', ')
    $staleRisk = @($paceRows | ForEach-Object { $c = $_.PSObject.Copy(); $c.lastRead = $c.lastRead - 7200; $c })
    Check 'an old reading never shows the pace cue on the pill' (
        @(Get-PantheonPillMetrics $staleRisk $paceClock | Where-Object { $_.level -ne 'neutral' }).Count -eq 0) ''
    $atLimit = @($paceRows | ForEach-Object { $c = $_.PSObject.Copy(); if ($c.name -in $risky) { $c.weekly = 100 }; $c })
    Check 'a seat at its limit stays red on the pill, never amber' (
        @(Get-PantheonPillMetrics $atLimit $paceClock | Where-Object { $_.name -in $risky -and $_.level -ne 'red' }).Count -eq 0) ''
    [array]::Reverse($rows)
    $refreshed = @(Get-PantheonPillMetrics $rows $time.UtcDateTime)
    Check 'unchanged readings keep their order when collection order reverses' (($refreshed.label -join ' ') -eq $labels) ($refreshed.label -join ' ')
    $hueOf = @{}; foreach ($m in $refreshed) { $hueOf[$m.label] = $m.hue }
    Check 'each account label has an HW hue' (@($refreshed | Where-Object { $_.hue -notin $script:PantheonHues }).Count -eq 0) ($refreshed.hue -join ' ')
    ($rows | Where-Object { $_.seatId -eq 'atlas' }).weekly = 97
    $changed = @(Get-PantheonPillMetrics $rows $time.UtcDateTime)
    Check 'updated usage moves the account while preserving its abbreviation' (($changed.label -join ' ') -eq 'AT HY AR ATM OR ELM OLD') ($changed.label -join ' ')
    Check 'updated usage keeps each account''s hue' (@($changed | Where-Object { $hueOf[$_.label] -ne $_.hue }).Count -eq 0) ($changed.hue -join ' ')
    $pv = New-PillVisual; $script:Pills = @($pv); $script:Settings = @{compact=$false}
    Set-PantheonPillState @{} $rows $theme @{status='ok'} $time.UtcDateTime
    $first = $pv.UI.PillContent.Children[0].Child.Child
    $head = $first.Children[0]
    # Third design pass (#454): an 8 DIP dot and a label of at least 11 DIP balance the 17 DIP share; the 2 lines fit
    # the 33 DIP inside the pill's 1 DIP neutral hairline with air above and below, centred.
    Check 'pill cells lead with a bold 17 DIP weekly share under an 8 DIP hue dot and a muted label of 11 DIP or more' (
        $first.Children[1].FontSize -eq 17 -and $first.Children[1].FontWeight -eq [Windows.FontWeights]::Bold -and
        [string]$head.Children[0].Fill -eq ('#FF' + $script:PillState.metrics[0].hue.TrimStart('#')) -and
        $head.Children[0].Width -eq 8 -and $head.Children[0].Height -eq 8 -and $head.Children[1].FontSize -ge 11 -and
        $head.Children[1].Foreground -eq (Get-PantheonFrame $theme.name).sub -and
        $head.Children[1].LineHeight + $first.Children[1].LineHeight -le 30 -and $first.VerticalAlignment -eq 'Center') "$($first.Children[1].FontSize) $($head.Children[1].FontSize)"
    Check 'the pill wears a 1 DIP neutral hairline, no rainbow rim' (
        $pv.UI.Pill.BorderBrush -is [Windows.Media.SolidColorBrush] -and $pv.UI.Pill.BorderThickness.Left -eq 1 -and
        $pv.UI.Pill.BorderBrush.Color.R -eq $pv.UI.Pill.BorderBrush.Color.G -and $pv.UI.Pill.BorderBrush.Color.G -eq $pv.UI.Pill.BorderBrush.Color.B) ([string]$pv.UI.Pill.BorderBrush)
    $pv.Win.Close()
    $script:Pills = @()
}
