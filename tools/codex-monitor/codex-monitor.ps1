# Codex の作業モニター(ウィンドウ版)
# Codex の作業記録(.codex の sessions フォルダ)を読み、いま Codex が何をしているかを
# 日本語の「状態」だけで表示します。依頼の中身やプログラムの中身は表示しません。
# 「設定」から、Codex のモデルと考える深さを変えられます(.codex の config.toml を書きかえます)。
# このモニターは記録を読むだけで、Codex や Cinema 4D の操作はしません。

param(
    [int]$ReplayMinutes = 5,       # 起動時、この分数以内に動いていた作業があれば最初から表示する
    [string]$ConfigPath = '',      # 設定ファイルの場所(動作確認用。ふだんは空のまま)
    [string]$Snapshot = '',        # 動作確認用: 画面を画像に保存して終わる
    [switch]$SnapshotSettings,     # 動作確認用: 設定を開いた状態で画像にする
    [switch]$SnapshotRunning       # 動作確認用: 作業中の見た目で画像にする
)

$ErrorActionPreference = 'Continue'

# ウィンドウは STA という動き方でないと開けない。違っていたら開き直す
if ([Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') {
    $a = @('-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath)
    if ($ConfigPath) { $a += @('-ConfigPath', $ConfigPath) }
    Start-Process pwsh -ArgumentList $a -WindowStyle Hidden
    return
}

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

$codexHome = $env:CODEX_HOME
if (-not $codexHome) { $codexHome = Join-Path $env:USERPROFILE '.codex' }
$sessionsDir = Join-Path $codexHome 'sessions'
if (-not $ConfigPath) { $ConfigPath = Join-Path $codexHome 'config.toml' }
$modelsCache = Join-Path $codexHome 'models_cache.json'
$pluginState = Join-Path $env:USERPROFILE '.claude\plugins\data\codex-openai-codex\state'

# ---------------------------------------------------------------- 色(白黒が基本。指示と結果だけ、ごく控えめに色をつける)
$Ink = @{
    bg    = '#0E0E0E'
    line  = '#242424'
    text  = '#F2F2F2'
    sub   = '#8C8C8C'
    faint = '#555555'
    warm  = '#D9A066'   # 依頼・指示
    cool  = '#8CB4DE'   # 結果
    bad   = '#E07A7A'   # 失敗・中断
}

function Get-Brush([string]$hex) { return [Windows.Media.BrushConverter]::new().ConvertFromString($hex) }

# ---------------------------------------------------------------- 画面の形
$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Codex の作業モニター" Width="560" Height="720" MinWidth="420" MinHeight="400"
        Background="$($Ink.bg)" Foreground="$($Ink.text)"
        FontFamily="Yu Gothic UI, Meiryo UI, Segoe UI" FontSize="15"
        WindowStartupLocation="CenterScreen" UseLayoutRounding="True"
        TextOptions.TextFormattingMode="Display">
  <Window.Resources>
    <Style x:Key="Btn" TargetType="Button">
      <Setter Property="Foreground" Value="$($Ink.text)"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="Transparent" BorderBrush="#3A3A3A" BorderThickness="1" CornerRadius="6" Padding="14,5">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="$($Ink.sub)"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="BtnMain" TargetType="Button">
      <Setter Property="Foreground" Value="$($Ink.bg)"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="$($Ink.text)" CornerRadius="6" Padding="16,6">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#D0D0D0"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Choice" TargetType="RadioButton">
      <Setter Property="Foreground" Value="$($Ink.text)"/>
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Margin" Value="0,0,6,6"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="b" Background="Transparent" BorderBrush="#2E2E2E" BorderThickness="1" CornerRadius="6" Padding="12,6">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="$($Ink.sub)"/></Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="b" Property="Background" Value="$($Ink.text)"/>
                <Setter TargetName="b" Property="BorderBrush" Value="$($Ink.text)"/>
                <Setter Property="Foreground" Value="$($Ink.bg)"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <Border x:Name="Root" Background="$($Ink.bg)">
  <Grid Margin="32,26,32,20">
    <Grid.RowDefinitions>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="*"/>
      <RowDefinition Height="Auto"/>
    </Grid.RowDefinitions>

    <DockPanel Grid.Row="0">
      <Border x:Name="Pill" DockPanel.Dock="Right" CornerRadius="13" Padding="12,4" BorderThickness="1" BorderBrush="#3A3A3A" VerticalAlignment="Center">
        <StackPanel Orientation="Horizontal">
          <Ellipse x:Name="Dot" Width="7" Height="7" Fill="$($Ink.faint)" Margin="0,0,8,0" VerticalAlignment="Center"/>
          <TextBlock x:Name="PillText" Text="待機中" FontSize="13" Foreground="$($Ink.sub)"/>
        </StackPanel>
      </Border>
      <TextBlock Text="Codex" FontSize="24" FontWeight="SemiBold" VerticalAlignment="Center"/>
    </DockPanel>

    <DockPanel Grid.Row="1" Margin="0,8,0,20">
      <Button x:Name="SettingsBtn" DockPanel.Dock="Right" Style="{StaticResource Btn}" Content="設定"/>
      <TextBlock x:Name="CurrentSetting" Foreground="$($Ink.sub)" FontSize="13" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
    </DockPanel>

    <Border x:Name="SettingsPanel" Grid.Row="2" Visibility="Collapsed" BorderBrush="$($Ink.line)" BorderThickness="0,1,0,1" Padding="0,18,0,18" Margin="0,0,0,18">
      <StackPanel>
        <TextBlock Text="モデル" Foreground="$($Ink.sub)" FontSize="12" Margin="0,0,0,8"/>
        <WrapPanel x:Name="ModelList"/>
        <TextBlock x:Name="ModelNote" Foreground="$($Ink.sub)" FontSize="12" Margin="0,2,0,14" TextWrapping="Wrap"/>
        <TextBlock Text="考える深さ" Foreground="$($Ink.sub)" FontSize="12" Margin="0,0,0,8"/>
        <WrapPanel x:Name="EffortList"/>
        <TextBlock x:Name="EffortNote" Foreground="$($Ink.sub)" FontSize="12" Margin="0,2,0,16" TextWrapping="Wrap"/>
        <StackPanel Orientation="Horizontal">
          <Button x:Name="SaveBtn" Style="{StaticResource BtnMain}" Content="保存"/>
          <Button x:Name="CloseBtn" Style="{StaticResource Btn}" Content="閉じる" Margin="8,0,0,0"/>
        </StackPanel>
      </StackPanel>
    </Border>

    <ScrollViewer x:Name="Scroll" Grid.Row="3" VerticalScrollBarVisibility="Hidden">
      <StackPanel x:Name="Log"/>
    </ScrollViewer>

    <Border x:Name="ThinkBar" Grid.Row="4" BorderBrush="$($Ink.line)" BorderThickness="0,1,0,0" Padding="0,12,0,0" Margin="0,6,0,0" Visibility="Collapsed">
      <TextBlock x:Name="ThinkText" Text="考え中" FontSize="13" Foreground="$($Ink.sub)"/>
    </Border>
  </Grid>
  </Border>
</Window>
"@

$win = [Windows.Markup.XamlReader]::Parse($xaml)

# 一番上のタイトルの帯(Windows が描く部分)を黒くする
if (-not ('CodexMonitorDwm' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class CodexMonitorDwm {
    [DllImport("dwmapi.dll")]
    public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);
}
'@
}
$win.Add_SourceInitialized({
    try {
        $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
        $on = 1
        [void][CodexMonitorDwm]::DwmSetWindowAttribute($hwnd, 20, [ref]$on, 4)        # 暗い帯にする
        $caption = 0x000E0E0E                                                      # 帯の色(画面の背景と同じ黒)
        [void][CodexMonitorDwm]::DwmSetWindowAttribute($hwnd, 35, [ref]$caption, 4)
        $textColor = 0x00F2F2F2                                                    # 帯の文字の色(白)
        [void][CodexMonitorDwm]::DwmSetWindowAttribute($hwnd, 36, [ref]$textColor, 4)
        $border = 0x00242424                                                       # ウィンドウのふちの色
        [void][CodexMonitorDwm]::DwmSetWindowAttribute($hwnd, 34, [ref]$border, 4)
    } catch {}
})
$ui = @{}
foreach ($n in 'Root', 'Pill', 'Dot', 'PillText', 'ThinkBar', 'ThinkText', 'SettingsBtn', 'CurrentSetting', 'SettingsPanel', 'ModelList', 'ModelNote', 'EffortList', 'EffortNote', 'SaveBtn', 'CloseBtn', 'Scroll', 'Log') {
    $ui[$n] = $win.FindName($n)
}

# ---------------------------------------------------------------- 設定(モデルと考える深さ)
$EffortNames = [ordered]@{
    'none'    = @('考えない', 'いちばん速い。考えずに答えます')
    'minimal' = @('ほんの少し', 'とても速い。かんたんな作業向き')
    'low'     = @('かるめ', '速い。手順がはっきりした作業向き')
    'medium'  = @('ふつう', '速さと丁寧さのバランスがよい。おすすめ')
    'high'    = @('じっくり', '少し時間がかかるが丁寧')
    'xhigh'   = @('かなりじっくり', '時間がかかる。むずかしい作業向き')
    'max'     = @('最大', 'いちばん時間がかかる。とてもむずかしい作業向き')
    'ultra'   = @('超最大', 'とても時間がかかる。特別にむずかしい作業向き')
}

function Get-EffortLabel([string]$e) {
    if ($EffortNames.Contains($e)) { return $EffortNames[$e][0] }
    if ($e) { return $e }
    return 'おまかせ'
}

function Get-ModelNote([string]$desc) {
    $parts = @()
    if ($desc -match 'Legacy') { $parts += '前の世代' }
    if ($desc -match 'Fast') { $parts += '速い' }
    if ($desc -match 'affordable') { $parts += '利用枠の減りが少ない' }
    if ($desc -match 'balanced') { $parts += 'バランス型' }
    if ($desc -match 'easier|simpler') { $parts += 'かんたんな作業向き' }
    if ($desc -match 'agentic coding') { $parts += 'プログラムの作業向き' }
    if ($desc -match 'powerful|frontier|most capable|complex') { $parts += 'むずかしい作業向き' }
    return ($parts -join '・')
}

function Get-Models {
    $list = @()
    try {
        $j = Get-Content $modelsCache -Raw -Encoding utf8 | ConvertFrom-Json
        $m = $j.models
        if (-not $m) { $m = $j }
        foreach ($x in $m) {
            if ($x.visibility -ne 'list') { continue }
            $levels = @()
            foreach ($l in @($x.supported_reasoning_levels)) { if ($l.effort) { $levels += "$($l.effort)" } elseif ($l) { $levels += "$l" } }
            $list += [pscustomobject]@{ slug = $x.slug; name = $x.display_name; note = (Get-ModelNote "$($x.description)"); levels = $levels; def = "$($x.default_reasoning_level)" }
        }
    } catch {}
    return $list
}

function Get-CurrentSetting {
    $model = ''; $effort = ''
    try {
        foreach ($l in (Get-Content $ConfigPath -Encoding utf8)) {
            if ($l -match '^\s*\[') { break }
            if ($l -match '^\s*model\s*=\s*"([^"]*)"') { $model = $Matches[1] }
            if ($l -match '^\s*model_reasoning_effort\s*=\s*"([^"]*)"') { $effort = $Matches[1] }
        }
    } catch {}
    return [pscustomobject]@{ model = $model; effort = $effort }
}

function Get-ModelName([string]$slug) {
    foreach ($m in $script:models) { if ($m.slug -eq $slug) { return $m.name } }
    if ($slug) { return $slug }
    return 'おまかせ'
}

function Set-TopLevel([System.Collections.Generic.List[string]]$lines, [string]$key, [string]$value) {
    $top = $lines.Count
    for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match '^\s*\[') { $top = $i; break } }
    for ($i = 0; $i -lt $top; $i++) {
        if ($lines[$i] -match ('^\s*' + [regex]::Escape($key) + '\s*=')) { $lines[$i] = "$key = `"$value`""; return }
    }
    $lines.Insert(0, "$key = `"$value`"")
}

function Save-Setting([string]$model, [string]$effort) {
    $backup = "$ConfigPath.bak-monitor"
    if ((Test-Path $ConfigPath) -and -not (Test-Path $backup)) { Copy-Item $ConfigPath $backup }
    $lines = New-Object System.Collections.Generic.List[string]
    if (Test-Path $ConfigPath) { foreach ($l in (Get-Content $ConfigPath -Encoding utf8)) { $lines.Add($l) } }
    if ($model) { Set-TopLevel $lines 'model' $model }
    if ($effort) { Set-TopLevel $lines 'model_reasoning_effort' $effort }
    [System.IO.File]::WriteAllLines($ConfigPath, [string[]]$lines, (New-Object System.Text.UTF8Encoding($false)))
}

function Update-SettingLine {
    $c = Get-CurrentSetting
    $ui.CurrentSetting.Text = "{0}  ・  考える深さ {1}" -f (Get-ModelName $c.model), (Get-EffortLabel $c.effort)
}

$script:models = @(Get-Models)
$script:pickModel = $null
$script:pickEffort = ''

function New-Choice([string]$text, [string]$group, [bool]$checked) {
    $r = New-Object Windows.Controls.RadioButton
    $r.Style = $win.FindResource('Choice')
    $r.GroupName = $group
    $r.Content = $text
    $r.IsChecked = $checked
    return $r
}

function Show-EffortChoices($model, [string]$want) {
    $ui.EffortList.Children.Clear()
    $levels = @($model.levels)
    if ($levels.Count -eq 0) { $levels = @('low', 'medium', 'high') }
    if (-not ($levels -contains $want)) { $want = $model.def }
    if (-not ($levels -contains $want)) { $want = $levels[0] }
    $script:pickEffort = $want
    foreach ($e in $levels) {
        $r = New-Choice (Get-EffortLabel $e) 'effort' ($e -eq $want)
        $r.Tag = $e
        $r.Add_Checked({ param($s, $ev) $script:pickEffort = "$($s.Tag)"; Update-EffortNote })
        [void]$ui.EffortList.Children.Add($r)
    }
    Update-EffortNote
}

function Update-EffortNote {
    $e = $script:pickEffort
    if ($EffortNames.Contains($e)) { $ui.EffortNote.Text = $EffortNames[$e][1] } else { $ui.EffortNote.Text = '' }
}

function Open-Settings {
    $script:models = @(Get-Models)
    $c = Get-CurrentSetting
    $ui.ModelList.Children.Clear()
    if ($script:models.Count -eq 0) {
        $ui.ModelNote.Text = 'モデルの一覧を読み込めませんでした。Codex を一度使ってから、もう一度ためしてください'
        $ui.SettingsPanel.Visibility = 'Visible'
        return
    }
    $cur = $script:models | Where-Object { $_.slug -eq $c.model } | Select-Object -First 1
    if (-not $cur) { $cur = $script:models[0] }
    $script:pickModel = $cur
    foreach ($m in $script:models) {
        $r = New-Choice $m.name 'model' ($m.slug -eq $cur.slug)
        $r.Tag = $m.slug
        $r.Add_Checked({
            param($s, $ev)
            $script:pickModel = $script:models | Where-Object { $_.slug -eq "$($s.Tag)" } | Select-Object -First 1
            $ui.ModelNote.Text = $script:pickModel.note
            Show-EffortChoices $script:pickModel $script:pickEffort
        })
        [void]$ui.ModelList.Children.Add($r)
    }
    $ui.ModelNote.Text = $cur.note
    Show-EffortChoices $cur $c.effort
    $ui.SettingsPanel.Visibility = 'Visible'
}

$ui.SettingsBtn.Add_Click({
    if ($ui.SettingsPanel.Visibility -eq 'Visible') { $ui.SettingsPanel.Visibility = 'Collapsed' } else { Open-Settings }
})
$ui.CloseBtn.Add_Click({ $ui.SettingsPanel.Visibility = 'Collapsed' })
$ui.SaveBtn.Add_Click({
    if (-not $script:pickModel) { return }
    try {
        Save-Setting $script:pickModel.slug $script:pickEffort
        Update-SettingLine
        $ui.SettingsPanel.Visibility = 'Collapsed'
        Add-Row 'done' '設定' ("「$($script:pickModel.name)」と「$(Get-EffortLabel $script:pickEffort)」にしました。次の作業から使われます") '' '' ''
    } catch {
        Add-Row 'bad' '設定' '設定ファイルを書きかえられませんでした。もう一度ためしてください' '' '' ''
    }
})

# ---------------------------------------------------------------- 作業の流れ(1行ずつ追加する)
$script:lastRowKey = ''

function Add-Separator([string]$text) {
    $sp = New-Object Windows.Controls.StackPanel
    $sp.Margin = '0,10,0,16'
    $ln = New-Object Windows.Controls.Border
    $ln.Height = 1; $ln.Background = Get-Brush $Ink.line; $ln.Margin = '0,0,0,12'
    $tb = New-Object Windows.Controls.TextBlock
    $tb.Text = $text; $tb.FontSize = 12; $tb.Foreground = Get-Brush $Ink.sub
    [void]$sp.Children.Add($ln); [void]$sp.Children.Add($tb)
    Push-Item $sp
    $script:lastRowKey = ''
}

# kind: warm / cool / think / done / bad
function Add-Row([string]$kind, [string]$label, [string]$text, [string]$result, [string]$resultKind, [string]$note) {
    $key = "$label|$text|$result"
    if ($key -eq $script:lastRowKey) { return }
    $script:lastRowKey = $key

    $g = New-Object Windows.Controls.Grid
    $g.Margin = '0,0,0,14'
    foreach ($w in @(56, -1, -2)) {
        $cd = New-Object Windows.Controls.ColumnDefinition
        if ($w -gt 0) { $cd.Width = [Windows.GridLength]::new($w) }
        elseif ($w -eq -1) { $cd.Width = [Windows.GridLength]::new(1, 'Star') }
        else { $cd.Width = [Windows.GridLength]::Auto }
        [void]$g.ColumnDefinitions.Add($cd)
    }
    [void]$g.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition))
    [void]$g.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition))

    $labelColor = switch ($kind) { 'warm' { $Ink.warm } 'cool' { $Ink.cool } 'bad' { $Ink.bad } 'done' { $Ink.text } 'claude' { $Ink.text } default { $Ink.faint } }
    $textColor = switch ($kind) { 'think' { $Ink.faint } 'bad' { $Ink.bad } default { $Ink.text } }

    $lb = New-Object Windows.Controls.TextBlock
    $lb.Text = $label; $lb.FontSize = 12; $lb.Foreground = Get-Brush $labelColor; $lb.Margin = '0,2,0,0'
    [Windows.Controls.Grid]::SetColumn($lb, 0)

    $tx = New-Object Windows.Controls.TextBlock
    $tx.Text = $text; $tx.TextWrapping = 'Wrap'; $tx.Foreground = Get-Brush $textColor
    [Windows.Controls.Grid]::SetColumn($tx, 1)

    [void]$g.Children.Add($lb); [void]$g.Children.Add($tx)
    $script:lastText = $tx

    if ($result) {
        $rs = New-Object Windows.Controls.TextBlock
        $rs.Text = $result; $rs.FontSize = 13; $rs.Margin = '16,2,0,0'
        if ($resultKind -eq 'bad') { $rs.Foreground = Get-Brush $Ink.bad } else { $rs.Foreground = Get-Brush $Ink.cool }
        [Windows.Controls.Grid]::SetColumn($rs, 2)
        [void]$g.Children.Add($rs)
    }
    if ($note) {
        $nt = New-Object Windows.Controls.TextBlock
        $nt.Text = $note; $nt.FontSize = 13; $nt.TextWrapping = 'Wrap'; $nt.Margin = '0,4,0,0'
        $nt.Foreground = Get-Brush $Ink.bad
        [Windows.Controls.Grid]::SetColumn($nt, 1); [Windows.Controls.Grid]::SetRow($nt, 1)
        [Windows.Controls.Grid]::SetColumnSpan($nt, 2)
        [void]$g.Children.Add($nt)
    }
    Push-Item $g
}

