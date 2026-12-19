$ErrorActionPreference='Stop'
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
# The WPF host is powershell.exe. Give this process its own taskbar group before creating the window.
Add-Type -AssemblyName System.Drawing
$shellApi=@'
 [System.Runtime.InteropServices.DllImport("shell32.dll", CharSet=System.Runtime.InteropServices.CharSet.Unicode, ExactSpelling=true)]
 public static extern int SetCurrentProcessExplicitAppUserModelID(string appId);
 [System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint="SendMessageW", ExactSpelling=true)]
 public static extern System.IntPtr SendMessage(System.IntPtr window, uint message, System.IntPtr wParam, System.IntPtr lParam);
 // One fresh snapshot for both names. Any enumeration failure blocks changes.
 [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential, CharSet=System.Runtime.InteropServices.CharSet.Unicode)]
 private struct ProcessEntry {
  public uint size, usage, id; public System.UIntPtr heap; public uint module, threads, parent; public int priority; public uint flags;
  [System.Runtime.InteropServices.MarshalAs(System.Runtime.InteropServices.UnmanagedType.ByValTStr, SizeConst=260)] public string name;
 }
 [System.Runtime.InteropServices.DllImport("kernel32.dll",SetLastError=true)] private static extern System.IntPtr CreateToolhelp32Snapshot(uint flags, uint pid);
 [System.Runtime.InteropServices.DllImport("kernel32.dll",SetLastError=true)] private static extern bool Process32FirstW(System.IntPtr snapshot, ref ProcessEntry entry);
 [System.Runtime.InteropServices.DllImport("kernel32.dll",SetLastError=true)] private static extern bool Process32NextW(System.IntPtr snapshot, ref ProcessEntry entry);
 [System.Runtime.InteropServices.DllImport("kernel32.dll")] private static extern bool CloseHandle(System.IntPtr handle);
 public static bool GameRunning() {
  var snapshot = CreateToolhelp32Snapshot(2,0);
  if(snapshot == new System.IntPtr(-1)) throw new System.ComponentModel.Win32Exception();
  try {
   var entry = new ProcessEntry(); entry.size = (uint)System.Runtime.InteropServices.Marshal.SizeOf(entry);
   if(!Process32FirstW(snapshot,ref entry)) throw new System.ComponentModel.Win32Exception();
   do {
    if(string.Equals(entry.name,"RDR2.exe",System.StringComparison.OrdinalIgnoreCase) || string.Equals(entry.name,"PlayRDR2.exe",System.StringComparison.OrdinalIgnoreCase)) return true;
   } while(Process32NextW(snapshot,ref entry));
   int error = System.Runtime.InteropServices.Marshal.GetLastWin32Error();
   if(error != 18) throw new System.ComponentModel.Win32Exception(error);
   return false;
  } finally { CloseHandle(snapshot); }
 }
'@
try {
 Add-Type -Namespace Rdr2GM -Name Shell -MemberDefinition $shellApi
 $script:appIdSet=([Rdr2GM.Shell]::SetCurrentProcessExplicitAppUserModelID("Hanestl.RDR2GM.Desktop") -eq 0)
} catch {$script:appIdSet=$false}
[xml]$layout=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="荒野大镖客 2 · 画质管理器" Background="#0D0D0D" Foreground="#F0EEE9" Width="1280" Height="810" MinWidth="900" MinHeight="590" WindowStartupLocation="CenterScreen" FontFamily="Microsoft YaHei UI" FontSize="14" UseLayoutRounding="True" TextOptions.TextFormattingMode="Display">
<Window.Resources>
<FontFamily x:Key="ink">Georgia, SimSun, Microsoft YaHei UI</FontFamily>
<Style TargetType="Button"><Setter Property="Foreground" Value="#F4F1EB"/><Setter Property="Background" Value="Transparent"/><Setter Property="Padding" Value="10,7"/><Setter Property="Cursor" Value="Hand"/><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button"><Border x:Name="b" Background="{TemplateBinding Background}" Padding="{TemplateBinding Padding}" BorderThickness="1" BorderBrush="Transparent"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border><ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#693328"/></Trigger><Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#E5BD7B"/></Trigger><Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.48"/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>
<Style TargetType="TextBox"><Setter Property="Background" Value="#1C1C1C"/><Setter Property="Foreground" Value="White"/><Setter Property="CaretBrush" Value="White"/><Setter Property="BorderBrush" Value="#56534B"/><Setter Property="Padding" Value="9,6"/></Style>
<Style TargetType="ListBox"><Setter Property="Background" Value="Transparent"/><Setter Property="Foreground" Value="#F0EDE7"/><Setter Property="BorderThickness" Value="0"/><Setter Property="ScrollViewer.HorizontalScrollBarVisibility" Value="Disabled"/></Style>
<Style TargetType="ListBoxItem"><Setter Property="Padding" Value="9,6"/><Setter Property="HorizontalContentAlignment" Value="Stretch"/><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBoxItem"><Border x:Name="r" BorderBrush="Transparent" BorderThickness="0,0,0,2" Padding="{TemplateBinding Padding}" Background="Transparent"><ContentPresenter/></Border><ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="r" Property="Background" Value="#282828"/></Trigger><Trigger Property="IsSelected" Value="True"><Setter TargetName="r" Property="BorderBrush" Value="#D47D53"/><Setter TargetName="r" Property="Background" Value="#392C26"/></Trigger><Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="r" Property="BorderBrush" Value="#F1CC90"/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>
<Style x:Key="hint" TargetType="TextBlock"><Setter Property="Foreground" Value="#C4C1BC"/><Setter Property="TextWrapping" Value="Wrap"/><Setter Property="FontSize" Value="14"/><Setter Property="LineHeight" Value="22"/></Style>
<Style x:Key="arrow" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}"><Setter Property="Padding" Value="8,6"/><Setter Property="Width" Value="33"/><Setter Property="Focusable" Value="False"/><Setter Property="Visibility" Value="Hidden"/><Style.Triggers><MultiDataTrigger><MultiDataTrigger.Conditions><Condition Binding="{Binding IsSelected, RelativeSource={RelativeSource AncestorType=ListBoxItem}}" Value="True"/><Condition Binding="{Binding Adjustable}" Value="True"/></MultiDataTrigger.Conditions><Setter Property="Visibility" Value="Visible"/></MultiDataTrigger></Style.Triggers></Style>
<Style TargetType="ScrollBar"><Setter Property="Width" Value="11"/><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ScrollBar"><Grid Background="Transparent"><Track Maximum="{TemplateBinding Maximum}" Minimum="{TemplateBinding Minimum}" ViewportSize="{TemplateBinding ViewportSize}" Value="{Binding Value, RelativeSource={RelativeSource TemplatedParent}, Mode=TwoWay}" x:Name="PART_Track" IsDirectionReversed="True" Orientation="Vertical"><Track.DecreaseRepeatButton><RepeatButton Command="ScrollBar.PageUpCommand" Opacity="0"/></Track.DecreaseRepeatButton><Track.IncreaseRepeatButton><RepeatButton Command="ScrollBar.PageDownCommand" Opacity="0"/></Track.IncreaseRepeatButton><Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb"><Border Margin="3,1,2,1" CornerRadius="3" Background="#746C5E"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track></Grid></ControlTemplate></Setter.Value></Setter></Style>
<Style x:Key="reviewNote" TargetType="TextBlock" BasedOn="{StaticResource hint}"><Setter Property="Margin" Value="0,0,0,10"/><Style.Triggers><Trigger Property="Text" Value=""><Setter Property="Visibility" Value="Collapsed"/></Trigger></Style.Triggers></Style>
<Style x:Key="policyChoice" TargetType="Button">
 <Setter Property="Background" Value="Transparent"/>
 <Setter Property="Cursor" Value="Hand"/><Setter Property="Focusable" Value="False"/><Setter Property="FontSize" Value="14"/><Setter Property="Foreground" Value="#D5CABB"/>
 <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
  <Border x:Name="Chip" CornerRadius="3" Background="{TemplateBinding Background}" BorderBrush="Transparent" BorderThickness="1" Margin="1" Padding="5,3">
   <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
  </Border><ControlTemplate.Triggers>
   <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Chip" Property="BorderBrush" Value="#E6C188"/></Trigger>
   <Trigger Property="IsPressed" Value="True"><Setter TargetName="Chip" Property="Opacity" Value="0.7"/></Trigger>
  </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
</Style>
</Window.Resources>
<Grid Name="CanvasRoot"><Grid.Background><LinearGradientBrush StartPoint="0,0" EndPoint="1,0.6"><GradientStop Color="#191817" Offset="0"/><GradientStop Color="#0A0A0A" Offset="0.52"/><GradientStop Color="#101010" Offset="1"/></LinearGradientBrush></Grid.Background>
<Grid Name="Workspace" Margin="26,18,24,14"><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
<Grid Margin="0,0,0,16"><Grid.ColumnDefinitions><ColumnDefinition Width="34*" MinWidth="272"/><ColumnDefinition Width="66*"/></Grid.ColumnDefinitions>
 <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
  <Grid Width="40" Height="35" Margin="0,0,13,0"><Ellipse Fill="#CF4C32" Width="26" Height="26" VerticalAlignment="Top"/><Path Fill="#EAD7B8" Data="M0,29 L12,15 18,21 27,9 40,29 Z"/><Path Fill="#1B1917" Data="M3,29 L12,18 15,22 12,21 11,24 9,24 7,29 Z M14,29 L27,12 35,24 28,20 26,22 24,20 19,29 Z"/><Rectangle Fill="#CF4C32" Height="2" VerticalAlignment="Bottom"/></Grid>
  <TextBlock Text="画质设置" FontFamily="{StaticResource ink}" FontSize="29" FontWeight="Bold" VerticalAlignment="Center"/>
  <TextBlock Name="ApiLabel" Margin="16,3,0,0" FontSize="13" Foreground="#D3B98F" VerticalAlignment="Center" ToolTip="当前游戏配置的图形 API"/>
 </StackPanel>
 <DockPanel Grid.Column="1">
 <Button DockPanel.Dock="Right" Name="AboutButton" Content="关于与帮助" ToolTip="F1"/><Button DockPanel.Dock="Right" Name="ToolToggle" Content="方案与工具   ▾" Background="#332D25" Foreground="#F4D6A3" Margin="6,0"/><Button DockPanel.Dock="Right" Name="Manage" Content="自定义列表"/>
  <Border Name="SearchBar" Margin="0,0,12,0" Background="#24221F" CornerRadius="4" BorderThickness="1" VerticalAlignment="Center">
   <Border.Style><Style TargetType="Border"><Setter Property="BorderBrush" Value="#61594D"/><Style.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter Property="BorderBrush" Value="#9F9079"/></Trigger>
    <Trigger Property="IsKeyboardFocusWithin" Value="True"><Setter Property="BorderBrush" Value="#F1C17F"/></Trigger>
   </Style.Triggers></Style></Border.Style>
   <Grid Height="34">
    <TextBox Name="Search" Background="Transparent" BorderThickness="0" Padding="31,0,56,0" VerticalContentAlignment="Center" MaxLength="256" AutomationProperties.Name="搜索画质设置" ToolTip="搜索当前分类中的名称、别名或配置字段，多个关键词用空格分隔"/>
    <Path Data="M 11,6 A 5,5 0 1 1 1,6 A 5,5 0 1 1 11,6 M 10,10 L 15,15" Stroke="#DBC9A9" StrokeThickness="1.6" HorizontalAlignment="Left" VerticalAlignment="Center" Margin="10,0,0,0" IsHitTestVisible="False"/>
    <DockPanel Name="SearchHint" IsHitTestVisible="False" Margin="33,0,8,0" VerticalAlignment="Center">
     <Border DockPanel.Dock="Right" BorderBrush="#675E50" BorderThickness="1" CornerRadius="3" Padding="5,1"><TextBlock Text="Ctrl+F" FontSize="12" Foreground="#CCBFA9"/></Border>
     <TextBlock Text="搜索画质设置" VerticalAlignment="Center" Foreground="#C5BCAF" TextTrimming="CharacterEllipsis"/>
    </DockPanel>
    <Button Name="Clear" Visibility="Collapsed" HorizontalAlignment="Right" Width="34" Padding="0" ToolTip="清空搜索  Esc" AutomationProperties.Name="清空搜索"><Path Data="M 0,0 L 10,10 M 0,10 L 10,0" Stroke="#F0D7B9" StrokeThickness="1.6"/></Button>
   </Grid>
  </Border>
 </DockPanel>
</Grid>
<Grid Grid.Row="1"><Grid.ColumnDefinitions><ColumnDefinition Width="34*" MinWidth="272"/><ColumnDefinition Width="66*"/></Grid.ColumnDefinitions>
<Grid Margin="0,0,22,0"><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition/></Grid.RowDefinitions>
<Border Name="SourceBanner" BorderThickness="3,0,0,0" BorderBrush="#BD4630" Background="#24211D" Padding="11,9"><DockPanel><TextBlock Text="编辑中" Foreground="#C0AF99" FontSize="13" VerticalAlignment="Center" Margin="0,0,10,0"/><TextBlock Name="PlanTitle" ToolTip="{Binding Text,RelativeSource={RelativeSource Self}}" TextTrimming="CharacterEllipsis" Foreground="#F2D5A7" FontSize="15"/></DockPanel></Border>
<ScrollViewer Grid.Row="1" Name="InfoScroll" VerticalScrollBarVisibility="Auto"><StackPanel Margin="1,12,8,0">
<StackPanel Name="PolicyArea" Visibility="Collapsed">
 <TextBlock Text="自定义列表" FontFamily="{StaticResource ink}" FontSize="24" Foreground="#F4DEBD"/>
 <TextBlock Text="在右侧逐行选择要显示的设置。" Style="{StaticResource hint}" Margin="0,7,0,9"/>
 <Border Background="#28231D" BorderBrush="#544839" BorderThickness="1" Padding="10,8" CornerRadius="4">
  <StackPanel><TextBlock Name="PolicyStats" Foreground="#F1CC90" FontWeight="SemiBold" TextWrapping="Wrap"/>
   <TextBlock Text="自动保存，不改游戏画质。" Style="{StaticResource hint}" Margin="0,4,0,0"/></StackPanel>
 </Border>
 <Grid Margin="0,10,0,8"><Grid.ColumnDefinitions><ColumnDefinition Width="50"/><ColumnDefinition/></Grid.ColumnDefinitions><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
  <TextBlock Grid.Row="0" Text="自动" Foreground="#EEC889" Margin="0,3"/><TextBlock Grid.Row="0" Grid.Column="1" TextWrapping="Wrap" Text="按首次读取的配置决定" Margin="0,3"/>
  <TextBlock Grid.Row="1" Text="显示" Foreground="#ABD8BD" Margin="0,3"/><TextBlock Grid.Row="1" Grid.Column="1" TextWrapping="Wrap" Text="始终放在画质列表里" Margin="0,3"/>
  <TextBlock Grid.Row="2" Text="隐藏" Foreground="#DAB5A8" Margin="0,3"/><TextBlock Grid.Row="2" Grid.Column="1" TextWrapping="Wrap" Text="从画质列表中移除" Margin="0,3"/>
 </Grid>
 <Button Name="Reset" Content="全部恢复自动…" ToolTip="清除所有手动显示和隐藏的偏好" HorizontalAlignment="Left" Background="#362F26" Foreground="#F0CCA0" Padding="11,5"/>
 <Border Height="1" Background="#4A4339" Margin="0,12,0,10"/>
 <TextBlock Name="PolicySelection" FontSize="16" Foreground="#F1D9AF" TextWrapping="Wrap"/>
 <TextBlock Name="PolicyResult" Style="{StaticResource hint}" Margin="0,4,0,6"/>
</StackPanel>
<StackPanel Name="OptionInfo"><TextBlock Name="GroupName" Foreground="#B3B0A9"/>
<TextBlock Name="TitleText" FontSize="24" FontWeight="Bold" FontFamily="{StaticResource ink}" Margin="0,8,0,9" TextWrapping="Wrap"/><TextBlock Name="Meaning" FontSize="16" LineHeight="26" TextWrapping="Wrap"/><TextBlock Name="Tip" Margin="0,9,0,0"><TextBlock.Style><Style TargetType="TextBlock" BasedOn="{StaticResource hint}"><Style.Triggers><Trigger Property="Text" Value=""><Setter Property="Visibility" Value="Collapsed"/></Trigger></Style.Triggers></Style></TextBlock.Style></TextBlock>
</StackPanel>
<TextBlock Name="Advice" Foreground="#CBBFA9" TextWrapping="Wrap" LineHeight="23" Margin="0,8,0,12"/>
<StackPanel Name="Editor">
<StackPanel Name="RangeArea" Visibility="Collapsed">
 <DockPanel><TextBlock Name="RangeLow" DockPanel.Dock="Left"/><TextBlock Name="RangeHigh" DockPanel.Dock="Right"/><TextBlock Name="RangeValue" HorizontalAlignment="Center" Foreground="#FFC675"/></DockPanel>
 <Slider Name="RangeInput" Minimum="0" TickFrequency="1" SmallChange="1" LargeChange="1" IsSnapToTickEnabled="True" IsMoveToPointEnabled="True" Margin="0,7" AutomationProperties.Name="滑块档位"/>
</StackPanel>
<ListBox Name="Levels" AutomationProperties.Name="选择档位" KeyboardNavigation.DirectionalNavigation="Contained">
 <ListBox.ItemsPanel><ItemsPanelTemplate><WrapPanel/></ItemsPanelTemplate></ListBox.ItemsPanel>
 <ListBox.ItemContainerStyle><Style TargetType="ListBoxItem">
  <Setter Property="Cursor" Value="Hand"/><Setter Property="MinWidth" Value="46"/><Setter Property="Margin" Value="0,0,5,5"/>
  <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBoxItem">
   <Border x:Name="Level" CornerRadius="3" Background="#24221F" BorderBrush="#49443F" BorderThickness="1" Padding="9,5"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
   <ControlTemplate.Triggers>
    <Trigger Property="IsSelected" Value="True"><Setter TargetName="Level" Property="Background" Value="#7C3326"/><Setter TargetName="Level" Property="BorderBrush" Value="#DA805A"/><Setter Property="Foreground" Value="#FFF2DB"/></Trigger>
    <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Level" Property="BorderBrush" Value="#DDA56E"/></Trigger>
    <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="Level" Property="BorderBrush" Value="#FFE1A0"/></Trigger>
   </ControlTemplate.Triggers>
  </ControlTemplate></Setter.Value></Setter>
 </Style></ListBox.ItemContainerStyle>
