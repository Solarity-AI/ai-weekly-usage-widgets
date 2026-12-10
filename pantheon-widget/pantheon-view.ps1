# SPDX-FileCopyrightText: 2026 Solarity AI LLC <https://solarityai.com>
# SPDX-License-Identifier: LicenseRef-Solarity-AI-Use
# The overview plugs into the family card. Seat details reuse its limit rows and burn-up renderer.
function Test-PantheonFresh {
    param($Seat, [double]$NowUnix)
    return ($null -ne $Seat -and -not $Seat.stale -and $null -ne $Seat.weekly -and
        $null -ne $Seat.lastRead -and $Seat.lastRead -le $NowUnix -and $NowUnix - $Seat.lastRead -le 1800)
}

function New-PantheonWindow {
    param($Used, $ResetUnix, [int]$WindowSeconds)
    if ($null -eq $Used) { return $null }
    $reset = if ($null -ne $ResetUnix) { [DateTimeOffset]::FromUnixTimeSeconds([long]$ResetUnix).UtcDateTime }
    return @{ used = $Used; resets_at = $reset; window_seconds = $WindowSeconds }
}

function Get-PantheonSamples {
    param($Seat)
    foreach ($point in $Seat.history) {
        if ($null -ne $point.p -and $null -ne $point.t -and $point.t -ge ($Seat.reset - 604800)) {
            @{ t = $point.t; u = $point.p; r = $Seat.reset }
        }
    }
}

function Format-PantheonTime {
    param($Seconds, [string]$Format)
    if ($null -eq $Seconds) { return 'Unknown' }
    return [DateTimeOffset]::FromUnixTimeSeconds([long]$Seconds).LocalDateTime.ToString($Format, $script:Inv)
}

function New-PantheonAction {
    param($Content, $Theme)
    $button = New-Object Windows.Controls.Button
    if (-not $script:PantheonButtonTemplate) {
        $script:PantheonButtonTemplate = New-FromXaml @'
<ControlTemplate TargetType="Button" xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <Border BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" Background="{TemplateBinding Background}" CornerRadius="6" Padding="{TemplateBinding Padding}">
    <ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="Center"/>
  </Border>
  <ControlTemplate.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="{DynamicResource PantheonHover}"/></Trigger>
  </ControlTemplate.Triggers>
</ControlTemplate>
'@
    }
    $button.Template = $script:PantheonButtonTemplate; $button.Resources['PantheonHover'] = $Theme.headerTintB.PSObject.BaseObject
    $button.Content = $Content; $button.Cursor = 'Hand'; $button.HorizontalContentAlignment = 'Stretch'
    $button.BorderBrush = $Theme.lineB; $button.BorderThickness = '0,0,0,1'
    $button.Background = [Windows.Media.Brushes]::Transparent
    return $button
}

function Format-PantheonAge {
    param($Read, $Now)
    if ($null -eq $Read) { return 'No reading' }
    return (Format-Age ([DateTimeOffset]::FromUnixTimeSeconds([long]$Read).UtcDateTime) $Now)
}

# The system stats (HW) widget's look: its metric hues, one per account, and its rainbow rim.
$script:PantheonHues = @('#38BDF8', '#2DD4BF', '#A3E635', '#FBBF24', '#A5B4FC', '#FB923C')
$script:PantheonRim = @('#22D3EE', '#38BDF8', '#2DD4BF', '#34D399', '#A3E635', '#FACC15', '#FB923C')

# Each account keeps its hue while readings change: hues go round in seat ID order, like the pill labels,
# so both pools of a shared seat share one.
function Get-PantheonHueMap {
    param($Rows)
    $map = @{}; $i = 0
    foreach ($id in @($Rows | Where-Object { $_ } | ForEach-Object { [string]$_.seatId } | Sort-Object -Unique)) {
        $map[$id] = $script:PantheonHues[$i % $script:PantheonHues.Count]; $i++
    }
    return $map
}

# A hue as text: as is on the dark theme, darkened by half on the light one (HW's label tint).
function Get-PantheonHueText {
    param([string]$Hex, [bool]$Dark)
    if ($Dark) { return $Hex }
    $v = [Convert]::ToInt32($Hex.TrimStart('#'), 16)
    return ('#{0:X2}{1:X2}{2:X2}' -f ((($v -shr 16) -band 255) -shr 1), ((($v -shr 8) -band 255) -shr 1), (($v -band 255) -shr 1))
}

function Get-PantheonFrame {
    param([string]$Theme)
    if ($script:PantheonFrame -and $script:PantheonFrame.name -eq $Theme) { return $script:PantheonFrame }
    $color = { param($hex) [Windows.Media.ColorConverter]::ConvertFromString($hex) }
    $gradient = { param($from, $to, $angle) $b = New-Object Windows.Media.LinearGradientBrush((& $color $from), (& $color $to), [double]$angle); $b.Freeze(); $b }
    $dark = $Theme -ne 'light'
    $rim = New-Object Windows.Media.LinearGradientBrush
    $rim.StartPoint = '0,0'; $rim.EndPoint = '1,0'
    for ($i = 0; $i -lt $script:PantheonRim.Count; $i++) {
        $rim.GradientStops.Add((New-Object Windows.Media.GradientStop((& $color $script:PantheonRim[$i]), ($i / ($script:PantheonRim.Count - 1.0)))))
    }
    $rim.Freeze()
    $hues = @{}
    foreach ($hue in $script:PantheonHues) { $hues[$hue] = @{ dot = (Get-Brush $hue); text = (Get-Brush (Get-PantheonHueText $hue $dark)) } }
    $script:PantheonFrame = @{
        name = $Theme; rim = $rim; hues = $hues
        card = $(if ($dark) { & $gradient '#26263B' '#15151F' 90 } else { & $gradient '#FFFFFF' '#F3F5FB' 90 })
        pill = $(if ($dark) { & $gradient '#2A2A40' '#18182A' 90 } else { & $gradient '#FFFFFF' '#EEF1F8' 90 })
        mark = (& $gradient '#22D3EE' '#34D399' 45)
        rule = (Get-Brush $(if ($dark) { '#1AFFFFFF' } else { '#1F111827' }))
        divider = (Get-Brush $(if ($dark) { '#33FFFFFF' } else { '#2E111827' }))
        # Muted text one step brighter than the family's sub text, so the sub-line, the column headers and the
        # pill labels read well on the dark card (8.9:1 and more; light 7:1 and more).
        sub = (Get-Brush $(if ($dark) { '#C3C8DA' } else { '#4A5368' }))
        # On the light card the family's orange text (#9A3412) reads as red and its amber (#92400E) as rust;
        # Pantheon keeps red for a reached limit and gives each step its own hue (both 5:1 or more).
        orange = $(if ($dark) { $null } else { Get-Brush '#C2410C' })
        amber = $(if ($dark) { $null } else { Get-Brush '#8A5A00' })
    }
    return $script:PantheonFrame
}

# A share used in the level ramp. Red means the limit is reached, nothing less: a nearly full limit is orange.
function Get-PantheonLevel {
    param($Used)
    if ($null -eq $Used) { return 'gray' }
    if ([double]$Used -ge 100) { return 'red' }
    $level = Get-LevelKey (100.0 - [double]$Used)
    if ($level -eq 'red') { return 'orange' }
    return $level
}