function Push-Item($el) {
    $atBottom = ($ui.Scroll.VerticalOffset -ge ($ui.Scroll.ScrollableHeight - 40))
    [void]$ui.Log.Children.Add($el)
    while ($ui.Log.Children.Count -gt 300) { $ui.Log.Children.RemoveAt(0) }
    if ($atBottom) { $ui.Scroll.ScrollToEnd() }
}

# ---------------------------------------------------------------- 記録を日本語の状態に直す
$ToolWords = @{
    'ping' = 'Cinema 4D とつながっているか確かめています'
    'list_entities' = 'シーンにあるものの一覧を読んでいます'
    'describe' = 'オブジェクトの設定項目を調べています'
    'get_entity_description' = 'オブジェクトの設定項目を調べています'
    'get_params' = 'オブジェクトの設定値を読んでいます'
    'get_parameters' = 'オブジェクトの設定値を読んでいます'
    'get_container' = 'オブジェクトの設定値を読んでいます'
    'set_params' = 'オブジェクトの設定値を変えています'
    'set_parameters' = 'オブジェクトの設定値を変えています'
    'set_transform' = 'オブジェクトの位置・回転・大きさを変えています'
    'get_transform' = 'オブジェクトの位置・回転・大きさを読んでいます'
    'sample_transform' = 'オブジェクトの動きを読んでいます'
    'create_entity' = '新しいものを作っています'
    'clone_entity' = 'オブジェクトを複製しています'
    'remove_entity' = 'オブジェクトを削除しています'
    'move_entity' = 'オブジェクトの並び順や親子関係を変えています'
    'move_in_hierarchy' = 'オブジェクトの並び順や親子関係を変えています'
    'assign_material' = 'マテリアル(素材)を割り当てています'
    'set_material_surface' = 'マテリアル(素材)を設定しています'
    'apply_node_material_graph' = 'マテリアル(素材)を組み立てています'
    'apply_graph_description' = 'マテリアル(素材)を組み立てています'
    'render' = 'レンダリングしています'
    'start_render' = 'レンダリングを始めています'
    'render_to_file_blocking' = 'レンダリングしています'
    'start_queued_render' = 'レンダリングの順番待ちに加えています'
    'stop_render' = 'レンダリングを止めています'
    'remove_queued_render' = 'レンダリングの順番待ちから外しています'
    'get_render_status' = 'レンダリングの進み具合を確かめています'
    'preview_render' = '確認用の画像を作っています'
    'render_preview_image' = '確認用の画像を作っています'
    'capture_viewport' = '画面の様子を画像にしています'
    'save_document' = 'シーンを保存しています'
    'open_document' = 'ファイルを開いています'
    'import_scene' = 'ファイルを読み込んでいます'
    'merge_scene_file' = 'ファイルを読み込んでいます'
    'new_document' = '新しいシーンを作っています'
    'close_document' = 'シーンを閉じています'
    'list_documents' = '開いているシーンを確かめています'
    'set_active_document' = '作業するシーンを切りかえています'
    'get_document_state' = 'シーンの状態を読んでいます'
    'get_document_settings' = 'シーンの設定を読んでいます'
    'set_document' = 'シーンの設定を変えています'
    'set_document_settings' = 'シーンの設定を変えています'
    'reset_scene' = 'シーンを初期状態に戻しています'
    'undo' = '直前の操作を取り消しています'
    'exec_python' = 'プログラムを実行しています'
    'call_command' = 'Cinema 4D のコマンドを実行しています'
    'batch' = 'いくつかの操作をまとめて行っています'
    'run_batch' = 'いくつかの操作をまとめて行っています'
    'set_keyframe' = 'アニメーションのキーを打っています'
    'get_keyframes' = 'アニメーションの情報を読んでいます'
    'list_tracks' = 'アニメーションの情報を読んでいます'
    'list_animation_tracks' = 'アニメーションの情報を読んでいます'
    'delete_keyframe' = 'アニメーションのキーを削除しています'
    'remove_keyframe' = 'アニメーションのキーを削除しています'
    'delete_track' = 'アニメーションを削除しています'
    'remove_animation_track' = 'アニメーションを削除しています'
    'get_selection' = '選択中のものを確かめています'
    'set_selection' = '選択を変えています'
    'get_mesh' = '形のデータを読んでいます'
    'set_mesh' = '形を変えています'
    'set_mesh_selection' = '形の一部を選択しています'
    'modeling_command' = '形を変える操作をしています'
    'send_modeling_command' = '形を変える操作をしています'
    'list_layers' = 'レイヤーを読んでいます'
    'create_layer' = 'レイヤーを作っています'
    'assign_to_layer' = 'オブジェクトをレイヤーに入れています'
    'set_entity_layer' = 'オブジェクトをレイヤーに入れています'
    'get_object_layer' = 'レイヤーを読んでいます'
    'get_entity_layer' = 'レイヤーを読んでいます'
    'set_layer_flags' = 'レイヤーの設定を変えています'
    'add_user_data' = 'ユーザーデータを追加しています'
    'list_user_data' = 'ユーザーデータを読んでいます'
    'remove_user_data' = 'ユーザーデータを削除しています'
    'create_take' = 'テイクを作っています'
    'take_override' = 'テイクの設定を変えています'
    'set_take_override' = 'テイクの設定を変えています'
    'create_render_data' = 'レンダリング設定を作っています'
    'create_marker' = 'マーカーを作っています'
    'set_marker' = 'マーカーを変えています'
    'remove_marker' = 'マーカーを削除しています'
    'list_markers' = 'マーカーを読んでいます'
    'list_graph_nodes' = 'ノードの情報を読んでいます'
    'get_graph_info' = 'ノードの情報を読んでいます'
    'list_graph_node_assets' = 'ノードの情報を読んでいます'
    'get_graph_spaces' = 'ノードの情報を読んでいます'
    'list_xpresso_nodes' = 'エクスプレッソの情報を読んでいます'
    'set_graph_port' = 'ノードを編集しています'
    'remove_graph_node' = 'ノードを削除しています'
    'apply_xpresso_graph' = 'エクスプレッソを組み立てています'
    'set_xpresso_port' = 'エクスプレッソを編集しています'
    'remove_xpresso_node' = 'エクスプレッソを編集しています'
    'list_mograph_clones' = 'クローンの情報を読んでいます'
    'search_assets' = '素材ライブラリを探しています'
    'insert_asset' = '素材ライブラリから読み込んでいます'
    'list_plugins' = '使える機能を調べています'
    'dump_shader' = 'シェーダーの中身を調べています'
    'get_shader_tree' = 'シェーダーの中身を調べています'
}