</ListBox>
<Button Name="RevertOne" Content="还原此项" HorizontalAlignment="Left" Margin="0,3,0,0"/></StackPanel>
</StackPanel></ScrollViewer>
<Border Name="ToolPanel" Grid.RowSpan="2" Visibility="Collapsed" Background="#1C1B19" BorderBrush="#51483D" BorderThickness="1" Padding="10,8">
 <DockPanel>
  <DockPanel DockPanel.Dock="Top" Margin="0,0,0,8"><Button Name="CloseTools" DockPanel.Dock="Right" Padding="6,5" Content="返回" ToolTip="返回画质说明  Esc"/><UniformGrid Columns="2"><Button Name="PlanTab" Padding="3,6" Content="方案" Background="#863125"/><Button Name="GameTab" Padding="3,6" Content="游戏配置"/></UniformGrid></DockPanel>
  <ScrollViewer Name="ToolsScroll" VerticalScrollBarVisibility="Auto"><Grid>
   <StackPanel Name="PlanPage" Margin="2,0,4,0">
    <Button Name="MatchPlans" Visibility="Collapsed" Foreground="#F1CC90" Background="#342D21" HorizontalContentAlignment="Stretch" Padding="6,5" AutomationProperties.Name="查找方案与比较画质"><DockPanel><TextBlock DockPanel.Dock="Left" Text="查找方案" FontWeight="SemiBold" Margin="0,0,7,0"/><TextBlock Name="MatchLabel" Foreground="#DED1BC" TextAlignment="Right" TextTrimming="CharacterEllipsis"/></DockPanel></Button>
    <Button Name="ResumeDraft" Content="找回草稿…" Foreground="#F1CC90" Visibility="Collapsed"/>
    <DockPanel Margin="2,4,2,2"><TextBlock Name="PlanCount" DockPanel.Dock="Right" Foreground="#BEB3A4"/><TextBlock Text="编辑来源" Foreground="#D8C5A4"/></DockPanel>
    <ListBox Name="Plans" MaxHeight="70" ScrollViewer.HorizontalScrollBarVisibility="Disabled" Background="#141413" Margin="0,0,0,3" AutomationProperties.Name="编辑来源"><ListBox.ItemTemplate><DataTemplate><TextBlock Text="{Binding}" ToolTip="{Binding}" TextTrimming="CharacterEllipsis"/></DataTemplate></ListBox.ItemTemplate></ListBox>
    <DockPanel Name="NoteStrip" Margin="2,0,2,2"><Button Name="EditNote" DockPanel.Dock="Right" Padding="5,3" Foreground="#F4CF92" Background="#382F24" Content="加备注"/><TextBlock Name="PlanStamp" FontSize="12" VerticalAlignment="Center" Foreground="#C9BEAE" TextTrimming="CharacterEllipsis"/></DockPanel>
    <TextBlock Name="PlanNote" Margin="2,0,2,6" FontSize="14" Foreground="#F5DAB0" TextTrimming="CharacterEllipsis" ToolTip="{Binding Text,RelativeSource={RelativeSource Self}}"/>
    <TextBlock Name="PlanHint" Style="{StaticResource hint}" Margin="2,0,2,7"/>
    <Button Name="ApplyPlan" Background="#9C3024" Content="应用所选方案到游戏…" Padding="2,5" Margin="0,0,0,3"/>
    <UniformGrid Columns="2"><Button Name="CopyPlan" Padding="2,4" Background="#40342A"/><Button Name="Compare" Content="画质对比…" Padding="2,4" ToolTip="与游戏配置或其他方案对比，保留当前草稿"/></UniformGrid>
    <UniformGrid Name="PlanActions" Columns="2"><Button Name="RenamePlan" Content="重命名…" Padding="2,4"/><Button Name="TrashPlan" Content="移入回收站…" Foreground="#FFC4AC" Padding="2,4"/></UniformGrid>
    <Button Name="Undo" Content="放弃全部修改" Foreground="#FFC4AC" Padding="2,4"/>
    <UniformGrid Columns="2"><Button Name="Refresh" Content="重新读取" Padding="2,4"/><Button Name="OpenBin" Content="方案回收站…" Foreground="#C9BDAC" Padding="2,4"/></UniformGrid>
    <Button Name="ViewHidden" Content="查看隐藏参数…" Padding="2,4" Foreground="#D8C5A4" ToolTip="只读查看当前编辑来源中未列入画质菜单的参数"/>
   </StackPanel>
   <StackPanel Name="GamePage" Visibility="Collapsed" Margin="2,0,4,0">
    <TextBlock Name="LiveState" TextWrapping="Wrap" Foreground="#F1C580" FontSize="16" Margin="0,7"/>
    <TextBlock Name="StorageHint" Style="{StaticResource hint}" Margin="0,0,0,10"/>
    <Button Name="Protection" Content="切换只读…" Background="#383129"/>
    <Border Height="1" Margin="0,15" Background="#4B453B"/>
    <TextBlock Text="备份与恢复" Foreground="#E6C9A1" FontSize="16"/>
    <TextBlock Style="{StaticResource hint}" Margin="0,6,0,10" Text="恢复会替换整份配置，包括图形 API 和分辨率。确认前可预览变化。"/>
    <Button Name="MakeBackup" Content="备份当前游戏配置" Background="#40342A"/>
    <Button Name="BackupList" Content="查看可恢复的备份…" Margin="0,4"/>
    <StackPanel Name="Archive" Visibility="Collapsed"><ListBox Name="Backups" MaxHeight="145" AutomationProperties.Name="按时间倒序排列的备份"/><Button Name="Restore" Content="预览所选备份…"/></StackPanel>
   </StackPanel>
  </Grid></ScrollViewer>
 </DockPanel>
</Border></Grid>
<Grid Grid.Column="1"><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition/></Grid.RowDefinitions>
<DockPanel Margin="0,0,0,7">
 <Button Name="SearchAll" DockPanel.Dock="Right" Padding="7,4" Foreground="#F1CC90" Background="#342D21" Visibility="Collapsed" ToolTip="在全部设置中搜索这些关键词"/>
 <TextBlock Name="SearchHits" DockPanel.Dock="Right" VerticalAlignment="Center" Margin="6,0,8,0" Foreground="#DDCDAF" FontSize="13"/>
 <ListBox Name="Nav" ScrollViewer.VerticalScrollBarVisibility="Disabled"><ListBox.ItemsPanel><ItemsPanelTemplate><WrapPanel/></ItemsPanelTemplate></ListBox.ItemsPanel></ListBox></DockPanel>
<Grid Grid.Row="1"><TextBlock Name="EmptyRows" HorizontalAlignment="Center" VerticalAlignment="Center" FontSize="17" TextWrapping="Wrap" TextAlignment="Center" LineHeight="30" Foreground="#D8CCB9"/>
<ListBox Name="Rows" FontSize="16" ScrollViewer.CanContentScroll="False" ScrollViewer.VerticalScrollBarVisibility="Auto" KeyboardNavigation.DirectionalNavigation="Contained">
<ListBox.ItemContainerStyle><Style TargetType="ListBoxItem"><Setter Property="IsEnabled" Value="{Binding CanSelect}"/><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBoxItem"><StackPanel Margin="0,0,8,1">
<DockPanel Visibility="{Binding HeaderVisible}" Height="40" Margin="3,0,0,0"><TextBlock Text="{Binding Row.section}" FontSize="15" Foreground="#E3BF88" VerticalAlignment="Center" Margin="0,0,12,0"/><Rectangle Height="1" VerticalAlignment="Center" Fill="#464039"/></DockPanel>
<Border x:Name="ItemFrame" BorderThickness="4,0,0,0" BorderBrush="Transparent" Background="#1F1E1C" Padding="7,2,5,2" MinHeight="43">
 <Grid><Grid.ColumnDefinitions><ColumnDefinition Width="18"/><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
 <Ellipse x:Name="Marker" Width="6" Height="6" Fill="#E6B776" HorizontalAlignment="Left" Visibility="{Binding Marker}"/>
 <TextBlock Grid.Column="1" x:Name="RowLabel" Text="{Binding Label}" VerticalAlignment="Center" TextWrapping="Wrap"/>
 <DockPanel Grid.Column="2" Visibility="{Binding PolicyVisible}" Margin="5,0,0,0" VerticalAlignment="Center">
  <Border DockPanel.Dock="Right" Background="#161514" BorderBrush="#51483F" BorderThickness="1" CornerRadius="5" Padding="1">
   <UniformGrid Columns="3" Width="174">
    <Button x:Name="Modeauto" Tag="auto" Content="自动" ToolTip="按该设置的默认规则显示或隐藏">
     <Button.Style><Style TargetType="Button" BasedOn="{StaticResource policyChoice}"><Style.Triggers>
      <DataTrigger Binding="{Binding Policy}" Value="auto"><Setter Property="Background" Value="#664A28"/><Setter Property="Foreground" Value="#FFE3AD"/><Setter Property="FontWeight" Value="SemiBold"/></DataTrigger>
     </Style.Triggers></Style></Button.Style>
    </Button>
    <Button x:Name="Modeshow" Tag="show" Content="显示" ToolTip="始终显示在画质列表中">
     <Button.Style><Style TargetType="Button" BasedOn="{StaticResource policyChoice}"><Style.Triggers>
      <DataTrigger Binding="{Binding Policy}" Value="show"><Setter Property="Background" Value="#25573F"/><Setter Property="Foreground" Value="#CAF5D8"/><Setter Property="FontWeight" Value="SemiBold"/></DataTrigger>
     </Style.Triggers></Style></Button.Style>
    </Button>
    <Button x:Name="Modehide" Tag="hide" Content="隐藏" ToolTip="从画质列表中隐藏">
     <Button.Style><Style TargetType="Button" BasedOn="{StaticResource policyChoice}"><Style.Triggers>
      <DataTrigger Binding="{Binding Policy}" Value="hide"><Setter Property="Background" Value="#783F32"/><Setter Property="Foreground" Value="#FFD7C7"/><Setter Property="FontWeight" Value="SemiBold"/></DataTrigger>
     </Style.Triggers></Style></Button.Style>
    </Button>
   </UniformGrid>
  </Border>
  <TextBlock Text="{Binding Display}" Margin="0,0,9,0" FontSize="13" Foreground="#C8BCA9" VerticalAlignment="Center"/>
 </DockPanel>
 <Grid Visibility="{Binding ValueVisible}" Grid.Column="2" Margin="6,0,0,0"><Grid.ColumnDefinitions><ColumnDefinition Width="33"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="33"/></Grid.ColumnDefinitions>
<Button x:Name="PrevArrow" Style="{StaticResource arrow}" Tag="-1" AutomationProperties.Name="上一档"><Path Fill="#F4F1EA" Data="M 12,0 L 6,0 0,7 6,14 12,14 6,7 Z"/></Button>
 <TextBlock Grid.Column="1" x:Name="RowValue" Text="{Binding Display}" VerticalAlignment="Center" TextAlignment="Center" Foreground="#E3D5C1" MinWidth="72" MaxWidth="172" TextWrapping="Wrap" Margin="3,0"/>
<Button x:Name="NextArrow" Grid.Column="2" Style="{StaticResource arrow}" Tag="1" AutomationProperties.Name="下一档"><Path Fill="#F4F1EA" Data="M 0,0 L 6,0 12,7 6,14 0,14 6,7 Z"/></Button>
</Grid></Grid></Border></StackPanel><ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="ItemFrame" Property="Background" Value="#30302E"/></Trigger><Trigger Property="IsSelected" Value="True"><Setter TargetName="ItemFrame" Property="BorderBrush" Value="#EC6946"/><Setter TargetName="ItemFrame" Property="Background" Value="#452823"/><Setter TargetName="RowValue" Property="Foreground" Value="#FFDA9F"/><Setter TargetName="RowLabel" Property="FontWeight" Value="SemiBold"/></Trigger><Trigger Property="IsEnabled" Value="False"><Setter TargetName="ItemFrame" Property="Opacity" Value="0.56"/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style></ListBox.ItemContainerStyle></ListBox></Grid></Grid></Grid>
<StackPanel Grid.Row="2" Margin="0,10,0,0">
<DockPanel><TextBlock Name="Dirty" DockPanel.Dock="Right" Foreground="#E6B776" Margin="12,0,0,0"/><Border DockPanel.Dock="Left" Name="StatusBadge" Background="#383129" Visibility="Collapsed" Margin="0,0,9,0" VerticalAlignment="Top" Padding="7,1" CornerRadius="3"><TextBlock Name="StatusLabel" FontSize="13"/></Border><TextBlock Name="Notice" MaxHeight="48" ToolTip="{Binding Text, RelativeSource={RelativeSource Self}}" Foreground="#DDCDAF" TextWrapping="Wrap"/></DockPanel>
<StackPanel Name="ListFooter" Orientation="Horizontal" HorizontalAlignment="Right" Visibility="Collapsed" Margin="0,6,0,0"><Button Name="DoneList" Background="#943326" Content="完成" ToolTip="返回画质设置" Padding="24,7"/></StackPanel>
<DockPanel LastChildFill="False" Name="GraphicsFooter" Margin="0,6,0,0"><Button DockPanel.Dock="Right" Name="Save" Background="#A41E17" Content="保存…" Padding="24,8" ToolTip="Ctrl+S"/><Button DockPanel.Dock="Right" Name="SaveAs" Content="另存为…" ToolTip="Ctrl+Shift+S"/>
<Button DockPanel.Dock="Right" Name="Forward" Content="重做" ToolTip="Ctrl+Y"/><Button DockPanel.Dock="Right" Name="Back" Content="撤销" ToolTip="Ctrl+Z"/></DockPanel></StackPanel></Grid>
<Border Name="Review" Visibility="Collapsed" Background="#DB080706" Padding="20">
<Border Name="ReviewCard" Background="#1B1A19" BorderBrush="#685745" BorderThickness="1" CornerRadius="5" Padding="24,20" MaxWidth="780" MaxHeight="650" VerticalAlignment="Center" KeyboardNavigation.TabNavigation="Cycle">
 <DockPanel>
  <StackPanel DockPanel.Dock="Top" Margin="0,0,0,13">
   <DockPanel><Border Name="ChangeBadge" DockPanel.Dock="Right" Visibility="Collapsed" Background="#382E21" CornerRadius="3" VerticalAlignment="Center" Padding="10,4"><TextBlock Name="ChangeCount" Foreground="#F2CD93"/></Border>
    <Border BorderBrush="#D15A37" BorderThickness="4,0,0,0" Padding="12,0"><TextBlock Name="ReviewHeading" FontFamily="{StaticResource ink}" FontSize="23" FontWeight="Bold" TextWrapping="Wrap"/></Border></DockPanel>
   <TextBlock Name="ReviewHint" Style="{StaticResource hint}" Margin="0,8,0,0"/>
  </StackPanel>
 <StackPanel Name="MatchArea" DockPanel.Dock="Top" Visibility="Collapsed" Margin="0,0,0,8">
  <DockPanel Margin="0,0,0,6">
   <UniformGrid DockPanel.Dock="Right" Columns="3" Margin="10,0,0,0"><Button Name="SortDelta" Content="差异最少" Padding="9,5"/><Button Name="SortRecent" Content="最近修改" Padding="9,5"/><Button Name="SortTitle" Content="按名称" Padding="9,5"/></UniformGrid>
   <Border Background="#141413" BorderBrush="#665744" BorderThickness="1" CornerRadius="4" Padding="9,0,2,0">
    <DockPanel><Button Name="ClearMatch" DockPanel.Dock="Right" Visibility="Collapsed" Content="×" Padding="8,0" FontSize="18" ToolTip="清空搜索  Esc" AutomationProperties.Name="清空方案搜索"/>
     <Grid><TextBlock Name="MatchPlaceholder" Text="搜索方案名或备注" Foreground="#CBBBA5" IsHitTestVisible="False" VerticalAlignment="Center"/><TextBox Name="MatchQuery" Background="Transparent" Foreground="#F5E7CF" CaretBrush="#F5E7CF" BorderThickness="0" Padding="0" VerticalContentAlignment="Center" AutomationProperties.Name="搜索方案名或备注"/></Grid>
    </DockPanel>
   </Border>
  </DockPanel>
  <ListBox Name="MatchRows" Height="102" ScrollViewer.CanContentScroll="False" Background="#141413" ScrollViewer.HorizontalScrollBarVisibility="Disabled" AutomationProperties.Name="查找方案结果"/>
 </StackPanel>
 <DockPanel Name="CompareArea" DockPanel.Dock="Top" Visibility="Collapsed" Margin="0,0,0,10">
  <TextBlock Text="左侧对比对象" Foreground="#DDCDAF" Margin="0,6,16,0"/>
  <ListBox Name="CompareTargets" MaxHeight="102" Background="#141413" ScrollViewer.HorizontalScrollBarVisibility="Disabled" AutomationProperties.Name="左侧对比对象"/>
 </DockPanel>
 <StackPanel DockPanel.Dock="Bottom" Margin="0,14,0,0">
 <StackPanel Name="NotePanel" Visibility="Collapsed" Margin="0,0,0,14">
  <DockPanel Margin="0,0,0,7"><TextBlock Name="NoteCounter" DockPanel.Dock="Right" Foreground="#CCBFA9"/><TextBlock Text="用途备注" Foreground="#F0CD93"/></DockPanel>
  <TextBox Name="NoteInput" MaxLength="120" TextWrapping="Wrap" MinHeight="74" Padding="10,7" VerticalScrollBarVisibility="Auto" AutomationProperties.Name="用途备注"/>
  <TextBlock Style="{StaticResource hint}" Text="例如：夜景拍照，优先远景与光照。清空后保存可移除备注。" Margin="0,7,0,0"/>
 </StackPanel>
 <DockPanel Name="Naming" Visibility="Collapsed" Margin="0,0,0,10"><TextBlock Text="方案名称" VerticalAlignment="Center" Margin="0,0,16,0"/><TextBox Name="DraftName" MaxLength="44" AutomationProperties.Name="方案名称"/></DockPanel>
 <TextBlock Name="ReviewWarning" Style="{StaticResource reviewNote}" Foreground="#E6BB80"/>
 <StackPanel Orientation="Horizontal" HorizontalAlignment="Right"><Button Name="DropDraft" Content="放弃这份草稿…" Visibility="Collapsed" Margin="0,0,16,0"/><Button Name="ReviewClose" Content="返回  Esc" Padding="16,7"/><Button Name="EditMatch" Visibility="Collapsed" Background="#49392A" Content="选中方案并编辑" Margin="12,0,0,0" Padding="18,7"/><Button Name="Proceed" Background="#A43123" Margin="12,0,0,0" Padding="18,7"/></StackPanel></StackPanel>
 <ListBox Name="DraftRows" DockPanel.Dock="Top" MaxHeight="104" Visibility="Collapsed" AutomationProperties.Name="可恢复的草稿"/>
 <TextBlock Name="ReviewBody" DockPanel.Dock="Top" Style="{StaticResource reviewNote}" FontSize="15" Foreground="#EEE7DB"/>
 <StackPanel Name="ReviewHeader" DockPanel.Dock="Top" HorizontalAlignment="Left" Width="{Binding ActualWidth,ElementName=ReviewRows}"/>
 <ScrollViewer Name="ReviewScroll" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Focusable="True" AutomationProperties.Name="逐项详情"><StackPanel>
  <ListBox Name="BinRows" Visibility="Collapsed" MaxHeight="174" AutomationProperties.Name="移入回收站的方案"/><StackPanel Name="ReviewRows"/>
  <ItemsControl Name="HiddenRows" Visibility="Collapsed" AutomationProperties.Name="隐藏参数（只读）">
   <ItemsControl.ItemTemplate><DataTemplate>
    <Grid Background="#252423" Margin="0,0,0,2">
     <Grid.ColumnDefinitions><ColumnDefinition Width="3*"/><ColumnDefinition Width="2*"/></Grid.ColumnDefinitions>
     <StackPanel Margin="12,8"><TextBlock Text="{Binding zh}" TextWrapping="Wrap"/><TextBlock Text="{Binding path}" TextWrapping="Wrap" Foreground="#C3BEB6" FontSize="13"/></StackPanel>
     <TextBlock Grid.Column="1" Margin="8,8,12,8" Text="{Binding value}" TextWrapping="Wrap" Foreground="#F1CC90" TextAlignment="Right" VerticalAlignment="Center"/>
    </Grid>
   </DataTemplate></ItemsControl.ItemTemplate>
  </ItemsControl>
 </StackPanel></ScrollViewer>
 </DockPanel>
</Border></Border>
<Border Name="LockScreen" Background="#FC181917" Visibility="Collapsed"><ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel HorizontalAlignment="Center" VerticalAlignment="Center" Width="540" Margin="0,36">
 <TextBlock Name="LockHeading" Text="画质管理器已暂停" FontSize="28" FontWeight="Bold" Foreground="#F1C580"/>
 <TextBlock Name="LockText" TextWrapping="Wrap" FontSize="17" Margin="0,20"/>
 <StackPanel Name="RootArea" Visibility="Collapsed"><TextBlock Text="游戏根目录" Margin="0,0,0,8"/><TextBox Name="RootPath" MinHeight="38" Margin="0,0,0,18" ToolTip="粘贴包含 RDR2.exe 的文件夹路径"/></StackPanel>
  <StackPanel Name="Recovery" Visibility="Collapsed"><ListBox Name="RescueList" MaxHeight="158"/><Button Name="Rescue" Content="从所选备份恢复…" HorizontalAlignment="Left" Margin="0,6,0,16"/></StackPanel>