# The text brush of a level: the family's chip colours, with Pantheon's clearer orange on the light card.
function Get-PantheonLevelBrush {
    param([string]$Level, $T)
    $frame = Get-PantheonFrame $T.name
    if ($Level -eq 'orange' -and $frame.orange) { return $frame.orange }
    if ($Level -eq 'amber' -and $frame.amber) { return $frame.amber }
    return $T[$Level + 'ChipB']
}

# A score's band: green from 80, amber from 50, muted below (a low score is not an alarm, so never red).
function Get-PantheonScoreLevel {
    param($Score)
    if ($null -eq $Score -or $null -eq $Score.score) { return 'gray' }
    if ([double]$Score.score -ge 80) { return 'green' }
    if ([double]$Score.score -ge 50) { return 'amber' }
    return 'muted'
}

# The pace word: red only when the limit is reached, amber when it runs fast or close, else muted text.
function Get-PantheonPaceBrush {
    param($Summary, $T)
    if ($Summary.status -eq 'Limit reached') { return $T.redChipB }
    if ($Summary.level -in 'red', 'amber') { return (Get-PantheonLevelBrush 'amber' $T) }
    return (Get-PantheonFrame $T.name).sub
}

function Set-PantheonNumber {
    # Bold digits of equal width, centred in their column, so the 3 columns sit evenly across the row.
    param($Block, [string]$Name)
    $Block.Name = $Name; $Block.TextAlignment = 'Center'; $Block.HorizontalAlignment = 'Center'; $Block.TextWrapping = 'NoWrap'
    [Windows.Documents.Typography]::SetNumeralAlignment($Block, [Windows.FontNumeralAlignment]::Tabular)
    return $Block
}

function New-PantheonPercent {
    param($Used, $T, [double]$Size = 18)
    $level = Get-PantheonLevel $Used
    $text = if ($null -ne $Used) { Format-UsedShare $Used } else { '—' }
    # A zero share is the quietest value in its column, so muted, not a loud green.
    $brush = if ($null -ne $Used -and [double]$Used -eq 0) { (Get-PantheonFrame $T.name).sub } else { Get-PantheonLevelBrush $level $T }
    return (New-TextBlock $text $Size $brush 'Bold')
}

# A seat's 0-100 score for today, colored by the dashboard's band. The pill never shows it.
function New-PantheonScore {
    param($Score, $T, [double]$Size = 18)
    $band = Get-PantheonScoreLevel $Score
    $text = if ($null -ne $Score -and $null -ne $Score.score) { [string]$Score.score } else { '—' }
    $brush = if ($band -eq 'muted') { $T.dimB } elseif ($band -eq 'gray') { $T.grayChipB } else { Get-PantheonLevelBrush $band $T }
    $block = New-TextBlock $text $Size $brush 'Bold'
    $tip = if ($null -eq $Score) { 'No score for today' } elseif ($null -eq $Score.score) { 'No score data today' }
        else { "Score today $($Score.score) of 100" }
    if ($Score.weakestWhy) { $tip += " · Weakest: $($Score.weakestWhy)" }
    $block.ToolTip = $tip
    [Windows.Automation.AutomationProperties]::SetName($block, $tip)
    return $block
}

function Format-PantheonLost {
    param($Lost)
    if ($null -eq $Lost) { return 'No data' }
    if ($Lost -lt 0.05) { return 'Full points' }
    return ('−' + ([Math]::Round([double]$Lost, 1)).ToString('0.#', $script:Inv) + ' pts')
}

function Add-PantheonScoreDetail {
    param($HostPanel, $Score, $T)
    $box = New-Object Windows.Controls.Border
    $box.CornerRadius = 8; $box.BorderThickness = '1'; $box.BorderBrush = $T.lineB; $box.Background = $T.boxBgB
    $box.Padding = '12,8,12,10'; $box.Margin = '0,12,0,0'; $box.HorizontalAlignment = 'Left'; $box.MaxWidth = 520
    $panel = New-Object Windows.Controls.StackPanel
    $heading = New-Object Windows.Controls.WrapPanel
    $title = New-TextBlock 'Score today' 15 $T.fgB 'SemiBold'
    $title.Margin = '0,0,10,0'; $title.VerticalAlignment = 'Center'
    [void]$heading.Children.Add($title); [void]$heading.Children.Add((New-PantheonScore $Score $T))
    [void]$panel.Children.Add($heading)
    if ($null -eq $Score) {
        [void]$panel.Children.Add((New-TextBlock 'Company Dashboard has no score for this seat today.' 14.7 $T.dimB))
    }
    foreach ($part in $Score.parts) {
        $line = New-Object Windows.Controls.DockPanel
        $line.Margin = '0,6,0,0'
        $lostColor = if ($null -eq $part.lost) { $T.dimB } elseif ($part.lost -ge 5) { $T.amberChipB } else { $T.fgB }
        $points = New-TextBlock (Format-PantheonLost $part.lost) 14.7 $lostColor 'SemiBold'
        $points.Margin = '12,0,0,0'
        [Windows.Controls.DockPanel]::SetDock($points, 'Right')
        [void]$line.Children.Add($points)
        [void]$line.Children.Add((New-TextBlock $part.label 14.7 $T.fgB 'SemiBold'))
        [void]$panel.Children.Add($line)
        if ($part.why) { [void]$panel.Children.Add((New-TextBlock $part.why 14 $T.dimB)) }
    }
    $box.Child = $panel
    [void]$HostPanel.Children.Add($box)
}

# The account column's width (DIP): it fits the longest sub-line uncut; the 3 number columns share the rest.
$script:PantheonAccountWidth = 560

function New-PantheonGrid {
    # Like the HW card's rows, the columns span the row: a fixed account column (its dot, name and sub-line), then
    # Weekly, 5-hour and Score in 3 equal columns, each number centred in its column, then the arrow.
    $grid = New-Object Windows.Controls.Grid
    foreach ($width in @($script:PantheonAccountWidth, -1, -1, -1, 36)) {
        $col = New-Object Windows.Controls.ColumnDefinition
        $col.Width = if ($width -lt 0) { New-Object Windows.GridLength(1, 'Star') } else { New-Object Windows.GridLength($width) }
        [void]$grid.ColumnDefinitions.Add($col)
    }
    return $grid
}

# Machine, then the pace word in its status colour, the weekly reset and the reading's age, on 1 muted line.
function New-PantheonSubLine {
    param($Seat, $Summary, [string]$ResetText, [string]$Read, $T, [double]$Size)
    $line = New-TextBlock '' $Size (Get-PantheonFrame $T.name).sub
    $line.Name = 'Detail'; $line.TextWrapping = 'NoWrap'; $line.TextTrimming = 'CharacterEllipsis'
    $parts = New-Object System.Collections.ArrayList
    if ($Seat.machine) { [void]$parts.Add((New-Object Windows.Documents.Run([string]$Seat.machine))) }
    if ($Summary) {
        $pace = New-Object Windows.Documents.Run([string]$Summary.status)
        $pace.Foreground = Get-PantheonPaceBrush $Summary $T; $pace.FontWeight = 'SemiBold'
        [void]$parts.Add($pace)
    }
    if ($ResetText) { [void]$parts.Add((New-Object Windows.Documents.Run(("resets $ResetText").Replace(' ', [string][char]0x00A0)))) }
    [void]$parts.Add((New-Object Windows.Documents.Run($Read.Replace(' ', [string][char]0x00A0))))
    for ($i = 0; $i -lt $parts.Count; $i++) {
        if ($i) { $line.Inlines.Add((New-Object Windows.Documents.Run(' · '))) }
        $line.Inlines.Add($parts[$i])
    }
    return $line
}