function Get-ToolWords([string]$server, [string]$tool) {
    if ($ToolWords.ContainsKey($tool)) { return $ToolWords[$tool] }
    if ($server -notmatch 'cinema|c4d') { return 'Cinema 4D 以外の道具を使っています' }
    if ($tool -match '^(list|get)_') { return 'Cinema 4D の情報を読んでいます' }
    if ($tool -match '^set_') { return 'Cinema 4D の設定を変えています' }
    if ($tool -match '^(create|add)_') { return 'Cinema 4D で新しく作っています' }
    if ($tool -match '^(remove|delete)_') { return 'Cinema 4D で削除しています' }
    return 'Cinema 4D の道具を使っています'
}

function Get-Reason([string]$s) {
    if (-not $s) { return '理由は分かりません' }
    if ($s -match 'Cannot connect to Cinema 4D|ECONNREFUSED|connection refused') { return 'Cinema 4D につながりませんでした。起動しているか確かめてください' }
    if ($s -match 'requires approval|approval') { return '許可が必要なため止まりました' }
    if ($s -match 'not supported' -and $s -match 'model') { return '選んだモデルは、今のアカウントでは使えません' }
    if ($s -match 'rate limit|usage limit|quota') { return '利用枠の上限に達しました' }
    if ($s -match 'timed out|timeout') { return '時間内に終わりませんでした' }
    if ($s -match 'unknown command') { return 'Cinema 4D 側の部品と版が合っていません' }
    if ($s -match 'not found|no such|見つかり') { return '対象が見つかりませんでした' }
    if ($s -match 'authentication|token') { return '合言葉(トークン)が合いませんでした' }
    if ($s -match 'disabled') { return 'その機能はオフになっています' }
    return '理由は分かりません'
}

