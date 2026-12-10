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
        $frame = Get-PantheonFrame $theme.name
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
                (& $cell $savedRow 'Weekly').Text -eq '87%' -and (& $cell $savedRow 'Weekly').Foreground -eq $frame.fg -and
                $savedDetail -like 'Studio · resets * · saved reading from 2h 0m ago' -and $savedDetail -notmatch 'pace|fast|close') $savedDetail
            $freshDetail = & $cell $zeroRow 'Detail'
            $freshText = ((@($freshDetail.Inlines) | ForEach-Object { $_.Text }) -join '').Replace([string][char]0x00A0, ' ')
            $paceRun = @($freshDetail.Inlines | Where-Object { $_.Text -eq 'On pace' })
            Check "a fresh row's sub-line holds machine, pace in its status colour, reset and age at $width px" (
                $freshText -like 'Studio · On pace · resets * · read 4m ago' -and $paceRun.Count -eq 1 -and
                $paceRun[0].Foreground -eq (Get-PantheonFrame $theme.name).sub) $freshText
            Check "missing and zero 5-hour readings stay distinct: a muted dash, a neutral 0% at $width px" (
                (& $cell $savedRow 'Session').Text -eq '—' -and (& $cell $zeroRow 'Session').Text -eq '0%' -and
                (& $cell $savedRow 'Session').Foreground -eq $frame.sub -and
                (& $cell $zeroRow 'Session').Foreground -eq $frame.fg) (& $cell $zeroRow 'Session').Text
            $numbers = @('Weekly','Session','Score' | ForEach-Object { & $cell $savedRow $_ })
            Check "numbers line up by place, the bold weekly share leads, 5-hour and score one weight lighter at $width px" (
                @($numbers | Where-Object { $_.TextAlignment -eq 'Right' }).Count -eq 3 -and $numbers[0].FontWeight -eq [Windows.FontWeights]::Bold -and
                $numbers[1].FontWeight -eq [Windows.FontWeights]::SemiBold -and $numbers[2].FontWeight -eq [Windows.FontWeights]::SemiBold -and
                $numbers[0].FontSize -gt $numbers[1].FontSize -and $numbers[1].FontSize -eq $numbers[2].FontSize) ($numbers.FontSize -join ',')
            $poolRows = @($buttons | Where-Object { (& $cell $_.Content 'Account').Text -like 'Hyperion*' })
            Check "each Hyperion pool keeps its weekly percentage at $width px" (
                $poolRows.Count -eq 2 -and (& $cell $poolRows[0].Content 'Weekly').Text -eq '34%' -and
                (& $cell $poolRows[1].Content 'Weekly').Text -eq '30%') $poolRows.Count
            $poolDots = @($poolRows | ForEach-Object { [string](& $cell $_.Content 'Dot').Fill })
            $allDots = @($buttons | ForEach-Object { ([string](& $cell $_.Content 'Dot').Fill).Substring(3) } | Sort-Object -Unique)
            Check "both Hyperion pools share their account's hue, every hue a cool identity hue at $width px" (
                $poolDots[0] -eq $poolDots[1] -and @($allDots | Where-Object { "#$_" -notin $script:PantheonHues }).Count -eq 0 -and
                $allDots.Count -ge 5) ($allDots -join ',')
            $savedScore = $saved.score
            $scoreCell = & $cell $savedRow 'Score'
            Check "the score column shows today's score in neutral text at $width px" (
                $scoreCell.Text -eq [string]$savedScore.score -and $scoreCell.Foreground -eq $frame.fg -and
                $scoreCell.ToolTip -like "Score today $($savedScore.score) of 100*") $scoreCell.Text
            Check "a seat without a score shows a muted dash at $width px" (
                (& $cell $zeroRow 'Score').Text -eq '—' -and (& $cell $zeroRow 'Score').Foreground -eq $frame.sub) (& $cell $zeroRow 'Score').Text
            Check "both Hyperion pools show their shared seat score at $width px" (
                (& $cell $poolRows[0].Content 'Score').Text -eq (& $cell $poolRows[1].Content 'Score').Text -and
                (& $cell $poolRows[0].Content 'Score').Text -match '^[0-9]+$') (& $cell $poolRows[0].Content 'Score').Text
            $rowHeights = @($buttons | ForEach-Object { $_.ActualHeight })
            Check "rows are at least 52 DIP tall at $width px" (($rowHeights | Measure-Object -Minimum).Minimum -ge 52) (($rowHeights | Measure-Object -Minimum).Minimum)
            Check "the card wears a 1 DIP neutral hairline and 16 DIP radius at $width px" (
                $script:UI.Card.BorderBrush -is [Windows.Media.SolidColorBrush] -and $script:UI.Card.BorderThickness.Left -eq 1 -and
                $script:UI.Card.BorderBrush.Color.R -eq $script:UI.Card.BorderBrush.Color.B -and
                $script:UI.Card.BorderBrush.Color.G -eq $script:UI.Card.BorderBrush.Color.B -and
                $script:UI.Card.CornerRadius.TopLeft -eq 16) ([string]$script:UI.Card.BorderBrush)
            # Third design pass (#454): the account column fits its content plus 48 DIP, the 3 number columns are
            # equal, the arrow sits right after Score, and the block is centred in the card with the title and footer.
            $grid = $list.Children[0]
            $defs = @($grid.ColumnDefinitions | ForEach-Object { $_.ActualWidth })
            $identityWidths = @($buttons | ForEach-Object {
                $who = & $cell $_.Content 'Who'
                $who.Measure([Windows.Size]::new([double]::PositiveInfinity, [double]::PositiveInfinity)); $who.DesiredSize.Width })
            $longest = ($identityWidths | Measure-Object -Maximum).Maximum
            Check "the account column fits its longest name and sub-line plus 48 px at $width px" (
                [Math]::Abs($defs[0] - [Math]::Ceiling($longest + 48 / ($script:PantheonScale * $layout.zoom))) -le 1) "$($defs[0]) for $longest"
            Check "the number columns are equal and the arrow sits right after Score at $width px" (
                [Math]::Abs($defs[1] - $defs[2]) -lt 0.5 -and [Math]::Abs($defs[2] - $defs[3]) -lt 0.5 -and $defs[4] -le 24 -and
                [Math]::Abs(($defs | Measure-Object -Sum).Sum - $grid.ActualWidth) -lt 1) ($defs -join ',')
            $cardChild = $script:UI.Card.Child
            $left = $cardChild.TranslatePoint([Windows.Point]::new(0, 0), $script:UI.Card).X
            $right = $script:UI.Card.ActualWidth - $left - $cardChild.ActualWidth * $script:PantheonScale
            Check "the overview is centred in the card at $width px" ([Math]::Abs($left - $right) -le 2) "$left / $right"
            # The widest gap between the content of adjacent columns, in screen pixels: from the account column's longest
            # text to the weekly column's widest cell, then between the number columns' widest cells, then to the arrow.
            $toScreen = $layout.zoom * $script:PantheonScale
            $extent = { param([string]$Name)
                $boxes = @($buttons | ForEach-Object { $e = & $cell $_.Content $Name
                    $x = $e.TranslatePoint([Windows.Point]::new(0, 0), $grid).X; ,@($x, ($x + $e.ActualWidth)) })
                ,@(($boxes | ForEach-Object { $_[0] } | Measure-Object -Minimum).Minimum, ($boxes | ForEach-Object { $_[1] } | Measure-Object -Maximum).Maximum) }
            $accountEnd = @($buttons | ForEach-Object { $w = & $cell $_.Content 'Who'
                $w.TranslatePoint([Windows.Point]::new(0, 0), $grid).X + $w.DesiredSize.Width } | Measure-Object -Maximum).Maximum
            $spans = @((& $extent 'Weekly'), (& $extent 'Session'), (& $extent 'Score'), (& $extent 'Arrow'))
            $gaps = @(($spans[0][0] - $accountEnd), ($spans[1][0] - $spans[0][1]), ($spans[2][0] - $spans[1][1]), ($spans[3][0] - $spans[2][1])) |
                ForEach-Object { [Math]::Round($_ * $toScreen) }
            Check "no gap between adjacent columns passes 160 px at $width px" (
                @($gaps | Where-Object { $_ -gt 160 -or $_ -lt 8 }).Count -eq 0) ($gaps -join ', ')
            $clipped = @($buttons | Where-Object {
                $detail = & $cell $_.Content 'Detail'
                $detail.Measure([Windows.Size]::new([double]::PositiveInfinity, [double]::PositiveInfinity))
                $detail.DesiredSize.Width -gt $detail.ActualWidth + 0.5 })
            Check "no sub-line is cut at $width px" ($clipped.Count -eq 0) $clipped.Count
            $viewer = $script:UI.PantheonScroll
            $lastBottom = $buttons[-1].TranslatePoint([Windows.Point]::new(0, $buttons[-1].ActualHeight), $viewer).Y
            $footerTop = $script:UI.FooterText.TranslatePoint([Windows.Point]::new(0, 0), $viewer).Y
            Check "the last row draws the same rule and the footer sits right under it at $width px" (
                [Math]::Abs($viewer.ViewportHeight - $lastBottom) -le 2 -and $buttons[-1].BorderThickness.Bottom -eq 1 -and
                $script:UI.Divider.Visibility -eq 'Collapsed' -and $footerTop - $lastBottom -le 14) "$lastBottom of $($viewer.ViewportHeight), footer at $footerTop"
            Check "the footer text reads at WCAG AA at $width px" (
                $script:UI.FooterText.Foreground -eq $frame.sub) ([string]$script:UI.FooterText.Foreground)
            $reds = @($buttons | ForEach-Object {
                $row = $_.Content
                foreach ($name in 'Weekly','Session','Score') { if ((& $cell $row $name).Foreground -eq $frame.red) { "$($_.Tag) $name" } }
                foreach ($run in @((& $cell $row 'Detail').Inlines)) { if ($run.Foreground -eq $frame.red) { "$($_.Tag) pace" } }
            })
            Check "no red on the overview while no limit is reached at $width px" ($reds.Count -eq 0) ($reds -join ', ')
            # Below 90% every number is neutral or a muted dash; the pace word is the 1 amber cue.
            $tinted = @($buttons | ForEach-Object {
                $row = $_.Content
                foreach ($name in 'Weekly','Session','Score') { $b = (& $cell $row $name).Foreground; if ($b -ne $frame.fg -and $b -ne $frame.sub) { "$($_.Tag) $name" } }
            })
            $amberRuns = @($buttons | ForEach-Object { @((& $cell $_.Content 'Detail').Inlines) | Where-Object { $_.Foreground -eq $frame.amber } | ForEach-Object { $_.Text } })
            Check "colour only for meaning: neutral numbers, the pace word the 1 amber cue at $width px" (
                $tinted.Count -eq 0 -and @($amberRuns | Where-Object { $_ -ne 'Too fast' -and $_ -ne 'Cutting close' }).Count -eq 0) (($tinted + $amberRuns) -join ', ')
            $chip = $script:UI.PlanBadge
            $chipGap = $script:UI.Card.Child.ActualWidth - $chip.TranslatePoint([Windows.Point]::new($chip.ActualWidth, 0), $script:UI.Card.Child).X
            Check "the header chip ends where the rows' rules end, inside the card at $width px" (
                [Math]::Abs($chipGap) -le 1 -and $chip.TranslatePoint([Windows.Point]::new($chip.ActualWidth, 0), $script:UI.Card).X -le $script:UI.Card.ActualWidth - 20) $chipGap
            # The logo dot's centre sits on the rows' dot column; the footer starts at that column's left edge.
            $mark = $script:UI.CardMark
            $markCentre = $mark.TranslatePoint([Windows.Point]::new($mark.ActualWidth / 2, 0), $script:UI.Card.Child).X
            $rowDot = & $cell $buttons[0].Content 'Dot'
            $dotCentre = $rowDot.TranslatePoint([Windows.Point]::new($rowDot.ActualWidth / 2, 0), $script:UI.Card.Child).X
            $dotLeft = $rowDot.TranslatePoint([Windows.Point]::new(0, 0), $script:UI.Card.Child).X
            $footerLeft = $script:UI.FooterText.TranslatePoint([Windows.Point]::new(0, 0), $script:UI.Card.Child).X
            Check "the title, rows and footer share 1 left edge at $width px" (
                [Math]::Abs($markCentre - $dotCentre) -le 1 -and [Math]::Abs($footerLeft - $dotLeft) -le 1) "$markCentre/$dotCentre, $footerLeft/$dotLeft"
        }
    }
}
# Third design pass (#454): colour only for meaning. A weekly share is neutral below 90%, amber at 90-99% and red only
# at 100%; the 5-hour share and the score are neutral text; the pace word is amber when fast or close. Pantheon has
# exactly 1 amber and 1 red per theme, and every text colour reads at WCAG AA on both cards.
Check 'weekly shares: neutral below 90%, amber at 90-99%, red only at 100%' (
    (@(87, 89.9, 90, 99.6, 100, 58, 0, $null) | ForEach-Object { Get-PantheonLevel $_ }) -join ' ' -eq 'neutral neutral amber amber red neutral neutral gray') ''