function New-PantheonDot {
    param($Brush)
    $dot = New-Object Windows.Shapes.Ellipse
    $dot.Width = 10; $dot.Height = 10; $dot.Fill = $Brush; $dot.Name = 'Dot'
    $dot.VerticalAlignment = 'Top'; $dot.Margin = '0,7,12,0'
    [Windows.Controls.DockPanel]::SetDock($dot, 'Left')
    return $dot
}

function Add-PantheonCell {
    param($Grid, $Control, [int]$Index)
    $Control.VerticalAlignment = 'Center'
    [Windows.Controls.Grid]::SetColumn($Control, $Index)
    [void]$Grid.Children.Add($Control)
}

function Add-PantheonRow {
    param($HostPanel, $Seat, $T, [bool]$Fresh, [bool]$Narrow, $Now, [double]$RowHeight, $Hue)
    $account = New-TextBlock $Seat.name 16 $T.fgB 'Bold'
    $account.Name = 'Account'; $account.TextWrapping = 'NoWrap'; $account.TextTrimming = 'CharacterEllipsis'
    $weekly = Set-PantheonNumber (New-PantheonPercent $Seat.weekly $T 19) 'Weekly'
    $session = Set-PantheonNumber (New-PantheonPercent $Seat.fiveHour $T 16) 'Session'
    $score = Set-PantheonNumber (New-PantheonScore $Seat.score $T 16) 'Score'
    $read = 'read ' + (Format-PantheonAge $Seat.lastRead $Now)
    if ($null -eq $Seat.lastRead) { $read = 'no reading yet' }
    elseif (-not $Fresh -and $null -ne $Seat.weekly) { $read = 'saved reading from ' + (Format-PantheonAge $Seat.lastRead $Now) }
    $summary = if ($Fresh) {
        $window = New-PantheonWindow $Seat.weekly $Seat.reset 604800
        Get-PaceSummary (Get-PaceInfo $window @(Get-PantheonSamples $Seat) $Now) $Now
    }
    $resetText = if ($null -ne $Seat.reset) { Format-PantheonTime $Seat.reset 'ddd HH:mm' }
    $dot = New-PantheonDot $Hue.dot
    $identity = New-Object Windows.Controls.StackPanel
    $identity.Name = 'Identity'
    [void]$identity.Children.Add($account)
    $sub = New-PantheonSubLine $Seat $summary $resetText $read $T $(if ($Narrow) { 14 } else { 14.7 })
    $sub.Margin = '0,2,0,0'
    if ($Narrow) {
        # Too narrow for columns: the weekly share sits right of the name, the 5-hour share and score under it.
        $metrics = New-Object Windows.Controls.WrapPanel
        $metrics.Margin = '0,2,0,0'
        foreach ($metric in @(@('5-hour', $session), @('Score', $score))) {
            $label = New-TextBlock $metric[0] 14 $T.dimB
            $label.VerticalAlignment = 'Center'; $label.Margin = '0,0,6,0'
            $metric[1].FontSize = 14; $metric[1].VerticalAlignment = 'Center'; $metric[1].Margin = '0,0,16,0'
            [void]$metrics.Children.Add($label); [void]$metrics.Children.Add($metric[1])
        }
        [void]$identity.Children.Add($metrics)
        $sub.TextWrapping = 'Wrap'
        [void]$identity.Children.Add($sub)
        $body = New-Object Windows.Controls.DockPanel
        $weekly.VerticalAlignment = 'Top'; $weekly.Margin = '12,-2,0,0'
        [Windows.Controls.DockPanel]::SetDock($weekly, 'Right')
        [void]$body.Children.Add($weekly); [void]$body.Children.Add($dot); [void]$body.Children.Add($identity)
    } else {
        [void]$identity.Children.Add($sub)
        $who = New-Object Windows.Controls.DockPanel
        $who.Margin = '0,0,24,0'
        [void]$who.Children.Add($dot); [void]$who.Children.Add($identity)
        $body = New-PantheonGrid
        Add-PantheonCell $body $who 0
        Add-PantheonCell $body $weekly 1
        Add-PantheonCell $body $session 2
        Add-PantheonCell $body $score 3
        $arrow = New-TextBlock '›' 20 (Get-PantheonFrame $T.name).sub
        $arrow.HorizontalAlignment = 'Right'
        Add-PantheonCell $body $arrow 4
    }
    $row = New-PantheonAction $body $T
    $row.BorderBrush = (Get-PantheonFrame $T.name).rule
    $row.Padding = if ($Narrow) { '6,10' } else { '4,0,8,0' }
    $row.MinHeight = if ($Narrow) { 0 } else { $RowHeight }
    $row.Tag = $Seat.id
    [Windows.Automation.AutomationProperties]::SetName($row, "Open details for $($Seat.name)")
    $row.add_Click({ param($sender, $e) $script:PantheonSelected = [string]$sender.Tag; Update-View; $e.Handled = $true })
    if ($HostPanel -is [Windows.Controls.Grid]) {
        # One star row per seat: the rows share the list's height, so the last one meets the footer.
        $slot = New-Object Windows.Controls.RowDefinition
        if ($Narrow) { $slot.Height = 'Auto' }
        else { $slot.Height = New-Object Windows.GridLength(1, 'Star'); $slot.MinHeight = $RowHeight; $slot.MaxHeight = 92 }
        [void]$HostPanel.RowDefinitions.Add($slot)
        [Windows.Controls.Grid]::SetRow($row, $HostPanel.RowDefinitions.Count - 1)
    }
    [void]$HostPanel.Children.Add($row)
}

function Show-PantheonTokenDialog {
    param([ValidateSet('olympus','scores')][string]$Kind = 'olympus')
    # A separate, activatable window accepts a paste while the taskbar card stays non-activating.
    $dialog = New-FromXaml @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="Set Olympus token" Width="420" SizeToContent="Height" WindowStartupLocation="CenterScreen" ResizeMode="NoResize" Topmost="True" FontFamily="Segoe UI">
  <StackPanel Margin="20">
    <TextBlock x:Name="Heading" Text="Read-only Olympus token" FontSize="17" FontWeight="SemiBold"/>
    <TextBlock x:Name="Help" Margin="0,8" TextWrapping="Wrap" Text="Paste a token with olympus.read access. Windows encrypts it for your account."/>
    <PasswordBox x:Name="Token" Padding="6"/>
    <TextBlock x:Name="Message" TextWrapping="Wrap" Margin="0,5"/>
    <Button x:Name="Save" Content="Save token" HorizontalAlignment="Right" Padding="12,5"/>
  </StackPanel>
</Window>
'@
    if ($Kind -eq 'scores') {
        $dialog.Title = 'Set dashboard score token'
        $dialog.FindName('Heading').Text = 'Company Dashboard score token'
        $dialog.FindName('Help').Text = 'Paste the token that reads today''s seat scores from Company Dashboard. Windows encrypts it for your account.'
    }
    $dialog.Tag = $Kind
    $dialog.FindName('Save').add_Click({
        param($sender, $e)
        $win = [Windows.Window]::GetWindow($sender)
        $box = $win.FindName('Token')
        if ($box.SecurePassword.Length -eq 0) { $win.FindName('Message').Text = 'Paste the read-only token first.'; return }
        try {
            . (Join-Path $PSScriptRoot 'pantheon-credentials.ps1')
            Save-PantheonToken -Token $box.SecurePassword -Kind ([string]$win.Tag)
            $box.Clear(); $win.DialogResult = $true
        } catch { $win.FindName('Message').Text = 'Windows could not save the token. Try again.' }
    })
    $dialog.add_ContentRendered({ param($sender,$e) [void]$sender.FindName('Token').Focus() })
    if ($dialog.ShowDialog()) { Reset-Refresh; Start-Refresh $true }
}