<Button Name="Retry" Content="重新检测" Background="#A7392D" HorizontalAlignment="Left"/>
<Button Name="HelpWhenLocked" Content="关于与帮助" Margin="0,10,0,0" HorizontalAlignment="Left"/>
</StackPanel></ScrollViewer></Border>
<Border Name="HelpPage" Background="#141413" Visibility="Collapsed" Padding="32,22">
 <DockPanel>
  <DockPanel DockPanel.Dock="Top" Margin="0,0,0,20"><Button Name="LeaveHelp" DockPanel.Dock="Right" Content="返回画质设置    Esc"/><TextBlock Text="关于与帮助" FontFamily="{StaticResource ink}" FontSize="30"/></DockPanel>
  <Grid><Grid.ColumnDefinitions><ColumnDefinition Width="205"/><ColumnDefinition/></Grid.ColumnDefinitions>
   <DockPanel Margin="0,0,24,0">
    <StackPanel DockPanel.Dock="Bottom"><TextBlock Text="RDR2GM" FontSize="18" Foreground="#E7C591"/><TextBlock Name="LocalVersion" Foreground="#BAB2A6" Margin="0,4,0,6"/></StackPanel>
    <StackPanel><Button Name="GoInfo" Content="软件与更新" HorizontalContentAlignment="Left" Padding="16,12"/><Button Name="GoGuide" Content="使用指南" HorizontalContentAlignment="Left" Padding="16,12"/><Button Name="GoAI" Content="与 AI 协作" HorizontalContentAlignment="Left" Padding="16,12"/></StackPanel>
   </DockPanel>
   <Border Grid.Column="1" BorderThickness="1,0,0,0" BorderBrush="#51493F" Padding="30,0,0,0">
    <ScrollViewer Name="HelpScroll" VerticalScrollBarVisibility="Auto"><Grid Margin="0,0,14,16">
     <Grid.Resources><Style TargetType="TextBlock" x:Key="body"><Setter Property="TextWrapping" Value="Wrap"/><Setter Property="FontSize" Value="16"/><Setter Property="LineHeight" Value="27"/><Setter Property="Foreground" Value="#D4CFC6"/><Setter Property="Margin" Value="0,6,0,20"/></Style><Style TargetType="TextBlock" x:Key="chapter"><Setter Property="FontSize" Value="20"/><Setter Property="Foreground" Value="#E9C797"/><Setter Property="TextWrapping" Value="Wrap"/></Style></Grid.Resources>
     <StackPanel Name="InfoPage">
      <DockPanel Margin="0,0,0,8"><Image Source="{Binding Icon, RelativeSource={RelativeSource AncestorType=Window}}" Width="32" Height="32" Margin="0,0,12,0"/><TextBlock Text="荒野大镖客 2 · 画质管理器" FontFamily="{StaticResource ink}" FontSize="27" TextWrapping="Wrap"/></DockPanel>
      <TextBlock Style="{StaticResource chapter}" Text="为什么做这个工具？"/>
      <TextBlock Style="{StaticResource body}" Text="部分玩家在 DX12 下调整画质，点击应用时游戏会崩溃。这是我们做这款工具的初衷。你可以保留 DX12，退出游戏后在这里修改、预览并应用画质方案，再启动游戏。"/>
      <TextBlock Style="{StaticResource body}" Text="无需再进游戏菜单保存。这个办法能避开那次操作，不能解决所有 DX12 崩溃。日常游玩和拍照也可以各存一套方案。"/>
      <TextBlock Style="{StaticResource chapter}" Text="版本更新"/>
      <TextBlock Name="UpdateText" Style="{StaticResource body}" Margin="0,6,0,10" Text="点击后查询 GitHub 上的最新正式版。"/>
      <WrapPanel Margin="0,0,0,26"><Button Name="CheckLatest" Background="#A41E17" Content="检查更新" Padding="18,9"/><Button Name="SeeReleases" Content="查看发布记录  ↗" Margin="10,0,0,0"/></WrapPanel>
      <TextBlock Style="{StaticResource chapter}" Text="项目与反馈"/>
      <TextBlock Style="{StaticResource body}" Margin="0,6,0,8" Text="遇到问题时，附上版本号和重现步骤即可。分享截图前，请遮住个人路径和账户信息。"/>
      <WrapPanel><Button Name="VisitRepo" Content="GitHub 仓库  ↗"/><Button Name="ReportIssue" Content="反馈问题  ↗" Margin="10,0,0,0"/></WrapPanel>
      <TextBlock Style="{StaticResource body}" Margin="0,20,0,0" FontSize="14" Text="玩家制作的独立工具，与 Rockstar Games 无隶属关系。"/>
     </StackPanel>
     <StackPanel Name="GuidePage" Visibility="Collapsed">
      <TextBlock Style="{StaticResource chapter}" Text="DX12 下保存画质时崩溃怎么办？"/>
      <TextBlock Style="{StaticResource body}" Text="完全退出游戏和启动器，保留 DX12。先在管理器里调好画质，按 Ctrl+S 核对差异并保存方案。再从「方案与工具」应用到游戏，看到成功提示后启动游戏即可。无需进游戏再次点击应用。"/>
      <TextBlock Style="{StaticResource chapter}" Text="为什么保存后没有变化？"/><TextBlock Style="{StaticResource body}" Text="保存只会更新本地方案。选择「应用到游戏」才会写入游戏配置。应用时会保留本机的图形 API、显示设备和分辨率。"/>
      <TextBlock Style="{StaticResource chapter}" Text="第一次打开，没有方案怎么办？"/>
      <TextBlock Style="{StaticResource chapter}" Text="怎么找回隐藏的设置？"/>
      <TextBlock Style="{StaticResource body}" Text="点「自定义列表」，在对应行选「显示」。选「自动」时，首次读取的配置中有这一项就显示，否则隐藏。选择自动保存到本机，点「完成」返回画质设置。"/>
      <TextBlock Style="{StaticResource body}" Text="未列入画质菜单的参数，可在「方案与工具 → 查看隐藏参数」只读查看。"/>
      <TextBlock Style="{StaticResource body}" Text="「游戏当前配置」会自动读取现有设置。想原样保留，打开「方案与工具」点「新建方案…」。调过画质后按 Ctrl+S 保存；想保留旧方案，用 Ctrl+Shift+S 另存。"/>
      <TextBlock Style="{StaticResource chapter}" Text="移走最后一套方案会影响游戏吗？"/>
      <TextBlock Style="{StaticResource body}" Text="不会。管理器会切回「游戏当前配置」。要找回方案，进「方案回收站」选中记录，确认名称后恢复。恢复方案只把它放回列表，恢复游戏备份才会替换游戏配置。"/>
      <TextBlock Style="{StaticResource chapter}" Text="恢复前，先看会改变什么"/><TextBlock Style="{StaticResource body}" Text="在「方案与工具 → 游戏配置」查看备份，按本地时间选择一份，点「预览所选备份…」核对当前值和恢复后的值。恢复会替换整份配置，包含分辨率和图形 API。操作前会自动保留一份当前配置。"/>
      <TextBlock Style="{StaticResource chapter}" Text="游戏里改了却存不住？"/><TextBlock Style="{StaticResource body}" Text="检查只读保护。要让游戏保存新设置，先退出游戏，再在「方案与工具 → 游戏配置」中解除只读。移动管理器时，记得带上旁边的 rdr2gm-data 文件夹，里面有你的方案和备份。"/>
      <TextBlock Style="{StaticResource chapter}" Text="先对比，再决定是否保存"/><TextBlock Style="{StaticResource body}" Text="在「方案与工具」点「画质对比…」，左侧选游戏配置或另一套方案，右侧保留正在编辑的内容。"/>
      <TextBlock Style="{StaticResource chapter}" Text="快速找到设置"/><TextBlock Style="{StaticResource body}" Text="在顶部直接搜贴图、动态模糊或 DX12。切换分类会保留关键词，点「搜全部」可跨分类查看。按 Enter 或 ↓ 进入结果，Esc 清空搜索。"/>
      <TextBlock Style="{StaticResource body}" Text="想知道游戏当前画质与哪些方案一致？在「方案与工具」点「查找方案」，可按名称、备注搜索，按最近修改排序，或查看应用后会改变哪些设置。"/>
      <TextBlock Style="{StaticResource chapter}" Text="下次接着调"/><TextBlock Style="{StaticResource body}" Text="每次调整都会在本机暂存。退出时可选择保留草稿。下次在「方案与工具 → 找回草稿」核对变化，点「继续编辑」。如果原方案变了，草稿会保留并暂停恢复。"/>
      <TextBlock Style="{StaticResource chapter}" Text="常用快捷键"/><TextBlock Style="{StaticResource body}" Text="↑ ↓  选择设置　　← →  调档　　Ctrl+F  搜索&#10;Ctrl+Z  撤销　　Ctrl+Y  重做　　Esc  返回　　F1  帮助"/>
     </StackPanel>
     <StackPanel Name="AIPage" Visibility="Collapsed">
      <TextBlock Style="{StaticResource chapter}" Text="让 AI 帮你搭配画质"/><TextBlock Style="{StaticResource body}" Text="选一个目标，复制提示词，发给能在这台电脑上运行命令的 AI 助手。也可以补充你的显示器分辨率和目标帧率。"/>
      <WrapPanel><Button Name="AimBalanced" Content="均衡"/><Button Name="AimSpeed" Content="流畅优先"/><Button Name="AimQuality" Content="画质优先"/></WrapPanel>
      <TextBox Name="PromptText" IsReadOnly="True" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto" MaxHeight="190" FontSize="15" Padding="14" Margin="0,12,0,14"/>
      <WrapPanel><Button Name="CopyPrompt" Content="复制提示词" Background="#A41E17" Padding="18,9"/><Button Name="CopyCLI" Content="复制 CLI 指南" Margin="12,0,0,0"/></WrapPanel>
      <TextBlock Name="ClipInfo" Style="{StaticResource body}" Text="提示词含本机程序路径。管理器不会连接 AI 服务。"/>
     </StackPanel>
    </Grid></ScrollViewer>
   </Border>
  </Grid>
 </DockPanel>