function Get-Text($content) {
    if ($null -eq $content) { return '' }
    $parts = @()
    foreach ($c in @($content)) { if ($c -is [string]) { $parts += $c } elseif ($c.text) { $parts += $c.text } }
    return ($parts -join "`n")
}

function Get-OriginWords([string]$o) {
    if ($o -match 'Claude') { return 'Claude Code からの依頼' }
    if ($o -match 'exec') { return 'コマンドからの依頼' }
    if ($o -match 'desktop|app') { return 'Codex アプリでの作業' }
    return 'Codex の作業'
}

# ---------------------------------------------------------------- 作業中かどうか
$script:running = $false
$script:lastActivity = Get-Date
$script:sessionId = ''
$script:blink = $false
$script:dots = 0

function Set-Running([bool]$on) {
    $script:running = $on
    Update-Pill
}

function Update-Pill {
    $quiet = ((Get-Date) - $script:lastActivity).TotalSeconds
    if ($script:running) { $ui.ThinkBar.Visibility = 'Visible' } else { $ui.ThinkBar.Visibility = 'Collapsed' }
    if ($script:running) {
        $ui.Pill.Background = Get-Brush $Ink.text
        $ui.Pill.BorderBrush = Get-Brush $Ink.text
        $ui.PillText.Foreground = Get-Brush $Ink.bg
        $ui.Dot.Fill = Get-Brush $Ink.bg
        if ($quiet -ge 300) { $ui.PillText.Text = '反応がありません'; $ui.Pill.Background = Get-Brush $Ink.bad; $ui.Pill.BorderBrush = Get-Brush $Ink.bad }
        elseif ($quiet -ge 90) { $ui.PillText.Text = 'じっくり考え中' }
        else { $ui.PillText.Text = '作業中' }
    } else {
        $ui.Pill.Background = [Windows.Media.Brushes]::Transparent
        $ui.Pill.BorderBrush = Get-Brush '#3A3A3A'
        $ui.PillText.Foreground = Get-Brush $Ink.sub
        $ui.PillText.Text = '待機中'
        $ui.Dot.Fill = Get-Brush $Ink.faint
        $ui.Dot.Opacity = 1
    }
}

