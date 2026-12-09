# SPDX-FileCopyrightText: 2026 Solarity AI LLC <https://solarityai.com>
# SPDX-License-Identifier: LicenseRef-Solarity-AI-Use
# The overview plugs into the family card. Seat details use its limit bars and burn-up renderer.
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

function New-PantheonChip {
    param([string]$Text, $Foreground, $Background)
    $chip = New-Object Windows.Controls.Border
    $chip.Background = $Background; $chip.Padding = '10,2,10,3'; $chip.CornerRadius = 12
    $chip.HorizontalAlignment = 'Left'; $chip.VerticalAlignment = 'Center'
    $chip.Child = New-TextBlock $Text 14.7 $Foreground 'SemiBold'
    return $chip
}

function New-PantheonGrid {
    $grid = New-Object Windows.Controls.Grid
    foreach ($weight in @(2.1, 2.15, 1.15, 1.35, 1.65, 1.15, 0.2)) {
        $col = New-Object Windows.Controls.ColumnDefinition
        $col.Width = New-Object Windows.GridLength($weight, 'Star')
        [void]$grid.ColumnDefinitions.Add($col)
    }
    return $grid
}

function Add-PantheonCell {
    param($Grid, $Control, [int]$Index)
    $Control.VerticalAlignment = 'Center'
    [Windows.Controls.Grid]::SetColumn($Control, $Index)
    [void]$Grid.Children.Add($Control)
}

function Add-PantheonRow {
    param($HostPanel, $Seat, $T, [bool]$Fresh, [bool]$Narrow, $Now)
    $name = New-Object Windows.Controls.StackPanel
    [void]$name.Children.Add((New-TextBlock $Seat.name 17 $T.fgB 'SemiBold'))
    [void]$name.Children.Add((New-TextBlock $Seat.machine 14.7 $T.dimB))
    $usage = New-Object Windows.Controls.StackPanel
    $usage.Margin = '0,0,20,0'
    $read = Format-PantheonTime $Seat.lastRead 'HH:mm'
    if ($Fresh) {
        $level = Get-LevelKey (100.0 - $Seat.weekly)
        [void]$usage.Children.Add((New-TextBlock (Format-UsedShare $Seat.weekly) 17 $T[$level + 'ChipB'] 'SemiBold'))
        $bar = New-Bar ($Seat.weekly / 100.0) $T[$level + 'GradB'] $T.trackB 8
        $bar.Margin = '0,4,0,0'; [void]$usage.Children.Add($bar)
    } else {
        $unknown = if ($null -eq $Seat.lastRead) { 'Unknown · no reading yet' } else { "Unknown · last read $read" }
        [void]$usage.Children.Add((New-TextBlock $unknown 14.7 $T.amberChipB 'SemiBold'))
    }
    $session = if ($Fresh -and $null -ne $Seat.fiveHour) {
        New-PantheonChip ('5h ' + (Format-UsedShare $Seat.fiveHour)) $T.chipFgB $T.chipBgB
    }
    $summary = if ($Fresh) {
        $window = New-PantheonWindow $Seat.weekly $Seat.reset 604800
        Get-PaceSummary (Get-PaceInfo $window @(Get-PantheonSamples $Seat) $Now) $Now
    }
    $paceText = if ($summary) { $summary.status } else { 'Unknown' }
    $paceColor = if ($summary) { $T[$summary.level + 'ChipB'] } else { $T.dimB }
    $resetText = Format-PantheonTime $Seat.reset 'ddd HH:mm'
    if ($Narrow) {
        $body = New-Object Windows.Controls.StackPanel
        $top = New-Object Windows.Controls.DockPanel
        $arrow = New-TextBlock '›' 22 $T.dimB
        $arrow.Margin = '8,0,0,0'; $arrow.VerticalAlignment = 'Center'
        [Windows.Controls.DockPanel]::SetDock($arrow,'Right')
        [void]$top.Children.Add($arrow)
        if ($Fresh) {
            $usage.Margin = '8,0,0,0'; $usage.Width = 64; $usage.VerticalAlignment = 'Center'
            [Windows.Controls.DockPanel]::SetDock($usage,'Right'); [void]$top.Children.Add($usage)
        }
        [void]$top.Children.Add($name); [void]$body.Children.Add($top)
        if ($Fresh) {
            $metrics = New-Object Windows.Controls.WrapPanel
            $metrics.Margin = '0,4,0,2'
            if ($session) { $session.Margin = '0,0,8,0'; [void]$metrics.Children.Add($session) }
            $paceLabel = New-TextBlock $paceText 14.7 $paceColor
            $paceLabel.VerticalAlignment = 'Center'; [void]$metrics.Children.Add($paceLabel)
            [void]$body.Children.Add($metrics)
            [void]$body.Children.Add((New-TextBlock "Resets $resetText · Read $read" 14.7 $T.dimB))
        } else { [void]$body.Children.Add($usage) }
    } else {
        $body = New-PantheonGrid
        Add-PantheonCell $body $name 0
        Add-PantheonCell $body $usage 1
        if ($session) { Add-PantheonCell $body $session 2 }
        if ($Fresh) {
            Add-PantheonCell $body (New-TextBlock $paceText 15 $paceColor 'SemiBold') 3
            Add-PantheonCell $body (New-TextBlock $resetText 15 $T.fgB) 4
            Add-PantheonCell $body (New-TextBlock $read 15 $T.dimB) 5
        }
        Add-PantheonCell $body (New-TextBlock '›' 22 $T.dimB) 6
    }
    $row = New-PantheonAction $body $T
    $row.Padding = '10,6'; $row.Tag = $Seat.id
    [Windows.Automation.AutomationProperties]::SetName($row, "Open details for $($Seat.name)")
    $row.add_Click({ param($sender, $e) $script:PantheonSelected = [string]$sender.Tag; Update-View; $e.Handled = $true })
    [void]$HostPanel.Children.Add($row)
}