function Show-PantheonDetail {
    param($Seat, $T, [bool]$Fresh, $Now)
    $ui = $script:UI
    $ui.PantheonDetailScroll.Visibility = 'Visible'
    $narrow = $script:CardLayout.width -lt 550
    $ui.PantheonDetailScroll.VerticalScrollBarVisibility = 'Auto'
    $ui.PaceGrid.Visibility = if ($narrow) { 'Collapsed' } else { 'Visible' }
    $ui.ChartLegend.Margin = if ($narrow) { '0,23,0,0' } else { '0' }
    $ui.ChartPanel.Margin = if ($narrow) { '0' } else { '0,16,0,0' }
    $ui.ChartLegend.HorizontalAlignment = if ($narrow) { 'Left' } else { 'Right' }
    # The card spans the monitor. Its centered reading area limits the distance between a label and its value.
    $innerWidth = [Math]::Min($ui.Card.Child.MaxWidth, $script:CardLayout.width - 46)
    $script:ChartW = if ($script:CardLayout.columns -eq 2) { [Math]::Floor(($innerWidth - 28) / 2) }
        elseif ($narrow) { $innerWidth - 12 } else { $innerWidth }
    $ui.ChartReset.Width = $script:ChartW
    $ui.Rows.MaxWidth = 650; $ui.Rows.HorizontalAlignment = 'Left'
    $ui.Rows.Width = [Math]::Min(650, $script:ChartW)
    $ui.PaceBox.MaxWidth = 540; $ui.PaceBox.HorizontalAlignment = 'Left'
    $ui.PaceBox.Width = [Math]::Min(540, $script:ChartW)
    $ui.Chart.Width = $script:ChartW - 2; $ui.ChartDays.Width = $script:ChartW
    $chartIndex = if ($narrow) { 0 } else { 2 }
    if ($ui.RightCol.Children.IndexOf($ui.ChartPanel) -ne $chartIndex) {
        $ui.RightCol.Children.Remove($ui.ChartPanel); $ui.RightCol.Children.Insert($chartIndex,$ui.ChartPanel)
    }
    $ui.Columns.Visibility = 'Visible'; $ui.CardTitle.Text = "Pantheon · $($Seat.name)"
    $ui.CardHero.Text = if ($null -ne $Seat.weekly) { Format-UsedShare $Seat.weekly } else { '—' }
    $level = Get-PantheonLevel $Seat.weekly
    $ui.CardHero.Foreground = Get-PantheonLevelBrush $level $T; $ui.CardHero.FontSize = if ($script:CardLayout.width -lt 550) { 34 } else { 56 }
    $ui.CardHeroLabel.Text = if ($Fresh) { 'used this week' } elseif ($null -ne $Seat.weekly) { 'last weekly reading' } else { 'No weekly reading' }
    $ui.HeroVerdict.Visibility = 'Collapsed'
    [void]$ui.HeroLines.Children.Add((New-TextBlock $Seat.machine 17 $T.fgB 'SemiBold'))
    $stamp = if ($null -ne $Seat.lastRead) { 'Last read ' + (Format-PantheonAge $Seat.lastRead $Now) + ' · ' + (Format-PantheonTime $Seat.lastRead 'ddd HH:mm') } else { 'No reading yet' }
    [void]$ui.HeroLines.Children.Add((New-TextBlock $stamp 15 $T.dimB))
    if ($script:PantheonScoresStatus -eq 'ok') { Add-PantheonScoreDetail $ui.HeroLines $Seat.score $T }
    if ($null -eq $Seat.weekly) { return }
    $weekly = New-PantheonWindow $Seat.weekly $Seat.reset 604800
    $session = New-PantheonWindow $Seat.fiveHour $Seat.sessionReset 18000
    $samples = @(Get-PantheonSamples $Seat)
    $limitSamples = if (-not $narrow) { $samples }
    Add-LimitRow 'Weekly limit' $weekly $T $true $limitSamples $false
    if ($session) { Add-LimitRow '5-hour session' $session $T $false @() $false }
    foreach ($model in $Seat.scoped) {
        if ($null -ne $model -and $null -ne (Get-Left $model)) { Add-LimitRow $model.name $model $T $false @() $false }
    }
    $ui.LimitsHeader.Visibility = 'Visible'
    $ui.LimitsNote.Text = ''
    if (-not $Fresh) { return }
    $pace = Get-PaceInfo $weekly $samples $Now
    $summary = Get-PaceSummary $pace $Now
    if ($summary -and $narrow) {
        $verdict = $summary.status
        if ($pace.runs_out) { $verdict += ' · Runs out ' + (Format-DayTime $pace.run_out_at) }
        [void]$ui.HeroLines.Children.Add((New-TextBlock $verdict 15 $T[$summary.level + 'ChipB'] 'SemiBold'))
    } elseif ($summary) {
        $palette = $T.pace[$summary.level]
        Set-BoxColors $ui.PaceBox $palette $ui.PaceLabel $ui.PaceText $ui.PaceStatus
        $ui.PaceLabel.Text = $summary.label; $ui.PaceStatus.Text = $summary.status; $ui.PaceText.Text = $summary.text
        $ui.PaceBarHost.Visibility = 'Collapsed'
        [Windows.Controls.Grid]::SetColumnSpan($ui.PaceBox, 3); $ui.PaceBox.Visibility = 'Visible'
        if ($script:CardLayout.columns -eq 2) {
            $budget = Get-DailyBudget $weekly $samples $Now
            $view = Get-PaceView $pace (Get-PaceInfo $session @() $Now) $Now $budget
            foreach ($line in $view.lines) {
                $text = New-TextBlock $line 15 $T.dimB
                $text.Margin = if ($ui.PaceLines.Children.Count) { '0,20,0,0' } else { '0,4,0,0' }
                [void]$ui.PaceLines.Children.Add($text)
            }
            $ui.PaceDetails.Visibility = 'Visible'
        }
    }
    $script:ChartInput = @{ window = $weekly; samples = $samples; pace = $pace; now = $Now; theme = $T; brush = $T[$level + 'RingB']; level = $level }
    $script:ChartH = if ($narrow) { 150 } elseif ($script:CardLayout.columns -eq 2) {
        # Leave room for the card header and quota rows. The plot grows with the work area;
        # additional model limits can scroll without reducing the plot below the family minimum.
        $plotHeight = [Math]::Floor(($script:CardLayout.height - 360) * 0.6)
        [Math]::Max($script:CardLayout.chart_min_height, [Math]::Min(680, $plotHeight))
    } else { $script:CardLayout.chart_height }
    $ui.Chart.Height = $script:ChartH
    Update-Chart (Get-ChartGeometry $weekly $samples $pace $Now ($script:ChartW - 2) $script:ChartH) $T $T[$level + 'RingB'] $level
}