function Test-JobGone([string]$threadId) {
    if (-not $threadId -or -not (Test-Path $pluginState)) { return $false }
    foreach ($jf in (Get-ChildItem $pluginState -Recurse -Filter '*.json' -File -ErrorAction SilentlyContinue | Where-Object { $_.DirectoryName -match '\\jobs$' })) {
        try { $job = Get-Content $jf.FullName -Raw -Encoding utf8 | ConvertFrom-Json } catch { continue }
        if ("$($job.threadId)" -ne $threadId) { continue }
        if ("$($job.status)" -match 'completed|failed|cancel') { return $true }
        if ($job.pid) { if (-not (Get-Process -Id ([int]$job.pid) -ErrorAction SilentlyContinue)) { return $true } }
        return $false
    }
    # プラグインの記録が見つからないとき: 2分以上うごきがなく、作業用の Codex がどこにも動いていなければ止まったとみなす
    if (((Get-Date) - $script:lastActivity).TotalSeconds -ge 120 -and -not (Test-CodexWorker)) { return $true }
    return $false
}

function Test-CodexWorker {
    try {
        $procs = Get-CimInstance Win32_Process -Filter "Name='codex.exe'" -ErrorAction Stop
        foreach ($p in $procs) {
            $cmd = "$($p.CommandLine)"
            if ($cmd -match 'code_mode_host') { continue }   # Codex アプリ本体が常に動かしているもの
            if ($cmd -match '\s(exec|e|app-server|resume)(\s|$)') { return $true }
        }
        return $false
    } catch { return $true }   # 確かめられないときは、動いているものとして扱う
}