function Show-PantheonTokenDialog {
    # A separate, activatable window accepts a paste while the taskbar card stays non-activating.
    $dialog = New-FromXaml @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="Set Olympus token" Width="420" SizeToContent="Height" WindowStartupLocation="CenterScreen" ResizeMode="NoResize" Topmost="True" FontFamily="Segoe UI">
  <StackPanel Margin="20">
    <TextBlock Text="Read-only Olympus token" FontSize="17" FontWeight="SemiBold"/>
    <TextBlock Margin="0,8" TextWrapping="Wrap" Text="Paste a token with olympus.read access. Windows encrypts it for your account."/>
    <PasswordBox x:Name="Token" Padding="6"/>
    <TextBlock x:Name="Message" TextWrapping="Wrap" Margin="0,5"/>
    <Button x:Name="Save" Content="Save token" HorizontalAlignment="Right" Padding="12,5"/>
  </StackPanel>
</Window>
'@
    $dialog.FindName('Save').add_Click({
        param($sender, $e)
        $win = [Windows.Window]::GetWindow($sender)
        $box = $win.FindName('Token')
        if ($box.SecurePassword.Length -eq 0) { $win.FindName('Message').Text = 'Paste the read-only token first.'; return }
        try {
            . (Join-Path $PSScriptRoot 'pantheon-credentials.ps1')
            Save-PantheonToken -Token $box.SecurePassword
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
    $ui.PantheonDetailScroll.MaxHeight = [Math]::Max(60, $script:CardLayout.height - 160)
    $ui.PaceGrid.Visibility = if ($narrow) { 'Collapsed' } else { 'Visible' }
    $ui.ChartLegend.Margin = if ($narrow) { '0,23,0,0' } else { '0' }
    $ui.ChartPanel.Margin = if ($narrow) { '0' } else { '0,16,0,0' }
    $ui.ChartLegend.HorizontalAlignment = if ($narrow) { 'Left' } else { 'Right' }
    $script:ChartW = $script:CardLayout.chart_width - $(if ($narrow) { 12 } else { 0 })
    $ui.Chart.Width = $script:ChartW - 2; $ui.ChartDays.Width = $script:ChartW
    $chartIndex = if ($narrow) { 0 } else { 2 }
    if ($ui.RightCol.Children.IndexOf($ui.ChartPanel) -ne $chartIndex) {
        $ui.RightCol.Children.Remove($ui.ChartPanel); $ui.RightCol.Children.Insert($chartIndex,$ui.ChartPanel)
    }
    $ui.Columns.Visibility = 'Visible'; $ui.CardTitle.Text = "Pantheon · $($Seat.name)"
    $ui.CardHero.Text = if ($Fresh) { Format-UsedShare $Seat.weekly } else { 'Unknown' }
    $level = if ($Fresh) { Get-LevelKey (100 - $Seat.weekly) } else { 'amber' }
    $ui.CardHero.Foreground = $T[$level + 'ChipB']; $ui.CardHero.FontSize = if ($script:CardLayout.width -lt 550) { 34 } else { 56 }
    $ui.CardHeroLabel.Text = if ($Fresh) { 'used this week' } else { '' }
    $ui.HeroVerdict.Visibility = 'Collapsed'
    [void]$ui.HeroLines.Children.Add((New-TextBlock $Seat.machine 17 $T.fgB 'SemiBold'))
    $stamp = if ($null -ne $Seat.lastRead) { 'Last read ' + (Format-PantheonTime $Seat.lastRead 'ddd HH:mm') } else { 'No reading yet' }
    [void]$ui.HeroLines.Children.Add((New-TextBlock $stamp 15 $T.dimB))
    if (-not $Fresh) { return }
    $weekly = New-PantheonWindow $Seat.weekly $Seat.reset 604800
    $session = New-PantheonWindow $Seat.fiveHour $Seat.sessionReset 18000
    $samples = @(Get-PantheonSamples $Seat)
    if ($narrow) { Add-LimitRow 'Weekly limit' $weekly $T $true }
    else { Add-LimitRow 'Weekly limit' $weekly $T $true $samples }
    if ($session) { Add-LimitRow '5-hour session' $session $T }
    foreach ($model in $Seat.scoped) {
        if ($null -ne $model -and $null -ne (Get-Left $model)) { Add-LimitRow $model.name $model $T }
    }
    $ui.LimitsHeader.Visibility = 'Visible'
    $ui.LimitsNote.Text = ''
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
        $ui.PaceBarHost.Child = New-Bar $summary.fill $T[$summary.level + 'GradB'] $palette.track 7 $summary.marker $palette.marker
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
    $script:ChartH = if ($narrow) { 150 } else { $script:CardLayout.chart_height }
    $ui.Chart.Height = $script:ChartH
    Update-Chart (Get-ChartGeometry $weekly $samples $pace $Now ($script:ChartW - 2) $script:ChartH) $T $T[$level + 'RingB'] $level
    if ($narrow) {
        # Below the chart the single-column UniformGrid uses equal-height limit rows. End the
        # initial viewport between rows so the fixed footer never bisects a reset time.
        $ui.Columns.Measure([Windows.Size]::new(($script:CardLayout.width - 46 - 9), [double]::PositiveInfinity))
        $rowHeight = $ui.Rows.DesiredSize.Height / $ui.Rows.Children.Count
        $rowsTop = $ui.Columns.DesiredSize.Height - $ui.Rows.DesiredSize.Height
        $available = $ui.PantheonDetailScroll.MaxHeight
        if ($rowHeight -gt 0 -and $rowsTop -lt $available -and $ui.Columns.DesiredSize.Height -gt $available) {
            $visibleRows = [Math]::Floor(($available - $rowsTop) / $rowHeight)
            $end = if ($visibleRows -gt 0) { $rowsTop + $visibleRows * $rowHeight } else { $rowsTop - $ui.LimitsHeader.DesiredSize.Height }
            $ui.PantheonDetailScroll.MaxHeight = [Math]::Ceiling($end)
        }
    }
}

function Update-PantheonView {
    param($Data, $T, $State, $Now)
    $ui = $script:UI
    $nowUnix = ConvertTo-Unix $Now
    $rows = @($Data.seats | Where-Object { $_ })
    $fresh = @($rows | Where-Object { -not $script:CollectorFailure -and (Test-PantheonFresh $_ $nowUnix) })
    $freshIds = @{}; $hotIds = @{}; $seatIds = @{}
    foreach ($seat in $rows) { $seatIds[$seat.seatId] = $true }
    foreach ($seat in $fresh) { $freshIds[$seat.id] = $true; if ($seat.weekly -gt 75) { $hotIds[$seat.seatId] = $true } }
    $highest = $fresh | Select-Object -First 1
    $needsToken = $Data.status -eq 'no_token'
    $State.hero = if ($highest) { Format-UsedShare $highest.weekly } elseif ($null -eq $Data -and -not $script:CollectorFailure) { '…' } else { '—' }
    $State.sub = if ($highest) { "$($hotIds.Count) hot" } elseif ($needsToken) { 'add token' } elseif ($null -eq $Data -and -not $script:CollectorFailure) { 'loading' } else { 'unknown' }
    if ($highest) {
        $level = Get-LevelKey (100 - $highest.weekly)
        $State.ring = $T[$level + 'RingB']; $State.fraction = $highest.weekly / 100.0
        if ($hotIds.Count) { $State.subBrush = $T.warnB }
    } elseif ($State.sub -eq 'unknown') {
        $State.hero = 'Unknown'; $State.sub = 'No current reading'; $State.subBrush = $T.warnB
    } else { $State.stale = $true }
    $State.a11y = if ($highest) { "Pantheon: $($highest.name) has the highest weekly usage at $($State.hero). $($hotIds.Count) seats over 75%." } else { "Pantheon: $($State.sub)" }
    $script:PillState = $State
    foreach ($pill in $script:Pills) { Update-PillVisual $pill; $pill.UI.Pill.ToolTip = $State.a11y }

    if (-not $ui.PantheonHeader) {
        $ui.PantheonHeader = New-Object Windows.Controls.StackPanel
        $ui.PantheonHeader.Margin = '0,12,0,8'
        $ui.Card.Child.Children.Insert(1, $ui.PantheonHeader)
        $ui.PantheonScroll = New-Object Windows.Controls.ScrollViewer
        $ui.PantheonScroll.VerticalScrollBarVisibility = 'Auto'
        $ui.PantheonScroll.HorizontalScrollBarVisibility = 'Disabled'
        $ui.Card.Child.Children.Insert(2, $ui.PantheonScroll)
        $ui.PantheonDetailScroll = New-Object Windows.Controls.ScrollViewer
        $ui.PantheonDetailScroll.HorizontalScrollBarVisibility = 'Disabled'
        $ui.Card.Child.Children.Remove($ui.Columns)
        $ui.PantheonDetailScroll.Content = $ui.Columns
        $ui.Card.Child.Children.Insert(3, $ui.PantheonDetailScroll)
    }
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
    $ui.Card.Width = if ($needsToken) { [Math]::Min(530, $script:CardLayout.width) } else { $script:CardLayout.width }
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

    $narrow = $script:CardLayout.width -lt 950
    if ($seatIds.Count -gt 0) {
        $ui.PlanBadge.Visibility = 'Visible'; $ui.PlanText.Text = "$($seatIds.Count) seats"
        if ($rows.Count -gt $seatIds.Count) { $ui.PlanText.Text += " · $($rows.Count) limits" }
    }
    $hero = New-Object Windows.Controls.WrapPanel
    $hero.Orientation = 'Horizontal'
    $figure = New-TextBlock $(if ($highest) { $State.hero } else { '—' }) 48 $(if ($highest) { $T[$level + 'ChipB'] } else { $T.dimB }) 'SemiBold'
    $figure.Margin = '0,0,14,0'; [void]$hero.Children.Add($figure)
    $caption = New-Object Windows.Controls.StackPanel
    $caption.VerticalAlignment = 'Center'
    $title = if ($highest) { $highest.name } elseif ($null -eq $Data -and -not $script:CollectorFailure) { 'Reading seats…' } else { 'No current readings' }
    [void]$caption.Children.Add((New-TextBlock $title 19 $T.fgB 'SemiBold'))
    if ($highest) { [void]$caption.Children.Add((New-TextBlock 'Highest weekly usage' 15 $T.dimB)) }
    [void]$hero.Children.Add($caption)
    [void]$header.Children.Add($hero)
    if ($script:CollectorFailure -or $Data.message) {
        [void]$header.Children.Add((New-TextBlock $(if ($script:CollectorFailure) { $script:CollectorFailure } else { $Data.message }) 15 $T.amberChipB))
    }
    if ($rows.Count -eq 0) { return }
    $ui.PantheonScroll.Visibility = 'Visible'
    $list = New-Object Windows.Controls.StackPanel
    $ui.PantheonScroll.Content = $list
    $header.Measure((New-Object Windows.Size(($script:CardLayout.width - 46), [double]::PositiveInfinity)))
    $ui.PantheonScroll.MaxHeight = [Math]::Max(50, $script:CardLayout.height - $header.DesiredSize.Height - 132)
    if (-not $narrow) {
        $columns = New-PantheonGrid
        $columns.Margin = '10,0,10,4'
        $names = 'Seat / machine','Weekly usage','5-hour use','Pace','Resets','Last read'
        for ($i=0; $i -lt $names.Count; $i++) { Add-PantheonCell $columns (New-TextBlock $names[$i] 14.7 $T.accentTextB 'SemiBold') $i }
        [void]$list.Children.Add($columns)
    }
    $line = New-Object Windows.Controls.Border
    $line.Height = 1; $line.Background = $T.lineB; [void]$list.Children.Add($line)
    # A row may expire between collector polls. Fresh rows always precede unknowns.
    foreach ($seat in @($fresh) + @($rows | Where-Object { -not $freshIds.ContainsKey($_.id) })) {
        Add-PantheonRow $list $seat $T ($freshIds.ContainsKey($seat.id)) $narrow $Now
    }
    $ui.FooterText.Text = 'Olympus · Select a seat for limits and usage history'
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
        @('Hyperion · Gemini', 'Studio, Lab', $null, $null, $null),
        @('Hyperion · Claude and GPT', 'Studio, Lab', $null, $null, $null))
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
        [pscustomobject]@{id="row-$i"; seatId=$(if ($i -ge 7) { 'pool-seat' } else { "seat-$i" })
            name=$name; machine=$machine; weekly=$weekly; fiveHour=$session; stale=($null -eq $weekly)
            reset=$reset; sessionReset=($nowUnix + 7200); lastRead=$read; history=$points; pace=$pace
            scoped=@(if ($i -eq 0) { New-PantheonWindow 36 $reset 604800 | ForEach-Object { $_.name='Opus'; $_ } })}
    })
    if ($Kind -eq 'details') { $script:PantheonSelected = 'row-0' }
    if ($Kind -eq 'pools') { $rows = @($rows | Sort-Object weekly -Descending) }
    return @{schema_version=1; status='ok'; seats=$rows; message=''}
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