function Update-PantheonView {
    param($Data, $T, $State, $Now)
    $ui = $script:UI
    $nowUnix = ConvertTo-Unix $Now
    # A timer redraws the card between polls. Expire a window even if the next poll fails.
    $rows = @(foreach ($seat in $Data.seats) {
        if (-not $seat) { continue }
        $weekEnded = $null -ne $seat.reset -and $seat.reset -le $nowUnix
        $hideSession = $weekEnded -or $script:CollectorFailure -or -not (Test-PantheonFresh $seat $nowUnix) -or
            ($null -ne $seat.sessionReset -and $seat.sessionReset -le $nowUnix)
        if (($weekEnded -and $null -ne $seat.weekly) -or ($hideSession -and $null -ne $seat.fiveHour)) {
            # Keep the collector snapshot intact for history and alert processing.
            $seat = if ($seat -is [hashtable]) { $seat.Clone() } else { $seat.PSObject.Copy() }
            if ($weekEnded) { $seat.weekly = $null }
            if ($hideSession) { $seat.fiveHour = $null }
        }
        $seat
    })
    $fresh = @($rows | Where-Object { -not $script:CollectorFailure -and (Test-PantheonFresh $_ $nowUnix) })
    $freshIds = @{}; $seatIds = @{}
    foreach ($seat in $rows) { $seatIds[$seat.seatId] = $true }
    foreach ($seat in $fresh) { $freshIds[$seat.id] = $true }
    $highest = $fresh | Sort-Object weekly -Descending | Select-Object -First 1
    $needsToken = $Data.status -eq 'no_token'
    $script:PantheonScoresStatus = [string]$Data.scoresStatus
    Set-PantheonPillState $State $rows $T $Data $Now

    if (-not $ui.PantheonHeader) {
        # The family title and footer stay visible while the middle row scrolls inside the work area.
        $base = $ui.Card.Child
        $title = $base.Children[0]
        $base.Children.Clear()
        $grid = New-Object Windows.Controls.Grid
        foreach ($height in 'Auto','Auto','*','Auto','Auto') {
            $row = New-Object Windows.Controls.RowDefinition
            $row.Height = $height
            [void]$grid.RowDefinitions.Add($row)
        }
        $grid.MaxWidth = 1600
        $ui.Card.Child = $grid
        $ui.PantheonHeader = New-Object Windows.Controls.StackPanel
        $ui.PantheonHeader.Margin = '0,12,0,12'
        $ui.PantheonScroll = New-Object Windows.Controls.ScrollViewer
        $ui.PantheonDetailScroll = New-Object Windows.Controls.ScrollViewer
        foreach ($viewer in $ui.PantheonScroll, $ui.PantheonDetailScroll) {
            $viewer.VerticalScrollBarVisibility = 'Auto'
            $viewer.HorizontalScrollBarVisibility = 'Disabled'
            [Windows.Controls.Grid]::SetRow($viewer, 2); [void]$grid.Children.Add($viewer)
        }
        $ui.PantheonDetailScroll.Content = $ui.Columns
        [void]$grid.Children.Add($title)
        [Windows.Controls.Grid]::SetRow($ui.PantheonHeader, 1); [void]$grid.Children.Add($ui.PantheonHeader)
        [Windows.Controls.Grid]::SetRow($ui.Divider, 3); [void]$grid.Children.Add($ui.Divider)
        [Windows.Controls.Grid]::SetRow($ui.FooterText, 4); [void]$grid.Children.Add($ui.FooterText)
    }
    # The HW widget's frame: a dark gradient card with a thin rainbow rim, a gradient logo dot and a bold title.
    $frame = Get-PantheonFrame $T.name
    $ui.Card.Background = $frame.card; $ui.Card.BorderBrush = $frame.rim; $ui.Card.BorderThickness = '1.5'
    $ui.Card.CornerRadius = '16'; $ui.Card.Padding = '20'
    $ui.CardMark.Background = $frame.mark; $ui.CardMark.Width = 14; $ui.CardMark.Height = 14; $ui.CardMark.CornerRadius = '7'
    $ui.CardTitle.FontWeight = 'Bold'
    # The seat chip lines up with the rows' arrows, clear of the rim, its text in the brighter muted tone.
    $ui.PlanBadge.Margin = '0,0,8,0'; $ui.PlanText.Foreground = $frame.sub
    $ui.Divider.Background = $frame.rule; $ui.FooterText.FontSize = 15; $ui.FooterText.Foreground = $frame.sub
    $header = $ui.PantheonHeader
    Set-PantheonScrollTheme $ui.PantheonScroll $T
    Set-PantheonScrollTheme $ui.PantheonDetailScroll $T
    $header.Children.Clear()
    foreach ($key in 'Columns','PaceDetails','PaceBox','SessionPaceBox','StatusBar','ChartPanel','LimitsHeader','HeroVerdict','PlanBadge') { $ui[$key].Visibility = 'Collapsed' }
    $script:ChartInput = $null
    $ui.PantheonScroll.Visibility = 'Collapsed'
    $ui.PantheonDetailScroll.Visibility = 'Collapsed'
    $ui.CardTitle.Text = 'Pantheon'
    $ui.FooterText.Text = if ($script:Refreshing) { 'Refreshing Olympus readings…' } else { 'Readings from Olympus' }
    $selected = $rows | Where-Object { $_.id -eq $script:PantheonSelected } | Select-Object -First 1
    # Like the HW card, the overview fills the card edge to edge, so the title, the columns and the footer line up
    # with the rainbow rim; the seat detail keeps a centred reading area of at most 1,600 DIP.
    $ui.Card.Child.MaxWidth = if ($selected -or $needsToken) { 1600 } else { [double]::PositiveInfinity }
    # On a large screen (a 2560 px monitor) the overview is drawn 1.5x larger, so it reads like the laptop's
    # instead of a small table in a sea of space. The seat detail and token setup keep their own sizes.
    $script:PantheonScale = if (-not $selected -and -not $needsToken -and $script:CardLayout.width -ge 1800) { 1.5 } else { 1.0 }
    $ui.Card.Child.LayoutTransform = if ($script:PantheonScale -ne 1.0) { New-Object Windows.Media.ScaleTransform($script:PantheonScale, $script:PantheonScale) } else { [Windows.Media.Transform]::Identity }
    $ui.Card.Width = if ($needsToken) { [Math]::Min(530, $script:CardLayout.width) } else { $script:CardLayout.width }
    $ui.Card.Height = if ($needsToken) { [double]::NaN } else { $script:CardLayout.height }
    # Keep scrolling content bounded even when the offscreen renderer measures with infinite height.
    $ui.Card.Child.MaxHeight = [Math]::Max(0, ($script:CardLayout.height - 32) / $script:PantheonScale)
    if ($selected) {
        $back = New-PantheonAction (New-TextBlock '‹  All seats' 15 $T.accentTextB 'SemiBold') $T
        $back.Padding = '8,5'; $back.HorizontalAlignment = 'Left'
        $back.add_Click({ $script:PantheonSelected = $null; Update-View })
        [void]$header.Children.Add($back)
        Show-PantheonDetail $selected $T ($freshIds.ContainsKey($selected.id)) $Now
        return
    }
    $script:PantheonSelected = $null
    if ($needsToken) {
        Add-PantheonSetup $header $T $script:CardLayout
        return
    }

    $narrow = $script:CardLayout.width -lt 760
    if ($seatIds.Count -gt 0) {
        $ui.PlanBadge.Visibility = 'Visible'; $ui.PlanText.Text = "$($seatIds.Count) seats"
        if ($rows.Count -gt $seatIds.Count) { $ui.PlanText.Text += " · $($rows.Count) limits" }
    }
    # The rows lead (highest weekly usage first); the header only says when there is nothing current to show.
    if (-not $highest) {
        $state = if ($null -eq $Data -and -not $script:CollectorFailure) { 'Reading seats…' } else { 'No current readings' }
        [void]$header.Children.Add((New-TextBlock $state 16 $T.fgB 'Bold'))
    }
    if ($script:CollectorFailure -or $Data.message) {
        $problem = New-TextBlock $(if ($script:CollectorFailure) { $script:CollectorFailure } else { $Data.message }) 15 $T.amberChipB
        if (-not $script:CollectorFailure -and $Data.status -eq 'unauthorized') {
            # A refused token is fixed here, like the score token below, not only from the pill's menu.
            $note = New-Object Windows.Controls.WrapPanel
            $problem.VerticalAlignment = 'Center'; $problem.Margin = '0,0,10,0'
            [void]$note.Children.Add($problem)
            $action = New-PantheonAction (New-TextBlock 'Add Olympus token' 15 $T.accentTextB 'SemiBold') $T
            $action.Padding = '10,4'; $action.BorderThickness = '1'; $action.Background = $T.headerTintB
            $action.add_Click({ Show-PantheonTokenDialog })
            [void]$note.Children.Add($action)
            [void]$header.Children.Add($note)
        } else { [void]$header.Children.Add($problem) }
    }
    if ($Data.scoresMessage -and $Data.scoresStatus -ne 'ok') {
        $note = New-Object Windows.Controls.WrapPanel
        $note.Margin = '0,6,0,0'
        $text = New-TextBlock $Data.scoresMessage 15 $T.dimB
        $text.VerticalAlignment = 'Center'; $text.Margin = '0,0,10,0'
        [void]$note.Children.Add($text)
        if ($Data.scoresStatus -in 'no_token','unauthorized') {
            $action = New-PantheonAction (New-TextBlock 'Add score token' 15 $T.accentTextB 'SemiBold') $T
            $action.Padding = '10,4'; $action.BorderThickness = '1'; $action.Background = $T.headerTintB
            $action.add_Click({ Show-PantheonTokenDialog -Kind scores })
            [void]$note.Children.Add($action)
        }
        [void]$header.Children.Add($note)
    }
    if ($rows.Count -eq 0) { return }
    $ui.PantheonScroll.Visibility = 'Visible'
    # A grid, not a stack: its star rows stretch to the viewport, so no empty band sits above the footer.
    $list = New-Object Windows.Controls.Grid
    foreach ($height in 'Auto', 'Auto') {
        $slot = New-Object Windows.Controls.RowDefinition; $slot.Height = $height; [void]$list.RowDefinitions.Add($slot)
    }
    $ui.PantheonScroll.Content = $list
    if (-not $narrow) {
        $columns = New-PantheonGrid
        $columns.Margin = '4,0,8,8'
        $names = 'ACCOUNT','WEEKLY','5-HOUR','SCORE'
        for ($i=0; $i -lt $names.Count; $i++) {
            $label = New-TextBlock $names[$i] 12.5 $frame.sub 'SemiBold'
            if ($i -eq 0) { $label.Margin = '22,0,0,0' } else { $label.HorizontalAlignment = 'Center' }
            Add-PantheonCell $columns $label $i
        }
        [void]$list.Children.Add($columns)
    }
    $line = New-Object Windows.Controls.Border
    $line.Height = 1; $line.Background = $frame.rule
    [Windows.Controls.Grid]::SetRow($line, 1); [void]$list.Children.Add($line)
    $hues = Get-PantheonHueMap $rows
    # Rows are at least 60 DIP and share the list's height up to 92 DIP each, so the list fills the screen.
    $rowHeight = 60
    # A row may expire between collector polls. Fresh rows always precede unknowns.
    foreach ($seat in @($fresh) + @($rows | Where-Object { -not $freshIds.ContainsKey($_.id) })) {
        $hue = $frame.hues[$hues[[string]$seat.seatId]]
        Add-PantheonRow $list $seat $T ($freshIds.ContainsKey($seat.id)) $narrow $Now $rowHeight $hue
    }
    # The footer's hairline closes the list, so the last row draws no rule of its own.
    $list.Children[$list.Children.Count - 1].BorderThickness = '0'
    $ui.FooterText.Text = 'Readings from Olympus · select a seat for its limits and usage history'
}