# ---------------------------------------------------------------- 記録1行ずつの処理
function Show-Line([string]$line) {
    try { $j = $line | ConvertFrom-Json } catch { return }
    $p = $j.payload
    # 最後に動いた時刻は、記録に書かれた時刻を使う(あとから読み直したときも正しく判定するため)
    try { $script:lastActivity = ([datetime]$j.timestamp).ToLocalTime() } catch { $script:lastActivity = Get-Date }

    switch ($j.type) {
        'session_meta' {
            $script:sessionId = "$($p.id)"
            $script:fromClaude = ("$($p.originator)" -match 'Claude')
            $script:waitClaudeSince = $null
            Add-Separator (Get-OriginWords "$($p.originator)")
            Set-Running $true
        }
        'event_msg' {
            switch ($p.type) {
                'task_started' { Set-Running $true }
                'item_completed' {
                    $it = $p.item
                    switch ($it.type) {
                        'UserMessage' { Add-Row 'warm' '依頼' '作業の依頼を受け取りました' '' '' '' }
                        'Reasoning' { }   # 考え中は記録に残さず、一番下の表示だけで知らせる
                        'McpToolCall' {
                            $words = Get-ToolWords "$($it.server)" "$($it.tool)"
                            if (-not $it.readOnlyHint) { $words += '(変更あり)' }
                            $res = ''
                            if ($it.result -and $it.result.content) { $res = Get-Text $it.result.content }
                            if ("$($it.status)" -eq 'completed' -and $res -notmatch '^\s*Error:') { Add-Row 'warm' '指示' $words '✓ 成功' 'cool' '' }
                            else { Add-Row 'warm' '指示' $words '✕ 失敗' 'bad' (Get-Reason $res) }
                        }
                        'CommandExecution' {
                            if ("$($it.exit_code)" -eq '0') { Add-Row 'warm' '指示' 'パソコンでファイルの確認などをしています' '✓ 成功' 'cool' '' }
                            else { Add-Row 'warm' '指示' 'パソコンでファイルの確認などをしています' '― 続行' 'cool' '' }
                        }
                        'FileChange' { Add-Row 'warm' '指示' 'ファイルを書きかえています' '✓ 成功' 'cool' '' }
                        'WebSearch' { Add-Row 'warm' '指示' 'インターネットで調べています' '✓ 成功' 'cool' '' }
                        'AgentMessage' {
                            if ("$($it.phase)" -match 'final') { Add-Row 'cool' '結果' '報告をまとめました' '' '' '' }
                            else { Add-Row 'cool' '経過' '進み具合を書きとめました' '' '' '' }
                        }
                        default { }
                    }
                }
                'task_complete' {
                    Add-Row 'done' '完了' '作業が終わりました' '' '' ''
                    Set-Running $false
                    # Claude Code から頼まれた作業なら、このあと Claude が返事を書く
                    if ($script:fromClaude) {
                        Add-Row 'claude' 'Claude' 'Claude が返事を書いています' '' '' ''
                        $script:claudeText = $script:lastText
                        $script:waitClaudeSince = $script:lastActivity
                    }
                }
                'error' { Add-Row 'bad' 'エラー' ('問題が起きました。' + (Get-Reason "$($p.message)")) '' '' '' }
                'turn_aborted' { Add-Row 'bad' '中止' '作業が途中で止められました' '' '' ''; Set-Running $false }
                default { }
            }
        }
        default { }
    }
}

