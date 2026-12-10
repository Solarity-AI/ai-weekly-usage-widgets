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
        $actualText = @($cells | ForEach-Object { $_.Child.Child.Children[1].Text }) -join ' '
        Check "visible pill cells render all weekly values with the level brush, compact=$compact" (
            $actualText -eq $text -and $cells[0].Child.Child.Children[1].Foreground -eq (Get-PantheonFrame $theme.name).orange -and
            $cells[3].Child.Child.Children[1].Foreground -eq (Get-PantheonFrame $theme.name).amber) $actualText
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
    $label = $first.Children[0]
    # HW redesign (#457): a bold caps label in the account's hue over a bold 19 DIP share in its level colour; the 2
    # lines fit the 32 DIP inside the pill's 1.5 DIP rim, centred.
    $frame = Get-PantheonFrame $theme.name
    Check 'pill cells lead with a bold 19 DIP weekly share under a bold 11-12 DIP label in the account hue' (
        $first.Children[1].FontSize -ge 19 -and $first.Children[1].FontWeight -eq [Windows.FontWeights]::Bold -and
        $label.FontSize -ge 11 -and $label.FontSize -le 12 -and $label.FontWeight -eq [Windows.FontWeights]::Bold -and
        $label.Foreground -eq $frame.hues[$script:PillState.metrics[0].hue].text -and
        $label.LineHeight + $first.Children[1].LineHeight -le 32 -and $first.VerticalAlignment -eq 'Center') "$($first.Children[1].FontSize) $($label.FontSize)"
    $rimStops = @($pv.UI.Pill.BorderBrush.GradientStops | ForEach-Object { ([string]$_.Color).Substring(3) })
    Check 'the pill wears HW''s 1.5 DIP rainbow rim, cyan to orange' (
        $pv.UI.Pill.BorderBrush -is [Windows.Media.LinearGradientBrush] -and $pv.UI.Pill.BorderThickness.Left -eq 1.5 -and
        $rimStops[0] -eq '22D3EE' -and $rimStops[-1] -eq 'FB923C') ($rimStops -join ',')
    $pv.Win.Close()
    $script:Pills = @()
}