# Draw the same controls as the visible widget. Width and height are the primary work area in DIP.
function Export-PantheonSnapshot {
    param([string]$Folder, [double]$Width, [double]$Height)
    $path = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Folder)
    [void][IO.Directory]::CreateDirectory($path)
    $card = New-FromXaml $script:CardXaml
    Initialize-CardControls $card
    Set-CardLayout (Get-CardLayout $Width $Height $Width $Height)
    $pill = New-PillVisual
    $script:Pills = @($pill)
    $script:PantheonSelected = $null
    Update-View

    $scale = [Windows.Media.VisualTreeHelper]::GetDpi($card).DpiScaleX
    $pillRoot = $pill.Win.Content
    $pill.Win.Content = $null
    Save-RenderPng $pillRoot (Join-Path $path 'pill.png') $scale

    $body = $card.Content
    $card.Content = $null
    $body.Margin = '0'
    $body.Effect = $null
    $frame = New-Object Windows.Controls.Border
    $frame.Width = $Width; $frame.Height = $Height
    $body.HorizontalAlignment = 'Center'; $body.VerticalAlignment = 'Center'
    $frame.Child = $body
    [Windows.Documents.TextElement]::SetFontFamily($frame, $card.FontFamily)
    [Windows.Media.TextOptions]::SetTextFormattingMode($frame, [Windows.Media.TextFormattingMode]::Display)
    Save-RenderPng $frame (Join-Path $path 'overview.png') $scale
}