function Get-NewestRollout {
    $candidates = @()
    foreach ($d in @((Get-Date), (Get-Date).AddDays(-1))) {
        $dir = Join-Path $sessionsDir ($d.ToString('yyyy\\MM\\dd'))
        if (Test-Path $dir) { $candidates += Get-ChildItem $dir -Filter 'rollout-*.jsonl' -File -ErrorAction SilentlyContinue }
    }
    if ($candidates.Count -eq 0) { return $null }
    return $candidates | Sort-Object LastWriteTime -Descending | Select-Object -First 1
}

$script:current = $null
$script:reader = $null
$script:fs = $null
$script:pending = ''

function Open-Rollout([string]$path) {
    if ($script:reader) { $script:reader.Dispose() }
    if ($script:fs) { $script:fs.Dispose() }
    $script:current = $path
    $script:pending = ''
    $script:fs = [System.IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
    $script:reader = New-Object System.IO.StreamReader($script:fs, [System.Text.Encoding]::UTF8)
}

function Read-NewLines {
    if (-not $script:reader) { return }
    $chunk = $script:reader.ReadToEnd()
    if (-not $chunk) { return }
    $script:pending += $chunk
    $parts = $script:pending -split "`n"
    $script:pending = $parts[-1]
    for ($i = 0; $i -lt $parts.Count - 1; $i++) {
        $l = $parts[$i].Trim()
        if ($l) { Show-Line $l }
    }
}

# ---------------------------------------------------------------- 起動
Update-SettingLine
Update-Pill

if (-not (Test-Path $sessionsDir)) {
    Add-Row 'bad' '注意' 'Codex の作業記録が見つかりません。Codex を一度使ってから開き直してください' '' '' ''
}

$replay = $ReplayMinutes
if ($Snapshot) { $replay = 100000 }
$first = Get-NewestRollout
if ($first -and $first.LastWriteTime -gt (Get-Date).AddMinutes(-$replay)) { Open-Rollout $first.FullName; Read-NewLines }
elseif ($first) { $script:current = $first.FullName }

# ---------------------------------------------------------------- Claude の返事
# Claude Code の会話記録(.claude の projects フォルダ)の末尾を読み、
# Codex が終わったあとに Claude が返事を書き終えたかを確かめる。中身は読まない。
$claudeProjects = Join-Path $env:USERPROFILE '.claude\projects'
$script:lastClaudeCheck = Get-Date

function Test-ClaudeReplied([datetime]$since) {
    if (-not (Test-Path $claudeProjects)) { return $false }
    $files = Get-ChildItem $claudeProjects -Directory -ErrorAction SilentlyContinue |
        ForEach-Object { Get-ChildItem $_.FullName -Filter '*.jsonl' -File -ErrorAction SilentlyContinue } |
        Where-Object { $_.LastWriteTime -gt $since } | Sort-Object LastWriteTime -Descending | Select-Object -First 3
    foreach ($f in $files) {
        try {
            $fs = [System.IO.File]::Open($f.FullName, 'Open', 'Read', 'ReadWrite')
            $len = $fs.Length
            $take = [Math]::Min($len, 400000)
            $fs.Seek($len - $take, 'Begin') | Out-Null
            $buf = New-Object byte[] $take
            [void]$fs.Read($buf, 0, $take)
            $fs.Close()
            $tail = [System.Text.Encoding]::UTF8.GetString($buf)
            foreach ($l in ($tail -split "`n")) {
                if ($l -notmatch '"stop_reason":"end_turn"' -or $l -notmatch '"type":"assistant"') { continue }
                if ($l -match '"isSidechain":true') { continue }   # 取り次ぎ役の返事は数えない
                $m = [regex]::Match($l, '"timestamp":"([^"]+)"')
                if ($m.Success -and ([datetime]$m.Groups[1].Value).ToLocalTime() -gt $since) { return $true }
            }
        } catch {}
    }
    return $false
}

function Update-ClaudeWait {
    if (-not $script:waitClaudeSince) { return }
    if (Test-ClaudeReplied $script:waitClaudeSince) {
        if ($script:claudeText) { $script:claudeText.Text = 'Claude が返事を書きました' }
        $script:waitClaudeSince = $null
    } elseif (((Get-Date) - $script:waitClaudeSince).TotalMinutes -ge 20) {
        if ($script:claudeText) { $script:claudeText.Text = 'Claude の返事は確かめられませんでした' }
        $script:waitClaudeSince = $null
    }
}

# ---------------------------------------------------------------- 動作確認用: 画像に保存して終わる
if ($Snapshot) {
    if ($script:running -and (Test-JobGone $script:sessionId)) {
        Add-Row 'bad' '中断' 'Codex の作業は途中で止められました' '' '' ''
        Set-Running $false
    }
    Update-ClaudeWait
    if ($SnapshotSettings) { Open-Settings }
    if ($SnapshotRunning) { $script:lastActivity = Get-Date; Set-Running $true; $ui.ThinkText.Text = '考え中・・' }
    $win.Left = -4000; $win.Top = -4000; $win.ShowActivated = $false; $win.ShowInTaskbar = $false
    $win.Show()
    $ui.Scroll.ScrollToEnd()
    $win.Dispatcher.Invoke([Action] {}, [Windows.Threading.DispatcherPriority]::ApplicationIdle)
    $root = $ui.Root
    $w = [int]$root.ActualWidth; $h = [int]$root.ActualHeight
    $bmp = New-Object Windows.Media.Imaging.RenderTargetBitmap(($w * 2), ($h * 2), 192, 192, [Windows.Media.PixelFormats]::Pbgra32)
    $bmp.Render($root)
    $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder
    $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bmp))
    $out = [System.IO.File]::Create($Snapshot); $enc.Save($out); $out.Close()
    $win.Close()
    return
}

