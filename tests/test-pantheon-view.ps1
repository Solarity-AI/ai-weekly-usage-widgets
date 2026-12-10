# SPDX-FileCopyrightText: 2026 Solarity AI LLC <https://solarityai.com>
# SPDX-License-Identifier: LicenseRef-Solarity-AI-Use
# Exercise the real card offscreen without starting the widget or reading user settings.
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$widget = Join-Path $Dir 'pantheon-widget.ps1'
$ast = [Management.Automation.Language.Parser]::ParseFile($widget, [ref]$null, [ref]$null)
$constants = '$script:CardXaml', '$script:PillXaml', '$script:ProductKey', '$script:Accent', '$script:Inv', '$script:Themes', '$script:Thresholds'
foreach ($statement in $ast.EndBlock.Statements) {
    if ($statement -is [Management.Automation.Language.FunctionDefinitionAst] -or
        ($statement -is [Management.Automation.Language.AssignmentStatementAst] -and $statement.Left.Extent.Text -in $constants)) {
        . ([scriptblock]::Create($statement.Extent.Text))
    }
}
. (Join-Path $Dir 'pantheon-view.ps1')
$script:ForceTheme = 'dark'
$theme = Get-ThemeBrushes
$card = New-FromXaml $script:CardXaml
$script:UI = @{}
foreach ($match in [regex]::Matches($script:CardXaml, 'x:Name="(\w+)"')) {
    $key = $match.Groups[1].Value
    $script:UI[$key] = $card.FindName($key)
}
$rootPanel = $card.Content
$card.Content = $null
$clock = [DateTime]::UtcNow
foreach ($width in 360, 1536, 2560) {
    $workHeight = switch ($width) { 360 { 712 } 1536 { 872 } 2560 { 1352 } }
    foreach ($scale in 1.0, 1.5) {
        $layout = Get-CardLayout $width ($workHeight + 88) $width $workHeight $scale
        Check "Pantheon uses the work area at $width px and scale $scale" (
            [Math]::Abs($layout.width * $layout.zoom * $scale - $width) -lt 0.01 -and
            [Math]::Abs($layout.height * $layout.zoom * $scale - $workHeight) -lt 0.01) "$($layout.width) x $($layout.height)"
    }
    $layout = Get-CardLayout $width ($workHeight + 88) $width $workHeight
    Set-CardLayout $layout
    foreach ($kind in 'sample', 'details') {
        $data = New-PantheonRenderData $kind $clock
        $script:UI.Rows.Children.Clear(); $script:UI.HeroLines.Children.Clear(); $script:UI.PaceLines.Children.Clear()
        if ($kind -eq 'sample') {
            $saved = $data.seats | Where-Object name -eq 'Atlas'
            $saved.lastRead = (ConvertTo-Unix $clock.AddHours(-2))
            $expiredWeek = $data.seats | Where-Object id -eq 'row-1'
            $expiredWeek.reset = ConvertTo-Unix $clock
            $expiredSession = $data.seats | Where-Object id -eq 'row-2'
            $expiredSession.sessionReset = ConvertTo-Unix $clock
            ($data.seats | Where-Object id -eq 'row-3').score = $null
        }
        Update-PantheonView $data $theme @{} $clock
        $rootPanel.Measure([Windows.Size]::new(($width + 28), [double]::PositiveInfinity))
        $rootPanel.Arrange([Windows.Rect]::new($rootPanel.DesiredSize))
        $rootPanel.UpdateLayout()
        $body = $script:UI.Card
        Check "$kind fills the whole work area at $width px" (
            [Math]::Abs($body.ActualWidth * $layout.zoom - $width) -lt 1 -and
            [Math]::Abs($body.ActualHeight * $layout.zoom - $workHeight) -lt 1) "$($body.ActualWidth) x $($body.ActualHeight)"
        $footer = $script:UI.FooterText
        $bottom = $footer.TranslatePoint([Windows.Point]::new(0, $footer.ActualHeight), $rootPanel).Y
        $gap = $rootPanel.ActualHeight - $bottom
        Check "$kind footer stays on screen at $width px" ($gap -ge 0 -and $gap -le 40) $gap
        if ($kind -eq 'details') {
            if ($width -ge 1536) {
                $days = $script:UI.ChartDays
                $viewer = $script:UI.PantheonDetailScroll
                $labelBottom = $days.TranslatePoint([Windows.Point]::new(0, $days.ActualHeight), $viewer).Y
                Check "weekday axis is visible without scrolling at $width px" (
                    $days.Children.Count -gt 0 -and $labelBottom -gt 0 -and
                    $labelBottom + $days.Height -le $viewer.ViewportHeight + 1) "$labelBottom of $($viewer.ViewportHeight) DIP"
            }
            $limit = $script:UI.Rows.Children[0]
            Check "limit and pace details contain no progress bars at $width px" (
                @($limit.Children | Where-Object { $_ -is [Windows.Controls.DockPanel] }).Count -eq $limit.Children.Count -and
                $null -eq $script:UI.PaceBarHost.Child) $limit.Children.Count
        } elseif ($width -eq 360) {
            Check 'all account fields scroll within the narrow work area' ($script:UI.PantheonScroll.ScrollableHeight -gt 0) $script:UI.PantheonScroll.ScrollableHeight
        } else {
            $list = $script:UI.PantheonScroll.Content
            $headers = ($list.Children[0].Children | ForEach-Object { $_.Text }) -join '|'
            Check "4 columns (detail folded into each row's sub-line) at $width px" ($headers -eq 'ACCOUNT|WEEKLY|5-HOUR|SCORE') $headers
            $buttons = @($list.Children | Where-Object { $_ -is [Windows.Controls.Button] })
            $cell = { param($Row, [string]$Name) [Windows.LogicalTreeHelper]::FindLogicalNode($Row, $Name) }
            $savedRow = ($buttons | Where-Object Tag -eq 'row-0').Content
            $zeroRow = ($buttons | Where-Object Tag -eq 'row-3').Content
            $endedRow = ($buttons | Where-Object Tag -eq 'row-1').Content
            $sessionRow = ($buttons | Where-Object Tag -eq 'row-2').Content
            Check "a redraw expires each window independently at $width px" (
                (& $cell $endedRow 'Weekly').Text -eq '—' -and (& $cell $endedRow 'Session').Text -eq '—' -and
                (& $cell $sessionRow 'Weekly').Text -eq '58%' -and (& $cell $sessionRow 'Session').Text -eq '—' -and
                $expiredWeek.weekly -eq 78 -and $expiredSession.fiveHour -eq 9) (& $cell $sessionRow 'Weekly').Text
            $savedDetail = ((@((& $cell $savedRow 'Detail').Inlines) | ForEach-Object { $_.Text }) -join '').Replace([string][char]0x00A0, ' ')
            Check "saved weekly percentage keeps its age and omits pace at $width px" (
                (& $cell $savedRow 'Weekly').Text -eq '87%' -and (& $cell $savedRow 'Weekly').Foreground -eq $theme.orangeChipB -and
                $savedDetail -like 'Studio · resets * · saved reading from 2h 0m ago' -and $savedDetail -notmatch 'pace|fast|close') $savedDetail
            $freshDetail = & $cell $zeroRow 'Detail'
            $freshText = ((@($freshDetail.Inlines) | ForEach-Object { $_.Text }) -join '').Replace([string][char]0x00A0, ' ')
            $paceRun = @($freshDetail.Inlines | Where-Object { $_.Text -eq 'On pace' })
            Check "a fresh row's sub-line holds machine, pace in its status colour, reset and age at $width px" (
                $freshText -like 'Studio · On pace · resets * · read 4m ago' -and $paceRun.Count -eq 1 -and
                $paceRun[0].Foreground -eq (Get-PantheonFrame $theme.name).sub) $freshText
            Check "missing and zero 5-hour readings stay distinct at $width px" (
                (& $cell $savedRow 'Session').Text -eq '—' -and (& $cell $zeroRow 'Session').Text -eq '0%' -and
                (& $cell $zeroRow 'Session').Foreground -eq (Get-PantheonFrame $theme.name).sub) (& $cell $zeroRow 'Session').Text
            $numbers = @('Weekly','Session','Score' | ForEach-Object { & $cell $savedRow $_ })
            Check "numbers are bold, centred and weekly leads at $width px" (
                @($numbers | Where-Object { $_.FontWeight -eq [Windows.FontWeights]::Bold -and $_.TextAlignment -eq 'Center' }).Count -eq 3 -and
                $numbers[0].FontSize -gt $numbers[1].FontSize -and $numbers[1].FontSize -eq $numbers[2].FontSize) ($numbers.FontSize -join ',')
            $poolRows = @($buttons | Where-Object { (& $cell $_.Content 'Account').Text -like 'Hyperion*' })
            Check "each Hyperion pool keeps its weekly percentage at $width px" (
                $poolRows.Count -eq 2 -and (& $cell $poolRows[0].Content 'Weekly').Text -eq '34%' -and
                (& $cell $poolRows[1].Content 'Weekly').Text -eq '30%') $poolRows.Count
            $poolDots = @($poolRows | ForEach-Object { [string](& $cell $_.Content 'Dot').Fill })
            $allDots = @($buttons | ForEach-Object { ([string](& $cell $_.Content 'Dot').Fill).Substring(3) } | Sort-Object -Unique)
            Check "both Hyperion pools share their account's hue, every hue from the HW set at $width px" (
                $poolDots[0] -eq $poolDots[1] -and @($allDots | Where-Object { "#$_" -notin $script:PantheonHues }).Count -eq 0 -and
                $allDots.Count -ge 5) ($allDots -join ',')
            $savedScore = $saved.score
            $scoreCell = & $cell $savedRow 'Score'
            Check "the score column shows today's score in its band color at $width px" (
                $scoreCell.Text -eq [string]$savedScore.score -and
                $scoreCell.Foreground -eq $theme.greenChipB -and $savedScore.score -ge 80 -and
                $scoreCell.ToolTip -like "Score today $($savedScore.score) of 100*") $scoreCell.Text
            Check "a seat without a score shows a gray dash at $width px" (
                (& $cell $zeroRow 'Score').Text -eq '—' -and (& $cell $zeroRow 'Score').Foreground -eq $theme.grayChipB) (& $cell $zeroRow 'Score').Text
            Check "both Hyperion pools show their shared seat score at $width px" (
                (& $cell $poolRows[0].Content 'Score').Text -eq (& $cell $poolRows[1].Content 'Score').Text -and
                (& $cell $poolRows[0].Content 'Score').Text -match '^[0-9]+$') (& $cell $poolRows[0].Content 'Score').Text
            $rowHeights = @($buttons | ForEach-Object { $_.ActualHeight })
            Check "rows are at least 60 DIP tall at $width px" (($rowHeights | Measure-Object -Minimum).Minimum -ge 60) (($rowHeights | Measure-Object -Minimum).Minimum)
            Check "the card wears the rainbow rim and 16 DIP radius at $width px" (
                $script:UI.Card.BorderBrush -is [Windows.Media.LinearGradientBrush] -and $script:UI.Card.BorderBrush.GradientStops.Count -eq 7 -and
                $script:UI.Card.CornerRadius.TopLeft -eq 16) $script:UI.Card.CornerRadius
            # Like the HW card, the overview fills the card edge to edge (up to 1,600 DIP) instead of a narrow centred column.
            $inner = $script:UI.Card.ActualWidth - $script:UI.Card.Padding.Left - $script:UI.Card.Padding.Right - 2 * $script:UI.Card.BorderThickness.Left
            $drawn = $script:UI.Card.Child.ActualWidth * $script:PantheonScale
            Check "the overview fills the card's width at $width px" (
                $drawn -ge $inner - 2) "$drawn of $inner"
            # Second design pass (#454): the columns span the row as on the HW card, a fixed account column then 3
            # equal number columns, and the rows meet the footer with no empty band.
            $grid = $list.Children[0]
            $numberWidths = @(1..3 | ForEach-Object { $grid.ColumnDefinitions[$_].ActualWidth })
            $weeklyRight = $grid.ColumnDefinitions[0].ActualWidth + $numberWidths[0]
            Check "the number columns are equal and span the row at $width px" (
                $grid.ColumnDefinitions[0].ActualWidth -eq $script:PantheonAccountWidth -and
                ($numberWidths | Measure-Object -Maximum).Maximum - ($numberWidths | Measure-Object -Minimum).Minimum -lt 1 -and
                $weeklyRight -ge 0.4 * $grid.ActualWidth -and $numberWidths[0] -ge 200) "$($numberWidths -join ',') of $($grid.ActualWidth)"
            $clipped = @($buttons | Where-Object {
                $detail = & $cell $_.Content 'Detail'
                $detail.Measure([Windows.Size]::new([double]::PositiveInfinity, [double]::PositiveInfinity))
                $detail.DesiredSize.Width -gt $detail.ActualWidth + 0.5 })
            Check "no sub-line is cut at $width px" ($clipped.Count -eq 0) $clipped.Count
            $viewer = $script:UI.PantheonScroll
            $lastBottom = $buttons[-1].TranslatePoint([Windows.Point]::new(0, $buttons[-1].ActualHeight), $viewer).Y
            Check "the last row meets the footer with no empty band at $width px" (
                [Math]::Abs($viewer.ViewportHeight - $lastBottom) -le 2 -and $buttons[-1].BorderThickness.Bottom -eq 0) "$lastBottom of $($viewer.ViewportHeight)"
            $reds = @($buttons | ForEach-Object {
                $row = $_.Content
                foreach ($name in 'Weekly','Session','Score') { if ((& $cell $row $name).Foreground -eq $theme.redChipB) { "$($_.Tag) $name" } }
                foreach ($run in @((& $cell $row 'Detail').Inlines)) { if ($run.Foreground -eq $theme.redChipB) { "$($_.Tag) pace" } }
            })
            Check "no red on the overview while no limit is reached at $width px" ($reds.Count -eq 0) ($reds -join ', ')
            $chip = $script:UI.PlanBadge
            $chipGap = $script:UI.Card.Child.ActualWidth - $chip.TranslatePoint([Windows.Point]::new($chip.ActualWidth, 0), $script:UI.Card.Child).X
            Check "the header chip stays clear of the card's right edge at $width px" ($chipGap -ge 8) $chipGap
        }
    }
}
# Second design pass (#454): red is kept for a reached limit, scores get the 80/50 bands and are never red, pace words
# are amber or muted, and the muted text reads at WCAG AA on the card.
Check 'level ramp: red only for a reached limit' (
    (@(87, 99.6, 100, 58, 12, $null) | ForEach-Object { Get-PantheonLevel $_ }) -join ' ' -eq 'orange orange red amber green gray') ''
