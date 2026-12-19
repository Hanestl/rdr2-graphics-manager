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
'@
try {
 Add-Type -Namespace Rdr2GM -Name Shell -MemberDefinition $shellApi
 $script:appIdSet=([Rdr2GM.Shell]::SetCurrentProcessExplicitAppUserModelID("Hanestl.RDR2GM.Desktop") -eq 0)
} catch {$script:appIdSet=$false}
[xml]$layout=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="荒野大镖客 2 · 画质管理器" Background="#0D0D0D" Foreground="#F0EEE9" Width="1280" Height="810" MinWidth="900" MinHeight="590" WindowStartupLocation="CenterScreen" FontFamily="Microsoft YaHei UI" FontSize="14" UseLayoutRounding="True" TextOptions.TextFormattingMode="Display">
<Window.Resources>
<FontFamily x:Key="ink">Georgia, SimSun, Microsoft YaHei UI</FontFamily>
<Style TargetType="Button"><Setter Property="Foreground" Value="#F4F1EB"/><Setter Property="Background" Value="Transparent"/><Setter Property="Padding" Value="10,7"/><Setter Property="Cursor" Value="Hand"/><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button"><Border x:Name="b" Background="{TemplateBinding Background}" Padding="{TemplateBinding Padding}"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border><ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#922820"/></Trigger><Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="Background" Value="#8C261F"/></Trigger><Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.38"/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>
<Style TargetType="TextBox"><Setter Property="Background" Value="#1C1C1C"/><Setter Property="Foreground" Value="White"/><Setter Property="CaretBrush" Value="White"/><Setter Property="BorderBrush" Value="#56534B"/><Setter Property="Padding" Value="9,6"/></Style>
<Style TargetType="ListBox"><Setter Property="Background" Value="Transparent"/><Setter Property="Foreground" Value="#F0EDE7"/><Setter Property="BorderThickness" Value="0"/><Setter Property="ScrollViewer.HorizontalScrollBarVisibility" Value="Disabled"/></Style>
<Style TargetType="ListBoxItem"><Setter Property="Padding" Value="9,6"/><Setter Property="HorizontalContentAlignment" Value="Stretch"/><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBoxItem"><Border x:Name="r" BorderBrush="Transparent" BorderThickness="0,0,0,2" Padding="{TemplateBinding Padding}" Background="Transparent"><ContentPresenter/></Border><ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="r" Property="Background" Value="#282828"/></Trigger><Trigger Property="IsSelected" Value="True"><Setter TargetName="r" Property="BorderBrush" Value="#DC3428"/><Setter TargetName="r" Property="Background" Value="#272323"/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>
<Style x:Key="hint" TargetType="TextBlock"><Setter Property="Foreground" Value="#C4C1BC"/><Setter Property="TextWrapping" Value="Wrap"/><Setter Property="FontSize" Value="14"/><Setter Property="LineHeight" Value="22"/></Style>
<Style x:Key="arrow" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}"><Setter Property="Padding" Value="8,6"/><Setter Property="Width" Value="33"/><Setter Property="Focusable" Value="False"/><Setter Property="Visibility" Value="Hidden"/><Style.Triggers><MultiDataTrigger><MultiDataTrigger.Conditions><Condition Binding="{Binding IsSelected, RelativeSource={RelativeSource AncestorType=ListBoxItem}}" Value="True"/><Condition Binding="{Binding Adjustable}" Value="True"/></MultiDataTrigger.Conditions><Setter Property="Visibility" Value="Visible"/></MultiDataTrigger></Style.Triggers></Style>
<Style TargetType="ScrollBar"><Setter Property="Width" Value="5"/><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ScrollBar"><Grid Background="#212120"><Track Maximum="{TemplateBinding Maximum}" Minimum="{TemplateBinding Minimum}" ViewportSize="{TemplateBinding ViewportSize}" Value="{Binding Value, RelativeSource={RelativeSource TemplatedParent}, Mode=TwoWay}" x:Name="PART_Track" IsDirectionReversed="True" Orientation="Vertical"><Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb"><Border Background="#D9D7D1"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track></Grid></ControlTemplate></Setter.Value></Setter></Style>
</Window.Resources>
<Grid Name="CanvasRoot"><Grid.Background><LinearGradientBrush StartPoint="0,0" EndPoint="1,0.6"><GradientStop Color="#191817" Offset="0"/><GradientStop Color="#0A0A0A" Offset="0.52"/><GradientStop Color="#101010" Offset="1"/></LinearGradientBrush></Grid.Background>
<Grid Name="Workspace" Margin="32,20,28,14"><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
<DockPanel Margin="0,0,0,18"><Button DockPanel.Dock="Right" Name="AboutButton" Content="关于与帮助" ToolTip="F1"/><Button DockPanel.Dock="Right" Name="ToolToggle" Content="方案与工具   ▾"/><Button DockPanel.Dock="Right" Name="Manage" Content="自定义列表"/><TextBlock Text="画质设置" FontFamily="{StaticResource ink}" FontSize="32" FontWeight="Bold" VerticalAlignment="Center"/></DockPanel>
<Grid Grid.Row="1"><Grid.ColumnDefinitions><ColumnDefinition Width="34*"/><ColumnDefinition Width="66*"/></Grid.ColumnDefinitions>
<Grid Margin="0,0,32,0"><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition/></Grid.RowDefinitions>
<Border BorderThickness="0,1,0,1" BorderBrush="#57534C" Padding="0,12"><TextBlock Name="PlanTitle" TextWrapping="Wrap" Foreground="#DDCDAF" FontSize="16"/></Border>
<ScrollViewer Grid.Row="1" Name="InfoScroll" VerticalScrollBarVisibility="Auto"><StackPanel Margin="0,20,8,0"><DockPanel><TextBlock Name="Current" DockPanel.Dock="Right" Foreground="#E7D8BC" VerticalAlignment="Center" FontSize="16" Margin="6,0,0,0" MaxWidth="136" TextTrimming="CharacterEllipsis"/><TextBlock Name="GroupName" Foreground="#B3B0A9" VerticalAlignment="Center"/></DockPanel>
<TextBlock Name="TitleText" FontSize="25" FontWeight="Bold" FontFamily="{StaticResource ink}" Margin="0,10,0,12" TextWrapping="Wrap"/><TextBlock Name="Meaning" FontFamily="{StaticResource ink}" FontSize="18" LineHeight="29" TextWrapping="Wrap"/><TextBlock Name="Tip" Style="{StaticResource hint}" Margin="0,9,0,0"/>
<StackPanel Name="PolicyArea"><TextBlock Text="菜单显示方式" Margin="0,6"/><ListBox Name="Policy"/><Button Name="Reset" Content="恢复首次常驻项" HorizontalAlignment="Left" Margin="0,10"/></StackPanel>
<TextBlock Name="Advice" Foreground="#CBBFA9" TextWrapping="Wrap" LineHeight="23" Margin="0,10,0,20"/>
<StackPanel Name="Editor">
<StackPanel Name="RangeArea" Visibility="Collapsed">
 <DockPanel><TextBlock Name="RangeLow" DockPanel.Dock="Left"/><TextBlock Name="RangeHigh" DockPanel.Dock="Right"/><TextBlock Name="RangeValue" HorizontalAlignment="Center" Foreground="#FFC675"/></DockPanel>
 <Slider Name="RangeInput" Minimum="0" TickFrequency="1" SmallChange="1" LargeChange="1" IsSnapToTickEnabled="True" IsMoveToPointEnabled="True" Margin="0,7" AutomationProperties.Name="滑块档位"/>