# ---------------------------------------------------------------- 一定時間ごとに記録を読む
$script:lastScan = Get-Date
$script:lastGone = Get-Date
$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(400)
$timer.Add_Tick({
    try {
        Read-NewLines
        if (((Get-Date) - $script:lastScan).TotalSeconds -ge 1) {
            $script:lastScan = Get-Date
            $newest = Get-NewestRollout
            if ($newest -and $newest.FullName -ne $script:current) { Open-Rollout $newest.FullName; Read-NewLines }
        }
        if ($script:waitClaudeSince -and ((Get-Date) - $script:lastClaudeCheck).TotalSeconds -ge 2) {
            $script:lastClaudeCheck = Get-Date
            Update-ClaudeWait
        }
        if ($script:running -and ((Get-Date) - $script:lastGone).TotalSeconds -ge 5) {
            $script:lastGone = Get-Date
            if (((Get-Date) - $script:lastActivity).TotalSeconds -ge 10 -and (Test-JobGone $script:sessionId)) {
                Add-Row 'bad' '中断' 'Codex の作業は途中で止められました' '' '' ''
                Set-Running $false
            }
        }
        if ($script:running) {
            $script:blink = -not $script:blink
            if ($script:blink) { $ui.Dot.Opacity = 0.25 } else { $ui.Dot.Opacity = 1 }
            $script:dots = ($script:dots + 1) % 4
            $ui.ThinkText.Text = '考え中' + ('・' * $script:dots)
            Update-Pill
        }
    } catch {}
})
$timer.Start()

$win.Add_Closed({
    $timer.Stop()
    if ($script:reader) { $script:reader.Dispose() }
    if ($script:fs) { $script:fs.Dispose() }
})

$ui.Scroll.ScrollToEnd()
[void]$win.ShowDialog()