$darkFrame = Get-PantheonFrame 'dark'
Check 'the 5-hour share and the score are neutral at every value, a dash muted' (
    (New-PantheonPercent 95 $theme 16 -Neutral).Foreground -eq $darkFrame.fg -and (New-PantheonPercent 100 $theme 16 -Neutral).Foreground -eq $darkFrame.red -and
    (New-PantheonPercent $null $theme 16 -Neutral).Foreground -eq $darkFrame.sub -and
    @(12, 50, 94 | Where-Object { (New-PantheonScore ([pscustomobject]@{score=$_; band='red'}) $theme).Foreground -ne $darkFrame.fg }).Count -eq 0 -and
    (New-PantheonScore $null $theme).Foreground -eq $darkFrame.sub) ''
Check 'pace words: amber when fast or close, red only at the limit, else muted' (
    (Get-PantheonPaceBrush @{status='Too fast'; level='red'} $theme) -eq $darkFrame.amber -and
    (Get-PantheonPaceBrush @{status='Cutting close'; level='amber'} $theme) -eq $darkFrame.amber -and
    (Get-PantheonPaceBrush @{status='Limit reached'; level='red'} $theme) -eq $darkFrame.red -and
    (Get-PantheonPaceBrush @{status='On pace'; level='green'} $theme) -eq $darkFrame.sub) ''