Check 'score bands: green from 80, amber from 50, muted below, never red' (
    (@(100, 80, 79, 50, 49, 0) | ForEach-Object { Get-PantheonScoreLevel ([pscustomobject]@{score=$_}) }) -join ' ' -eq 'green green amber amber muted muted' -and
    (Get-PantheonScoreLevel $null) -eq 'gray' -and (New-PantheonScore ([pscustomobject]@{score=12; band='red'}) $theme).Foreground -eq $theme.dimB) ''
Check 'pace words: amber when fast or close, red only at the limit, else muted' (
    (Get-PantheonPaceBrush @{status='Too fast'; level='red'} $theme) -eq $theme.amberChipB -and
    (Get-PantheonPaceBrush @{status='Cutting close'; level='amber'} $theme) -eq $theme.amberChipB -and
    (Get-PantheonPaceBrush @{status='Limit reached'; level='red'} $theme) -eq $theme.redChipB -and
    (Get-PantheonPaceBrush @{status='On pace'; level='green'} $theme) -eq (Get-PantheonFrame 'dark').sub) ''
$contrast = foreach ($pair in @(@('dark', '#26263B', '#15151F'), @('light', '#FFFFFF', '#F3F5FB'))) {
    $script:PantheonFrame = $null
    $sub = [string](Get-PantheonFrame $pair[0]).sub
    foreach ($bg in $pair[1], $pair[2]) { Get-ContrastRatio ('#' + $sub.Substring(3)) $bg }
}
$script:PantheonFrame = $null
Check 'the sub-line, column headers and pill labels reach WCAG AA on both cards' (
    @($contrast | Where-Object { $_ -lt 4.5 }).Count -eq 0) (($contrast | ForEach-Object { [Math]::Round($_, 1) }) -join ', ')
# QA-01: a refused Olympus token offers to add a current one in the card, as a refused score token does.
$refusedData = New-PantheonRenderData 'sample' $clock
$refusedData.status = 'unauthorized'; $refusedData.message = 'Olympus refused the token.'
Update-PantheonView $refusedData $theme @{} $clock
$tokenActions = @($script:UI.PantheonHeader.Children | Where-Object { $_ -is [Windows.Controls.WrapPanel] } |
    ForEach-Object { $_.Children } | Where-Object { $_ -is [Windows.Controls.Button] -and $_.Content.Text -eq 'Add Olympus token' })
Check 'TC-434 a refused Olympus token shows an Add Olympus token action in the card' ($tokenActions.Count -eq 1) $tokenActions.Count
. (Join-Path $PSScriptRoot 'test-pantheon-pill.ps1')
