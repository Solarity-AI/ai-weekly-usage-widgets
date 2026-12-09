# SPDX-FileCopyrightText: 2026 Solarity AI LLC <https://solarityai.com>
# SPDX-License-Identifier: LicenseRef-Solarity-AI-Use
# Exercise the real card offscreen without starting the widget or reading user settings.
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$widget = Join-Path $Dir 'pantheon-widget.ps1'
$ast = [Management.Automation.Language.Parser]::ParseFile($widget, [ref]$null, [ref]$null)
$constants = '$script:CardXaml', '$script:ProductKey', '$script:Accent', '$script:Inv', '$script:Themes', '$script:Thresholds'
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
foreach ($width in 1536, 2560) {
    $workHeight = if ($width -eq 1536) { 872 } else { 1352 }
    $layout = Get-CardLayout $width ($workHeight + 88) $width $workHeight
    Set-CardLayout $layout
    foreach ($kind in 'sample', 'details') {
        $data = New-PantheonRenderData $kind $clock
        if ($kind -eq 'sample') { ($data.seats | Where-Object name -eq 'Atlas').fiveHour = $null }
        Update-PantheonView $data $theme @{} $clock
        $rootPanel.Measure([Windows.Size]::new(($width + 28), [double]::PositiveInfinity))
        $rootPanel.Arrange([Windows.Rect]::new($rootPanel.DesiredSize))
        $rootPanel.UpdateLayout()
        $footer = $script:UI.FooterText
        $bottom = $footer.TranslatePoint([Windows.Point]::new(0, $footer.ActualHeight), $rootPanel).Y
        $gap = $rootPanel.ActualHeight - $bottom
        Check "$kind footer fits inside one row of the card edge at $width px" ($gap -ge 0 -and $gap -le 40) $gap
        if ($kind -eq 'sample') {
            $buttons = @($script:UI.PantheonScroll.Content.Children | Where-Object { $_ -is [Windows.Controls.Button] })
            $zeroChip = $buttons[3].Content.Children | Where-Object { [Windows.Controls.Grid]::GetColumn($_) -eq 2 }
            $missingChip = $buttons[0].Content.Children | Where-Object { [Windows.Controls.Grid]::GetColumn($_) -eq 2 }
            $unknownChip = $buttons[-1].Content.Children | Where-Object { [Windows.Controls.Grid]::GetColumn($_) -eq 2 }
            Check "real zero shows its muted 5h chip at $width px" ($zeroChip.Child.Text -eq '5h 0%' -and $zeroChip.Child.Foreground -eq $theme.chipFgB) $zeroChip.Child.Text
            Check "a fresh weekly row with no session has no chip at $width px" ($null -eq $missingChip) $missingChip
            Check "an unread pool has no 5h chip at $width px" ($null -eq $unknownChip) $unknownChip
        }
    }
}
$data = New-PantheonRenderData 'stale' $clock
Update-PantheonView $data $theme @{} $clock
Check 'the all-stale pill identifies unknown usage' ($script:PillState.hero -eq 'Unknown' -and $null -eq $script:PillState.fraction) $script:PillState.hero
$data = New-PantheonRenderData 'pools' $clock
Update-PantheonView $data $theme @{} $clock
Check 'two fresh Hyperion pools show distinct readings and count as one hot seat' (
    $data.seats[0].seatId -eq $data.seats[1].seatId -and $data.seats[0].weekly -ne $data.seats[1].weekly -and
    $script:PillState.sub -eq '3 hot') $script:PillState.sub