$hueOf = { param([string]$Hex)
    $v = [Convert]::ToInt32($Hex.TrimStart('#').Substring($Hex.TrimStart('#').Length - 6), 16)
    $r = (($v -shr 16) -band 255) / 255.0; $g = (($v -shr 8) -band 255) / 255.0; $b = ($v -band 255) / 255.0
    $max = [Math]::Max($r, [Math]::Max($g, $b)); $min = [Math]::Min($r, [Math]::Min($g, $b)); $d = $max - $min
    $h = if ($d -eq 0) { 0 } elseif ($max -eq $r) { 60 * ((($g - $b) / $d) % 6) } elseif ($max -eq $g) { 60 * (($b - $r) / $d + 2) } else { 60 * (($r - $g) / $d + 4) }
    if ($h -lt 0) { $h += 360 }
    @{ hue = $h; sat = $(if ($max -eq 0) { 0 } else { $d / $max }) } }
$warm = @($script:PantheonHues + @($script:PantheonLightHues.Values) | Where-Object { $c = & $hueOf $_; $c.sat -ge 0.25 -and ($c.hue -lt 165 -or $c.hue -gt 275) })
Check 'account dots use only cool hues (blue, teal, cyan, indigo, slate, violet), never warm, green or pink' ($warm.Count -eq 0) ($warm -join ',')
$script:PantheonFrame = $null
$lightFrame = Get-PantheonFrame 'light'
$lightTheme = @{ name = 'light' }
Check 'the light theme keeps the rule: neutral below 90%, its 1 amber at 90-99%, its 1 red only at 100%' (
    (Get-PantheonLevelBrush (Get-PantheonLevel 87) $lightTheme) -eq $lightFrame.fg -and
    [string](Get-PantheonLevelBrush (Get-PantheonLevel 95) $lightTheme) -eq ('#FF' + $script:PantheonAmber.light.TrimStart('#')) -and
    [string](Get-PantheonLevelBrush (Get-PantheonLevel 100) $lightTheme) -eq ('#FF' + $script:PantheonRed.light.TrimStart('#'))) ''