</StackPanel><Button Name="Change" Background="#84221E" HorizontalAlignment="Left"/><ListBox Name="Levels" AutomationProperties.Name="选择档位"><ListBox.ItemsPanel><ItemsPanelTemplate><WrapPanel/></ItemsPanelTemplate></ListBox.ItemsPanel></ListBox><Button Name="RevertOne" Content="还原此项" HorizontalAlignment="Left" Margin="0,8,0,0"/></StackPanel>
<Expander Header="配置详情" Foreground="#BAB6AF" Margin="0,15,0,0"><TextBlock Name="Raw" FontFamily="Consolas" TextWrapping="Wrap" Margin="0,9,0,0" Foreground="#C8BCA9"/></Expander></StackPanel></ScrollViewer>
<Border Name="ToolPanel" Grid.RowSpan="2" Visibility="Collapsed" Background="#171716" BorderBrush="#87847C" BorderThickness="0,1" Padding="12,8"><ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel><DockPanel><Button Name="CloseTools" DockPanel.Dock="Right" Content="返回  Esc"/><TextBlock Text="画质方案" VerticalAlignment="Center" FontFamily="{StaticResource ink}" FontSize="21"/></DockPanel>
<TextBlock Name="PlanHint" Style="{StaticResource hint}" Margin="0,6,0,2"/>
<ListBox Name="Plans" MaxHeight="144" Margin="0,6" AutomationProperties.Name="编辑来源"/>
<Button Name="CopyPlan" Content="从当前设置创建方案…" Background="#593228"/>
<UniformGrid Name="PlanActions" Columns="2" Margin="0,3"><Button Name="RenamePlan" Content="重命名…"/><Button Name="TrashPlan" Content="移入回收站…" Foreground="#FFC4AC"/></UniformGrid>
<Button Name="OpenBin" Content="方案回收站…"/>
<UniformGrid Columns="2"><Button Name="Compare" Content="与游戏对比"/><Button Name="Refresh" Content="重新读取"/></UniformGrid><Button Name="Undo" Content="放弃全部修改"/>
<Separator Margin="0,12"/><TextBlock Name="LiveState" TextWrapping="Wrap" Foreground="#F1C580"/>
<Button Name="ApplyPlan" Background="#84221E" Content="应用所选方案到游戏…"/>
<Button Name="Protection" Content="切换只读…"/>
<Button Name="MakeBackup" Content="备份当前游戏配置"/>
<Button Name="BackupList" Content="查看可恢复的备份"/>
<StackPanel Name="Archive" Visibility="Collapsed"><ListBox Name="Backups" MaxHeight="145" AutomationProperties.Name="按时间倒序排列的备份"/><Button Name="Restore" Content="预览所选备份…"/></StackPanel></StackPanel></ScrollViewer></Border></Grid>
<Grid Grid.Column="1"><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition/></Grid.RowDefinitions>
<DockPanel Margin="0,0,0,7"><Button DockPanel.Dock="Right" Name="Find" Content="搜索…" ToolTip="Ctrl+F"/><ListBox Name="Nav" ScrollViewer.VerticalScrollBarVisibility="Disabled"><ListBox.ItemsPanel><ItemsPanelTemplate><WrapPanel/></ItemsPanelTemplate></ListBox.ItemsPanel></ListBox></DockPanel>
<DockPanel Grid.Row="1" Name="SearchBar" Visibility="Collapsed" Margin="0,0,0,9"><Button Name="Clear" Content="收起  Esc" DockPanel.Dock="Right"/><TextBox Name="Search" ToolTip="在当前分类中搜索中文、英文、分组或 XML 字段，空格分隔多个关键词"/></DockPanel>
<Grid Grid.Row="2"><TextBlock Name="EmptyRows" FontFamily="{StaticResource ink}" HorizontalAlignment="Center" VerticalAlignment="Center" FontSize="21" Foreground="#B6B3AE"/>
<ListBox Name="Rows" FontFamily="{StaticResource ink}" FontSize="18" ScrollViewer.CanContentScroll="False" ScrollViewer.VerticalScrollBarVisibility="Auto" KeyboardNavigation.DirectionalNavigation="Contained">
<ListBox.ItemContainerStyle><Style TargetType="ListBoxItem"><Setter Property="IsEnabled" Value="{Binding CanSelect}"/><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBoxItem"><StackPanel Margin="0,0,8,1">
<Grid Visibility="{Binding HeaderVisible}" Height="43"><Rectangle Height="1" VerticalAlignment="Top" Fill="#85817D"/><TextBlock Text="{Binding Row.section}" FontSize="22" HorizontalAlignment="Center" VerticalAlignment="Center"/></Grid>
<Border x:Name="ItemFrame" BorderThickness="2" BorderBrush="Transparent" Background="#202020" Padding="7,2,5,2" MinHeight="44">
 <Grid><Grid.ColumnDefinitions><ColumnDefinition Width="18"/><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
 <Ellipse x:Name="Marker" Width="6" Height="6" Fill="#E6B776" HorizontalAlignment="Left" Visibility="{Binding Marker}"/>
 <TextBlock Grid.Column="1" x:Name="RowLabel" Text="{Binding Label}" VerticalAlignment="Center" TextWrapping="Wrap"/>
 <Grid Grid.Column="2" Margin="6,0,0,0"><Grid.ColumnDefinitions><ColumnDefinition Width="33"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="33"/></Grid.ColumnDefinitions>