function New-PantheonRenderData {
    # Synthetic seats and readings for the offline family renderer.
    param([string]$Kind, [DateTime]$Now)
    $script:PantheonSelected = $null
    if ($Kind -eq 'loading') { return $null }
    if ($Kind -eq 'signin') { return @{schema_version=1; status='no_token'; seats=@()} }
    $nowUnix = [long](ConvertTo-Unix $Now)
    $fixture = @(
        @('Atlas', 'Studio', 87, 38, 'Too fast'),
        @('Orion', 'Workstation', 78, 12, 'Cutting close'),
        @('Selene', 'Notebook', 58, 9, 'On pace'),
        @('Nova', 'Studio', 49, 0, 'On pace'),
        @('Vega', 'Lab', 36, 8, 'On pace'),
        @('Lyra', 'Notebook', 22, 0, 'On pace'),
        @('Polaris', 'Workstation', 6, 0, 'On pace'),
        @('Hyperion · Gemini', 'Studio, Lab', 34, $null, $null),
        @('Hyperion · Claude and GPT', 'Studio, Lab', 30, $null, $null))
    # Each seat's shares for output, pace, active, quality, efficiency and readiness; $null means no data.
    $shareSets = @(@(0.95,0.9,1,0.9,1,1), @(0.8,0.6,0.9,0.7,0.8,1), @(0.7,0.5,0.8,0.6,0.7,1),
        @(0.3,0.4,0.6,0.5,0.6,1), @(0.9,0.85,0.8,0.8,0.7,1), @(0.4,$null,0.5,$null,0.6,0), @(0.6,0.5,0.7,$null,0.5,1), @(0.7,0.8,0.75,0.6,0.8,1))
    $partInfo = @(@('output','Output',30,'4 merged PRs today'), @('pace','Pace',25,'12 weekly points used, 9 planned so far'),
        @('active','Active hours',15,'6 of 8 working hours active'), @('quality','Quality',15,'1 of 5 runs needed a retry'),
        @('efficiency','Efficiency',10,'Most tokens went to finished work'), @('readiness','Readiness',5,'Seat ready for work'))
    $scores = @{}
    for ($s = 0; $s -lt $shareSets.Count; $s++) {
        $observed = 0.0
        for ($p = 0; $p -lt 6; $p++) { if ($null -ne $shareSets[$s][$p]) { $observed += $partInfo[$p][2] } }
        $total = 0.0; $worst = $null; $worstLost = 0.0
        $parts = @(for ($p = 0; $p -lt 6; $p++) {
            $share = $shareSets[$s][$p]
            $lost = $null
            if ($null -ne $share) {
                $lost = 100.0 * $partInfo[$p][2] / $observed * (1 - $share); $total += 100.0 * $partInfo[$p][2] / $observed * $share
                if ($lost -gt $worstLost) { $worstLost = $lost; $worst = $p }
            }
            [pscustomobject]@{key=$partInfo[$p][0]; label=$partInfo[$p][1]; weight=$partInfo[$p][2]; lost=$lost
                why=$(if ($null -eq $share) { 'No reading today' } else { $partInfo[$p][3] })}
        })
        $value = [int][Math]::Round($total)
        $band = if ($value -ge 80) { 'green' } elseif ($value -ge 50) { 'amber' } else { 'red' }
        $id = if ($s -eq 7) { 'pool-seat' } else { "seat-$s" }
        $scores[$id] = [pscustomobject]@{id=$id; score=$value; band=$band; weakest=$parts[$worst].key
            weakestWhy=$parts[$worst].why; computedAt=''; parts=$parts}
    }
    $rows = @(for ($i = 0; $i -lt $fixture.Count; $i++) {
        $name,$machine,$weekly,$session,$pace = $fixture[$i]
        if ($Kind -eq 'pools' -and $i -ge 7) {
            $weekly,$session = if ($i -eq 7) { 93, 48 } else { 91, 0 }
        } elseif ($Kind -eq 'stale') {
            $weekly = $null; $session = $null
        }
        $reset = $nowUnix + 136800 + $i * 7600
        $read = if ($null -eq $weekly) { $nowUnix - 4500 } else { $nowUnix - 65 * ($i + 1) }
        $points = @(if ($null -ne $weekly) {
            for ($h=0; $h -le 18; $h++) {
                $progress = $h / 18.0
                @{t = [long](($reset-604800) + ($read - ($reset-604800)) * $progress); p = [Math]::Round($weekly * [Math]::Pow($progress, 1.35))}
            }
        })
        $seatId = if ($i -ge 7) { 'pool-seat' } else { "seat-$i" }
        [pscustomobject]@{id="row-$i"; seatId=$seatId; score=$scores[$seatId]
            name=$name; machine=$machine; weekly=$weekly; fiveHour=$session; stale=($null -eq $weekly)
            reset=$reset; sessionReset=($nowUnix + 7200); lastRead=$read; history=$points; pace=$pace
            scoped=@(if ($i -eq 0) { New-PantheonWindow 36 $reset 604800 | ForEach-Object { $_.name='Opus'; $_ } })}
    })
    if ($Kind -eq 'details') { $script:PantheonSelected = 'row-0' }
    $rows = @($rows | Sort-Object weekly -Descending)
    return @{schema_version=1; status='ok'; seats=$rows; message=''; scoresStatus='ok'; scoresMessage=''}
}

function Set-PantheonScrollTheme {
    param($Viewer, $T)
    if (-not $script:PantheonScrollStyle) {
        $script:PantheonScrollStyle = New-FromXaml @'
<Style TargetType="ScrollBar" xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <Setter Property="Width" Value="9"/><Setter Property="MinWidth" Value="0"/>
  <Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="ScrollBar">
      <Grid Background="Transparent" Margin="3,2,0,2">
        <Track x:Name="PART_Track" Orientation="Vertical" IsDirectionReversed="True">
          <Track.DecreaseRepeatButton><RepeatButton Command="ScrollBar.PageUpCommand" Focusable="False" Opacity="0"/></Track.DecreaseRepeatButton>
          <Track.Thumb><Thumb MinHeight="18"><Thumb.Template><ControlTemplate TargetType="Thumb"><Border Background="{DynamicResource PantheonThumb}" CornerRadius="3"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
          <Track.IncreaseRepeatButton><RepeatButton Command="ScrollBar.PageDownCommand" Focusable="False" Opacity="0"/></Track.IncreaseRepeatButton>
        </Track>
      </Grid>
    </ControlTemplate>
  </Setter.Value></Setter>
</Style>
'@
    }
    $Viewer.Resources[[Windows.Controls.Primitives.ScrollBar]] = $script:PantheonScrollStyle.PSObject.BaseObject
    $Viewer.Resources['PantheonThumb'] = $T.trackB.PSObject.BaseObject
}

function Add-PantheonSetup {
    param($Header, $T, $Layout)
    $panel = New-Object Windows.Controls.StackPanel
    $title = New-TextBlock 'Connect to Olympus' 26 $T.fgB 'SemiBold'
    [void]$panel.Children.Add($title)
    $body = New-TextBlock 'In AI tool access, create a read-only token with olympus.read access. Add it here to see your seats.' 16 $T.dimB
    $body.Margin = '0,8,0,18'; [void]$panel.Children.Add($body)
    $actions = New-Object Windows.Controls.WrapPanel
    foreach ($label in 'Open token page', 'Add Olympus token') {
        $action = New-PantheonAction (New-TextBlock $label 15 $T.accentTextB 'SemiBold') $T
        $action.Padding = '12,7'; $action.Margin = '0,0,8,5'; $action.BorderThickness = '1'
        if ($label -eq 'Open token page') { $action.add_Click({ Start-Process $script:UsageUrl }) }
        else { $action.Background = $T.headerTintB; $action.add_Click({ Show-PantheonTokenDialog }) }
        [void]$actions.Children.Add($action)
    }
    [void]$panel.Children.Add($actions)
    $box = New-Object Windows.Controls.Border
    $box.Width = [Math]::Min(480, [Math]::Max(150, $Layout.width - 50))
    $box.Padding = if ($Layout.width -lt 550) { '16' } else { '24' }
    $box.CornerRadius = 12; $box.Background = $T.boxBgB; $box.BorderBrush = $T.lineB; $box.BorderThickness = '1'
    $box.VerticalAlignment = 'Center'; $box.HorizontalAlignment = 'Center'; $box.Child = $panel
    [void]$Header.Children.Add($box)
}

