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
            Check "8 requested columns at $width px" ($headers -eq 'Account|Machine / seat|Weekly %|Score|5-hour %|Pace|Weekly reset|Last read') $headers
            $buttons = @($list.Children | Where-Object { $_ -is [Windows.Controls.Button] })
            $savedRow = ($buttons | Where-Object Tag -eq 'row-0').Content
            $zeroRow = ($buttons | Where-Object Tag -eq 'row-3').Content
            $endedRow = ($buttons | Where-Object Tag -eq 'row-1').Content
            $sessionRow = ($buttons | Where-Object Tag -eq 'row-2').Content
            Check "a redraw expires each window independently at $width px" (
                $endedRow.Children[2].Text -eq '—' -and $endedRow.Children[4].Text -eq '—' -and
                $sessionRow.Children[2].Text -eq '58%' -and $sessionRow.Children[4].Text -eq '—' -and
                $expiredWeek.weekly -eq 78 -and $expiredSession.fiveHour -eq 9) $sessionRow.Children[2].Text
            Check "saved weekly percentage keeps its age and omits pace at $width px" (
                $savedRow.Children[2].Text -eq '87%' -and $savedRow.Children[2].Foreground -eq $theme.orangeChipB -and
                $savedRow.Children[5].Text -eq '—' -and $savedRow.Children[7].Text -eq 'Saved · 2h 0m ago') $savedRow.Children[7].Text
            Check "missing and zero 5-hour readings stay distinct at $width px" (
                $savedRow.Children[4].Text -eq '—' -and $zeroRow.Children[4].Text -eq '0%' -and
                $zeroRow.Children[4].Foreground -eq $theme.greenChipB) $zeroRow.Children[4].Text
            $poolRows = @($buttons | Where-Object { $_.Content.Children[0].Text -like 'Hyperion*' })
            Check "each Hyperion pool keeps its weekly percentage at $width px" (
                $poolRows.Count -eq 2 -and $poolRows[0].Content.Children[2].Text -eq '34%' -and
                $poolRows[1].Content.Children[2].Text -eq '30%') $poolRows.Count
            $savedScore = $saved.score
            Check "the score column shows today's score in its band color at $width px" (
                $savedRow.Children[3].Text -eq [string]$savedScore.score -and
                $savedRow.Children[3].Foreground -eq $theme[$savedScore.band + 'ChipB'] -and
                $savedRow.Children[3].ToolTip -like "Score today $($savedScore.score) of 100*") $savedRow.Children[3].Text
            Check "a seat without a score shows a gray dash at $width px" (
                $zeroRow.Children[3].Text -eq '—' -and $zeroRow.Children[3].Foreground -eq $theme.grayChipB) $zeroRow.Children[3].Text
            Check "both Hyperion pools show their shared seat score at $width px" (
                $poolRows[0].Content.Children[3].Text -eq $poolRows[1].Content.Children[3].Text -and
                $poolRows[0].Content.Children[3].Text -match '^[0-9]+$') $poolRows[0].Content.Children[3].Text
        }
    }
}
# QA-01: a refused Olympus token offers to add a current one in the card, as a refused score token does.
$refusedData = New-PantheonRenderData 'sample' $clock
$refusedData.status = 'unauthorized'; $refusedData.message = 'Olympus refused the token.'
Update-PantheonView $refusedData $theme @{} $clock
$tokenActions = @($script:UI.PantheonHeader.Children | Where-Object { $_ -is [Windows.Controls.WrapPanel] } |
    ForEach-Object { $_.Children } | Where-Object { $_ -is [Windows.Controls.Button] -and $_.Content.Text -eq 'Add Olympus token' })
Check 'TC-434 a refused Olympus token shows an Add Olympus token action in the card' ($tokenActions.Count -eq 1) $tokenActions.Count
. (Join-Path $PSScriptRoot 'test-pantheon-pill.ps1')