</Border>
</Grid></Window>
'@
$win=[Windows.Markup.XamlReader]::Load([Xml.XmlNodeReader]::new($layout))
$appIcon=[Drawing.Icon]::ExtractAssociatedIcon($env:RDR2GM_APP)
try {
 $win.Icon=[Windows.Interop.Imaging]::CreateBitmapSourceFromHIcon($appIcon.Handle,[Windows.Int32Rect]::Empty,[Windows.Media.Imaging.BitmapSizeOptions]::FromEmptyOptions())
 $win.Icon.Freeze()
} finally { $appIcon.Dispose() }
foreach($n in $layout.SelectNodes('//*[@Name]')){Set-Variable -Scope Script -Name $n.GetAttribute('Name') -Value $win.FindName($n.GetAttribute('Name'))}
$win.Width=[Math]::Min($win.Width,[Windows.SystemParameters]::WorkArea.Width-16);$win.Height=[Math]::Min($win.Height,[Windows.SystemParameters]::WorkArea.Height-16)
$script:busy=$false;$script:showAll=$false;$script:blocked=$true;$script:menuRows=@()
$script:conflict=$false;$script:liveRevision="";$script:liveReadonly=$false;$script:baseRows=@{};$script:previewRows=@{}
function Pause-App($reason){$Review.Visibility=$Recovery.Visibility="Collapsed";$script:writeRequest=$null;$RootArea.Visibility="Collapsed";$Retry.Content="重新检测";$LockHeading.Text="画质管理器已暂停";$script:blocked=$true;$Workspace.IsEnabled=$false;$LockText.Text=$reason;if($HelpPage.Visibility -ne "Visible"){$LockScreen.Visibility="Visible"}}
function Check-Game {try{if([Rdr2GM.Shell]::GameRunning()){Pause-App "检测到《荒野大镖客 2》正在运行或启动。请完全退出游戏，再点击下方按钮。";return $false};return $true}catch{Pause-App "无法确认游戏状态，请检查后重试。";return $false}}
function Core([string[]]$words){
 $ErrorActionPreference="Continue"
 $out=& $env:RDR2GM_APP @words 2>&1 | Out-String
 $exitCode=$LASTEXITCODE; $ErrorActionPreference="Stop"
 if([string]::IsNullOrWhiteSpace($out)){throw "未收到配置数据，请重新启动管理器。"}
 $reply=($out | ForEach-Object {$_.ToString()}) -join ""
 if($exitCode -ne 0){if($reply -match '\b(CONFLICT|STALE_REVISION)\b'){Set-Conflict;throw "来源文件已变化，已保留草稿。请在「方案与工具」重新读取。"};if($reply -match "GAME_RUNNING|PROCESS_CHECK_FAILED"){Pause-App "游戏正在运行或无法确认进程状态。请完全退出游戏后重试。"};try{$msg=($reply|ConvertFrom-Json).message}catch{$msg=$reply};throw $msg}
 return ($reply | ConvertFrom-Json)
}
function Set-Status($kind,$message){
 $StatusLabel.Text=$kind
 if($kind -eq "已完成"){
  $StatusBadge.Background="#294336";$StatusLabel.Foreground="#B6EBC9"
 }elseif($kind -eq "需处理"){
  $StatusBadge.Background="#693226";$StatusLabel.Foreground="#FFD1BC"
 }else{
  $StatusBadge.Background="#383129";$StatusLabel.Foreground="#F1CE9C"
 }
 $StatusBadge.Visibility=if($message){"Visible"}else{"Collapsed"};$Notice.Text=$message
}
function Guard([scriptblock]$action){if($script:busy -or $script:blocked){return};if(!(Check-Game)){return};try{& $action}catch{Set-Status "需处理" ("操作未完成："+$_.Exception.Message)}}
$script:pending=@{}
$script:past=[Collections.Stack]::new();$script:future=[Collections.Stack]::new()
$script:listed=@{}
$script:activePlan="游戏当前配置"
$script:revision=""
function Source {if($script:activePlan.StartsWith("方案：")){return @("--profile",$script:activePlan.Substring(3))}}
function Set-Conflict {
 $script:conflict=$true;UpdateBar
 Set-Status "需处理" "来源已在外部更改，已暂停写入。请在「方案与工具」中重新读取。"
}
function UpdateBar {
 $n=$script:pending.Count
 $Back.IsEnabled=(!$script:showAll -and $script:past.Count -gt 0);$Forward.IsEnabled=(!$script:showAll -and $script:future.Count -gt 0)
 $PlanTitle.Text=$script:activePlan
 $named=$script:activePlan.StartsWith("方案：")
 $PlanActions.Visibility=if($named){"Visible"}else{"Collapsed"}
 $PlanCount.Text="{0} 套方案" -f [Math]::Max(0,($Plans.Items.Count-1))
 $PlanStamp.Visibility=if($named -and $PlanStamp.Text){"Visible"}else{"Collapsed"}
 $NoteStrip.Visibility=if($named){"Visible"}else{"Collapsed"}
 $PlanNote.Visibility=if($named -and $PlanNote.Text){"Visible"}else{"Collapsed"}
 $EditNote.IsEnabled=(!$n -and !$script:conflict)
 $EditNote.Content=if($PlanNote.Text){"改备注"}else{"加备注"}
 $EditNote.ToolTip=if($n){"请先保存或放弃画质修改。"}else{"编辑用途备注，不会改动游戏。"}
 $ApplyPlan.Visibility=if($named -and !$n){"Visible"}else{"Collapsed"}
 $Undo.Visibility=if($n){"Visible"}else{"Collapsed"}
 $PlanActions.IsEnabled=$OpenBin.IsEnabled=$ResumeDraft.IsEnabled=(!$n -and !$script:conflict)
 $CopyPlan.IsEnabled=(!$script:conflict -and !!$script:revision)
 $CopyPlan.Content=if($n){"另存修改…"}elseif($named){"复制方案…"}else{"新建方案…"}
 $CopyPlan.ToolTip=if($n){"将当前修改另存为新方案"}elseif($named){"复制当前方案及备注"}else{"从游戏当前配置创建方案"}
 $PlanHint.Text=if($script:conflict){"来源已变化，请重新读取。"}elseif($n){"先保存或放弃修改，再管理方案。"}elseif($named -and $PlanNote.Text){""}elseif($named){"应用前可先核对差异。"}elseif($Plans.Items.Count -le 1){"保存一份当前画质，方便以后切换。"}else{"选择方案即可编辑。"}
 $PlanHint.Visibility=if($PlanHint.Text){"Visible"}else{"Collapsed"}
 $Dirty.Text=if(!$n){""}elseif($script:journalError){"草稿暂存失败"}else{"$n 项未保存 · 草稿已暂存"}
 $Dirty.Foreground=if($n){"#FFC675"}else{"#C3BDB0"}
 $Undo.IsEnabled=($n -gt 0)
 $Save.IsEnabled=($n -gt 0 -and $script:revision.Length -gt 0)
 $Save.Content=if($script:activePlan.StartsWith("方案：")){"保存…"}else{"保存为方案…"}
 $SaveAs.Content=if($script:activePlan.StartsWith("方案：")){"另存为…"}else{"复制方案…"}
 $SaveAs.IsEnabled=($script:revision.Length -gt 0 -and (!$n -or $script:activePlan.StartsWith("方案：")))
 $Compare.IsEnabled=([bool]$script:revision -and ($Plans.Items.Count -gt 1 -or $n -gt 0))
 $ViewHidden.IsEnabled=(!$script:conflict -and [bool]$script:revision)
 $MatchPlans.IsEnabled=(!$script:conflict -and [bool]$script:liveRevision)
 $liveReady=(!$n -and !$script:conflict -and $script:liveRevision -and $script:revision)
 $ApplyPlan.IsEnabled=($liveReady -and $script:activePlan.StartsWith("方案："))
 $BackupList.IsEnabled=$MakeBackup.IsEnabled=$Protection.IsEnabled=$liveReady;$Restore.IsEnabled=($liveReady -and $null -ne $Backups.SelectedItem)
 $LiveState.Text=if($script:conflict){"版本冲突 · 请重新读取"}elseif(!$script:liveRevision){"游戏配置状态未知"}elseif($script:liveReadonly){"游戏配置 · 已设为只读"}else{"游戏配置 · 可写"}
 $Protection.Content=if($script:liveReadonly){"解除游戏配置只读…"}else{"将游戏配置设为只读…"}
 $StorageHint.Text=if($script:conflict){"返回方案页重新读取。"}elseif($n){"请先保存或放弃修改，再管理游戏配置。"}elseif($script:liveReadonly){"游戏内的修改无法保存。要在游戏里调整，先解除只读。"}else{"开启只读可防止游戏覆盖配置。"}
 if($script:conflict){$Save.IsEnabled=$SaveAs.IsEnabled=$Compare.IsEnabled=$false;$Dirty.Text="版本冲突 · $n 项未保存"}
 $win.Title="荒野大镖客 2   /   $script:activePlan" + $(if($n){"  *"}else{""})
}
function MayDiscard($reason){
 if(!$script:pending.Count){return $true}
 return [Windows.MessageBox]::Show($win,"还有 $($script:pending.Count) 项修改未保存。要放弃修改并${reason}吗？`n选择「否」可返回继续编辑或保存。","未保存的修改","YesNo","Warning","No") -eq "Yes"
}
function Option-Value($row){
 if($row.paths.Count -and $row.present -eq $false){return "当前来源无此项"}
 $prop=$row.id; $v=[string](DraftValue $row)
 if($row.choices.Count){return ChoiceLabel $prop $v}
 switch($prop){
 "video/adapterIndex" {if($v -match "^[0-9]+$"){return $v}}
 "video/outputIndex" {if($v -match "^[0-9]+$"){return $v}}
 "graphics/graphicsQualityPreset" {
  if($v -match "^(0([.][0-9]+)?|1([.]0+)?)$"){
   $position=[double]::Parse($v,[Globalization.CultureInfo]::InvariantCulture)
   return ("位置 {0:0.#}%" -f ($position*100))
  }
  if($v -eq "kSettingLevel_Custom"){return "自定义"};return "位置未知"
 }
 "video/resolutionIndex" {return "$($row.raw.'video/screenWidth')x$($row.raw.'video/screenHeight')"}
 "video/refreshRateIndex" {if([double]$row.raw.'video/refreshRateDenominator' -gt 0){return "$( [math]::Round([double]$row.raw.'video/refreshRateNumerator' / [double]$row.raw.'video/refreshRateDenominator',2))"}}
 "video/windowed" {if($v -in "0","1","2"){return @("全屏","窗口化","无边框窗口化")[[int]$v]}}
 "graphics/dlssIndex" {return "待核对"}
 "graphics/anisotropicFiltering" {if($v -in "0","1","2","3","4"){return @("关闭","X2","X4","X8","X16")[[int]$v]}}
 "advancedGraphics/locked" {if($v -eq "false"){return "解除锁定"};if($v -eq "true"){return "锁定"}}
 "graphics/fsr2Index" {if($v -eq "0"){return "关闭"};if($script:upscale -like "FSR 2 *"){return $script:upscale.Substring(6)};return "待核对"}
 "graphics/taa" {if($v -eq "kSettingLevel_Low"){return "关闭"}}
 "graphics:brightnessCalibration" {return "游戏内校准"}
 }
 $terms=@{true="开启";false="关闭";kSettingLevel_Low="低";kSettingLevel_Medium="中";kSettingLevel_High="高";kSettingLevel_Ultra="超高";kSettingLevel_Custom="自定义";kSettingAPI_DX12="DirectX 12";kSettingAPI_Vulkan="Vulkan";kSettingReflex_Off="已禁用";kSettingScale_Mode1o1="关闭"}
 if($terms.ContainsKey($v)){return $terms[$v]};if(!$v){return "待核对"};if($v -eq "0" -and $prop -in "video/vSync","graphics/msaa","graphics/fsr2Index","advancedGraphics/reflectionMSAA"){return "关闭"};return ($v -replace "^kSettingLevel_","")
}
function Details {
 $sel=$Rows.SelectedItem;$Meaning.Text=$Advice.Text="";if(!$sel.Row.slider -or !$sel.Row.choices.Count -or $script:showAll){$RangeArea.Visibility="Collapsed"};$valid=$null -ne $sel;$PolicySelection.Text=$PolicyResult.Text="";$Levels.Visibility=$RevertOne.Visibility="Collapsed"
 if(!$valid -and $Rows.Items.Count){$TitleText.Text="暂无可调选项";$GroupName.Text=$Tip.Text="";return}
 if(!$valid){
  $TitleText.Text=if($Search.Text.Trim()){"没有匹配项"}elseif($Nav.SelectedItem -eq "待保存" -and !$script:pending.Count){"还没有修改"}else{"没有可见设置"}
  $GroupName.Text=""
  $Tip.Text=if($Search.Text.Trim()){"按 Esc 清空搜索。"}else{"请切换分类。"};return
 }
 $r=$sel.Row;$Meaning.Text=$r.description;if($r.advice){$Advice.Text=$r.advice};if($script:detailId -ne $r.id){$InfoScroll.ScrollToTop();$script:detailId=$r.id};$GroupName.Text=$r.section;$TitleText.Text=$r.zh
 if($script:showAll){
  $Advice.Text=$Tip.Text="";$PolicySelection.Text=$r.zh
  $effect=if($r.visible){"显示"}else{"隐藏"}
  $origin=if($r.policy -eq "auto"){"自动"}else{"手动"}
  $PolicyResult.Text="${origin} · 画质列表中$effect"
  return
 }
 if($r.id -eq "graphics/graphicsQualityPreset"){$Tip.Text="显示配置中的滑块位置，预设名称因硬件而异。";return}
 if(!$r.choices.Count){$Tip.Text="请在游戏内调整。";return}
 $Tip.Text=""
 if($r.slider -and $r.choices.Count -gt 1){
  $script:filling=$true
  try{
   $RangeInput.Maximum=$r.choices.Count-1;$RangeInput.Value=[Math]::Max(0,[Array]::IndexOf([object[]]$r.choices,(DraftValue $r)))
   $RangeLow.Text="低";$RangeHigh.Text="高"
   $RangeValue.Text=Option-Value $r;$RangeArea.Visibility="Visible"
  }finally{$script:filling=$false}
 }else{
  $script:filling=$true
  try{
   if($Levels.Tag -ne $r.id){$Levels.Tag=$r.id;$Levels.Items.Clear();foreach($choice in $r.choices){[void]$Levels.Items.Add((ChoiceLabel $r.id $choice))}}
   $Levels.SelectedIndex=[Array]::IndexOf([object[]]$r.choices,(DraftValue $r));$Levels.Visibility="Visible"
  }finally{$script:filling=$false}
 }
 if($script:pending.ContainsKey($r.id)){$RevertOne.Visibility="Visible"}
}
$script:searchAliases=@{
 "video/adapterIndex"="显卡 GPU";"video/outputIndex"="屏幕 显示器"
 "video/resolutionIndex"="分辨率 画面尺寸";"video/refreshRateIndex"="刷新率 赫兹 Hz"
 "video/windowed"="窗口 无边框 全屏";"video/vSync"="垂直同步 垂同 防撕裂"
 "video/ReflexSettings"="低延迟";"graphics/textureQuality"="材质 贴图 纹理 显存"
 "graphics/anisotropicFiltering"="各向异性 AF";"graphics/ssao"="环境遮蔽 环境光遮蔽"
 "graphics/taa"="抗锯齿 反锯齿 时间性";"graphics/msaa"="抗锯齿 反锯齿 多重采样"
 "graphics/fxaaEnabled"="抗锯齿 反锯齿 快速近似";"graphics/dlssIndex"="超分 超采样 DLSS"
 "graphics/fsr2Index"="超分 超采样 FSR2 FSR 2";"advancedGraphics/API"="图形接口 DX12 DirectX12 DirectX 12 Vulkan"
 "advancedGraphics/motionBlur"="动态模糊 运动模糊";"advancedGraphics/scalingMode"="渲染比例 分辨率缩放"
 "advancedGraphics/sharpenIntensity"="TAA 锐化";"advancedGraphics/reflectionMSAA"="反射 抗锯齿 多重采样"
 "advancedGraphics/lodScale"="视距 远景 细节层次";"advancedGraphics/grassLod"="草地 草丛 视距"
}
function FilterRows {
 $id=$Rows.SelectedItem.Row.id;$prior=$Rows.SelectedIndex;$q=$Search.Text.Trim();$cat=$Nav.SelectedItem
 if(!$id -and $cat -eq $script:lastSearchCategory){$id=$script:lastSearchRow}
 $script:lastSearchCategory=$cat;$script:lastSearchRow=$id
 $Rows.Items.Clear();$lastSection="";$script:listed=@{};$index=-1
 $words=$q -split "\s+";$totalHits=0;$outside=$false
 foreach($r in $script:menuRows){
  $locked=$r.disabled -or $r.upscaleView.source.disabled
  $visible=$r.visible -or $script:showAll
  if(!$visible -and $cat -ne "待保存"){continue}
  if($q){
   $text="$($r.section) $($r.zh) $($r.en) $($r.id) $($r.paths)  $($names[$r.id]) $($script:searchAliases[$r.id])"
   $matchesAll=$true;foreach($word in $words){if($text.IndexOf($word,[StringComparison]::OrdinalIgnoreCase) -lt 0){$matchesAll=$false;break}}
   if(!$matchesAll){continue}
   if($visible){$totalHits++}
  }
  $inCategory=switch($cat){
   "全部设置" {$true}
   "待保存" {$script:pending.ContainsKey($r.id)}
   "可编辑" {$r.choices.Count -and !$locked}
   default {$cat -eq $r.section}
  }
  if(!$inCategory){if($q -and $visible){$outside=$true};continue}
  $v=if($script:showAll){if($r.policy -eq "auto"){if($r.visible){"默认显示"}else{"默认隐藏"}}else{""}}else{RowDisplay $r}
  $enabled=$script:showAll -or !$locked
 if($enabled -and ($index -lt 0 -or $r.id -eq $id)){$index=$Rows.Items.Count}
 $heading=if($lastSection -ne $r.section){"Visible"}else{"Collapsed"};$lastSection=$r.section
 $item=[pscustomobject]@{HeaderVisible=$heading;Policy=[string]$r.policy;PolicyVisible=$(if($script:showAll){"Visible"}else{"Collapsed"});ValueVisible=$(if($script:showAll){"Collapsed"}else{"Visible"});Adjustable=(!$script:showAll -and !$locked -and $r.choices.Count -gt 0);CanSelect=$enabled;Label=$r.zh;Marker=$(if(!$script:showAll -and $script:pending.ContainsKey($r.id)){"Visible"}else{"Hidden"});Display=$v;Row=$r};$script:listed[$r.id]=$item;[void]$Rows.Items.Add($item)}
 $hasText=$Search.Text.Length -gt 0
 $SearchHint.Visibility=if($hasText){"Collapsed"}else{"Visible"}
 $Clear.Visibility=if($hasText){"Visible"}else{"Collapsed"}
 $SearchHits.Text=if($q){"$($Rows.Items.Count) 项"}else{""}
 $canExpand=$outside
 $SearchAll.Content="搜全部 · $totalHits"
 $SearchAll.Visibility=if($canExpand){"Visible"}else{"Collapsed"}
 $EmptyRows.Text=if($Rows.Items.Count){""}elseif($canExpand){"「$cat」中没有匹配项`n点「搜全部」查看 $totalHits 项结果"}elseif($q){"没有匹配项，请换个关键词"}elseif($cat -eq "待保存"){"还没有待保存的修改"}else{"此分类暂时没有可见设置"}
 if($cat -eq "待保存" -and $prior -ge 0 -and $index -ge 0 -and !$script:listed[$id]){$candidate=[math]::Min($prior,$Rows.Items.Count-1);if($Rows.Items[$candidate].CanSelect){$index=$candidate}}
 if($script:showAll){Update-PolicyStats}
 if($index -ge 0){$Rows.SelectedIndex=$index;$Rows.ScrollIntoView($Rows.SelectedItem)};Details
}
function LoadSource($target,$model=$null) {
 if(!$target){$target="游戏当前配置"}
 $src=@();if($target.StartsWith("方案：")){$src=@("--profile",$target.Substring(3))}
 if(!$model){$model=Core (@("menu")+$src)}
 if($script:pending.Count -and !$script:blocked){$script:pending.Clear();$null=Sync-Journal}
 $script:activePlan=$target;$script:revision=$model.revision;$script:conflict=$false
 $PlanStamp.Text=if($model.modifiedMs){"修改于 "+[DateTimeOffset]::FromUnixTimeMilliseconds([long]$model.modifiedMs).ToLocalTime().ToString("yyyy-MM-dd  HH:mm")}else{""}
 $PlanNote.Text=[string]$model.note
 $script:gameApi=$model.gameApi
 $ApiLabel.Text=switch($model.gameApi){"kSettingAPI_DX12"{"DirectX 12"};"kSettingAPI_Vulkan"{"Vulkan"};default{""}}
 $script:liveRevision=$model.liveRevision;$script:liveReadonly=$model.liveReadonly
 $script:baseModel=$model;$script:baseRows=@{};foreach($entry in $model.items){$script:baseRows[$entry.id]=$entry}
 $script:linkedIds=@{}
 for($i=0;$i -lt $model.items.Count;$i++){
  $r=$model.items[$i];if($r.upscaleView){$script:linkedIds[$r.id]=$i}
 }
 $script:forcedAA=@{}
 foreach($r in $model.items){if($r.forcedAA){$script:forcedAA[$r.id]=$r.forcedAA}}
 Use-Preview $model;$Backups.Items.Clear();$Archive.Visibility="Collapsed"
 $script:editableLabels=@{};foreach($item in $model.items){if($item.choices.Count){$script:editableLabels[$item.id]=$item.choices}}
 $script:pending.Clear();Clear-History;$DraftName.Clear();$Naming.Visibility="Collapsed"
 Set-Status "提示" ("")
 FilterRows;UpdateBar
}
function RefreshPolicies {
 $model=Core (@("menu")+@(Source))
 if($model.revision -cne $script:revision -or $model.liveRevision -cne $script:liveRevision){Set-Conflict;return $false}
 $byId=@{};foreach($one in $model.items){$byId[$one.id]=$one}
 foreach($r in $script:menuRows){$item=$byId[$r.id];$r.policy=$item.policy;$r.visible=$item.visible;$script:baseRows[$r.id].policy=$item.policy;$script:baseRows[$r.id].visible=$item.visible}
 FilterRows;return $true
}
function Reload($target,$bundle=$null){
 $profiles=if($bundle){$bundle.profiles}else{Core @("profile","list")}
 $items=@("游戏当前配置");foreach($item in @($profiles)){if($item){$items+="方案："+$item}}
 if($items -cnotcontains $target){$target=$items[0]}
 if($bundle -and !$target.StartsWith("方案：")){LoadSource $target $bundle.model}else{LoadSource $target}
 $script:busy=$true;try{$Plans.Items.Clear();foreach($item in $items){[void]$Plans.Items.Add($item)};$Plans.SelectedItem=$target}finally{$script:busy=$false}
 $Plans.ScrollIntoView($target);UpdateBar
 if($ToolPanel.Visibility -eq "Visible" -and !$script:blocked){Refresh-MatchLabel}
}
function Use-Preview($model){
 $Levels.Tag=$null;$script:menuRows=$model.items.Clone();$script:upscale=$model.upscaler.candidate
 $script:previewRows=@{};foreach($entry in $model.items){$script:previewRows[$entry.id]=$entry}
}
function ChoiceLabel([string]$key,[string]$value){
 $track=$script:previewRows[$key]
 if($track.slider){
  $tick=[Array]::IndexOf([object[]]$track.choices,$value)
  if($tick -ge 0){return "$tick / $($track.choices.Count-1)"}
 }
 foreach($row in @($script:previewRows[$key],$script:baseRows[$key])){
  if(!$row.choiceLabels.Count){continue}
  $i=[Array]::IndexOf([object[]]$row.choices,$value)
  if($i -ge 0 -and $row.choiceLabels[$i]){return $row.choiceLabels[$i]}
 }
 if($key -eq "graphics/anisotropicFiltering" -and $value -match "^[0-4]$"){return @("关闭","2×","4×","8×","16×")[[int]$value]}
 $labels=@{true="开启";false="关闭";kSettingLevel_Low="低";kSettingLevel_Medium="中";kSettingLevel_High="高";kSettingLevel_Ultra="超高";kSettingLevel_Off="关闭";kSettingAPI_DX12="DirectX 12";kSettingAPI_Vulkan="Vulkan"}
 if($labels.ContainsKey($value)){return $labels[$value]};return $value
}
function CurrentValue($r){if($null -ne $r.current){return [string]$r.current};return $r.raw.($r.id)}
function OriginalValue($key){return CurrentValue $script:baseRows[$key]}
function DraftValue($r){
 if($script:pending.ContainsKey($r.id) -and !$r.disabled -and !$r.upscaleView.source.disabled){return $script:pending[$r.id]}
 if(!$r.disabled -and !$r.upscaleView.source.disabled -and $r.id -notin "graphics/dlssIndex","graphics/fsr2Index"){return OriginalValue $r.id}
 return CurrentValue $r
}
function RowDisplay($r){return Option-Value $r}
function Clear-History { $script:past.Clear();$script:future.Clear() }
function Draft-Args($action,$changes){
 $cmd=@("draft",$action,$script:revision)
 foreach($id in ($changes.Keys | Sort-Object)){$cmd+="${id}=$($changes[$id])"}
 return $cmd+@(Source)
}
# Only the upscaler changes other rows. Work on shallow copies, never on the source model.
function Preview-Upscaler($changes){
 $dlss="graphics/dlssIndex";$fsr="graphics/fsr2Index"
 # Use the normalized menu selection, not a dormant DLSS index left behind by FSR.
 $mode="off"
 foreach($id in @($fsr,$dlss)){
  $src=$script:baseRows[$id]
  if(!$src.present){continue}
  if(!$src.choices.Count){
   if($id -eq $dlss -and $mode -eq "fsr2"){continue}
   throw "无法识别原有超分设置，已保留当前画质。"
  }
  $code=if($changes.ContainsKey($id)){$changes[$id]}else{OriginalValue $id}
  if($code -and $code -ne "0"){
   if($mode -ne "off"){throw "请先关闭另一种超分模式。"}
   $mode=if($id -eq $dlss){"dlss"}else{"fsr2"}
  }
 }
 $switch=$changes.ContainsKey($dlss) -or $changes.ContainsKey($fsr)
 if($switch -and $mode -ne "off"){
  foreach($id in $script:forcedAA.Keys){
   if($script:baseRows[$id].choices -notcontains $script:forcedAA[$id]){throw "抗锯齿设置无法识别，已保留当前画质。"}
  }
 }
 $updated=@{}
 foreach($id in $script:linkedIds.Keys){
  $src=$script:baseRows[$id];$r=$src.PSObject.Copy()
  $r.upscaleView=$src.upscaleView.PSObject.Copy()
  if($switch){$r.upscaleView.source=$src.upscaleView.$mode}
  $r.disabled=$r.upscaleView.source.disabled
  if($switch -and $mode -ne "off" -and $script:forcedAA.ContainsKey($id)){$r.current=$script:forcedAA[$id]}
  elseif($changes.ContainsKey($id)){$r.current=$changes[$id]}
  $updated[$id]=$r
 }
 foreach($id in $updated.Keys){
  $script:previewRows[$id]=$updated[$id]
  $script:menuRows[$script:linkedIds[$id]]=$updated[$id]
 }
}
function Update-DraftRow($id){
 $item=$script:listed[$id];if(!$item){return}
 $r=$script:previewRows[$id];$display=RowDisplay $r
 $marker=if($script:pending.ContainsKey($id)){"Visible"}else{"Hidden"}
 $enabled=!$r.disabled -and !$r.upscaleView.source.disabled
 $item.Row=$r
 if($item.Display -eq $display -and $item.Marker -eq $marker -and $item.CanSelect -eq $enabled){return}
 $item.CanSelect=$enabled;$item.Adjustable=$enabled -and $r.choices.Count -gt 0
 $item.Display=$display;$item.Marker=$marker
 $box=$Rows.ItemContainerGenerator.ContainerFromItem($item)
 if($box){$box.DataContext=$null;$box.DataContext=$item}
}
function Set-Draft($key,$value){
 $next=$script:pending.Clone()
 if((OriginalValue $key) -ceq $value){$next.Remove($key)}else{$next[$key]=$value}
 $linked=$key -in "graphics/dlssIndex","graphics/fsr2Index"
 if($linked){Preview-Upscaler $next}
 $script:pending=$next
 $null=Sync-Journal
 if(($linked -and $Nav.SelectedItem -eq "可编辑") -or ($Nav.SelectedItem -eq "待保存" -and ([bool]$script:listed[$key] -ne $next.ContainsKey($key)))){FilterRows;return}
 if($linked){foreach($id in $script:linkedIds.Keys){Update-DraftRow $id}}else{Update-DraftRow $key}
 if($linked -or $Rows.SelectedItem.Row.id -eq $key){Details}
}
function SelectValue($value){
 if($script:blocked -or !$Rows.SelectedItem.CanSelect -or !$Workspace.IsEnabled){return}
 $r=$Rows.SelectedItem.Row
 if(!$r -or $script:showAll -or $r.choices -cnotcontains $value){return}
 $original=DraftValue $r;if($original -ceq $value){return}
 Set-Draft $r.id $value
 $script:past.Push([pscustomobject]@{Key=$r.id;Before=$original;After=$value});$script:future.Clear();UpdateBar
 Set-Status "提示" ("")
}
function Move-History([bool]$redo){
 if($script:blocked -or $script:showAll -or !$Workspace.IsEnabled){return}
 if($redo){$src=$script:future;$dst=$script:past;$verb="重做"}else{$src=$script:past;$dst=$script:future;$verb="撤销"}
 if(!$src.Count){return}
 $entry=$src.Peek();$key=$entry.Key;$value=if($redo){$entry.After}else{$entry.Before}
 Set-Draft $key $value;$dst.Push($src.Pop());UpdateBar
 Set-Status "提示" ("")
}
function StepValue([int]$step){
 $row=$Rows.SelectedItem.Row;if(!$row -or !$row.choices.Count){return}
 $i=[Array]::IndexOf([object[]]$row.choices,(DraftValue $row))
 $n=$row.choices.Count
 if($i -lt 0){$next=if($step -lt 0){$n-1}else{0}}
 elseif($row.slider){$next=[Math]::Max(0,[Math]::Min($n-1,$i+$step))}
 elseif($row.id -eq "video/vSync" -and $i -eq 0 -and $step -lt 0){$next=1}
 else{$next=($i+$step+$n)%$n}
 SelectValue $row.choices[$next]
}
function BeginNaming {CommitDraft "save-as"}
function CommitDraft($action){
 if($script:conflict -or !$script:revision){throw "请先重新读取来源。"}
 if($action -eq "save" -and !$script:activePlan.StartsWith("方案：")){$action="save-as"}
 $d=Core (Draft-Args "preview" $script:pending)
 $script:saveAction=$action
 $hint=if($action -eq "save-as"){"从「$script:activePlan」另存为新方案"}else{"更新「$($script:activePlan.Substring(3))」"}
 Show-Changes $d "保存修改" $hint @("draft",$action)
 if($action -eq "save-as"){
  $Naming.Visibility="Visible";[void]$DraftName.Focus();$DraftName.SelectAll()
 }
}
function Save-ReviewedDraft($action){
 if($script:conflict -or !$script:revision){throw "来源已更改，请重新读取。"}
 $cmd=@("draft",$action,$script:revision);$target=$script:activePlan
 if($action -eq "save-as"){
  $dest=$DraftName.Text.Trim();if(!$dest){throw "请填写新方案名称"};$cmd+=$dest;$target="方案："+$dest
  if($Plans.Items -contains $target){throw "已有同名方案，请换个名字"}
 }
 foreach($id in ($script:pending.Keys | Sort-Object)){$cmd+="${id}=$($script:pending[$id])"}
 $result=Core ($cmd+@(Source))
 Close-Review
 $script:pending.Clear();Clear-History;$null=Sync-Journal;$script:revision="";UpdateBar
 if($Nav.SelectedItem -eq "待保存"){$Nav.SelectedIndex=0}
 try{Reload $target;Set-Status "已完成" ("已保存到「$($target.Substring(3))」")}catch{Set-Status "需处理" ("方案已保存，请重新读取："+$_.Exception.Message)}
}
foreach($item in @("全部设置","视频","图形","高级图形","可编辑","待保存")){[void]$Nav.Items.Add($item)};$Nav.SelectedIndex=0
$script:modes=@("auto","show","hide")
$Nav.add_SelectionChanged({Guard {FilterRows}})
$Rows.add_SelectionChanged({Details})
$Search.add_TextChanged({Guard {FilterRows}})
$Clear.add_Click({Guard {$Search.Clear();[void]$Search.Focus()}})
function Update-PolicyStats {
 $shown=0;$custom=0
 foreach($entry in $script:menuRows){
  if($entry.visible){$shown++}
  if($entry.policy -ne "auto"){$custom++}
 }
 $PolicyStats.Text="显示 $shown 项    隐藏 $($script:menuRows.Count-$shown) 项"
 $Reset.IsEnabled=$custom -gt 0 -and !$script:conflict
 $Reset.Content=if($custom){"全部恢复自动 · $custom 项…"}else{"全部已设为自动"}
}
function Set-ListMode($entry,$mode){
 if(!$script:showAll -or !$entry -or $mode -notin $script:modes -or !$Workspace.IsEnabled){return}
 if($script:conflict){Set-Conflict;return}
 $Rows.SelectedItem=$entry;$row=$entry.Row
 if($row.policy -eq $mode){Focus-Row;return}
 $null=Core @("visibility","set",$row.id,$mode)
 if(!(RefreshPolicies)){return}
 $result=$script:listed[$row.id].Row
 $effect=if($result.visible){"显示"}else{"隐藏"}
 Set-Status "已完成" "已保存 · $($row.zh) 在画质列表中将$effect。"
 Focus-Row
}
function Toggle-List {
 $script:showAll=!$script:showAll
 $on=if($script:showAll){"Visible"}else{"Collapsed"}
 $off=if($script:showAll){"Collapsed"}else{"Visible"}
 $PolicyArea.Visibility=$ListFooter.Visibility=$on
 $SourceBanner.Visibility=$OptionInfo.Visibility=$Editor.Visibility=$Advice.Visibility=$GraphicsFooter.Visibility=$off
 $Manage.Content=if($script:showAll){"返回画质设置"}else{"自定义列表"}
 $ToolPanel.Visibility="Collapsed";$ToolToggle.Content="方案与工具   ▾"
 $InfoScroll.ScrollToTop();FilterRows;UpdateBar
 if(!$script:conflict){Set-Status "提示" ""}
 if($Rows.SelectedItem){Focus-Row}else{[void]$Search.Focus()}
}
$Manage.add_Click({Guard {Toggle-List}})
$DoneList.add_Click({Guard {if($script:showAll){Toggle-List}}})
$Reset.add_Click({Guard {
 if(!$script:showAll -or $script:conflict){return}
 $changed=@($script:menuRows | Where-Object {$_.policy -ne "auto"})
 if(!$changed.Count){return}
 Open-Review "恢复自动显示规则" "将清除全部 $($changed.Count) 项手动偏好，包括当前筛选之外的设置。" "" @("resetList") "仅更改本机列表，不影响游戏画质、方案和草稿。"
 Add-ReviewRow "设置" "手动选择" "恢复自动后" $true
 foreach($row in $changed){
  $was=if($row.visible){"显示"}else{"隐藏"};$after=if($row.defaultVisible){"默认显示"}else{"默认隐藏"}
  Add-ReviewRow $row.zh $was $after
 }
 $Proceed.Content="全部恢复自动"
}})
$Plans.add_SelectionChanged({
 if($script:busy){return};$target=$Plans.SelectedItem
 try{Guard {if($target -and $target -cne $script:activePlan -and (MayDiscard "切换方案")){LoadSource $target}}}
 finally{if($Plans.SelectedItem -cne $script:activePlan){$script:busy=$true;try{$Plans.SelectedItem=$script:activePlan}finally{$script:busy=$false}}}
})
$Refresh.add_Click({Guard {if(MayDiscard "重新读取"){Reload $script:activePlan}}})
$win.add_Closing({param($sender,$eventArgs)
 if(!$script:pending.Count){return}
 if($script:blocked -or !(Check-Game)){
  $eventArgs.Cancel=[Windows.MessageBox]::Show($win,"当前已暂停，退出时只保留上次暂存的内容。确定退出吗？","退出管理器","YesNo","Warning","No") -ne "Yes";return
 }
 $answer=[Windows.MessageBox]::Show($win,"下次继续编辑这 $($script:pending.Count) 项修改吗？`n`n是：保留草稿并退出`n否：放弃修改并退出`n取消：返回编辑","保留未完成的草稿","YesNoCancel","Question","Yes")
 if($answer -eq "Cancel"){$eventArgs.Cancel=$true;return}
 $keep=$script:pending;if($answer -eq "No"){$script:pending=@{}}
 if(!(Sync-Journal)){$script:pending=$keep;$eventArgs.Cancel=$true;UpdateBar;return}
})
$Save.add_Click({Guard {CommitDraft "save"}})
$SaveAs.add_Click({Guard {BeginNaming}})
$CopyPlan.add_Click({Guard {BeginNaming}})
$RevertOne.add_Click({Guard {$r=$Rows.SelectedItem.Row;SelectValue (OriginalValue $r.id)}})
$RangeInput.add_ValueChanged({
 if(!$script:filling -and $Rows.SelectedItem.Row.slider){Guard {SelectValue $Rows.SelectedItem.Row.choices[[int]$RangeInput.Value]}}
})
$Levels.add_SelectionChanged({
 if(!$script:filling -and $Levels.SelectedIndex -ge 0){Guard {SelectValue $Rows.SelectedItem.Row.choices[$Levels.SelectedIndex]}}
})
$adjustKey={param($sender,$ev)
 if($script:showAll -and $Rows.SelectedItem -and $ev.Key -in "Left","Right"){
  $ev.Handled=$true;if($ev.IsRepeat){return}
  $dir=if($ev.Key -eq "Right"){1}else{-1}
  $next=($script:modes.IndexOf($Rows.SelectedItem.Row.policy)+$dir+3)%3
  Guard {Set-ListMode $Rows.SelectedItem $script:modes[$next]};return
 }
 if(!$script:showAll -and $ev.Key -in "Left","Right"){
  $ev.Handled=$true;Guard {if($ev.Key -eq "Right"){StepValue 1}else{StepValue -1}}
 }
}
$Rows.add_PreviewKeyDown($adjustKey)
$Editor.add_PreviewKeyDown($adjustKey)
$Undo.add_Click({Guard {if(MayDiscard "恢复原值"){$script:pending.Clear();Clear-History;$null=Sync-Journal;Use-Preview $script:baseModel;FilterRows;UpdateBar;Set-Status "已完成" ("已放弃本次修改。")}}})
$DraftName.add_KeyDown({param($sender,$ev) if($ev.Key -eq "Return"){$ev.Handled=$true;$Proceed.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))}})
function Focus-Row {
 if($Rows.SelectedItem){$Rows.ScrollIntoView($Rows.SelectedItem);$Rows.UpdateLayout();$box=$Rows.ItemContainerGenerator.ContainerFromItem($Rows.SelectedItem);if($box){[void]$box.Focus()}}
}
function Show-ToolTab([bool]$game){
 $PlanPage.Visibility=if($game){"Collapsed"}else{"Visible"}
 $GamePage.Visibility=if($game){"Visible"}else{"Collapsed"}
 $PlanTab.Background=if($game){"Transparent"}else{"#863125"}
 $GameTab.Background=if($game){"#863125"}else{"Transparent"}
 $ToolsScroll.ScrollToTop()
 if(!$game){Refresh-MatchLabel;[void]$Plans.Focus()}
}
$ToolsScroll.add_SizeChanged({
 $Plans.MaxHeight=if($ToolsScroll.ActualHeight -ge 480){206}elseif($ToolsScroll.ActualHeight -ge 400){138}elseif($ToolsScroll.ActualHeight -ge 365){104}else{70}
})
$PlanTab.add_Click({Guard {Show-ToolTab $false}})
$GameTab.add_Click({Guard {Show-ToolTab $true}})
function Toggle-Tools {
 if($ToolPanel.Visibility -eq "Visible"){$ToolPanel.Visibility="Collapsed";$ToolToggle.Content="方案与工具   ▾";Focus-Row}
 else{if($script:showAll){Toggle-List};$ToolPanel.Visibility="Visible";$ToolToggle.Content="方案与工具   ▴";Show-ToolTab $false}
}
$SearchAll.add_Click({Guard {$Nav.SelectedIndex=0;[void]$Search.Focus();$Search.CaretIndex=$Search.Text.Length}})
function Search-Open {[void]$Search.Focus();$Search.SelectAll()}
function Escape-Page {
 if($Search.IsKeyboardFocusWithin -or $Clear.IsKeyboardFocusWithin){$Search.Clear();Focus-Row}
 elseif($ToolPanel.Visibility -eq "Visible"){Toggle-Tools}
 elseif($Search.Text.Length){$Search.Clear();Focus-Row}
 elseif($script:showAll){$Manage.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))}
 elseif($Nav.SelectedIndex -ne 0){$Nav.SelectedIndex=0;Focus-Row}
}
$ToolToggle.add_Click({Guard {Toggle-Tools}});$CloseTools.add_Click({Guard {Toggle-Tools}})
$Search.add_PreviewKeyDown({param($sender,$ev)
 if($ev.Key -in "Return","Down" -and [Windows.Input.Keyboard]::Modifiers -eq [Windows.Input.ModifierKeys]::None){
  $ev.Handled=$true;Guard {if($Rows.SelectedItem){Focus-Row}elseif($SearchAll.Visibility -eq "Visible"){[void]$SearchAll.Focus()}}
 }
})
$Back.add_Click({Guard {Move-History $false}});$Forward.add_Click({Guard {Move-History $true}})
$Rows.AddHandler([Windows.Controls.Button]::ClickEvent,[Windows.RoutedEventHandler]{param($sender,$e)
 $button=$e.OriginalSource
 if($script:showAll -and $button.Tag -in $script:modes){
  $e.Handled=$true;Guard {Set-ListMode $button.DataContext $button.Tag};return
 }
 if($button.Tag -in "-1","1" -and $button.DataContext -eq $Rows.SelectedItem){$e.Handled=$true;Guard {StepValue ([int]$button.Tag);Focus-Row}}
})
$win.add_ContentRendered({if(!$script:blocked){Focus-Row}})
$appInfo=Core @("version")
$script:hub=$appInfo.repository
$LocalVersion.Text="版本 "+$appInfo.version
$script:updateClient=$null
$script:checkTask=$null
$script:updateTimer=[Windows.Threading.DispatcherTimer]::new()
$script:updateTimer.Interval=[TimeSpan]::FromMilliseconds(180)
function Stop-UpdateCheck {
 $script:updateTimer.Stop()
 if($script:updateClient){$script:updateClient.Dispose()}
 $script:updateClient=$null;$script:checkTask=$null;$CheckLatest.IsEnabled=$true
}
function Show-Version([string]$tag){
 if($tag -notmatch "^v?([0-9]+[.][0-9]+[.][0-9]+)$"){throw "无效版本号"}
 $version=[version]$Matches[1]
 if($version -gt [version]$appInfo.version){$UpdateText.Text="发现新版本 $version";$SeeReleases.Content="前往下载  ↗"}
 elseif($version -eq [version]$appInfo.version){$UpdateText.Text="当前已是最新正式版。"}
 else{$UpdateText.Text="当前版本高于最新正式版 $version。"}
}
function Cannot-Check {$UpdateText.Text="暂时无法获取版本。请稍后重试，或直接查看发布记录。";Stop-UpdateCheck}
$script:updateTimer.add_Tick({
 if(!$script:checkTask -or !$script:checkTask.IsCompleted){return}
 $response=$null
 try{
  $response=$script:checkTask.GetAwaiter().GetResult()
  $location=$response.Headers.Location
  if([int]$response.StatusCode -notin 301,302,303,307,308 -or !$location){throw "未收到正式版地址"}
  $uri=[Uri]::new([Uri]($script:hub+"/releases/latest"),$location)
  $prefix=$script:hub+"/releases/tag/"
  if(!$uri.AbsoluteUri.StartsWith($prefix,[StringComparison]::Ordinal)){throw "不是本项目的版本地址"}
  Show-Version $uri.AbsoluteUri.Substring($prefix.Length)
 }catch{Cannot-Check}finally{if($response){$response.Dispose()};Stop-UpdateCheck}
})
$CheckLatest.add_Click({
 if($script:checkTask){return}
 $CheckLatest.IsEnabled=$false;$UpdateText.Text="正在查询最新版本…";$SeeReleases.Content="查看发布记录  ↗"
 try{
  Add-Type -AssemblyName System.Net.Http
  $handler=[Net.Http.HttpClientHandler]::new()
  $handler.AllowAutoRedirect=$false
  $script:updateClient=[Net.Http.HttpClient]::new($handler)
  $script:updateClient.Timeout=[TimeSpan]::FromSeconds(9)
  $script:updateClient.MaxResponseContentBufferSize=1048576
  $script:updateClient.DefaultRequestHeaders.UserAgent.ParseAdd("RDR2GM/"+$appInfo.version)
  $script:checkTask=$script:updateClient.GetAsync(($script:hub+"/releases/latest"),[Net.Http.HttpCompletionOption]::ResponseHeadersRead)
  $script:updateTimer.Start()
 }catch{Cannot-Check}
})
$win.add_Closed({Stop-UpdateCheck})
function Open-Project($suffix){
 try{Start-Process -FilePath ($script:hub+$suffix)}catch{$UpdateText.Text="请在浏览器打开："+$script:hub+$suffix}
}
$VisitRepo.add_Click({Open-Project ""})
$SeeReleases.add_Click({Open-Project "/releases/latest"})
$ReportIssue.add_Click({Open-Project "/issues"})
function Set-GoalText($button){
 foreach($entry in @($AimBalanced,$AimSpeed,$AimQuality)){$entry.Background=if($entry -eq $button){"#6B3025"}else{"Transparent"}}
 $path=$env:RDR2GM_APP.Replace("'","''")
 $PromptText.Text="请用本机荒野大镖客 2 画质管理器，按「$($button.Content)」帮我制定一套方案。先在 PowerShell 中运行 [Console]::OutputEncoding=[Text.UTF8Encoding]::new(`$false); & '$path' agent help | Out-String | ConvertFrom-Json | Select-Object -ExpandProperty guide，按返回的指南检查当前配置和可用档位。先列出建议、联动变化和取舍，等我确认再保存方案；应用到游戏或更改只读属性前另行征得我同意。不要直接改 XML。"
 $ClipInfo.Text="提示词含本机程序路径。管理器不会连接 AI 服务。"
}
foreach($entry in @($AimBalanced,$AimSpeed,$AimQuality)){$entry.add_Click({param($sender,$eventArgs) Set-GoalText $sender})}
Set-GoalText $AimBalanced
function Copy-Info([bool]$guide){
 try{
  $value=if($guide){(Core @("agent","help")).guide}else{$PromptText.Text}
  [Windows.Clipboard]::SetText($value)
  $ClipInfo.Text=if($guide){"CLI 指南已复制。"}else{"提示词已复制，粘贴给你的 AI 助手即可。"}
 }catch{$ClipInfo.Text="剪贴板暂时不可用，请稍后重试。"}
}
$CopyPrompt.add_Click({Copy-Info $false})
$CopyCLI.add_Click({Copy-Info $true})
function Help-Tab($button){
 foreach($entry in @($GoInfo,$GoGuide,$GoAI)){$entry.Background=if($entry -eq $button){"#762419"}else{"Transparent"}}
 $InfoPage.Visibility=if($button -eq $GoInfo){"Visible"}else{"Collapsed"}
 $GuidePage.Visibility=if($button -eq $GoGuide){"Visible"}else{"Collapsed"}
 $AIPage.Visibility=if($button -eq $GoAI){"Visible"}else{"Collapsed"}
 $HelpScroll.ScrollToHome()
}
foreach($entry in @($GoInfo,$GoGuide,$GoAI)){$entry.add_Click({param($sender,$eventArgs) Help-Tab $sender})}
function Show-HelpPage {
 if($Review.Visibility -eq "Visible"){return}
 $script:oldFocus=[Windows.Input.Keyboard]::FocusedElement
 $Workspace.Visibility=$LockScreen.Visibility="Collapsed";$HelpPage.Visibility="Visible"
 Help-Tab $GoInfo;[void]$LeaveHelp.Focus()
}
function Leave-HelpPage {
 $HelpPage.Visibility="Collapsed";$Workspace.Visibility="Visible"
 if($script:blocked){$LockScreen.Visibility="Visible";[void]$Retry.Focus()}elseif($script:oldFocus){[void]$script:oldFocus.Focus()}
}
$AboutButton.add_Click({Show-HelpPage})
$HelpWhenLocked.add_Click({Show-HelpPage})
$LeaveHelp.add_Click({Leave-HelpPage})
$win.add_PreviewKeyDown({param($sender,$ev)
 if($HelpPage.Visibility -eq "Visible"){if($ev.Key -in "Escape","F1"){$ev.Handled=$true;Leave-HelpPage};return}
 if($ev.Key -eq "F1"){$ev.Handled=$true;Show-HelpPage;return}
 if($script:blocked){return}
 if($Review.Visibility -eq "Visible"){
  if($MatchArea.Visibility -eq "Visible"){
   if($ev.Key -eq "Escape" -and $MatchQuery.Text){$ev.Handled=$true;$MatchQuery.Clear();[void]$MatchQuery.Focus();return}
   if($ev.Key -eq "F" -and ([Windows.Input.Keyboard]::Modifiers -eq "Control")){$ev.Handled=$true;[void]$MatchQuery.Focus();$MatchQuery.SelectAll();return}
  }
  if($ev.Key -eq "Escape"){$ev.Handled=$true;Close-Review};return
 }
 if($ev.Key -eq "Escape"){$ev.Handled=$true;Guard {Escape-Page};return}
 if(!([Windows.Input.Keyboard]::Modifiers -band [Windows.Input.ModifierKeys]::Control)){return}
 if($ev.Key -eq "F"){$ev.Handled=$true;Guard {Search-Open};return}
 if($script:showAll){return}
 if($ev.Key -eq "S"){$ev.Handled=$true;Guard {if([Windows.Input.Keyboard]::Modifiers -band [Windows.Input.ModifierKeys]::Shift){BeginNaming}elseif($Save.IsEnabled){CommitDraft "save"}};return}
 if($ev.OriginalSource -is [Windows.Controls.Primitives.TextBoxBase]){return}
 if($ev.Key -in "Z","Y"){$ev.Handled=$true;Guard {Move-History ($ev.Key -eq "Y" -or [bool]([Windows.Input.Keyboard]::Modifiers -band [Windows.Input.ModifierKeys]::Shift))}}
})
function Reset-Differences {
 $ReviewHeader.Children.Clear();$ReviewRows.Children.Clear();$ReviewScroll.ScrollToTop()
 $HiddenRows.Visibility="Collapsed";$HiddenRows.ItemsSource=$null
 $ChangeBadge.Visibility=$EditMatch.Visibility="Collapsed"
}
function Show-ChangeCount($count){
 $ChangeCount.Text="$count 项变化";$ChangeBadge.Visibility="Visible"
}
function Add-ReviewRow($label,$old,$new,[bool]$header=$false){
 $line=[Windows.Controls.Grid]::new()
 $line.Background=if($header){"#392E24"}elseif($ReviewRows.Children.Count % 2){"#21201F"}else{"#252423"}
 foreach($width in @("4*","2*","32","2*")){$col=[Windows.Controls.ColumnDefinition]::new();$col.Width=$width;[void]$line.ColumnDefinitions.Add($col)}
 $arrow=if($header){""}else{"→"}
 $cells=@($label,$old,$arrow,$new)
 for($i=0;$i -lt 4;$i++){
  $text=[Windows.Controls.TextBlock]::new();$text.Text=$cells[$i];$text.TextWrapping="Wrap";$text.VerticalAlignment="Center"
  $text.Margin=if($i -eq 2){"0"}elseif($header){"12,8"}else{"12,10"};if($i){$text.TextAlignment="Center"}
  $text.Foreground=if($header -or $i -eq 1 -or $i -eq 2){"#C3BEB6"}elseif($i -eq 3){"#F1CC90"}else{"#F1EEE9"}
  [Windows.Controls.Grid]::SetColumn($text,$i);[void]$line.Children.Add($text)
 }
 if($header){[void]$ReviewHeader.Children.Add($line)}else{[void]$ReviewRows.Children.Add($line)}
}
function Format-Difference($delta){
 $key=[string]$delta.path;$label=$script:menuLabels[$key]
 if(!$label){$label=$key}
 $from=$delta.before.value;$to=$delta.after.value
 # These deltas are raw XML, including legacy pairs whose index alone can be misleading.
 if($key -eq "graphics/dlssIndex"){$label="NVIDIA DLSS 档位索引（原值）"}
 if($key -eq "graphics/dlssQuality"){$label="NVIDIA DLSS 质量（原值）"}
 if($null -eq $from){$from="（无）"}elseif($script:editableLabels[$key] -contains $from -and $key -ne "graphics/dlssIndex"){$from=ChoiceLabel $key $from}
 if($null -eq $to){$to="（无）"}elseif($script:editableLabels[$key] -contains $to -and $key -ne "graphics/dlssIndex"){$to=ChoiceLabel $key $to}
 Add-ReviewRow $label $from $to
}
function Close-Review {
 $HiddenRows.Visibility="Collapsed";$HiddenRows.ItemsSource=$null
 $MatchArea.Visibility="Collapsed";$MatchRows.Items.Clear()
 $DropDraft.Visibility=$DraftRows.Visibility="Collapsed";$DraftRows.Items.Clear();$script:resumeData=$null
 $CompareArea.Visibility="Collapsed"
 $returnToBackups=$Archive.Visibility -eq "Visible" -and $ReviewHeading.Text -in "恢复备份","无需恢复"
 $BinRows.Visibility="Collapsed";$BinRows.Items.Clear()
 $NotePanel.Visibility="Collapsed";$Proceed.IsEnabled=$true
 $Naming.Visibility="Collapsed";$script:writeRequest=$null;$Review.Visibility="Collapsed";$Workspace.IsEnabled=!$script:blocked
 $ReviewCard.VerticalAlignment="Center";$ReviewCard.MaxHeight=650
 if($ToolPanel.Visibility -ne "Visible"){Focus-Row;return}
 if($returnToBackups){
  [void]$Backups.Focus();$Backups.ScrollIntoView($Backups.SelectedItem);$Archive.BringIntoView()
 }elseif($GamePage.Visibility -eq "Visible"){[void]$GameTab.Focus()}else{[void]$Plans.Focus()}
}
function Open-Review($heading,$hint,$body,$words=$null,$warning=""){
 $MatchArea.Visibility="Collapsed";$MatchRows.Items.Clear()
 $DropDraft.Visibility=$DraftRows.Visibility="Collapsed";$DraftRows.Items.Clear();$script:resumeData=$null
 $CompareArea.Visibility="Collapsed"
 $BinRows.Visibility="Collapsed";$BinRows.Items.Clear()
 $NotePanel.Visibility="Collapsed";$Proceed.IsEnabled=$true
 $Naming.Visibility="Collapsed";Reset-Differences;$ReviewHeading.Text=$heading;$ReviewHint.Text=$hint;$ReviewBody.Text=$body
 $script:writeRequest=$words;$ReviewWarning.Text=$warning
 if($words -and $words[0] -eq "apply" -and $script:gameApi -eq "kSettingAPI_DX12"){$ReviewWarning.Text+="`n当前使用 DX12。应用成功后直接启动游戏即可，无需在游戏内再次保存画质。"}
 $Proceed.Content="确认$heading";$Proceed.Visibility=if($words){"Visible"}else{"Collapsed"}
 $Workspace.IsEnabled=$false;$Review.Visibility="Visible";$ReviewScroll.ScrollToTop();[void]$ReviewClose.Focus()
}
$ViewHidden.add_Click({Guard {
 $fields=$script:baseModel.hiddenFields
 $body=if($fields.Count){""}else{"此来源没有隐藏参数。"}
 Open-Review "隐藏参数 · 只读" "$script:activePlan · 已读取的原值，不含草稿修改" $body
 if($fields.Count){
  $HiddenRows.ItemsSource=$fields;$HiddenRows.Visibility="Visible"
  $ChangeCount.Text="$($fields.Count) 项";$ChangeBadge.Visibility="Visible"
  [void]$ReviewScroll.Focus()
 }
}})
function Show-Changes($d,$heading,$direction,$words=$null){
 if($null -eq $d.count -or $d.count -ne $d.changes.Count){throw "差异数据不完整，请重新读取。"}
 $saving=$words -and $words[0] -eq "draft"
 $body=if($d.count){""}elseif($saving){"复制当前设置。"}else{"没有需要更改的设置。"}
 if(!$d.count -and !$saving){$words=$null}
 $warning=if($saving){"仅保存到本地方案。要更改游戏画质，请另行应用方案。"}elseif($words){"写入前会自动备份游戏配置，并保留当前只读状态。"}else{""}
 Open-Review $heading $direction $body $words $warning
 if($d.count){
  Show-ChangeCount $d.count
  if($saving){Add-ReviewRow "设置" "原值" "保存后" $true}else{Add-ReviewRow "设置" "游戏当前值" "应用后" $true}
  foreach($delta in $d.changes){Format-Difference $delta}
 }
 if($saving){$Proceed.Content="保存方案"}elseif($words){$Proceed.Content="应用到游戏"}
}
function Confirm-Write($verb,$hint){
 return [Windows.MessageBox]::Show($win,"${hint}`n`n确定要${verb}吗？", "确认操作", "YesNo", "Warning", "No") -eq "Yes"
}
function Ensure-LiveVersion {
 $snapshot=Core @("backup","list")
 if(!$script:liveRevision -or $script:liveRevision -cne $snapshot.liveRevision -or $script:liveReadonly -ne $snapshot.liveReadonly){Set-Conflict;throw "游戏配置或只读状态已变化，请重新读取。"}
 return $snapshot
}
function Backup-Label([string]$id){
 try {
  $ms=[long]$id.Substring(7,14)
  return [DateTimeOffset]::FromUnixTimeMilliseconds($ms).ToLocalTime().ToString("yyyy-MM-dd  HH:mm:ss.fff")
 }catch{return $id}
}
function Fill-Backups($list,$ids){
 $list.Items.Clear()
 foreach($id in $ids){
  $cell=[Windows.Controls.ListBoxItem]::new();$cell.Tag=$id
  $cell.Content=Backup-Label $id;$cell.ToolTip=$id
  [void]$list.Items.Add($cell)
 }
 if($list.Items.Count){$list.SelectedIndex=0;$list.ScrollIntoView($list.SelectedItem)}
}
function Review-Backup($p){
 if(!$p.backupRevision -or !$p.liveRevision -or !$p.id){throw "备份信息不完整，请刷新列表。"}
 $stamp=Backup-Label $p.id
 if($p.identical){
  Open-Review "无需恢复" "备份时间：$stamp" "备份与当前游戏配置完全一致。"
  return
 }
 $body="";$d=$p.diff
 if(!$p.currentReadable){$body="当前配置无法解析，不能逐项对比。所选备份已通过格式检查。"}
 elseif($null -eq $d.count -or $d.count -ne $d.changes.Count){throw "未能完整比较设置，请重新读取。"}
 elseif(!$d.count){$body="已识别的设置相同，但文件内容不同，例如注释、格式或其他字段。"}
 else{$body="共 $($d.count) 项设置变化"}
 $request=@("restore",$p.id,$p.liveRevision,$p.backupRevision)
 Open-Review "恢复备份" "备份时间：$stamp" $body $request "将先备份当前配置，再替换整个文件，包括图形 API、分辨率和设备设置。保留当前只读状态。"
 if($p.currentReadable -and $d.count){
  Add-ReviewRow "设置" "当前" "恢复后" $true
  foreach($delta in $d.changes){Format-Difference $delta}
 }
}
function List-Archives {
 $snapshot=Ensure-LiveVersion
 Fill-Backups $Backups $snapshot.backups
 $Archive.Visibility="Visible";Set-Status "提示" $(if($Backups.Items.Count){"按本地时间排列，最新在前。预览不会修改游戏配置。"}else{"还没有备份。点击「备份当前游戏配置」可保留一份。"})
 UpdateBar;$Archive.UpdateLayout();$Archive.BringIntoView()
}
$ReviewClose.add_Click({Close-Review})
function Refresh-MatchLabel {
 try{$null=Update-Matches}catch{$MatchLabel.Text="匹配失败 · 点击重试";$MatchPlans.ToolTip=$_.Exception.Message;if(!$script:conflict){Set-Status "需处理" ($_.Exception.Message)}}
}
function Update-Matches {
 $MatchPlans.Visibility=if($Plans.Items.Count -gt 1){"Visible"}else{"Collapsed"}
 $MatchPlans.IsEnabled=(!$script:conflict -and [bool]$script:liveRevision)
 if(!$MatchPlans.IsEnabled -or $MatchPlans.Visibility -ne "Visible"){return}
 $set=Core @("profile","matches",$script:liveRevision)
 $first=$set.items | Select-Object -First 1
 $title=if(!$first){"暂无可比较的方案"}elseif($set.matched -gt 1){"$($set.matched) 套与游戏一致"}elseif($set.matched){"一致：$($first.name)"}elseif($first.issue){"方案暂时无法比较"}else{"最接近：$($first.name) · 差 $($first.count) 项"}
 $MatchLabel.Text=$title+"  ›";$MatchPlans.ToolTip="${title}。按名称、备注查找，或按修改时间排序。"
 return $set
}
function Show-MatchDetail {
 $item=$MatchRows.SelectedItem.Tag
 if(!$item -or $MatchArea.Visibility -ne "Visible"){return}
 Reset-Differences
 if($item.issue){$ReviewBody.Text="无法比较：$($item.message)";return}
 if($null -eq $item.count -or $item.count -ne $item.changes.Count){$ReviewBody.Text="数据不完整，请重新打开。";return}
 if(!$script:pending.Count -and !$script:conflict -and $item.revision -and $Plans.Items -ccontains ("方案："+$item.name)){$EditMatch.Visibility="Visible"}
 if(!$item.count){$ReviewBody.Text="可应用的画质设置一致，无需切换。";return}
 Show-ChangeCount $item.count
 $ReviewBody.Text="「$($item.name)」应用后会改变 $($item.count) 项设置"
 Add-ReviewRow "设置" "游戏当前值" "应用后" $true
 foreach($delta in $item.changes){Format-Difference $delta}
}
$MatchRows.add_SelectionChanged({
 $selected=$MatchRows.SelectedItem
 if($selected){
  $MatchRows.UpdateLayout()
  $selected.BringIntoView()
  $MatchRows.UpdateLayout()
 }
 Show-MatchDetail
})
$EditMatch.add_Click({Guard {
 $item=$MatchRows.SelectedItem.Tag
 if($MatchArea.Visibility -ne "Visible" -or !$item.revision -or $item.issue -or $script:pending.Count -or $script:conflict){return}
 $target="方案："+$item.name
 try{
  $model=Core @("menu","--profile",$item.name)
  if($model.revision -cne $item.revision -or $model.liveRevision -cne $script:liveRevision -or $Plans.Items -cnotcontains $target){throw "方案或游戏配置已变化，请返回后重新读取。"}
  if(!(Check-Game)){return}
  Close-Review;LoadSource $target $model
  $script:busy=$true;try{$Plans.SelectedItem=$target}finally{$script:busy=$false}
  $Plans.ScrollIntoView($target);Toggle-Tools
  Set-Status "提示" ("正在编辑「$($item.name)」。游戏配置未改变。")
 }catch{$ReviewWarning.Text=$_.Exception.Message;Set-Status "需处理" ($_.Exception.Message);$EditMatch.Visibility="Collapsed"}
}})
function Filter-Matches {
 if($MatchArea.Visibility -ne "Visible"){return}
 $prior=$MatchRows.SelectedItem.Tag.name
 if(!$prior -and $script:activePlan.StartsWith("方案：")){$prior=$script:activePlan.Substring(3)}
 $query=$MatchQuery.Text.Trim()
 $tokens=@($query -split "\s+" | Where-Object {$_})
 $MatchPlaceholder.Visibility=if($MatchQuery.Text){"Collapsed"}else{"Visible"}
 $ClearMatch.Visibility=if($MatchQuery.Text){"Visible"}else{"Collapsed"}
 $MatchRows.Items.Clear();Reset-Differences
 $ordered=$script:matchItems
 if($script:matchOrder -eq "recent"){
  $ordered=$ordered | Sort-Object @{Expression={[long]$_.modifiedMs};Descending=$true},name
 }elseif($script:matchOrder -eq "title"){$ordered=$ordered | Sort-Object name}
 $keep=$null
 foreach($item in $ordered){
  $haystack="$($item.name) $($item.note)"
  $hit=$true;foreach($term in $tokens){if($haystack.IndexOf($term,[StringComparison]::OrdinalIgnoreCase) -lt 0){$hit=$false;break}}
  if(!$hit){continue}
  $state=if($item.issue){"无法比较"}elseif(!$item.count){"一致"}else{"差 $($item.count) 项"}
  $entry=[Windows.Controls.ListBoxItem]::new();$entry.Tag=$item
  $entry.Content="$state    ·    $($item.name)";if($item.note){$entry.Content+="    ·    "+$item.note};$entry.ToolTip=$entry.Content
  if(!$item.issue -and !$item.count){$entry.Foreground="#F1CC90"}
  $stamp=if($item.modifiedMs){[DateTimeOffset]::FromUnixTimeMilliseconds([long]$item.modifiedMs).ToLocalTime().ToString("yyyy-MM-dd  HH:mm")}else{""}
  $text=[Windows.Controls.TextBlock]::new();$text.Text=$entry.Content;$text.TextTrimming="CharacterEllipsis"
  $row=[Windows.Controls.DockPanel]::new();$entry.HorizontalContentAlignment="Stretch"
  if($stamp){
   $time=[Windows.Controls.TextBlock]::new();$time.Text=$stamp;$time.FontSize=12;$time.Foreground="#C8BBA7";$time.VerticalAlignment="Center";$time.Margin="12,0,0,0"
   [Windows.Controls.DockPanel]::SetDock($time,"Right");[void]$row.Children.Add($time)
   $entry.ToolTip+="`n修改于 $stamp"
  }
  [void]$row.Children.Add($text);$entry.Content=$row
  [Windows.Automation.AutomationProperties]::SetName($entry,$entry.ToolTip)
  [void]$MatchRows.Items.Add($entry)
  if($item.name -ceq $prior){$keep=$entry}
 }
 $n=$MatchRows.Items.Count;$total=$script:matchItems.Count
 $ReviewHint.Text=if($query){"找到 $n / $total 套方案。选择一套查看与游戏的差异。"}else{$script:matchSummary}
 if(!$n){$ReviewBody.Text="没有符合条件的方案。请换个关键词，或按 Esc 清空搜索。";return}
 if(!$keep){$keep=$MatchRows.Items[0]}
 $MatchRows.SelectedItem=$keep
}
function Sort-Matches($order){
 $script:matchOrder=$order
 $SortDelta.Background=if($order -eq "delta"){"#723425"}else{"Transparent"}
 $SortRecent.Background=if($order -eq "recent"){"#723425"}else{"Transparent"}
 $SortTitle.Background=if($order -eq "title"){"#723425"}else{"Transparent"}
 Filter-Matches
}
$SortDelta.add_Click({Sort-Matches "delta"})
$SortRecent.add_Click({Sort-Matches "recent"})
$SortTitle.add_Click({Sort-Matches "title"})
$MatchQuery.add_TextChanged({Filter-Matches})
$ClearMatch.add_Click({$MatchQuery.Clear();[void]$MatchQuery.Focus()})
$MatchQuery.add_PreviewKeyDown({param($sender,$e)
 if($e.Key -in "Down","Return" -and $MatchRows.SelectedItem){$e.Handled=$true;[void]$MatchRows.SelectedItem.Focus()}
})
$MatchPlans.add_Click({Guard {
 $set=Update-Matches
 if(!$set.items.Count){Set-Status "需处理" ("没有可比较的方案，请重新读取。");return}
 $summary=if($set.matched){"$($set.matched) 套一致"}elseif($set.items.Count -eq $set.unavailable){"暂无可比较的方案"}else{"没有完全一致的方案"}
 if($set.unavailable){$summary+="，$($set.unavailable) 套无法比较"}
 $script:matchItems=@($set.items);$script:matchSummary="$summary。选择方案查看与游戏的差异。"
 Open-Review "游戏画质与方案" $script:matchSummary ""
 $ReviewWarning.Text="只比较已保存方案会改变的设置，不含草稿、图形 API 和设备信息。"
 if($script:pending.Count){$ReviewWarning.Text+=" 当前有草稿，保存或放弃后可切换方案。"}
 $ReviewCard.VerticalAlignment="Stretch";$ReviewCard.MaxHeight=600
 $MatchQuery.Clear();$MatchRows.Height=34*[Math]::Min(3,$script:matchItems.Count);$MatchArea.Visibility="Visible";Sort-Matches "delta";[void]$MatchQuery.Focus()
}})
function Refresh-Comparison {
 $ref=$CompareTargets.SelectedItem
 if(!$ref -or $CompareArea.Visibility -ne "Visible"){return}
 Reset-Differences;$ReviewBody.Text=""
 $ReviewWarning.Text="这里只对比设置。应用方案时，请以应用前的预览为准。"
 try{
  $cmd=@("draft","compare",$script:revision)
  if($ref -eq "游戏当前配置"){$cmd+="live"}else{$cmd+=@("profile",$ref.Substring(3))}
  foreach($id in ($script:pending.Keys | Sort-Object)){$cmd+="${id}=$($script:pending[$id])"}
  $d=Core ($cmd+@(Source))
  if($null -eq $d.count -or $d.count -ne $d.changes.Count){throw "无法读取完整差异。"}
  if(!$d.count){$ReviewBody.Text="两边的设置相同。";return}
  Show-ChangeCount $d.count
  $right=if($script:pending.Count){"我的草稿"}else{"当前选择"}
  Add-ReviewRow "设置" "对比对象" $right $true
  foreach($delta in $d.changes){Format-Difference $delta}
 }catch{
  Reset-Differences;$ReviewBody.Text=""
  $ReviewWarning.Text="无法对比："+$_.Exception.Message
  if($script:conflict){Close-Review;Set-Conflict}
 }
}
$CompareTargets.add_SelectionChanged({if(Check-Game){Refresh-Comparison}})
$Compare.add_Click({Guard {
 $right=if($script:pending.Count){"我的草稿（基于 $script:activePlan）"}else{$script:activePlan}
 Open-Review "画质对比" "右侧：$right" ""
 $CompareTargets.Items.Clear()
 foreach($label in $Plans.Items){
  if($label -cne $script:activePlan -or $script:pending.Count){[void]$CompareTargets.Items.Add($label)}
 }
 $CompareArea.Visibility="Visible"
 $CompareTargets.SelectedIndex=0;[void]$CompareTargets.Focus()
}})
$ApplyPlan.add_Click({Guard {
 $name=$script:activePlan.Substring(3)
 $d=Core @("apply","preview",$name,$script:liveRevision,$script:revision)
 Show-Changes $d "应用方案" "将「$name」应用到游戏当前配置" @("apply",$name,$script:liveRevision,$script:revision,"keep")
}})
$Protection.add_Click({Guard {
 $action=if($script:liveReadonly){"unlock"}else{"lock"}
 $heading=if($script:liveReadonly){"解除只读"}else{"设为只读"}
 $body=if($script:liveReadonly){"游戏可以再次保存画面设置。"}else{"只读可能阻止游戏保存新的画面设置。"}
 Open-Review $heading "目标：当前游戏配置" $body @("protection",$script:liveRevision,$action) "切换只读前将自动备份当前游戏配置。"
}})
$MakeBackup.add_Click({Guard {
 $result=Core @("backup","create",$script:liveRevision)
 if(!$result.ok){throw "未能确认备份结果。"};List-Archives;Set-Status "已完成" ("已备份当前游戏配置。")
}})
$BackupList.add_Click({Guard {List-Archives}})
$Backups.add_SelectionChanged({UpdateBar})
$Restore.add_Click({Guard {
 $id=$Backups.SelectedItem.Tag;if(!$id){throw "请选择备份。"}
 $null=Ensure-LiveVersion
 Review-Backup (Core @("restore","preview",$id,$script:liveRevision))
}})
function Plan-Name([string]$name){
 $Naming.Visibility="Visible";$DraftName.Text=$name
 [void]$DraftName.Focus();$DraftName.SelectAll()
}
function Update-NoteInput {
 if($NotePanel.Visibility -ne "Visible"){return}
 $NoteCounter.Text="$($NoteInput.Text.Length) / 120"
 $Proceed.Content=if($NoteInput.Text.Trim()){"保存备注"}else{"移除备注"}
 $Proceed.IsEnabled=($NoteInput.Text.Trim() -cne $PlanNote.Text)
}
$NoteInput.add_TextChanged({Update-NoteInput})
$EditNote.add_Click({Guard {
 if($script:pending.Count -or $script:conflict -or !$script:activePlan.StartsWith("方案：")){return}
 $name=$script:activePlan.Substring(3)
 Open-Review "方案备注" "「$name」" "" @("note",$name,$script:revision) "备注保存在方案内，分享方案时会一同带上。"
 $NotePanel.Visibility="Visible";$NoteInput.Text=$PlanNote.Text;Update-NoteInput
 [void]$NoteInput.Focus();$NoteInput.CaretIndex=$NoteInput.Text.Length
}})
function Save-Note($request){
 if($script:pending.Count -or $script:activePlan -cne ("方案："+$request[1]) -or $script:revision -cne $request[2]){return}
 $value=$NoteInput.Text.Trim()
 if($value -match "[\p{Cc}\p{Zl}\p{Zp}]"){throw "请将备注写在一行内。"}
 $hex=[BitConverter]::ToString([Text.Encoding]::UTF8.GetBytes($value)).Replace("-","")
 $result=Core @("profile","note",$request[1],$request[2],"utf8:$hex")
 if(!$result.revision){throw "未能确认备注版本，请重新读取。"}
 $script:revision=$script:baseModel.revision=$result.revision
 $PlanNote.Text=$value;$script:baseModel.note=$value
 $PlanStamp.Text="修改于 "+[DateTime]::Now.ToString("yyyy-MM-dd  HH:mm")
 Close-Review;UpdateBar;[void]$EditNote.Focus()
 $done=if($value){"已保存「$($request[1])」的备注。"}else{"已移除「$($request[1])」的备注。"}
 Set-Status "已完成" $done
}
function Review-Plan([string]$action){
 if($script:pending.Count -or $script:conflict){return}
 if($action -eq "recover"){
  $items=(Core @("profile","recycled")).items
  if(!$items.Count){Open-Review "方案回收站" "只存放移走的画质方案" "回收站是空的。";return}
  Open-Review "方案回收站" "选择记录，确认恢复后的方案名称。" "" @("profile","recover") "恢复只会放回方案列表，不会改动游戏。"
  $BinRows.Visibility="Visible";$Proceed.Content="恢复方案"
  foreach($item in $items){
   $stamp=[DateTimeOffset]::FromUnixTimeMilliseconds([long]$item.time).ToLocalTime().ToString("yyyy-MM-dd HH:mm:ss")
   $cell=[Windows.Controls.ListBoxItem]::new();$cell.Tag=$item
   $cell.Content="$stamp    $($item.name)";if($item.note){$cell.Content+="    ·    "+$item.note};$cell.ToolTip=$cell.Content
   [void]$BinRows.Items.Add($cell)
  }
  $BinRows.SelectedIndex=0;[void]$BinRows.Focus();return
 }
 if(!$script:activePlan.StartsWith("方案：")){return}
 $old=$script:activePlan.Substring(3)
 $argsPlan=@("profile",$action,$old,$script:revision)
 if($action -eq "rename"){
  Open-Review "重命名方案" "当前名称：$old" "" $argsPlan "只更改方案名称，不会改动游戏。"
  $Proceed.Content="确认重命名";Plan-Name $old
 }else{
  Open-Review "移入回收站" "方案：$old" "移走后会切回「游戏当前配置」。已应用的画质保持不变。" $argsPlan "可在「方案回收站」中恢复。"
  $Proceed.Content="移入回收站"
 }
}
$BinRows.add_SelectionChanged({
 if(!$BinRows.SelectedItem){return}
 $original=$BinRows.SelectedItem.Tag.name;$candidate=$original;$i=1
 while($Plans.Items -contains ("方案："+$candidate)){
  $suffix=" 恢复$i";$candidate=$original.Substring(0,[Math]::Min($original.Length,44-$suffix.Length)).TrimEnd()+$suffix;$i++
 }
 $Naming.Visibility="Visible";$DraftName.Text=$candidate
 $ReviewWarning.Text=if($candidate -ne $original){"原名称已被使用，已建议新名称。不会覆盖现有方案。"}else{"恢复只会放回方案列表，不会改动游戏。"}
})
$RenamePlan.add_Click({Guard {Review-Plan "rename"}})
$TrashPlan.add_Click({Guard {Review-Plan "trash"}})
$OpenBin.add_Click({Guard {Review-Plan "recover"}})
function Finish-Plan($request){
 if($script:pending.Count -or $script:conflict){return}
 $op=$request[1];$target="游戏当前配置"
 if($op -eq "recover"){
  $item=$BinRows.SelectedItem.Tag;if(!$item){throw "请选择要恢复的方案。"}
  $request=@("profile","recover",$item.id,$item.revision)
 }
 if($op -ne "trash"){
  $newName=$DraftName.Text.Trim();if(!$newName){throw "请填写方案名称。"}
  $target="方案："+$newName
  if($Plans.Items -contains $target){throw "已有同名方案，请换个名字。"}
  $request+=$newName
 }
 $done=Core $request;if(!$done.ok){throw "未能确认操作结果，请重新读取。"}
 Close-Review
 try{
  Reload $target
  Set-Status "已完成" $(if($op -eq "trash"){"已移入方案回收站。游戏画质未改变。"}elseif($op -eq "recover"){"已恢复「$newName」，尚未应用到游戏。"}else{"已重命名为「$newName」。"})
 }catch{Set-Conflict;Set-Status "需处理" ("操作已完成，列表刷新失败，请重新读取。")}
}
# 每个窗口占用一份记录。只有原进程结束后，其他窗口才能认领。
$script:journalDir=Join-Path (Split-Path -Parent $env:RDR2GM_APP) "rdr2gm-data/drafts"
$script:journalPath=Join-Path $script:journalDir ("$PID-"+[guid]::NewGuid().ToString("N")+".json")
$script:resumeData=$null;$script:journalError=""
function Other-Journals {
 if(![IO.Directory]::Exists($script:journalDir)){return}
 foreach($f in (Get-ChildItem -LiteralPath $script:journalDir -File -Filter "*.json" | Sort-Object LastWriteTimeUtc -Descending)){
  if($f.Name -cnotmatch "^([0-9]{1,10})-[a-f0-9]{32}\.json$" -or ($f.Attributes -band [IO.FileAttributes]::ReparsePoint)){continue}
  $ownerId=[long]$Matches[1];if($ownerId -gt [int]::MaxValue){continue}
  try{$proc=[Diagnostics.Process]::GetProcessById([int]$ownerId);$proc.Dispose();continue}catch [ArgumentException]{}
  $f
 }
}
function Refresh-Journals {
 try{
  $n=@(Other-Journals).Count
  $ResumeDraft.Visibility=if($n){"Visible"}else{"Collapsed"};$ResumeDraft.Content="找回草稿（$n）…"
  if($n -and !$script:pending.Count){Set-Status "提示" ("发现 $n 份未完成的草稿。可在「方案与工具」中查看。")}
 }catch{Set-Status "需处理" ("暂时无法读取草稿列表："+$_.Exception.Message)}
}
function Sync-Journal {
 $script:journalError=""
 if($script:blocked -or !(Check-Game)){return $false}
 $path=$script:journalPath
 try{
  if(!$script:pending.Count){
   if([IO.File]::Exists($path)){[IO.File]::Delete($path)}
   return $true
  }
  $json=@{schema=2;source=$script:activePlan;revision=$script:revision;changes=$script:pending} | ConvertTo-Json -Compress -Depth 4
  [void][IO.Directory]::CreateDirectory($script:journalDir)
  $temp=$path+".tmp"
  try{
   [IO.File]::WriteAllText($temp,$json,[Text.UTF8Encoding]::new($false))
   if(!(Check-Game)){return $false}
   if([IO.File]::Exists($path)){[IO.File]::Replace($temp,$path,[System.Management.Automation.Language.NullString]::Value)}else{[IO.File]::Move($temp,$path)}
  }finally{if([IO.File]::Exists($temp)){[IO.File]::Delete($temp)}}
  return $true
 }catch{
  $script:journalError=$_.Exception.Message
  Set-Status "需处理" $(if($script:pending.Count){"草稿暂存失败，请及时另存方案。"}else{"旧草稿未清理，请核对恢复列表。"})
  return $false
 }
}
function Read-Journal($f){
 $f.Refresh();if(!$f.Exists -or $f.Length -gt 65536){throw "记录已移走或大小异常。"}
 $raw=[IO.File]::ReadAllText($f.FullName);$item=$raw|ConvertFrom-Json
 if($item.schema -notin 1,2 -or !$item.revision -or $item.source -isnot [string] -or !$item.changes){throw "草稿格式无法识别。"}
 # Translate pre-0.24 DLSS choice numbers in memory only; preserve the journal on disk.
 if($item.schema -eq 1){
  $choice=$item.changes.PSObject.Properties["graphics/dlssIndex"]
  if($null -ne $choice){
   $legacy=@{"0"="0";"2"="3";"3"="4";"4"="5";"5"="6"}
   if($choice.Value -isnot [string] -or !$legacy.ContainsKey($choice.Value)){throw "无法识别旧版 DLSS 档位，草稿已保留。"}
   $choice.Value=$legacy[$choice.Value]
  }
 }
 $item
}
function Journal-Preview($file){
 $item=Read-Journal $file;$target=$item.source
 if($Plans.Items -cnotcontains $target){throw "原方案不存在或已改名。请先恢复原方案并重新读取。"}
 $src=@();if($target.StartsWith("方案：")){$src=@("--profile",$target.Substring(3))}
 $model=Core (@("menu")+$src)
 if($item.revision -cne $model.revision){throw "原配置已变化，无法直接恢复。这份草稿已保留。"}
 $pending=@{};$argsModel=@("draft","model",$model.revision)
 foreach($p in ($item.changes.PSObject.Properties | Sort-Object Name)){
  if($p.Name -cnotmatch "^[a-zA-Z0-9_]+/[a-zA-Z0-9_]+$" -or $p.Value -isnot [string] -or $p.Value -cnotmatch "^[a-zA-Z0-9_.+-]{1,100}$" -or $pending.Count -ge 128){throw "无法识别草稿中的设置。"}
  $pending[$p.Name]=$p.Value;$argsModel+="$($p.Name)=$($p.Value)"
 }
 if(!$pending.Count){throw "这份草稿没有修改。"}
 $preview=Core ($argsModel+$src)
 if(!$preview.diff.count -or $preview.diff.count -ne $preview.diff.changes.Count){throw "未找到有效改动。"}
 return @{source=$target;model=$model;preview=$preview;pending=$pending;file=$file;stamp=$file.LastWriteTimeUtc.Ticks}
}
$DraftRows.add_SelectionChanged({
 $script:resumeData=$null
 if(!$DraftRows.SelectedItem -or $DraftRows.Visibility -ne "Visible"){return}
 $Proceed.Visibility="Collapsed";Reset-Differences;$ReviewBody.Text=""
 if(!(Check-Game)){return}
 try{
  $draft=Journal-Preview $DraftRows.SelectedItem.Tag
  $ReviewBody.Text="共 $($draft.preview.diff.count) 项变化"
  Add-ReviewRow "设置" "原值" "草稿" $true
  foreach($delta in $draft.preview.diff.changes){Format-Difference $delta}
  $ReviewWarning.Text="只恢复到编辑区。保存方案或应用到游戏仍需单独确认。"
  $script:resumeData=$draft;$Proceed.Visibility="Visible"
 }catch{$ReviewWarning.Text=$_.Exception.Message}
})
$ResumeDraft.add_Click({Guard {
 if($script:pending.Count -or $script:conflict){return}
 $files=@(Other-Journals);if(!$files.Count){Refresh-Journals;Set-Status "提示" ("没有待恢复的草稿。");return}
 Open-Review "找回草稿" "选择上次编辑的记录，核对改动后继续。" "" @("resume")
 $Proceed.Content="继续编辑";$Proceed.Visibility="Collapsed";$DropDraft.Visibility=$DraftRows.Visibility="Visible"
 foreach($f in $files){
  try{$label=(Read-Journal $f).source}catch{$label="无法读取的草稿"}
  $cell=[Windows.Controls.ListBoxItem]::new();$cell.Tag=$f
  $cell.Content=$f.LastWriteTime.ToString("yyyy-MM-dd  HH:mm:ss")+"    "+$label;$cell.ToolTip=$cell.Content
  [void]$DraftRows.Items.Add($cell)
 }
 $DraftRows.SelectedIndex=0;[void]$DraftRows.Focus()
}})
$DropDraft.add_Click({Guard {
 $f=$DraftRows.SelectedItem.Tag;if(!$f){return}
 if([Windows.MessageBox]::Show($win,"放弃「$($DraftRows.SelectedItem.Content)」？此操作只移除这份草稿，不能撤销。","放弃草稿","YesNo","Warning","No") -ne "Yes"){return}
 try{
  if(!(Check-Game)){return}
  [IO.File]::Delete($f.FullName);Close-Review;Set-Status "已完成" ("已放弃所选草稿。");Refresh-Journals
 }catch{$ReviewWarning.Text=$_.Exception.Message}
}})
function Resume-Journal {
 $old=$script:resumeData;if(!$old -or $script:pending.Count){return}
 $new=Journal-Preview $old.file
 if($old.stamp -ne $new.stamp -or $old.source -cne $new.source -or $old.model.revision -cne $new.model.revision){throw "草稿有变化，请重新预览。"}
 if(!(Check-Game)){return}
 [IO.File]::Move($new.file.FullName,$script:journalPath)
 Close-Review;LoadSource $new.source $new.model
 $script:busy=$true;try{$Plans.SelectedItem=$new.source}finally{$script:busy=$false}
 $script:pending=$new.pending;Use-Preview $new.preview
 foreach($id in ($new.pending.Keys | Sort-Object)){$script:past.Push([pscustomobject]@{Key=$id;Before=(OriginalValue $id);After=$new.pending[$id]})}
 $Search.Clear();$Nav.SelectedItem="待保存";FilterRows;UpdateBar;Refresh-Journals
 Set-Status "已完成" ("已找回草稿。可继续调整，或按 Ctrl+S 保存方案。")
}
$Proceed.add_Click({Guard {
 $words=$script:writeRequest;$verb=$ReviewHeading.Text
 if(!$words -or $script:conflict){return}
 if($words[0] -eq "resetList"){
  try{$null=Core @("visibility","reset")}catch{$ReviewWarning.Text=$_.Exception.Message;return}
  Close-Review
  if(RefreshPolicies){Set-Status "已完成" "已恢复自动显示规则。";Focus-Row}
  return
 }
 if($words[0] -eq "note"){
  try{Save-Note $words}catch{$ReviewWarning.Text=$_.Exception.Message;if($script:conflict){Close-Review;Set-Conflict}}
  return
 }
 if($words[0] -eq "resume"){try{Resume-Journal}catch{$Proceed.Visibility="Collapsed";$ReviewWarning.Text=$_.Exception.Message};return}
 if($words[0] -eq "profile"){
  try{Finish-Plan $words}catch{$ReviewWarning.Text=$_.Exception.Message;if($script:conflict){Close-Review;Set-Conflict}}
  return
 }
 if($words[0] -eq "draft"){
  try{Save-ReviewedDraft $words[1]}catch{$ReviewWarning.Text=$_.Exception.Message;if($script:conflict){Close-Review;Set-Conflict}}
  return
 }
 if($script:pending.Count){return}
 if(!(Confirm-Write $verb ($ReviewHint.Text+"`n"+$ReviewWarning.Text))){return}
 if($script:blocked -or !(Check-Game)){return}
 Close-Review;$null=Ensure-LiveVersion
 if($words[0] -eq "protection"){
  $copy=Core @("backup","create",$script:liveRevision)
  if(!$copy.ok){throw "未能确认备份结果，已取消只读切换。"}
  if(!(Check-Game)){return}
 }
 $result=Core $words;if(!$result.ok){throw "操作结果未知，请重新读取。"}
 try{Reload $script:activePlan;Set-Status "已完成" $(if($words[0] -eq "apply" -and $script:gameApi -eq "kSettingAPI_DX12"){"已应用。直接启动游戏即可，无需在 DX12 菜单再次保存。"}else{"${verb}成功，已重新读取配置。"})}catch{Set-Conflict;Set-Status "需处理" ("${verb}成功，请手动重新读取："+$_.Exception.Message)}
}})
$Rescue.add_Click({
 if(!$RescueList.SelectedItem -or !(Check-Game)){return}
 $id=$RescueList.SelectedItem.Tag
 try{
  $p=Core @("restore","preview",$id,$script:rescueRevision)
  if(!$p.backupRevision -or $p.identical -or $p.currentReadable){throw "配置状态已变化，请重新检测。"}
  if(!(Confirm-Write "恢复备份" "所选备份：$(Backup-Label $id)（$($p.backupBytes) 字节）`n当前配置无法逐项比较。将保留损坏的原件，再用这份已通过格式检查的备份替换整个配置。")){return}
  if($Recovery.Visibility -ne "Visible" -or !(Check-Game)){return}
  $result=Core @("restore",$id,$p.liveRevision,$p.backupRevision);if(!$result.ok){throw "未能确认恢复结果。"}
  Start-Manager
 }catch{Pause-App $_.Exception.Message}
})