$contrast = foreach ($pair in @(@('dark', '#26263B', '#15151F', '#2A2A40', '#18182A'), @('light', '#FFFFFF', '#F3F5FB', '#FFFFFF', '#EEF1F8'))) {
    $script:PantheonFrame = $null
    $f = Get-PantheonFrame $pair[0]
    foreach ($role in 'sub', 'fg', 'amber', 'red') {
        foreach ($bg in $pair[1..4]) { [pscustomobject]@{ name = "$($pair[0]) $role on $bg"; ratio = (Get-ContrastRatio ('#' + ([string]$f[$role]).Substring(3)) $bg) } }
    }
}
$script:PantheonFrame = $null
Check 'muted, neutral, amber and red text reach WCAG AA on the card and the pill in both themes' (
    @($contrast | Where-Object { $_.ratio -lt 4.5 }).Count -eq 0) ((@($contrast | Where-Object { $_.ratio -lt 4.5 }) | ForEach-Object { "$($_.name) $([Math]::Round($_.ratio, 2))" }) -join ', ')
# QA-01: a refused Olympus token offers to add a current one in the card, as a refused score token does.
$refusedData = New-PantheonRenderData 'sample' $clock
$refusedData.status = 'unauthorized'; $refusedData.message = 'Olympus refused the token.'
Update-PantheonView $refusedData $theme @{} $clock
$tokenActions = @($script:UI.PantheonHeader.Children | Where-Object { $_ -is [Windows.Controls.WrapPanel] } |
    ForEach-Object { $_.Children } | Where-Object { $_ -is [Windows.Controls.Button] -and $_.Content.Text -eq 'Add Olympus token' })
