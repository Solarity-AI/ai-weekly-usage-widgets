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
        Check "pill shares in the level ramp: orange from 75%, amber from 50%, green below, red only at 100%, compact=$compact" ($colors -eq 'orange orange orange amber green gray gray') $colors
        $desc = [Windows.Automation.AutomationProperties]::GetName($pv.UI.Pill)
        Check "accessible pill gives full names and reading age, compact=$compact" ($desc -like '*Hyperion 93% weekly*Orion 58% weekly, last read 2h 0m ago*' -and $desc -notlike '*99%*') $desc
        $cells = @($pv.UI.PillContent.Children | Where-Object { $_ -is [Windows.Controls.Border] })
        $hairlines = @($pv.UI.PillContent.Children | Where-Object { $_ -is [Windows.Shapes.Rectangle] })
        $part = { param($Cell, [string]$Name) [Windows.LogicalTreeHelper]::FindLogicalNode($Cell, $Name) }
        $actualText = @($cells | ForEach-Object { (& $part $_ 'Value').Text }) -join ' '
        Check "visible pill cells render all weekly values with the level brush, compact=$compact" (
            $actualText -eq $text -and (& $part $cells[0] 'Value').Foreground -eq (Get-PantheonFrame $theme.name).orange -and
            (& $part $cells[3] 'Value').Foreground -eq (Get-PantheonFrame $theme.name).amber) $actualText
        # Owner request (#505): a bar under each number, HW's pill meter, filled to the weekly share in the number's
        # colour; an old reading's fill is muted and no reading is the track alone.
        $pv.Win.Content.Measure([Windows.Size]::new([double]::PositiveInfinity, [double]::PositiveInfinity))
        $pv.Win.Content.Arrange([Windows.Rect]::new($pv.Win.Content.DesiredSize))
        $pv.Win.Content.UpdateLayout()
        $badBars = @(for ($i = 0; $i -lt $cells.Count; $i++) {
            $m = $metrics[$i]; $bar = & $part $cells[$i] 'Bar'; $fill = & $part $cells[$i] 'Fill'; $value = & $part $cells[$i] 'Value'
            $inner = $cells[$i].ActualWidth - $cells[$i].Padding.Left - $cells[$i].Padding.Right
            $why = @()
            if ($bar.Height -lt 3 -or [Math]::Abs($bar.ActualWidth - $inner) -gt 0.5) { $why += "width $($bar.ActualWidth) of $inner, height $($bar.Height)" }
            if ((& $part $cells[$i] 'Track').CornerRadius.TopLeft -ne $bar.Height / 2) { $why += 'square ends' }
            if ($null -eq $m.weekly) { if ($fill) { $why += 'fill without a reading' } }
            else {
                $want = [Math]::Max($bar.Height, $bar.ActualWidth * [Math]::Min(100, $m.weekly) / 100)
                if ([Math]::Abs($fill.ActualWidth - $want) -gt 0.6) { $why += "fill $($fill.ActualWidth), want $want" }
                $end = if ($fill.Background -is [Windows.Media.LinearGradientBrush]) { $fill.Background.GradientStops[-1].Color } else { $fill.Background.Color }
                $wantColor = if ($m.stale) { (Get-PantheonFrame $theme.name).sub.Color } else { $value.Foreground.Color }
                if ($end -ne $wantColor) { $why += "colour $end, want $wantColor" }
            }
            if ($why) { "$($m.label): $($why -join '; ')" } })
        Check "each pill bar spans its cell, fills to the weekly share in the number's colour, muted when old, empty with no reading, compact=$compact" (
            $badBars.Count -eq 0 -and @($metrics | Where-Object stale).Count -eq 1 -and @($metrics | Where-Object { $null -eq $_.weekly }).Count -eq 2) ($badBars -join ' | ')
        $pillInner = 35 - 2 * $pv.UI.Pill.BorderThickness.Top
        $tall = @($cells | Where-Object { $_.Child.DesiredSize.Height -gt $pillInner })
        Check "label, number and bar fit inside the pill's rim, compact=$compact" ($tall.Count -eq 0) (@($cells | ForEach-Object { $_.Child.DesiredSize.Height }) -join ',')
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
    # Pace risk (#464, kept with the HW ramp in #457): a seat whose overview pace word is amber shows its weekly share
    # at least in amber on the pill (a share the ramp already shows amber or orange keeps its colour); every other seat
    # keeps its ramp colour, an old reading never warns, and red stays for 100% only.
    $paceClock = [DateTime]::UtcNow
    $paceRows = @((New-PantheonRenderData 'sample' $paceClock).seats)
    $paceMetrics = @(Get-PantheonPillMetrics $paceRows $paceClock)
    $paceOf = @{}; foreach ($m in $paceMetrics) { $paceOf[$m.name] = $m }
    $risky = @($paceRows | Where-Object { Test-PantheonPaceRisk (Get-PantheonPace $_ $paceClock) } | ForEach-Object { $_.name })
    Check 'a seat marked Too fast on the overview is never green on the pill and says so' (
        $risky -contains 'Atlas' -and
        @($risky | Where-Object { $paceOf[$_].level -notin 'amber', 'orange' -or $paceOf[$_].description -notlike '*too fast*' }).Count -eq 0 -and
        @($paceMetrics | Where-Object { $_.name -notin $risky -and $_.level -ne (Get-PantheonLevel $_.weekly) }).Count -eq 0) (($paceMetrics | ForEach-Object { "$($_.name) $($_.level)" }) -join ', ')
    $lowFast = @($paceRows | Where-Object { $_.name -eq 'Atlas' } | ForEach-Object { $c = $_.PSObject.Copy(); $c.weekly = 20; $c })
    $lowFastMetric = & {
        function Get-PantheonPace { @{ status = 'Too fast'; level = 'red' } }
        @(Get-PantheonPillMetrics $lowFast $paceClock)[0]
    }
    Check 'a Too fast seat the ramp would show green turns amber on the pill' (
        $lowFastMetric.level -eq 'amber' -and $lowFastMetric.description -like '*too fast*') "$($lowFastMetric.level) $($lowFastMetric.description)"
    $staleRisk = @($paceRows | ForEach-Object { $c = $_.PSObject.Copy(); $c.lastRead = $c.lastRead - 7200; $c })
    Check 'an old reading never shows the pace cue on the pill' (
        @(Get-PantheonPillMetrics $staleRisk $paceClock | Where-Object { $_.level -ne (Get-PantheonLevel $_.weekly) -or $_.description -like '*too fast*' }).Count -eq 0) ''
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
    $firstCell = $pv.UI.PillContent.Children[0]
    $label = [Windows.LogicalTreeHelper]::FindLogicalNode($firstCell, 'Label')
    $share = [Windows.LogicalTreeHelper]::FindLogicalNode($firstCell, 'Value')
    $bar = [Windows.LogicalTreeHelper]::FindLogicalNode($firstCell, 'Bar')
    # HW redesign (#457): a bold caps label in the account's hue over a bold share in its level colour; with the bar
    # (#505) the label line is at least 10.5 DIP and the number line at least 17 DIP, and the 3 lines fit the 32 DIP
    # inside the pill's 1.5 DIP rim, centred.
    $frame = Get-PantheonFrame $theme.name
    Check 'pill cells lead with a bold 17+ DIP weekly share under a bold 11-12 DIP label in the account hue, over the bar' (
        $share.FontSize -ge 17 -and $share.LineHeight -ge 17 -and $share.FontWeight -eq [Windows.FontWeights]::Bold -and
        $label.FontSize -ge 11 -and $label.FontSize -le 12 -and $label.LineHeight -ge 10.5 -and $label.FontWeight -eq [Windows.FontWeights]::Bold -and
        $label.Foreground -eq $frame.hues[$script:PillState.metrics[0].hue].text -and
        $label.LineHeight + $share.LineHeight + $bar.Margin.Top + $bar.Height -le 32 -and $firstCell.Child.VerticalAlignment -eq 'Center') "$($share.FontSize) $($label.FontSize)"
    $rimStops = @($pv.UI.Pill.BorderBrush.GradientStops | ForEach-Object { ([string]$_.Color).Substring(3) })
    Check 'the pill wears HW''s 1.5 DIP rainbow rim, cyan to orange' (
        $pv.UI.Pill.BorderBrush -is [Windows.Media.LinearGradientBrush] -and $pv.UI.Pill.BorderThickness.Left -eq 1.5 -and
        $rimStops[0] -eq '22D3EE' -and $rimStops[-1] -eq 'FB923C') ($rimStops -join ',')
    $pv.Win.Close()
    $script:Pills = @()
}