function Get-PantheonPillMetrics {
    param($Rows, $Now)
    $nowUnix = ConvertTo-Unix $Now
    $labels = @{}
    $hues = Get-PantheonHueMap $Rows
    # Assign abbreviations in seat ID order so they stay with the same account as readings change.
    $metrics = foreach ($group in @($Rows | Group-Object { $_.seatId } | Sort-Object Name)) {
        $account = ($group.Group[0].name -replace ' · (Gemini|Claude and GPT)$', '').Trim()
        $letters = ($account -replace '[^\p{L}\p{N}]','').ToUpperInvariant()
        if (-not $letters) { $letters = $group.Name.ToUpperInvariant() }
        $n = if ($letters.Length -le 3) { $letters.Length } else { 2 }
        $label = $letters.Substring(0,$n)
        # Extend a colliding abbreviation, then number it if the registry even repeats the full name.
        while ($labels.ContainsKey($label) -and $n -lt [Math]::Min(4,$letters.Length)) {
            $n++; $label = $letters.Substring(0,$n)
        }
        $suffix = 2; $prefix = $label
        while ($labels.ContainsKey($label)) { $label = "$prefix$suffix"; $suffix++ }
        $labels[$label] = $true
        $reading = $group.Group | Where-Object {
            $null -ne $_.weekly -and ($null -eq $_.reset -or $_.reset -gt $nowUnix)
        } | Sort-Object @{Expression={$_.weekly};Descending=$true}, @{Expression={$_.lastRead};Descending=$true} | Select-Object -First 1
        $used = $reading.weekly
        $value = Format-Percent $used
        $level = Get-PantheonLevel $used
        $description = if ($null -eq $used) { "$account weekly usage unknown" } else { "$account $value weekly" }
        if ($reading -and ($script:CollectorFailure -or -not (Test-PantheonFresh $reading $nowUnix))) {
            $age = if ($null -ne $reading.lastRead) { Format-Age ([DateTimeOffset]::FromUnixTimeSeconds($reading.lastRead)) $Now } else { 'unknown time' }
            $description += ", last read $age"
            $value += '*'
        }
        [pscustomobject]@{name=$account; seatId=$group.Name; label=$label; hue=$hues[[string]$group.Name]; value=$value; weekly=$used; level=$level; description=$description}
    }
    $metrics | Sort-Object @{Expression={$_.weekly};Descending=$true}, name, seatId
}

function Set-PantheonPillState {
    param($State, $Rows, $T, $Data, $Now)
    $State.metrics = @(Get-PantheonPillMetrics $Rows $Now)
    $State.theme = $T
    $State.message = if ($Data.status -in 'no_token','unauthorized') { 'Add token' }
        elseif ($null -eq $Data -and -not $script:CollectorFailure) { 'Loading…' } else { 'No readings' }
    $State.a11y = if ($State.metrics.Count) { 'Pantheon · ' + ($State.metrics.description -join ' · ') } else { 'Pantheon · ' + $State.message }
    $script:PillState = $State
    foreach ($pill in $script:Pills) { Update-PillVisual $pill }
}

function Update-PantheonPillVisual {
    param($Ui, $State)
    $theme = $State.theme
    $Ui.Pill.ToolTip = $State.a11y
    [Windows.Automation.AutomationProperties]::SetName($Ui.Pill, $State.a11y)
    $Ui.PillContent.Children.Clear()
    # The HW pill: a gradient capsule with a 1.5 DIP rainbow rim and hairlines between the cells.
    $frame = Get-PantheonFrame $theme.name
    $Ui.Pill.Background = $frame.pill; $Ui.Pill.BorderBrush = $frame.rim; $Ui.Pill.BorderThickness = '1.5'
    $Ui.Pill.CornerRadius = 18; $Ui.Pill.Padding = '8,0'
    if (-not $State.metrics.Count) {
        $message = New-TextBlock $State.a11y 13 $theme.pillFgB 'SemiBold'
        [void]$Ui.PillContent.Children.Add($message)
    }
    foreach ($metric in $State.metrics) {
        # Each cell: a dot in the account's hue and its muted label over the weekly share in the level ramp, which
        # leads. A 1 DIP hairline, inset from the rim as on the HW pill, sits between cells; even side padding
        # keeps the digits off the hairlines.
        if ($Ui.PillContent.Children.Count) {
            $rule = New-Object Windows.Shapes.Rectangle
            $rule.Name = 'Hairline'; $rule.Width = 1; $rule.Height = 17; $rule.Fill = $frame.divider
            $rule.VerticalAlignment = 'Center'; $rule.SnapsToDevicePixels = $true; $rule.UseLayoutRounding = $true
            [void]$Ui.PillContent.Children.Add($rule)
        }
        $cell = New-Object Windows.Controls.Border
        $cell.Name = 'Cell'; $cell.Padding = '9,0'
        $cell.MinWidth = if ($script:Settings.compact) { 44 } else { 54 }
        $stack = New-Object Windows.Controls.StackPanel
        $stack.VerticalAlignment = 'Center'
        $hue = $frame.hues[$metric.hue]
        $head = New-Object Windows.Controls.StackPanel
        $head.Orientation = 'Horizontal'; $head.HorizontalAlignment = 'Center'
        $dot = New-Object Windows.Shapes.Ellipse
        $dot.Name = 'Dot'; $dot.Width = 6; $dot.Height = 6; $dot.Margin = '0,1,4,0'; $dot.VerticalAlignment = 'Center'
        $dot.Fill = if ($hue) { $hue.dot } else { $theme.pillDimB }
        $label = New-TextBlock $metric.label 11.5 $frame.sub 'Bold'
        $label.LineStackingStrategy = 'BlockLineHeight'; $label.LineHeight = 12
        [void]$head.Children.Add($dot); [void]$head.Children.Add($label)
        $value = New-TextBlock $metric.value 20 (Get-PantheonLevelBrush $metric.level $theme) 'Bold'
        # 12 + 19 DIP lines leave 2 DIP above and below inside the 35 DIP pill, so the digits clear the rim.
        $value.LineStackingStrategy = 'BlockLineHeight'; $value.LineHeight = 19
        [Windows.Documents.Typography]::SetNumeralAlignment($value, [Windows.FontNumeralAlignment]::Tabular)
        foreach ($text in $label,$value) {
            $text.FontFamily = 'Segoe UI Variable Text, Segoe UI'; $text.TextAlignment = 'Center'; $text.TextWrapping = 'NoWrap'
        }
        [void]$stack.Children.Add($head); [void]$stack.Children.Add($value)
        $fit = New-Object Windows.Controls.Viewbox
        $fit.StretchDirection = 'DownOnly'; $fit.Child = $stack; $cell.Child = $fit
        [void]$Ui.PillContent.Children.Add($cell)
    }
    Set-PillWidth $Ui
}