<Button x:Name="PrevArrow" Style="{StaticResource arrow}" Tag="-1" AutomationProperties.Name="上一档"><Path Fill="#F4F1EA" Data="M 12,0 L 6,0 0,7 6,14 12,14 6,7 Z"/></Button>
 <TextBlock Grid.Column="1" x:Name="RowValue" Text="{Binding Display}" VerticalAlignment="Center" TextAlignment="Center" MinWidth="72" MaxWidth="172" TextWrapping="Wrap" Margin="3,0"/>
<Button x:Name="NextArrow" Grid.Column="2" Style="{StaticResource arrow}" Tag="1" AutomationProperties.Name="下一档"><Path Fill="#F4F1EA" Data="M 0,0 L 6,0 12,7 6,14 0,14 6,7 Z"/></Button>
</Grid></Grid></Border></StackPanel><ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="ItemFrame" Property="Background" Value="#30302E"/></Trigger><Trigger Property="IsSelected" Value="True"><Setter TargetName="ItemFrame" Property="BorderBrush" Value="#D31E16"/><Setter TargetName="ItemFrame" Property="Background" Value="#292727"/></Trigger><Trigger Property="IsEnabled" Value="False"><Setter TargetName="ItemFrame" Property="Opacity" Value="0.41"/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style></ListBox.ItemContainerStyle></ListBox></Grid></Grid></Grid>
<Border Grid.Row="2" Margin="0,12,0,0" BorderBrush="#726F6A" BorderThickness="0,1,0,0" Padding="0,8,0,0"><StackPanel>
<DockPanel><TextBlock Name="Dirty" DockPanel.Dock="Right" Foreground="#E6B776" Margin="12,0,0,0"/><TextBlock Name="Notice" MaxHeight="48" ToolTip="{Binding Text, RelativeSource={RelativeSource Self}}" Foreground="#DDCDAF" TextWrapping="Wrap"/></DockPanel>
<DockPanel Margin="0,6,0,0"><Button DockPanel.Dock="Right" Name="Save" Background="#A41E17" Content="保存…" Padding="24,8" ToolTip="Ctrl+S"/><Button DockPanel.Dock="Right" Name="SaveAs" Content="另存为…" ToolTip="Ctrl+Shift+S"/>
<Button DockPanel.Dock="Right" Name="Forward" Content="重做" ToolTip="Ctrl+Y"/><Button DockPanel.Dock="Right" Name="Back" Content="撤销" ToolTip="Ctrl+Z"/><TextBlock Text="↑ ↓  选择       ← →  调整" Foreground="#BBB6AE" VerticalAlignment="Center"/></DockPanel></StackPanel></Border></Grid>
<Border Name="Review" Visibility="Collapsed" Background="#D9000000" Padding="24">
<Border Background="#1B1A19" BorderBrush="#70675B" BorderThickness="1" Padding="28,24" MaxWidth="750" MaxHeight="600" VerticalAlignment="Center">
 <DockPanel><StackPanel DockPanel.Dock="Top"><TextBlock Name="ReviewHeading" FontSize="24" FontWeight="Bold"/><TextBlock Name="ReviewHint" Style="{StaticResource hint}" Margin="0,8,0,16"/></StackPanel>
 <StackPanel DockPanel.Dock="Bottom" Margin="0,14,0,0">
 <DockPanel Name="Naming" Visibility="Collapsed" Margin="0,0,0,16"><TextBlock Text="方案名称" VerticalAlignment="Center" Margin="0,0,16,0"/><TextBox Name="DraftName" MaxLength="44"/></DockPanel>
 <TextBlock Name="ReviewWarning" Foreground="#E6B776" TextWrapping="Wrap" Margin="0,0,0,10"/>
 <StackPanel Orientation="Horizontal" HorizontalAlignment="Right"><Button Name="ReviewClose" Content="返回  Esc"/><Button Name="Proceed" Background="#A41E17" Margin="12,0,0,0"/></StackPanel></StackPanel>
 <ScrollViewer Name="ReviewScroll" VerticalScrollBarVisibility="Auto"><StackPanel><TextBlock Name="ReviewBody" FontSize="16" LineHeight="30" TextWrapping="Wrap"/><ListBox Name="BinRows" Visibility="Collapsed" MaxHeight="174" AutomationProperties.Name="移入回收站的方案"/><StackPanel Name="ReviewRows"/></StackPanel></ScrollViewer>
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
      <TextBlock Style="{StaticResource body}" Text="「游戏当前配置」会自动读取现有设置。想原样保留，打开「方案与工具」点「从当前设置创建方案…」。调过画质后按 Ctrl+S 保存；想保留旧方案，用 Ctrl+Shift+S 另存。"/>
      <TextBlock Style="{StaticResource chapter}" Text="移走最后一套方案会影响游戏吗？"/>
      <TextBlock Style="{StaticResource body}" Text="不会。管理器会切回「游戏当前配置」。要找回方案，进「方案回收站」选中记录，确认名称后恢复。恢复方案只把它放回列表，恢复游戏备份才会替换游戏配置。"/>
      <TextBlock Style="{StaticResource chapter}" Text="恢复前，先看会改变什么"/><TextBlock Style="{StaticResource body}" Text="在「方案与工具」查看备份，按本地时间选择一份，点「预览所选备份…」核对当前值和恢复后的值。恢复会替换整份配置，包含分辨率和图形 API。操作前会自动保留一份当前配置。"/>
      <TextBlock Style="{StaticResource chapter}" Text="游戏里改了却存不住？"/><TextBlock Style="{StaticResource body}" Text="检查只读保护。要让游戏保存新设置，先退出游戏，再在「方案与工具」中解除只读。移动管理器时，记得带上旁边的 rdr2gm-data 文件夹，里面有你的方案和备份。"/>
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
function Check-Game {try{if([Diagnostics.Process]::GetProcessesByName("RDR2").Length -or [Diagnostics.Process]::GetProcessesByName("PlayRDR2").Length){Pause-App "检测到《荒野大镖客 2》正在运行或启动。请完全退出游戏，再点击下方按钮。";return $false};return $true}catch{Pause-App "无法确认游戏状态，请检查后重试。";return $false}}
function Core([string[]]$words){
 $ErrorActionPreference="Continue"
 $out=& $env:RDR2GM_APP @words 2>&1 | Out-String
 $exitCode=$LASTEXITCODE; $ErrorActionPreference="Stop"
 if([string]::IsNullOrWhiteSpace($out)){throw "未收到配置数据，请重新启动管理器。"}
 $reply=($out | ForEach-Object {$_.ToString()}) -join ""
 if($exitCode -ne 0){if($reply -match '\b(CONFLICT|STALE_REVISION)\b'){Set-Conflict;throw "来源文件已变化，已保留草稿。请在「方案与工具」重新读取。"};if($reply -match "GAME_RUNNING|PROCESS_CHECK_FAILED"){Pause-App "游戏正在运行或无法确认进程状态。请完全退出游戏后重试。"};try{$msg=($reply|ConvertFrom-Json).message}catch{$msg=$reply};throw $msg}
 return ($reply | ConvertFrom-Json)
}
function Guard([scriptblock]$action){if($script:busy -or $script:blocked){return};if(!(Check-Game)){return};try{& $action}catch{$Notice.Text="操作未完成："+$_.Exception.Message}}
$script:pending=@{}
$script:past=[Collections.Stack]::new();$script:future=[Collections.Stack]::new()
$script:listed=@{}
$script:activePlan="游戏当前配置"
$script:revision=""
function Source {if($script:activePlan.StartsWith("方案：")){return @("--profile",$script:activePlan.Substring(3))}}
function Set-Conflict {
 $script:conflict=$true;UpdateBar
 $Notice.Text="来源已在外部更改，已暂停写入。请在「方案与工具」中重新读取。"
}
function UpdateBar {
 $n=$script:pending.Count
 $Back.IsEnabled=(!$script:showAll -and $script:past.Count -gt 0);$Forward.IsEnabled=(!$script:showAll -and $script:future.Count -gt 0)
 $PlanTitle.Text=$script:activePlan
 $named=$script:activePlan.StartsWith("方案：")
 $PlanActions.Visibility=if($named){"Visible"}else{"Collapsed"}
 $PlanActions.IsEnabled=$OpenBin.IsEnabled=(!$n -and !$script:conflict)
 $CopyPlan.IsEnabled=(!$script:conflict -and !!$script:revision)
 $CopyPlan.Content=if($n){"将当前修改另存为…"}elseif($named){"复制所选方案…"}else{"从当前设置创建方案…"}
 $PlanHint.Text=if($script:conflict){"来源有变化，请重新读取。"}elseif($n){"有未保存的修改。保存或放弃后再管理方案。"}elseif($named){"编辑的是本地方案，应用后才会改变游戏画质。"}elseif($Plans.Items.Count -le 1){"还没有方案。可以直接调画质，或先存一份当前设置。"}else{"正在读取游戏当前配置。选择方案可切换编辑来源。"}
 $Dirty.Text=if($n){"有未保存的修改"}else{""}
 $Dirty.Foreground=if($n){"#FFC675"}else{"#C3BDB0"}
 $Undo.IsEnabled=($n -gt 0)
 $Save.IsEnabled=($n -gt 0 -and $script:revision.Length -gt 0)
 $Save.Content=if($script:activePlan.StartsWith("方案：")){"保存…"}else{"保存为方案…"}
 $SaveAs.Content=if($script:activePlan.StartsWith("方案：")){"另存为…"}else{"复制方案…"}
 $SaveAs.IsEnabled=($script:revision.Length -gt 0 -and (!$n -or $script:activePlan.StartsWith("方案：")))
 $Compare.IsEnabled=$script:activePlan.StartsWith("方案：") -and !$n
 $liveReady=(!$n -and !$script:conflict -and $script:liveRevision -and $script:revision)
 $ApplyPlan.IsEnabled=($liveReady -and $script:activePlan.StartsWith("方案："))
 $BackupList.IsEnabled=$MakeBackup.IsEnabled=$Protection.IsEnabled=$liveReady;$Restore.IsEnabled=($liveReady -and $null -ne $Backups.SelectedItem)
 $LiveState.Text=if($script:conflict){"版本冲突 · 请重新读取"}elseif(!$script:liveRevision){"游戏配置状态未知"}elseif($script:liveReadonly){"游戏配置 · 已设为只读"}else{"游戏配置 · 可写"}
 $Protection.Content=if($script:liveReadonly){"解除游戏配置只读…"}else{"将游戏配置设为只读…"}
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
 "graphics/graphicsQualityPreset" {return "游戏内调节"}
 "video/resolutionIndex" {return "$($row.raw.'video/screenWidth')x$($row.raw.'video/screenHeight')"}
 "video/refreshRateIndex" {if([double]$row.raw.'video/refreshRateDenominator' -gt 0){return "$( [math]::Round([double]$row.raw.'video/refreshRateNumerator' / [double]$row.raw.'video/refreshRateDenominator',2))"}}
 "video/windowed" {if($v -in "0","1","2"){return @("全屏","窗口化","无边框窗口化")[[int]$v]}}
 "graphics/dlssIndex" {if($v -eq "0"){return "关闭"};if($script:upscale -like "DLSS *"){return $script:upscale.Substring(5)};return "待核对"}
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
 $sel=$Rows.SelectedItem;$Meaning.Text=$Advice.Text="";if(!$sel.Row.slider -or !$sel.Row.choices.Count -or $script:showAll){$RangeArea.Visibility="Collapsed"};$valid=$null -ne $sel;$Policy.IsEnabled=$valid;$Change.Visibility=$Levels.Visibility=$RevertOne.Visibility="Collapsed";$Raw.Text=""
 if(!$valid -and $Rows.Items.Count){$TitleText.Text="暂无可调选项";$Current.Text=$GroupName.Text=$Tip.Text="";return}
 if(!$valid){$TitleText.Text=if($Nav.SelectedItem -eq "待保存" -and !$script:pending.Count){"还没有修改"}else{"没有匹配项"};$Current.Text="";$Tip.Text="请切换分类或清除搜索。";$GroupName.Text="";return}
 $r=$sel.Row;$Meaning.Text=$r.description;if($r.advice){$Advice.Text=$r.advice};if($script:detailId -ne $r.id){$InfoScroll.ScrollToTop();$script:detailId=$r.id};$GroupName.Text=$r.section;$TitleText.Text=$r.zh;$Current.Text=Option-Value $r
  $base=$script:baseRows[$r.id];$original=OriginalValue $r.id
 $Raw.Text=($base.raw.psobject.Properties | ForEach-Object {
  $path=$_.Name;$next=$r.raw.$path;if($path -eq $r.id -and !$r.disabled -and $path -notin "graphics/dlssIndex","graphics/fsr2Index"){$next=if($script:pending.ContainsKey($path)){$script:pending[$path]}else{$_.Value}}
  "$path`n$next"
 }) -join "`n`n"
 $script:settingPolicy=$true;try{$Policy.SelectedIndex=@("auto","show","hide").IndexOf($r.policy)}finally{$script:settingPolicy=$false}
 if($script:showAll){$Tip.Text="选择要在菜单里显示的设置。";return}
 if(!$r.choices.Count -and $r.id -eq "graphics/graphicsQualityPreset"){$Tip.Text="请在游戏内调整。";return}
 if(!$r.choices.Count){$Tip.Text="请在游戏内调整。";return}
 $Tip.Text=""
 if($r.slider -and $r.choices.Count -gt 1){
  $script:filling=$true
  try{
   $RangeInput.Maximum=$r.choices.Count-1;$RangeInput.Value=[Math]::Max(0,[Array]::IndexOf([object[]]$r.choices,(DraftValue $r)))
   $RangeLow.Text=ChoiceLabel $r.id $r.choices[0];$RangeHigh.Text=ChoiceLabel $r.id $r.choices[-1]
   $RangeValue.Text=$Current.Text;$RangeArea.Visibility="Visible"
  }finally{$script:filling=$false}
 }elseif($r.choices.Count -eq 2 -and $r.choices -contains "true"){
  $Change.Visibility="Visible";$next=if((DraftValue $r) -eq "true"){"false"}else{"true"};$Change.Content=ChoiceLabel $r.id $next
 }else{
  $script:filling=$true
  try{
   if($Levels.Tag -ne $r.id){$Levels.Tag=$r.id;$Levels.Items.Clear();foreach($choice in $r.choices){[void]$Levels.Items.Add((ChoiceLabel $r.id $choice))}}
   $Levels.SelectedIndex=[Array]::IndexOf([object[]]$r.choices,(DraftValue $r));$Levels.Visibility="Visible"
  }finally{$script:filling=$false}
 }
 if($script:pending.ContainsKey($r.id)){$RevertOne.Visibility="Visible"}
}
function FilterRows {
 $id=$Rows.SelectedItem.Row.id;$prior=$Rows.SelectedIndex;$Rows.Items.Clear();$q=$Search.Text.Trim();$cat=$Nav.SelectedItem;$lastSection="";$script:listed=@{};$index=-1
 foreach($r in $script:menuRows){
  $locked=$r.disabled -or $r.upscaleView.source.disabled
  if($cat -eq "待保存"){if(!$script:pending.ContainsKey($r.id)){continue}}elseif(!$r.visible -and !$script:showAll){continue}
  if($cat -eq "可编辑" -and (!$r.choices.Count -or $locked)){continue}
  if($cat -notin "全部设置","可编辑","待保存" -and $cat -ne $r.section){continue}
  if($q){
   $text="$($r.section) $($r.zh) $($r.en) $($r.id) $($r.paths) $($names[$r.id])"
   $matchesAll=$true;foreach($word in ($q -split "\s+")){if($text.IndexOf($word,[StringComparison]::OrdinalIgnoreCase) -lt 0){$matchesAll=$false;break}}
   if(!$matchesAll){continue}
  }
  $v=if($script:showAll){@{auto=$(if($r.defaultVisible){"自动 · 常驻"}else{"自动 · 隐藏"});show="始终显示";hide="始终隐藏"}[$r.policy]}else{RowDisplay $r}
  $enabled=$script:showAll -or !$locked
 if($enabled -and ($index -lt 0 -or $r.id -eq $id)){$index=$Rows.Items.Count}
 $heading=if($lastSection -ne $r.section){"Visible"}else{"Collapsed"};$lastSection=$r.section
 $item=[pscustomobject]@{HeaderVisible=$heading;Adjustable=(!$script:showAll -and !$locked -and $r.choices.Count -gt 0);CanSelect=$enabled;Label=$r.zh;Marker=$(if(!$script:showAll -and $script:pending.ContainsKey($r.id)){"Visible"}else{"Hidden"});Display=$v;Row=$r};$script:listed[$r.id]=$item;[void]$Rows.Items.Add($item)}
 $EmptyRows.Text=if($Rows.Items.Count){""}elseif($q){"没有匹配的设置"}elseif($cat -eq "待保存"){"还没有待保存的修改"}else{"此分类暂时没有可见设置"}
 if($cat -eq "待保存" -and $prior -ge 0 -and $index -ge 0 -and !$script:listed[$id]){$candidate=[math]::Min($prior,$Rows.Items.Count-1);if($Rows.Items[$candidate].CanSelect){$index=$candidate}}
 if($index -ge 0){$Rows.SelectedIndex=$index;$Rows.ScrollIntoView($Rows.SelectedItem)};Details
}
function LoadSource($target,$model=$null) {
 if(!$target){$target="游戏当前配置"}
 $src=@();if($target.StartsWith("方案：")){$src=@("--profile",$target.Substring(3))}
 if(!$model){$model=Core (@("menu")+$src)}
 $script:activePlan=$target;$script:revision=$model.revision;$script:conflict=$false
 $script:liveRevision=$model.liveRevision;$script:liveReadonly=$model.liveReadonly
 $script:baseModel=$model;$script:baseRows=@{};foreach($entry in $model.items){$script:baseRows[$entry.id]=$entry}
 Use-Preview $model;$Backups.Items.Clear();$Archive.Visibility="Collapsed"
 $script:editableLabels=@{};foreach($item in $model.items){if($item.choices.Count){$script:editableLabels[$item.id]=$item.choices}}
 $script:pending.Clear();Clear-History;$DraftName.Clear();$Naming.Visibility="Collapsed"
 $Notice.Text=""
 FilterRows;UpdateBar
}
function RefreshPolicies {
 $model=Core (@("menu")+@(Source))
 if($model.revision -cne $script:revision -or $model.liveRevision -cne $script:liveRevision){Set-Conflict;return}
 $byId=@{};foreach($one in $model.items){$byId[$one.id]=$one}
 foreach($r in $script:menuRows){$item=$byId[$r.id];$r.policy=$item.policy;$r.visible=$item.visible;$script:baseRows[$r.id].policy=$item.policy;$script:baseRows[$r.id].visible=$item.visible}
 FilterRows
}
function Reload($target,$bundle=$null){
 $profiles=if($bundle){$bundle.profiles}else{Core @("profile","list")}
 $items=@("游戏当前配置");foreach($item in @($profiles)){if($item){$items+="方案："+$item}}
 if($items -cnotcontains $target){$target=$items[0]}
 if($bundle -and !$target.StartsWith("方案：")){LoadSource $target $bundle.model}else{LoadSource $target}
 $script:busy=$true;try{$Plans.Items.Clear();foreach($item in $items){[void]$Plans.Items.Add($item)};$Plans.SelectedItem=$target}finally{$script:busy=$false}
 $Plans.ScrollIntoView($target);UpdateBar
}
function Use-Preview($model){
 $Levels.Tag=$null;$script:menuRows=$model.items;$script:upscale=$model.upscaler.candidate
 $script:previewRows=@{};foreach($entry in $model.items){$script:previewRows[$entry.id]=$entry}
}
function ChoiceLabel([string]$key,[string]$value){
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
function Set-Draft($key,$value){
 $next=$script:pending.Clone()
 if((OriginalValue $key) -ceq $value){$next.Remove($key)}else{$next[$key]=$value}
 # 联动项由核心重新计算。成功后才替换草稿与历史，原始配置始终独立保留。
 $rebuild=$key -in "graphics/dlssIndex","graphics/fsr2Index","advancedGraphics/locked","advancedGraphics/API","graphics/waterQuality","graphics/volumetricsQuality"
 if($rebuild){
  $model=if($next.Count){Core (Draft-Args "model" $next)}else{$script:baseModel}
  Use-Preview $model
 }
 $script:pending=$next
 if($rebuild -or ($Nav.SelectedItem -eq "待保存" -and ([bool]$script:listed[$key] -ne $next.ContainsKey($key)))){FilterRows;return}
 $item=$script:listed[$key]
 if($item){
  $item.Display=RowDisplay $item.Row;$item.Marker=if($next.ContainsKey($key)){"Visible"}else{"Hidden"}
  $box=$Rows.ItemContainerGenerator.ContainerFromItem($item)
  if($box){$box.DataContext=$null;$box.DataContext=$item}
  if($Rows.SelectedItem -eq $item){Details}
 }
}
function SelectValue($value){
 if($script:blocked -or !$Rows.SelectedItem.CanSelect -or !$Workspace.IsEnabled){return}
 $r=$Rows.SelectedItem.Row
 if(!$r -or $script:showAll -or $r.choices -cnotcontains $value){return}
 $original=DraftValue $r;if($original -ceq $value){return}
 Set-Draft $r.id $value
 $script:past.Push([pscustomobject]@{Key=$r.id;Before=$original;After=$value});$script:future.Clear();UpdateBar
 $Notice.Text=""
}
function Move-History([bool]$redo){
 if($script:blocked -or $script:showAll -or !$Workspace.IsEnabled){return}
 if($redo){$src=$script:future;$dst=$script:past;$verb="重做"}else{$src=$script:past;$dst=$script:future;$verb="撤销"}
 if(!$src.Count){return}
 $entry=$src.Peek();$key=$entry.Key;$value=if($redo){$entry.After}else{$entry.Before}
 Set-Draft $key $value;$dst.Push($src.Pop());UpdateBar
 $Notice.Text=""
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
 $hint=if($action -eq "save-as"){"另存为新方案"}else{"更新「$($script:activePlan.Substring(3))」"}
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
 $script:pending.Clear();Clear-History;$script:revision="";UpdateBar
 if($Nav.SelectedItem -eq "待保存"){$Nav.SelectedIndex=0}
 try{Reload $target;$Notice.Text="已保存到「$($target.Substring(3))」"}catch{$Notice.Text="方案已保存，请重新读取："+$_.Exception.Message}
}
foreach($item in @("全部设置","视频","图形","高级图形","可编辑","待保存")){[void]$Nav.Items.Add($item)};$Nav.SelectedIndex=0
foreach($item in @("自动","始终显示","始终隐藏")){[void]$Policy.Items.Add($item)}
$Nav.add_SelectionChanged({Guard {if($Nav.SelectedItem -eq "待保存"){$Search.Clear()};FilterRows}});$Rows.add_SelectionChanged({Details});$Search.add_TextChanged({Guard {FilterRows}});$Clear.add_Click({Guard {Search-Close}})
$Manage.add_Click({Guard {$script:showAll=!$script:showAll;$Manage.Content=if($script:showAll){"返回画质设置"}else{"自定义列表"};$PolicyArea.Visibility=if($script:showAll){"Visible"}else{"Collapsed"};$Editor.Visibility=if($script:showAll){"Collapsed"}else{"Visible"};$Nav.SelectedIndex=0;$Search.Clear();$ToolPanel.Visibility="Collapsed";$ToolToggle.Content="方案与工具   ▾";FilterRows;UpdateBar}})
$Policy.add_SelectionChanged({if(!$script:settingPolicy -and $script:showAll -and $Rows.SelectedItem){Guard {$id=$Rows.SelectedItem.Row.id;$mode=@("auto","show","hide")[$Policy.SelectedIndex];$null=Core @("visibility","set",$id,$mode);RefreshPolicies;$Notice.Text="已保存显示偏好"}}})
$Reset.add_Click({Guard {$null=Core @("visibility","reset");RefreshPolicies;$Notice.Text="已恢复首次读取的常驻项"}})
$Plans.add_SelectionChanged({
 if($script:busy){return};$target=$Plans.SelectedItem
 try{Guard {if($target -and $target -cne $script:activePlan -and (MayDiscard "切换方案")){LoadSource $target}}}
 finally{if($Plans.SelectedItem -cne $script:activePlan){$script:busy=$true;try{$Plans.SelectedItem=$script:activePlan}finally{$script:busy=$false}}}
})
$Refresh.add_Click({Guard {if(MayDiscard "重新读取"){Reload $script:activePlan}}})
$win.add_Closing({param($sender,$eventArgs) if(!(MayDiscard "退出")){$eventArgs.Cancel=$true}})
$Save.add_Click({Guard {CommitDraft "save"}})
$SaveAs.add_Click({Guard {BeginNaming}})
$CopyPlan.add_Click({Guard {BeginNaming}})
$Change.add_Click({Guard {if((DraftValue $Rows.SelectedItem.Row) -eq "true"){SelectValue "false"}else{SelectValue "true"}}})
$RevertOne.add_Click({Guard {$r=$Rows.SelectedItem.Row;SelectValue (OriginalValue $r.id)}})
$RangeInput.add_ValueChanged({
 if(!$script:filling -and $Rows.SelectedItem.Row.slider){Guard {SelectValue $Rows.SelectedItem.Row.choices[[int]$RangeInput.Value]}}
})
$Levels.add_SelectionChanged({
 if(!$script:filling -and $Levels.SelectedIndex -ge 0){Guard {SelectValue $Rows.SelectedItem.Row.choices[$Levels.SelectedIndex]}}
})
$Rows.add_PreviewKeyDown({param($sender,$ev)
 if(!$script:showAll -and $ev.Key -in "Left","Right"){
  $ev.Handled=$true;Guard {if($ev.Key -eq "Right"){StepValue 1}else{StepValue -1}}
 }
})
$Undo.add_Click({Guard {if(MayDiscard "恢复原值"){$script:pending.Clear();Clear-History;Use-Preview $script:baseModel;FilterRows;UpdateBar;$Notice.Text="已放弃本次修改。"}}})
$DraftName.add_KeyDown({param($sender,$ev) if($ev.Key -eq "Return"){$ev.Handled=$true;$Proceed.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))}})
function Focus-Row {
 if($Rows.SelectedItem){$Rows.ScrollIntoView($Rows.SelectedItem);$Rows.UpdateLayout();$box=$Rows.ItemContainerGenerator.ContainerFromItem($Rows.SelectedItem);if($box){[void]$box.Focus()}}
}
function Toggle-Tools {
 if($ToolPanel.Visibility -eq "Visible"){$ToolPanel.Visibility="Collapsed";$ToolToggle.Content="方案与工具   ▾";Focus-Row}
 else{$ToolPanel.Visibility="Visible";$ToolToggle.Content="方案与工具   ▴";[void]$Plans.Focus()}
}
function Search-Open {$SearchBar.Visibility="Visible";[void]$Search.Focus();$Search.SelectAll()}
function Search-Close {$Search.Clear();$SearchBar.Visibility="Collapsed";Focus-Row}
function Escape-Page {
 if($ToolPanel.Visibility -eq "Visible"){Toggle-Tools}
 elseif($SearchBar.Visibility -eq "Visible"){Search-Close}
 elseif($script:showAll){$Manage.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))}
 elseif($Nav.SelectedIndex -ne 0){$Nav.SelectedIndex=0;Focus-Row}
}
$ToolToggle.add_Click({Guard {Toggle-Tools}});$CloseTools.add_Click({Guard {Toggle-Tools}})
$Find.add_Click({Guard {Search-Open}});$Search.add_KeyDown({param($sender,$ev) if($ev.Key -eq "Return"){$ev.Handled=$true;Guard {Focus-Row}}})
$Back.add_Click({Guard {Move-History $false}});$Forward.add_Click({Guard {Move-History $true}})
$Rows.AddHandler([Windows.Controls.Button]::ClickEvent,[Windows.RoutedEventHandler]{param($sender,$e)
 $button=$e.OriginalSource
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
 if($Review.Visibility -eq "Visible"){if($ev.Key -eq "Escape"){$ev.Handled=$true;Close-Review};return}
 if($ev.Key -eq "Escape"){$ev.Handled=$true;Guard {Escape-Page};return}
 if(!([Windows.Input.Keyboard]::Modifiers -band [Windows.Input.ModifierKeys]::Control)){return}
 if($ev.Key -eq "F"){$ev.Handled=$true;Guard {Search-Open};return}
 if($ev.Key -eq "S"){$ev.Handled=$true;Guard {if([Windows.Input.Keyboard]::Modifiers -band [Windows.Input.ModifierKeys]::Shift){BeginNaming}elseif($Save.IsEnabled){CommitDraft "save"}};return}
 if($ev.OriginalSource -is [Windows.Controls.Primitives.TextBoxBase]){return}
 if($ev.Key -in "Z","Y"){$ev.Handled=$true;Guard {Move-History ($ev.Key -eq "Y" -or [bool]([Windows.Input.Keyboard]::Modifiers -band [Windows.Input.ModifierKeys]::Shift))}}
})
function Add-ReviewRow($label,$old,$new,[bool]$header=$false){
 $line=[Windows.Controls.Grid]::new()
 $line.Background=if($header){"#292724"}elseif($ReviewRows.Children.Count % 2){"#21201F"}else{"#252423"}
 foreach($width in @("4*","2*","32","2*")){$col=[Windows.Controls.ColumnDefinition]::new();$col.Width=$width;[void]$line.ColumnDefinitions.Add($col)}
 $arrow=if($header){""}else{"→"}
 $cells=@($label,$old,$arrow,$new)
 for($i=0;$i -lt 4;$i++){
  $text=[Windows.Controls.TextBlock]::new();$text.Text=$cells[$i];$text.TextWrapping="Wrap";$text.VerticalAlignment="Center"
  $text.Margin=if($i -eq 2){"0"}else{"12,10"};if($i){$text.TextAlignment="Center"}
  $text.Foreground=if($header -or $i -eq 1 -or $i -eq 2){"#C3BEB6"}elseif($i -eq 3){"#F1CC90"}else{"#F1EEE9"}
  [Windows.Controls.Grid]::SetColumn($text,$i);[void]$line.Children.Add($text)
 }
 [void]$ReviewRows.Children.Add($line)
}
function Format-Difference($delta){
 $key=[string]$delta.path;$label=$script:menuLabels[$key]
 if(!$label){$label=$key}
 $from=$delta.before.value;$to=$delta.after.value
 if($key -eq "graphics/dlssQuality"){$label="NVIDIA DLSS 质量"}
 if($null -eq $from){$from="（无）"}elseif($script:editableLabels[$key] -contains $from -and $key -ne "graphics/dlssIndex"){$from=ChoiceLabel $key $from}
 if($null -eq $to){$to="（无）"}elseif($script:editableLabels[$key] -contains $to -and $key -ne "graphics/dlssIndex"){$to=ChoiceLabel $key $to}
 Add-ReviewRow $label $from $to
}
function Close-Review {
 $returnToBackups=$Archive.Visibility -eq "Visible" -and $ReviewHeading.Text -in "恢复备份","无需恢复"
 $BinRows.Visibility="Collapsed";$BinRows.Items.Clear()
 $Naming.Visibility="Collapsed";$script:writeRequest=$null;$Review.Visibility="Collapsed";$Workspace.IsEnabled=!$script:blocked
 if($ToolPanel.Visibility -ne "Visible"){Focus-Row;return}
 if($returnToBackups){
  [void]$Backups.Focus();$Backups.ScrollIntoView($Backups.SelectedItem);$Archive.BringIntoView()
 }else{[void]$Plans.Focus()}
}
function Open-Review($heading,$hint,$body,$words=$null,$warning=""){
 $BinRows.Visibility="Collapsed";$BinRows.Items.Clear()
 $Naming.Visibility="Collapsed";$ReviewRows.Children.Clear();$ReviewHeading.Text=$heading;$ReviewHint.Text=$hint;$ReviewBody.Text=$body
 $script:writeRequest=$words;$ReviewWarning.Text=$warning
 if($words -and $words[0] -eq "apply" -and $script:gameApi -eq "kSettingAPI_DX12"){$ReviewWarning.Text+="`n当前使用 DX12。应用成功后直接启动游戏即可，无需在游戏内再次保存画质。"}
 $Proceed.Content="确认$heading";$Proceed.Visibility=if($words){"Visible"}else{"Collapsed"}
 $Workspace.IsEnabled=$false;$Review.Visibility="Visible";$ReviewScroll.ScrollToTop();[void]$ReviewClose.Focus()
}
function Show-Changes($d,$heading,$direction,$words=$null){
 if($null -eq $d.count -or $d.count -ne $d.changes.Count){throw "差异数据不完整，请重新读取。"}
 $saving=$words -and $words[0] -eq "draft"
 $body=if($d.count){""}elseif($saving){"复制当前设置。"}else{"没有需要更改的设置。"}
 if(!$d.count -and !$saving){$words=$null}
 $warning=if($saving){"保存到方案后，可在「方案与工具」中应用到游戏。"}elseif($words){"应用前将自动备份当前配置。"}else{""}
 Open-Review $heading $direction $body $words $warning
 if($d.count){
  Add-ReviewRow "设置" "原值" "新值" $true
  foreach($delta in $d.changes){Format-Difference $delta}
 }
 if($saving){$Proceed.Content="确认保存"}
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
 $Archive.Visibility="Visible";$Notice.Text=if($Backups.Items.Count){"按本地时间排列，最新在前。预览不会修改游戏配置。"}else{"还没有备份。点击「备份当前游戏配置」可保留一份。"}
 UpdateBar;$Archive.UpdateLayout();$Archive.BringIntoView()
}
$ReviewClose.add_Click({Close-Review})
$Compare.add_Click({Guard {Show-Changes (Core @("profile","diff",$script:activePlan.Substring(3))) "完整配置对比" "方案 → 游戏（应用时只变更受支持的项）"}})
$ApplyPlan.add_Click({Guard {
 $name=$script:activePlan.Substring(3)
 $d=Core @("apply","preview",$name,$script:liveRevision,$script:revision)
 Show-Changes $d "应用方案" "游戏当前值 → 应用后" @("apply",$name,$script:liveRevision,$script:revision,"keep")
}})
$Protection.add_Click({Guard {
 $action=if($script:liveReadonly){"unlock"}else{"lock"}
 $heading=if($script:liveReadonly){"解除只读"}else{"设为只读"}
 $body=if($script:liveReadonly){"游戏可以再次保存画面设置。"}else{"只读可能阻止游戏保存新的画面设置。"}
 Open-Review $heading "目标：当前游戏配置" $body @("protection",$script:liveRevision,$action) "切换只读前将自动备份当前游戏配置。"
}})
$MakeBackup.add_Click({Guard {
 $result=Core @("backup","create",$script:liveRevision)
 if(!$result.ok){throw "未能确认备份结果。"};List-Archives;$Notice.Text="已备份当前游戏配置。"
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
   $cell.Content="$stamp    $($item.name)";$cell.ToolTip=$cell.Content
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
  $Notice.Text=if($op -eq "trash"){"已移入方案回收站。游戏画质未改变。"}elseif($op -eq "recover"){"已恢复「$newName」，尚未应用到游戏。"}else{"已重命名为「$newName」。"}
 }catch{Set-Conflict;$Notice.Text="操作已完成，列表刷新失败，请重新读取。"}
}
$Proceed.add_Click({Guard {
 $words=$script:writeRequest;$verb=$ReviewHeading.Text
 if(!$words -or $script:conflict){return}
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
 try{Reload $script:activePlan;$Notice.Text=if($words[0] -eq "apply" -and $script:gameApi -eq "kSettingAPI_DX12"){"已应用。直接启动游戏即可，无需在 DX12 菜单再次保存。"}else{"${verb}成功，已重新读取配置。"}}catch{Set-Conflict;$Notice.Text="${verb}成功，请手动重新读取："+$_.Exception.Message}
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
  $script:gameApi=$ready.model.api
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
   if($fresh.revision -cne $script:revision -or $fresh.liveRevision -cne $script:liveRevision -or $fresh.liveReadonly -ne $script:liveReadonly){Set-Conflict}else{$Notice.Text="已解锁，未保存的修改已保留。"}
  }
  if(!(Check-Game)){return}
  $RootArea.Visibility="Collapsed";$RootPath.Clear();$LockScreen.Visibility="Collapsed"
  $script:blocked=$false;$Workspace.IsEnabled=$true;$Recovery.Visibility="Collapsed"
 } catch {Pause-App $_.Exception.Message}
}
$Retry.add_Click({Start-Manager})
$RootPath.add_KeyDown({param($sender,$ev) if($ev.Key -eq "Return"){$ev.Handled=$true;Start-Manager}})
$watch=[Windows.Threading.DispatcherTimer]::new();$watch.Interval=[TimeSpan]::FromSeconds(1);$watch.add_Tick({if(!$script:blocked -or $RootArea.Visibility -eq "Visible" -or $Recovery.Visibility -eq "Visible"){$null=Check-Game}})
UpdateBar;$PolicyArea.Visibility="Collapsed";$Notice.Text="";$names=@{}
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
 $Nav.SelectedIndex=1;$Rows.SelectedItem=($Rows.Items | Where-Object Adjustable | Select-Object -First 1)
 $other=$Rows.SelectedItem.Row
 if(!$other){throw "missing editable video row"}
 $different=$other.choices | Where-Object {$_ -ne (DraftValue $other)} | Select-Object -First 1
 SelectValue $different
 if($script:pending.Count -ne 2){throw "cross category"}
 $Nav.SelectedIndex=5
 if($Rows.Items.Count -ne 2 -or $Rows.Items[0].Display -match "→"){throw "draft display"}
 BeginNaming
 if($Workspace.IsEnabled -or $ReviewRows.Children.Count -ne 3 -or $Naming.Visibility -ne "Visible"){throw "review failed"}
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