function Start-Manager {
 $Workspace.IsEnabled=$false;$script:blocked=$true
 try {
  $words=@("workspace")
  if($RootArea.Visibility -eq "Visible" -and $RootPath.Text.Trim()){
   $chosen=$RootPath.Text.Trim().Trim([char]34)
   if($chosen.Length -gt 3){$chosen=$chosen.TrimEnd([char]92,[char]47)}
   $words+=$chosen
  }
  $ready=Core $words
  $script:gameApi=$ready.model.gameApi
  if($ready.issue){
   Pause-App $ready.message
   if($ready.issue -eq "SETTINGS_INVALID"){
    $snapshot=Core @("backup","list")
    Fill-Backups $RescueList $snapshot.backups
    if($RescueList.Items.Count -and $snapshot.liveRevision){
     $script:rescueRevision=$snapshot.liveRevision;$Recovery.Visibility="Visible"
     $LockText.Text+="`n可选择下方备份恢复配置，最新备份在前。"
    }
   }
   if($ready.issue -eq "GAME_NOT_FOUND"){
    $LockHeading.Text="未找到《荒野大镖客 2》";$RootArea.Visibility="Visible";$Retry.Content="验证目录并重新检测"
   }else{
    $LockHeading.Text=if($ready.issue -eq "SETTINGS_MISSING"){"需要先生成画面设置"}else{"无法读取画面设置"}
    if($RootPath.Text){$RootArea.Visibility="Visible"}
   }
   return
  }
  if(!(Check-Game)){return}
  $catalog=$ready
  foreach($field in $catalog.fields){$names[$field.path]=$field.en;$script:menuLabels[$field.path]=$field.zh}
  foreach($item in $catalog.menu){$script:menuLabels[$item.id]=$item.zh}
  if(!$script:pending.Count -and !$script:past.Count -and !$script:future.Count){Reload $script:activePlan $ready}else{
   $fresh=if($script:activePlan.StartsWith("方案：")){Core (@("menu")+@(Source))}else{$ready.model}
   if($fresh.revision -cne $script:revision -or $fresh.liveRevision -cne $script:liveRevision -or $fresh.liveReadonly -ne $script:liveReadonly){Set-Conflict}else{Set-Status "已完成" ("已解锁，未保存的修改已保留。")}
  }
  if(!(Check-Game)){return}
  $RootArea.Visibility="Collapsed";$RootPath.Clear();$LockScreen.Visibility="Collapsed"
  $script:blocked=$false;$Workspace.IsEnabled=$true;$Recovery.Visibility="Collapsed"
  Refresh-Journals
 } catch {Pause-App $_.Exception.Message}
}
$Retry.add_Click({Start-Manager})
$RootPath.add_KeyDown({param($sender,$ev) if($ev.Key -eq "Return"){$ev.Handled=$true;Start-Manager}})
$watch=[Windows.Threading.DispatcherTimer]::new();$watch.Interval=[TimeSpan]::FromSeconds(1);$watch.add_Tick({if(!$script:blocked -or $RootArea.Visibility -eq "Visible" -or $Recovery.Visibility -eq "Visible"){$null=Check-Game}})
UpdateBar;$PolicyArea.Visibility="Collapsed";Set-Status "提示" ("");$names=@{}
$script:menuLabels=@{};$script:editableLabels=@{}
Start-Manager
function Test-Interaction {
 $Nav.SelectedIndex=2;$Rows.SelectedItem=$script:listed["graphics/textureQuality"]
 $r=$Rows.SelectedItem.Row
 if(!$r -or !$r.choices.Count){throw "texture missing"}
 $i=[array]::IndexOf([object[]]$r.choices,(DraftValue $r));$dir=if($i){-1}else{1}
 $box=$Rows.ItemContainerGenerator.ContainerFromItem($Rows.SelectedItem)
 $frame=$box.Template.FindName("ItemFrame",$box)
 $part=if($dir -gt 0){"NextArrow"}else{"PrevArrow"}
 $btn=$box.Template.FindName($part,$box)
 $label=$box.Template.FindName("RowLabel",$box);$value=$box.Template.FindName("RowValue",$box)
 $x=$label.TranslatePoint([Windows.Point]::new(0,0),$frame).X
 $vx=$value.TranslatePoint([Windows.Point]::new(0,0),$frame).X
 $Rows.SelectedIndex=0;$Rows.UpdateLayout()
 if($value.TranslatePoint([Windows.Point]::new(0,0),$frame).X -ne $vx){throw "value moved"}
 $Rows.SelectedItem=$script:listed[$r.id];$Rows.UpdateLayout()
 if(!$btn -or $btn.Visibility -ne "Visible"){throw "arrow not visible"}
 $btn.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
 $Rows.UpdateLayout()
 if($script:pending.Count -ne 1 -or $Rows.SelectedItem.Display -match "→" -or $Rows.SelectedItem.Label -ne $r.zh -or $label.TranslatePoint([Windows.Point]::new(0,0),$frame).X -ne $x -or (DraftValue $r) -ne $r.choices[$i+$dir] -or $value.Text -ne $Rows.SelectedItem.Display){throw ("arrow value: "+$Notice.Text)}
 Render-Sample 1280 800 ($env:RDR2GM_SAMPLES+"-change")
 $priorHeight=$Rows.ActualHeight;$Search.Text="贴图 texture"
 if($Rows.Items.Count -ne 1 -or $SearchAll.Visibility -ne "Collapsed" -or $Rows.SelectedItem.Row.id -ne $r.id){throw "multi-word search"}
 Render-Sample 1280 800 ($env:RDR2GM_SAMPLES+"-result")
 if($Rows.ActualHeight -ne $priorHeight){throw "search shifted rows"}
 $Nav.SelectedItem="待保存"
 if(!$Search.Text -or $Rows.SelectedItem.Row.id -ne $r.id){throw "pending search"}
 $Nav.SelectedItem="视频"
 if($Rows.Items.Count -or $Levels.Visibility -ne "Collapsed" -or $RangeArea.Visibility -ne "Collapsed" -or $SearchAll.Visibility -ne "Visible"){throw "search scope"}
 Render-Sample 880 550 ($env:RDR2GM_SAMPLES+"-scope")
 $SearchAll.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
 if($Nav.SelectedIndex -ne 0 -or $Rows.SelectedItem.Row.id -ne $r.id){throw "expand search"}
 $Search.Text="xyz-no-match-123"
 if($Rows.Items.Count -or $SearchAll.Visibility -ne "Collapsed"){throw "empty search"}
 Escape-Page
 if($Search.Text -or $Rows.SelectedItem.Row.id -ne $r.id -or $script:pending.Count -ne 1 -or $script:past.Count -ne 1){throw "search lost selection or draft"}
 $Nav.SelectedIndex=2;Write-Output "search and draft OK"
 Show-HelpPage
 Render-Sample 1024 660 ($env:RDR2GM_SAMPLES+"-info")
 Help-Tab $GoGuide;Render-Sample 880 550 ($env:RDR2GM_SAMPLES+"-guide")
 Help-Tab $GoAI;Set-GoalText $AimSpeed
 Render-Sample 1024 660 ($env:RDR2GM_SAMPLES+"-agent")
 if(!$PromptText.Text.Contains("流畅优先") -or !(Core @("agent","help")).guide.Contains("apply preview")){throw "agent guide"}
 if(!$script:appIdSet -or !$win.Icon -or $win.Icon.PixelWidth -lt 16){throw "desktop identity or icon missing"}
 $originalApi=$script:gameApi
 try {
  $script:gameApi="kSettingAPI_DX12"
  Open-Review "完整配置对比" "方案 → 游戏" "只读对比"
  if($script:writeRequest -or $ReviewWarning.Text){throw "comparison must stay read-only"}
  Close-Review
  foreach($testApi in @("kSettingAPI_DX12","kSettingAPI_Vulkan")){
   $script:gameApi=$testApi
   Open-Review "应用方案" "游戏当前值 → 应用后" "示例" @("apply") "备份"
   if($ReviewWarning.Text.Contains("DX12") -ne ($testApi -eq "kSettingAPI_DX12")){throw "wrong API tip"}
   Close-Review
  }
 } finally { $script:gameApi=$originalApi }
 $hwnd=[Windows.Interop.WindowInteropHelper]::new($win).EnsureHandle()
 foreach($kind in @(0,1)){
  $hicon=[Rdr2GM.Shell]::SendMessage($hwnd,0x007F,[IntPtr]$kind,[IntPtr]::Zero)
  if($hicon -eq [IntPtr]::Zero){throw "window icon missing: $kind"}
 }
 Write-Output "window icons, comparison and DX12/Vulkan OK"
 if($env:RDR2GM_CHECK_RELEASE -eq "1"){
  $CheckLatest.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
  if(!$script:checkTask){throw $UpdateText.Text}
  $frameUpdate=[Windows.Threading.DispatcherFrame]::new()
  $deadline=[Diagnostics.Stopwatch]::StartNew()
  $checkEnd=[Windows.Threading.DispatcherTimer]::new()
  $checkEnd.Interval=[TimeSpan]::FromMilliseconds(120)
  $checkEnd.add_Tick({if(!$script:checkTask -or $deadline.Elapsed.TotalSeconds -gt 12){$frameUpdate.Continue=$false}})
  $checkEnd.Start()
  try{[Windows.Threading.Dispatcher]::PushFrame($frameUpdate)}finally{$checkEnd.Stop()}
  if(!$CheckLatest.IsEnabled -or $UpdateText.Text -notmatch "^(当前已是最新正式版|当前版本高于最新正式版|发现新版本)"){throw $UpdateText.Text}
  Write-Output ("release page: "+$UpdateText.Text)
 }
 $testVersion=[version]$appInfo.version
 $nextVersion="v$($testVersion.Major).$($testVersion.Minor+1).0"
 Show-Version $nextVersion;if(!$UpdateText.Text.Contains($nextVersion.Substring(1))){throw "version ordering"}
 Show-Version ("v"+$appInfo.version);if(!$UpdateText.Text.Contains("最新正式版")){throw "current release"}
 Leave-HelpPage
 if($script:pending.Count -ne 1 -or $Workspace.Visibility -ne "Visible"){throw "help reset draft"}
 $ViewHidden.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
 Render-Sample 880 550 ($env:RDR2GM_SAMPLES+"-hidden")
 if($Review.Visibility -ne "Visible" -or $script:writeRequest -or $Proceed.Visibility -ne "Collapsed" -or $HiddenRows.Items.Count -ne $script:baseModel.hiddenFields.Count){throw "hidden fields review"}
 if($HiddenRows.Items.Count -and ($ReviewScroll.ViewportHeight -le 0 -or $ReviewClose.ActualHeight -le 0)){throw "hidden fields layout"}
 Close-Review
 if($script:pending.Count -ne 1 -or !$Workspace.IsEnabled){throw "hidden fields lost draft"}
 $Nav.SelectedIndex=1;$Rows.SelectedItem=($Rows.Items | Where-Object Adjustable | Select-Object -First 1)
 $other=$Rows.SelectedItem.Row
 if(!$other){throw "missing editable video row"}
 $different=$other.choices | Where-Object {$_ -ne (DraftValue $other)} | Select-Object -First 1
 SelectValue $different
 if($script:pending.Count -ne 2){throw "cross category"}
 $Nav.SelectedIndex=5
 if($Rows.Items.Count -ne 2 -or $Rows.Items[0].Display -match "→"){throw "draft display"}
 BeginNaming
 if($Workspace.IsEnabled -or $ReviewHeader.Children.Count -ne 1 -or $ReviewRows.Children.Count -ne 2 -or $ChangeCount.Text -ne "2 项变化" -or $Naming.Visibility -ne "Visible"){throw "review failed"}
 Render-Sample 1024 660 ($env:RDR2GM_SAMPLES+"-save")
 Close-Review
 if($script:pending.Count -ne 2 -or !$Workspace.IsEnabled){throw "review lost draft"}
 Move-History $false;Move-History $false
 if($Rows.Items.Count -or $script:pending.Count -or !$Forward.IsEnabled){throw "undo"}
 Move-History $true;Move-History $true
 if($Rows.Items.Count -ne 2 -or $script:pending[$other.id] -ne $different){throw "redo"}
 Move-History $false;$Nav.SelectedIndex=2;$Rows.SelectedItem=$script:listed[$r.id]
 StepValue (-$dir)
 if($script:pending.Count -or $script:future.Count){throw "branch"}
 $watchTime=[Diagnostics.Stopwatch]::StartNew()
 for($i=0;$i -lt 25;$i++){StepValue $dir;StepValue (-$dir)}
 $watchTime.Stop();Write-Output ("50 edits ms: "+$watchTime.ElapsedMilliseconds)
 if($script:pending.Count -or $script:past.Count -ne 52){throw "repeat"}
 Clear-History;$Nav.SelectedIndex=1;$Rows.SelectedItem=$script:listed["video/vSync"]
 $sync=$Rows.SelectedItem.Row;$start=DraftValue $sync
 if($sync.id -eq "video/vSync"){
  SelectValue "0"
  foreach($expected in @("1","2","0")){StepValue 1;if((DraftValue $sync) -ne $expected){throw "vSync cycle"}}
  StepValue -1;if((DraftValue $sync) -ne "1"){throw "vSync left"};SelectValue $start
 }
 $Nav.SelectedIndex=0;$dlssRow=$script:listed["graphics/dlssIndex"]
 if($dlssRow.Adjustable){
  $Rows.SelectedItem=$dlssRow;$start=DraftValue $dlssRow.Row
  if(($dlssRow.Row.choices -join ",") -ne "0,1,2,3,4,5,6" -or ($Levels.Items -join ",") -ne "关闭,自动,超高质量,质量,平衡,性能,超高性能"){throw "DLSS choices"}
  SelectValue "0"
  foreach($expected in @("1","2","3","4","5","6","0")){
   StepValue 1
   if((DraftValue $dlssRow.Row) -ne $expected -or $dlssRow.Display -ne $Levels.Items[[int]$expected]){throw "DLSS preview: $expected"}
  }
  SelectValue $start
  if($script:pending.Count){throw "DLSS revert"}
 }
 Clear-History;UpdateBar;$Nav.SelectedIndex=0
 Write-Output "arrow, undo, redo, branch OK"
}
function Render-Sample([int]$width,[int]$height,$suffix){
 $CanvasRoot.Measure([Windows.Size]::new($width,$height));$CanvasRoot.Arrange([Windows.Rect]::new(0,0,$width,$height));$CanvasRoot.UpdateLayout()
 $image=[Windows.Media.Imaging.RenderTargetBitmap]::new($width,$height,96,96,[Windows.Media.PixelFormats]::Pbgra32);$image.Render($CanvasRoot)
 $enc=[Windows.Media.Imaging.PngBitmapEncoder]::new();$enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($image))
 $file=[IO.File]::Open((Join-Path (Split-Path $env:RDR2GM_APP) ("menu-"+$suffix+".png")),"CreateNew","Write");try{$enc.Save($file)}finally{$file.Dispose()}
}
if($env:RDR2GM_TEST_MODE -eq "render" -and $env:RDR2GM_SAMPLES -match "^[a-z0-9]{1,10}$"){
 if($script:blocked){throw ("启动失败："+$LockText.Text+" / "+$Notice.Text+" / "+($Error | Select-Object -First 2 | ForEach-Object { $_.Exception.Message + $_.InvocationInfo.PositionMessage } | Out-String))}
 $Nav.SelectedIndex=2;$Rows.SelectedIndex=1
 Render-Sample 1280 800 ($env:RDR2GM_SAMPLES+"-wide")
 Test-Interaction
 $Nav.SelectedIndex=3;$Rows.SelectedIndex=5
 Render-Sample 880 550 ($env:RDR2GM_SAMPLES+"-small")
 $Nav.SelectedIndex=0
}
if($env:RDR2GM_TEST_MODE -eq "render"){
 if($script:blocked){throw $LockText.Text};if(!$Rows.Items.Count){throw $Notice.Text}
 $Nav.SelectedIndex=4;if($Rows.Items.Count -ne @($script:menuRows | Where-Object {$_.choices.Count -and $_.visible -and !$_.disabled -and !$_.upscaleView.source.disabled}).Count){throw "editable filter"}
 $Nav.SelectedIndex=0;$Search.Text="DLSS";Write-Output $Rows.Items.Count;$Search.Clear()
 $testItem=$script:menuRows | Where-Object {$_.visible -and $_.choices.Count} | Select-Object -First 1
 if($testItem){$script:pending[$testItem.id]=($testItem.choices | Where-Object {$_ -ne $testItem.raw.($testItem.id)} | Select-Object -First 1)}
 $beforeView=$script:pending | ConvertTo-Json -Compress
 $win.Measure([Windows.Size]::new(1190,770));$win.Arrange([Windows.Rect]::new(0,0,1190,770));$win.UpdateLayout()
 foreach($listEntry in $Rows.Items){if(!$listEntry.CanSelect -and $listEntry.Adjustable){throw "disabled editor"}}
 $checkedCount=0
 foreach($entry in @($script:menuRows | Where-Object {$_.visible -and $_.upscaleView.source.disabled})){
  $Search.Text=$entry.zh
  $matching=$Rows.Items | Where-Object {$_.Row.id -eq $entry.id} | Select-Object -First 1
  if(!$matching){throw "missing row"}
  $Rows.Measure([Windows.Size]::new(580,420))
  $Rows.Arrange([Windows.Rect]::new(0,0,580,420))
  $Rows.UpdateLayout()
  $container=$Rows.ItemContainerGenerator.ContainerFromItem($matching)
  if(!$container -or $container.IsEnabled -or $container.IsSelected -or $container.Focus()){throw ("disabled container: "+$entry.zh)}
  $checkedCount++
 }
 $Search.Clear();Write-Output "disabled containers: $checkedCount"
 if(!$Workspace.IsEnabled -or ($script:pending | ConvertTo-Json -Compress) -ne $beforeView){throw "draft changed"}
 $script:pending.Clear();Clear-History;Write-Output "preview OK";$win.Close();exit 0
}
$watch.Start();try{[void]$win.ShowDialog()}finally{$watch.Stop()}