Check 'TC-434 a refused Olympus token shows an Add Olympus token action in the card' ($tokenActions.Count -eq 1) $tokenActions.Count
# A roster of 1 seat counts it in the singular, also when an Antigravity seat shows its 2 pool limits.
$chips = foreach ($names in @('Atlas'), @('Hyperion · Gemini', 'Hyperion · Claude and GPT')) {
    $oneSeat = New-PantheonRenderData 'pools' $clock
    $oneSeat.seats = @($oneSeat.seats | Where-Object { $_.name -in $names })
    Update-PantheonView $oneSeat $theme @{} $clock
    $script:UI.PlanText.Text
}
Check 'TC-468 the seat chip says 1 seat, not 1 seats' (($chips -join ' / ') -eq '1 seat / 1 seat · 2 limits') ($chips -join ' / ')
# A loss that rounds to 0.0 points reads "Full points", like any smaller loss; it never reads "−0 pts".
$lost = @(0.04, 0.05, 0.06) | ForEach-Object { Format-PantheonLost $_ }
Check 'TC-470 a score part never reads minus 0 pts' (($lost -join ' / ') -eq 'Full points / Full points / −0.1 pts') ($lost -join ' / ')
. (Join-Path $PSScriptRoot 'test-pantheon-pill.ps1')
