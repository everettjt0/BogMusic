param([string]$DataDirectory = (Join-Path $env:LOCALAPPDATA 'PersonalMusicApp'), [switch]$SmokeTest)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
if (-not $SmokeTest) {
    Add-Type -Name TaskbarIdentity -Namespace BogMusic -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("shell32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
public static extern int SetCurrentProcessExplicitAppUserModelID(string appId);
'@
    $null = [BogMusic.TaskbarIdentity]::SetCurrentProcessExplicitAppUserModelID('EverettJT0.BogMusic')
}
$null = New-Item -ItemType Directory -Path $DataDirectory -Force
$db = Join-Path $DataDirectory 'library.json'
$libraryRoot = $DataDirectory
$script:songs = @()
$script:albums = @()
$script:playlists = @()
if ($SmokeTest -and (Test-Path -LiteralPath $db)) {
    $saved = Get-Content -LiteralPath $db -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:songs = @($saved.songs)
    $script:albums = @($saved.albums)
    if ($saved.playlists) { $script:playlists = @($saved.playlists) }
}
function Open-AccountLibrary {
    $user = $script:musicSession.user
    if ($user.id -notmatch '^[a-z0-9]{15}$') { throw 'Invalid PocketBase account.' }
    $folder = Join-Path (Join-Path $libraryRoot 'pocketbase-accounts') $user.id
    $null = [IO.Directory]::CreateDirectory($folder)
    $accountDb = Join-Path $folder 'library.json'
    $saved = if ([IO.File]::Exists($accountDb)) { Get-Content -LiteralPath $accountDb -Raw -Encoding UTF8 | ConvertFrom-Json }
    $script:DataDirectory = $folder
    $script:db = $accountDb
    $script:songs = @($saved.songs | Where-Object { $_ })
    $script:albums = @($saved.albums | Where-Object { $_ })
    $script:playlists = @($saved.playlists | Where-Object { $_ })
}
function Write-Library($songs, $albums, $playlists = $script:playlists) {
    $temp = Join-Path $DataDirectory ('library-' + [guid]::NewGuid() + '.tmp')
    $lock = [IO.File]::Open((Join-Path $DataDirectory 'library.lock'), 'OpenOrCreate', 'ReadWrite', 'ReadWrite')
    try {
        $locked = $false
        for ($attempt = 0; $attempt -lt 40 -and -not $locked; $attempt++) {
            try { $lock.Lock(0, 1); $locked = $true }
            catch [IO.IOException] { Start-Sleep -Milliseconds 25 }
        }
        if (-not $locked) { throw 'The library is busy. Try again.' }
        $merged = @($playlists)
        if (Test-Path -LiteralPath $db) {
            $latest = Get-Content -LiteralPath $db -Raw -Encoding UTF8 | ConvertFrom-Json
            $known = @($script:playlists.id) + @($playlists.id)
            $merged += @($latest.playlists | Where-Object { $_ -and $_.id -notin $known })
        }
        @{ songs = @($songs); albums = @($albums); playlists = $merged } | ConvertTo-Json -Depth 5 |
            Set-Content -LiteralPath $temp -Encoding UTF8
        if (Test-Path -LiteralPath $db) { [IO.File]::Replace($temp, $db, [NullString]::Value) }
        else { [IO.File]::Move($temp, $db) }
    } finally {
        $lock.Dispose()
        if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp }
    }
}
# Rounded 24-unit vector icons match the iPhone player.
$musicIcons = @{
    CaptionMinimize = 'M5,12 H19'
    CaptionMaximize = 'M5,5 H19 V19 H5 Z'
    CaptionRestore = 'M5,9 H15 V19 H5 Z M9,9 V5 H19 V15 H15'
    CaptionClose = 'M5,5 L19,19 M19,5 L5,19'
    Home = 'M3,10 L12,3 21,10 V20 Q21,21 20,21 H15 V15 H9 V21 H4 Q3,21 3,20 Z'
    Search = 'M17,10.5 A6.5,6.5 0 1 1 4,10.5 A6.5,6.5 0 1 1 17,10.5 M16,16 L20.5,20.5'
    Playlists = 'M3,5 H20 M3,10 H20 M3,15 H11 M16,18 V14 L20,13 V17 M16,18.5 A1.5,1.5 0 1 1 13,18.5 A1.5,1.5 0 1 1 16,18.5 M20,17.5 A1.5,1.5 0 1 1 17,17.5 A1.5,1.5 0 1 1 20,17.5'
    Heart = 'M12,20 L4.5,12.5 C-1,7 7,1 12,7 C17,1 25,7 19.5,12.5 Z'
    Tracks = 'M11,18 V6 L20,4 V16 M11,18 A3,2.5 0 1 1 5,18 A3,2.5 0 1 1 11,18 M20,16 A3,2.5 0 1 1 14,16 A3,2.5 0 1 1 20,16'
    Albums = 'M21,12 A9,9 0 1 1 3,12 A9,9 0 1 1 21,12 M14,12 A2,2 0 1 1 10,12 A2,2 0 1 1 14,12'
    Profile = 'M3,12 A9,9 0 1 1 21,12 A9,9 0 1 1 3,12 M16,9 A4,4 0 1 1 8,9 A4,4 0 1 1 16,9 M6,18 Q12,11 18,18'
    Artists = 'M16,7 A4,4 0 1 1 8,7 A4,4 0 1 1 16,7 M4,21 V19 A8,5 0 0 1 20,19 V21'
    Edit = 'M4,16 L16,4 20,8 8,20 H4 Z'
    Settings = 'M4,6 H8 M12,6 H20 M4,12 H14 M18,12 H20 M4,18 H8 M12,18 H20 M8,4 V8 M16,10 V14 M10,16 V20 M10,4 V8'
    Add = 'M12,5 V19 M5,12 H19'
    Back = 'M19,12 H5 M12,5 L5,12 12,19'
    Previous = 'M5,5 V19 M19,5 L9,12 19,19 Z'
    Next = 'M19,5 V19 M5,5 L15,12 5,19 Z'
    Play = 'M8,4.8 Q8,3 9.55,3.97 L20.25,11.17 Q21.5,12 20.25,12.83 L9.55,20.03 Q8,21 8,19.2 Z'
    Pause = 'M8,6 V18 M16,6 V18'
    Shuffle = 'M3,6 H6 C10,6 14,18 18,18 H21 M17,14 L21,18 17,22 M3,18 H6 C10,18 14,6 18,6 H21 M17,2 L21,6 17,10'
    Repeat = 'M20,8 H7 Q3,8 3,12 M16,4 L20,8 16,12 M4,16 H17 Q21,16 21,12 M8,12 L4,16 8,20'
    Right = 'M9,5 L16,12 9,19'
    Up = 'M5,15 L12,8 19,15'
    Down = 'M5,9 L12,16 19,9'
}
function Get-IconMarkup([string]$name, [int]$size = 20, [string]$margin = '0') {
    $geometry = $musicIcons[$name]
    $brush = '{Binding Path=(TextElement.Foreground), RelativeSource={RelativeSource Self}}'
    $paint = switch ($name) {
        Play { "Fill='$brush'" }
        Pause { "Stroke='$brush' StrokeThickness='4'" }
        default { "Stroke='$brush' StrokeThickness='2'" }
    }
    "<Viewbox Width='$size' Height='$size' Margin='$margin' VerticalAlignment='Center' IsHitTestVisible='False'><Canvas Width='24' Height='24'><Path Data='$geometry' $paint StrokeStartLineCap='Round' StrokeEndLineCap='Round' StrokeLineJoin='Round'/></Canvas></Viewbox>"
}
function New-MusicIcon([string]$name, [int]$size = 20, [string]$margin = '0') {
    $markup = Get-IconMarkup $name $size $margin
    [Windows.Markup.XamlReader]::Parse($markup.Replace('<Viewbox ', '<Viewbox xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" '))
}
function Read-Layout($markup) {
    $sliderStyle = @'
    <Style TargetType="Slider">
      <Setter Property="MinHeight" Value="16"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Slider">
        <Grid Background="Transparent">
          <Track x:Name="PART_Track" Height="14" VerticalAlignment="Center">
            <Track.DecreaseRepeatButton><RepeatButton Command="Slider.DecreaseLarge"><RepeatButton.Template><ControlTemplate TargetType="RepeatButton"><Border Background="#BABABA" CornerRadius="3" Height="6" VerticalAlignment="Center"/></ControlTemplate></RepeatButton.Template></RepeatButton></Track.DecreaseRepeatButton>
            <Track.IncreaseRepeatButton><RepeatButton Command="Slider.IncreaseLarge"><RepeatButton.Template><ControlTemplate TargetType="RepeatButton"><Border Background="#4D4D4D" CornerRadius="3" Height="6" VerticalAlignment="Center"/></ControlTemplate></RepeatButton.Template></RepeatButton></Track.IncreaseRepeatButton>
            <Track.Thumb><Thumb Width="11" Height="11"><Thumb.Template><ControlTemplate TargetType="Thumb"><Ellipse Fill="#D2D2D2"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
          </Track>
        </Grid>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
'@
    $markup = [regex]::Replace($markup, '<!-- Icon:(\w+):(\d+):([\d,]+) -->', {
        param($match)
        Get-IconMarkup $match.Groups[1].Value ([int]$match.Groups[2].Value) $match.Groups[3].Value
    })
    [Windows.Markup.XamlReader]::Parse($markup.Replace('<!-- SliderStyle -->', $sliderStyle))
}
function Save-SmokePreview($target, $name) {
    if ($target -is [Windows.Window]) {
        $visual = $target.Content
        $visual.Background = $target.Background
        $visual.SetValue([Windows.Documents.TextElement]::ForegroundProperty, $target.Foreground)
        $visual.SetValue([Windows.Documents.TextElement]::FontFamilyProperty, $target.FontFamily)
        $width = [int]$target.Width
        $height = [int]$target.Height
    } else {
        $visual = $target
        $width = 825
        $height = 500
    }
    $visual.Measure([Windows.Size]::new($width, $height))
    $visual.Arrange([Windows.Rect]::new(0, 0, $width, $height))
    $visual.UpdateLayout()
    $bitmap = [Windows.Media.Imaging.RenderTargetBitmap]::new($width, $height, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
    $bitmap.Render($visual)
    $encoder = New-Object Windows.Media.Imaging.PngBitmapEncoder
    $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
    $stream = [IO.File]::Create((Join-Path $DataDirectory $name))
    try { $encoder.Save($stream) } finally { $stream.Dispose() }
}
$window = Read-Layout @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="BogMusic" AutomationProperties.Name="BogMusic" Width="1040" Height="650" MinWidth="750" MinHeight="565"
        Background="#1D1D1D" Foreground="#F3F3F3" FontFamily="Segoe UI" UseLayoutRounding="True">
  <Window.Resources>
    <Style TargetType="ScrollBar">
      <Style.Triggers>
        <Trigger Property="Orientation" Value="Vertical">
          <Setter Property="Width" Value="10"/>
          <Setter Property="Template">
            <Setter.Value>
              <ControlTemplate TargetType="ScrollBar">
                <Grid Background="Transparent">
                  <Track x:Name="PART_Track" IsDirectionReversed="True">
                    <Track.DecreaseRepeatButton>
                      <RepeatButton Command="ScrollBar.PageUpCommand" Opacity="0" Focusable="False"/>
                    </Track.DecreaseRepeatButton>
                    <Track.Thumb>
                      <Thumb>
                        <Thumb.Template>
                          <ControlTemplate TargetType="Thumb">
                            <Grid Background="Transparent">
                              <Border x:Name="Bar" Width="5" CornerRadius="3" Background="#888888"/>
                            </Grid>
                            <ControlTemplate.Triggers>
                              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bar" Property="Background" Value="#B0B0B0"/></Trigger>
                              <Trigger Property="IsDragging" Value="True"><Setter TargetName="Bar" Property="Background" Value="#C0C0C0"/></Trigger>
                            </ControlTemplate.Triggers>
                          </ControlTemplate>
                        </Thumb.Template>
                      </Thumb>
                    </Track.Thumb>
                    <Track.IncreaseRepeatButton>
                      <RepeatButton Command="ScrollBar.PageDownCommand" Opacity="0" Focusable="False"/>
                    </Track.IncreaseRepeatButton>
                  </Track>
                </Grid>
              </ControlTemplate>
            </Setter.Value>
          </Setter>
        </Trigger>
      </Style.Triggers>
    </Style>
    <!-- SliderStyle -->
    <Style TargetType="Button">
      <Setter Property="Background" Value="#343434"/>
      <Setter Property="Foreground" Value="#F3F3F3"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="Padding" Value="14,9"/>
      <Setter Property="Margin" Value="0,0,8,8"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border Background="{TemplateBinding Background}" CornerRadius="7" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter Property="Opacity" Value="0.78"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.38"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="TextBox">
      <Setter Property="Background" Value="#292929"/>
      <Setter Property="Foreground" Value="#F3F3F3"/>
      <Setter Property="CaretBrush" Value="White"/>
      <Setter Property="BorderBrush" Value="#545454"/>
      <Setter Property="Padding" Value="8"/>
    </Style>
    <Style x:Key="SearchField" TargetType="TextBox" BasedOn="{StaticResource {x:Type TextBox}}">
      <Setter Property="Padding" Value="14,9"/>
      <Setter Property="MinHeight" Value="40"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="TextBox">
            <Border x:Name="SearchBorder" CornerRadius="14" Background="{TemplateBinding Background}"
                    BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}"
                    Padding="{TemplateBinding Padding}">
              <ScrollViewer x:Name="PART_ContentHost" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsKeyboardFocusWithin" Value="True">
                <Setter TargetName="SearchBorder" Property="BorderBrush" Value="#A0A0A0"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>
  <DockPanel x:Name="WindowContent">
    <Border DockPanel.Dock="Top" Background="#1D1D1D" Height="44">
      <Grid>
        <Border HorizontalAlignment="Left" Visibility="{Binding Visibility, ElementName=Sidebar}" Width="{Binding ActualWidth, ElementName=Sidebar}"
                Background="{Binding Background, ElementName=Sidebar}" BorderBrush="{Binding BorderBrush, ElementName=Sidebar}"
                BorderThickness="{Binding BorderThickness, ElementName=Sidebar}"/>
        <StackPanel HorizontalAlignment="Left" VerticalAlignment="Center" Orientation="Horizontal" Margin="12,6,0,0">
          <Image x:Name="TitleBrandIcon" Width="36" Height="36" Margin="0,0,8,0">
            <Image.Clip><RectangleGeometry Rect="0.5,0.5,35,35" RadiusX="9" RadiusY="9"/></Image.Clip>
          </Image>
          <TextBlock Text="BogMusic" FontSize="20" FontWeight="Bold" VerticalAlignment="Center"/>
        </StackPanel>
        <StackPanel x:Name="CaptionButtons" HorizontalAlignment="Right" Orientation="Horizontal">
          <Button x:Name="MinimizeWindow" Width="46" Padding="0" Margin="0" Background="Transparent" ToolTip="Minimize" AutomationProperties.Name="Minimize"><!-- Icon:CaptionMinimize:16:0 --></Button>
          <Button x:Name="MaximizeWindow" Width="46" Padding="0" Margin="0" Background="Transparent" ToolTip="Maximize" AutomationProperties.Name="Maximize"><!-- Icon:CaptionMaximize:16:0 --></Button>
          <Button x:Name="CloseWindow" Width="46" Padding="0" Margin="0" Background="Transparent" ToolTip="Close" AutomationProperties.Name="Close"><!-- Icon:CaptionClose:16:0 --></Button>
        </StackPanel>
      </Grid>
    </Border>
    <Border x:Name="PlaybackBar" DockPanel.Dock="Bottom" Background="#262626" Padding="20,12,20,11" BorderBrush="#424242" BorderThickness="0,1,0,0" MinHeight="94">
      <Grid>
        <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
        <Grid.ColumnDefinitions><ColumnDefinition Width="24*"/><ColumnDefinition Width="52*"/><ColumnDefinition Width="24*"/></Grid.ColumnDefinitions>
        <DockPanel Grid.RowSpan="2" VerticalAlignment="Center" Margin="0,0,10,0">
          <Border x:Name="NowArt" Background="#383838" CornerRadius="8" Width="68" Height="68" VerticalAlignment="Center" Margin="0,0,14,0"/>
          <StackPanel VerticalAlignment="Center">
            <TextBlock x:Name="NowTitle" Text="Nothing playing" FontSize="16" FontWeight="SemiBold" TextTrimming="CharacterEllipsis"/>
            <TextBlock x:Name="NowArtist" Foreground="#BEBEBE" FontSize="14" Margin="0,2,0,0" TextTrimming="CharacterEllipsis"/>
          </StackPanel>
        </DockPanel>
        <StackPanel Grid.Column="1" Orientation="Horizontal" HorizontalAlignment="Center" VerticalAlignment="Center">
          <Button x:Name="Shuffle" ToolTip="Shuffle" AutomationProperties.Name="Shuffle" Background="Transparent" Padding="9" Margin="0"><!-- Icon:Shuffle:20:0 --></Button>
          <Button x:Name="Previous" ToolTip="Previous track" AutomationProperties.Name="Previous track" Background="Transparent" Width="36" Height="36" Padding="0" Margin="0"><!-- Icon:Previous:20:0 --></Button>
          <Button x:Name="Toggle" ToolTip="Play or pause" AutomationProperties.Name="Play or pause" Background="#ECECEC" Foreground="#202020" Width="36" Height="36" Padding="0" Margin="6,0">
            <Button.Template>
              <ControlTemplate TargetType="Button">
                <Border Background="{TemplateBinding Background}" CornerRadius="18">
                  <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                </Border>
              </ControlTemplate>
            </Button.Template>
            <!-- Icon:Play:20:0 -->
          </Button>
          <Button x:Name="Next" ToolTip="Next track" AutomationProperties.Name="Next track" Background="Transparent" Width="36" Height="36" Padding="0" Margin="0"><!-- Icon:Next:20:0 --></Button>
          <Button x:Name="Repeat" ToolTip="Repeat song" AutomationProperties.Name="Repeat song" Background="Transparent" Padding="9" Margin="0"><!-- Icon:Repeat:20:0 --></Button>
        </StackPanel>
        <DockPanel Grid.Column="2" Grid.RowSpan="2" Width="130" HorizontalAlignment="Right" VerticalAlignment="Center">
          <TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE767;" Margin="8,0" VerticalAlignment="Center"/>
          <Slider x:Name="Volume" Minimum="0" Maximum="1" Value="0.7" AutomationProperties.Name="Volume" VerticalAlignment="Center"/>
        </DockPanel>
        <DockPanel Grid.Row="1" Grid.Column="1" Margin="10,7,10,0">
          <Button x:Name="EditPlayingAudio" IsEnabled="False" ToolTip="Edit Audio" AutomationProperties.Name="Edit Audio" Background="Transparent" Padding="0" Margin="0,0,8,0" Width="20" Height="20"><TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE713;"/></Button>
          <TextBlock x:Name="Elapsed" Text="0:00" Foreground="#C5C5C5" Margin="0,0,8,0"/>
          <TextBlock x:Name="Duration" DockPanel.Dock="Right" Text="0:00" Foreground="#C5C5C5" Margin="8,0,0,0"/>
          <Slider x:Name="Progress" Minimum="0" Maximum="1" IsMoveToPointEnabled="True" AutomationProperties.Name="Playback position"/>
        </DockPanel>
      </Grid>
    </Border>
    <Border x:Name="Sidebar" DockPanel.Dock="Left" Width="215" Background="#242424" Padding="15,18,15,0" BorderBrush="#353535" BorderThickness="0,0,1,0">
      <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel>
        <Button x:Name="Home" Background="Transparent" HorizontalContentAlignment="Left"><StackPanel Orientation="Horizontal"><!-- Icon:Home:19:0,0,10,0 --><TextBlock Text="Home"/></StackPanel></Button>
        <Button x:Name="Search" Background="Transparent" HorizontalContentAlignment="Left"><StackPanel Orientation="Horizontal"><!-- Icon:Search:19:0,0,10,0 --><TextBlock Text="Search"/></StackPanel></Button>
        <Border Height="1" Background="#404040" Margin="0,3,8,0"/>
        <TextBlock Text="Your Library" FontWeight="SemiBold" Margin="12,16,0,10"/>
        <Button x:Name="Liked" Background="Transparent" HorizontalContentAlignment="Left"><StackPanel Orientation="Horizontal"><!-- Icon:Heart:19:0,0,10,0 --><TextBlock Text="Liked Songs"/></StackPanel></Button>
        <Button x:Name="AllSongs" Background="Transparent" HorizontalContentAlignment="Left"><StackPanel Orientation="Horizontal"><!-- Icon:Tracks:19:0,0,10,0 --><TextBlock Text="All Songs"/></StackPanel></Button>
        <Button x:Name="Albums" Background="Transparent" HorizontalContentAlignment="Left"><StackPanel Orientation="Horizontal"><!-- Icon:Albums:19:0,0,10,0 --><TextBlock Text="Albums"/></StackPanel></Button>
        <Button x:Name="Artists" Background="Transparent" HorizontalContentAlignment="Left"><StackPanel Orientation="Horizontal"><!-- Icon:Artists:19:0,0,10,0 --><TextBlock Text="Artists"/></StackPanel></Button>
        <Button x:Name="Playlists" Background="Transparent" HorizontalContentAlignment="Left"><StackPanel Orientation="Horizontal"><!-- Icon:Playlists:19:0,0,10,0 --><TextBlock Text="Playlists"/></StackPanel></Button>
        <Button x:Name="Profile" Background="Transparent" HorizontalContentAlignment="Left"><StackPanel Orientation="Horizontal"><Grid Width="24" Height="24" Margin="0,0,10,0"><Border HorizontalAlignment="Center" VerticalAlignment="Center"><!-- Icon:Profile:19:0 --></Border><Border x:Name="SidebarAvatar" CornerRadius="12"/></Grid><TextBlock Text="Profile" VerticalAlignment="Center"/></StackPanel></Button>
        <Border Height="1" Background="#404040" Margin="0,1,8,9"/>
        <Button x:Name="Settings" Background="Transparent" HorizontalContentAlignment="Left"><StackPanel Orientation="Horizontal"><!-- Icon:Settings:19:0,0,10,0 --><TextBlock Text="Settings"/></StackPanel></Button>
        <Button x:Name="Import" Background="Transparent" HorizontalContentAlignment="Left"><StackPanel Orientation="Horizontal"><!-- Icon:Add:19:0,0,10,0 --><TextBlock Text="Import MP3s"/></StackPanel></Button>
      </StackPanel></ScrollViewer>
    </Border>
    <Grid>
    <DockPanel x:Name="LibraryView" Margin="27,21,27,0">
      <TextBlock x:Name="Notice" DockPanel.Dock="Bottom" Foreground="#CCCCCC" TextWrapping="Wrap" Visibility="Collapsed"/>
      <DockPanel DockPanel.Dock="Top">
        <Button DockPanel.Dock="Right" Visibility="Collapsed" VerticalAlignment="Top" x:Name="CreatePlaylist" HorizontalContentAlignment="Left"><StackPanel Orientation="Horizontal"><!-- Icon:Add:19:0,0,10,0 --><TextBlock Text="Create Playlist"/></StackPanel></Button>
        <Button DockPanel.Dock="Right" Visibility="Collapsed" VerticalAlignment="Top" x:Name="CreateAlbum" HorizontalContentAlignment="Left"><StackPanel Orientation="Horizontal"><!-- Icon:Add:19:0,0,10,0 --><TextBlock Text="Create Album"/></StackPanel></Button>
      <Button x:Name="PageBack" DockPanel.Dock="Left" VerticalAlignment="Top" Width="38" Height="38" Padding="0" Margin="0,0,12,12" Visibility="Collapsed" ToolTip="Go back" AutomationProperties.Name="Go back"><!-- Icon:Back:20:0 --></Button>
      <Button x:Name="TrackSort" DockPanel.Dock="Right" VerticalAlignment="Top" Visibility="Collapsed" AutomationProperties.Name="Sort songs"/>
      <TextBlock x:Name="Heading" FontSize="30" FontWeight="Bold" Margin="0,0,0,16"/>
      </DockPanel>
      <TextBox x:Name="Query" Style="{StaticResource SearchField}" DockPanel.Dock="Top" Visibility="Collapsed" Margin="0,0,0,15" AutomationProperties.Name="Search songs and albums"/>
      <ScrollViewer x:Name="PageScroll" VerticalScrollBarVisibility="Auto"><StackPanel x:Name="Content"/></ScrollViewer>
    </DockPanel>
    <ContentControl x:Name="InlineHost" Visibility="Collapsed" HorizontalContentAlignment="Stretch" VerticalContentAlignment="Stretch"/>
    </Grid>
  </DockPanel>
</Window>
'@

$brandPath = Join-Path $PSScriptRoot 'bog-music-icon.png'
if (Test-Path -LiteralPath $brandPath) {
    $brandIcon = [Windows.Media.Imaging.BitmapImage]::new()
    $brandIcon.BeginInit()
    $brandIcon.CacheOption = 'OnLoad'
    $brandIcon.UriSource = [uri]$brandPath
    $brandIcon.EndInit()
    $window.FindName('TitleBrandIcon').Source = $brandIcon
    $window.Icon = $brandIcon
} else {
    $window.FindName('TitleBrandIcon').Visibility = 'Collapsed'
}

$chrome = New-Object Windows.Shell.WindowChrome
$chrome.CaptionHeight = 44
$chrome.GlassFrameThickness = '0'
$chrome.CornerRadius = '0'
$chrome.UseAeroCaptionButtons = $false
[Windows.Shell.WindowChrome]::SetWindowChrome($window, $chrome)
[Windows.Shell.WindowChrome]::SetIsHitTestVisibleInChrome($window.FindName('CaptionButtons'), $true)
$window.FindName('MinimizeWindow').Add_Click({ $window.WindowState = 'Minimized' })
$captionMaximize = $window.FindName('MaximizeWindow')
$captionMaximize.Add_Click({
    $window.WindowState = if ($window.WindowState -eq 'Maximized') { 'Normal' } else { 'Maximized' }
})
$window.FindName('CloseWindow').Add_Click({ $window.Close() })
$captionContent = $window.FindName('WindowContent')
if (-not $SmokeTest) {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -Name MusicClientBounds -Namespace MusicApp -MemberDefinition @"
[System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)]
public struct RECT { public int Left, Top, Right, Bottom; }
[System.Runtime.InteropServices.DllImport("user32.dll")]
public static extern bool GetClientRect(System.IntPtr hwnd, out RECT rect);
[System.Runtime.InteropServices.DllImport("user32.dll")]
public static extern int MapWindowPoints(System.IntPtr from, System.IntPtr to, ref RECT rect, uint points);
"@
}
function Update-CaptionBounds {
    if ($SmokeTest -or $window.WindowState -ne 'Maximized') {
        $captionContent.Margin = '0'
        return
    }
    $source = [Windows.PresentationSource]::FromVisual($window)
    if (-not $source) { return }
    $rect = New-Object 'MusicApp.MusicClientBounds+RECT'
    if (-not [MusicApp.MusicClientBounds]::GetClientRect($source.Handle, [ref]$rect)) { return }
    $null = [MusicApp.MusicClientBounds]::MapWindowPoints($source.Handle, [IntPtr]::Zero, [ref]$rect, 2)
    $work = [Windows.Forms.Screen]::FromHandle($source.Handle).WorkingArea
    $scale = $source.CompositionTarget.TransformFromDevice
    $captionContent.Margin = [Windows.Thickness]::new(
        [math]::Max(0, $work.Left - $rect.Left) * $scale.M11,
        [math]::Max(0, $work.Top - $rect.Top) * $scale.M22,
        [math]::Max(0, $rect.Right - $work.Right) * $scale.M11,
        [math]::Max(0, $rect.Bottom - $work.Bottom) * $scale.M22)
}
$window.Add_SizeChanged({ Update-CaptionBounds })
$window.Add_LocationChanged({ Update-CaptionBounds })
$window.Add_StateChanged({
    $maximized = $window.WindowState -eq 'Maximized'
    $captionMaximize.Content = New-MusicIcon $(if ($maximized) { 'CaptionRestore' } else { 'CaptionMaximize' }) 16
    $captionMaximize.ToolTip = if ($maximized) { 'Restore' } else { 'Maximize' }
    [Windows.Automation.AutomationProperties]::SetName($captionMaximize, $captionMaximize.ToolTip)
    $null = $window.Dispatcher.BeginInvoke([action]{ Update-CaptionBounds })
})


foreach ($name in 'Search','AllSongs','Import','Heading','Query','Content','NowArt','NowTitle','NowArtist','Previous','Toggle','Next','Elapsed','Duration','Progress','Volume','LibraryView','InlineHost','Notice') {
    Set-Variable -Name $name -Value $window.FindName($name)
}
$script:inlinePages = New-Object 'System.Collections.Generic.List[object]'
function Stop-InlinePages {
    foreach ($entry in $script:inlinePages) { $entry.Frame.Continue = $false }
}
$window.Add_Closing({ Stop-InlinePages })
$window.Add_PreviewKeyDown({
    if ($_.Key -eq 'Escape' -and $script:inlinePages.Count) {
        $script:inlinePages[$script:inlinePages.Count - 1].Frame.Continue = $false
        $_.Handled = $true
    }
})
function Show-InlinePage($view, $state) {
    $state.Frame = New-Object Windows.Threading.DispatcherFrame
    $state.View = $view
    $script:inlinePages.Add($state)
    $LibraryView.Visibility = 'Collapsed'
    $InlineHost.Content = $view
    $InlineHost.Visibility = 'Visible'
    $watchdog = $null
    if ($SmokeTest) {
        $watchdog = New-Object Windows.Threading.DispatcherTimer
        $watchdog.Interval = [TimeSpan]::FromSeconds(3)
        $watchdog.Add_Tick({
            $script:inlineTestError = 'Inline page test timed out.'
            Stop-InlinePages
        })
        $watchdog.Start()
    }
    try { [Windows.Threading.Dispatcher]::PushFrame($state.Frame) }
    finally {
        if ($watchdog) { $watchdog.Stop() }
        $null = $script:inlinePages.Remove($state)
        if ($InlineHost.Content -eq $view) {
            $prior = $script:inlinePages | Where-Object { $_.Frame.Continue } | Select-Object -Last 1
            $InlineHost.Content = if ($prior) { $prior.View } else { $null }
            if (-not $prior) {
                $InlineHost.Visibility = 'Collapsed'
                $LibraryView.Visibility = 'Visible'
            }
        }
    }
}
function Show-Notice($message) {
    $Notice.Text = $message
    $Notice.Visibility = 'Visible'
}
$player = New-Object Windows.Media.MediaPlayer
$player.Volume = $Volume.Value
$script:queue = @()
$script:index = -1
$script:playing = $false
$script:shuffleEnabled = $false
$script:repeatEnabled = $false
$script:updatingProgress = $false
$script:page = 'Home'
$script:albumId = ''
function Find-Album($id) { $script:albums | Where-Object id -eq $id | Select-Object -First 1 }
function Get-Art($name) {
    if ($name) {
        try {
            $bitmap = New-Object Windows.Media.Imaging.BitmapImage
            $bitmap.BeginInit()
            $bitmap.CacheOption = 'OnLoad'
            $bitmap.CreateOptions = 'IgnoreImageCache'
            $bitmap.DecodePixelWidth = 520
            $path = if ([IO.Path]::IsPathRooted($name)) { $name } else { Join-Path $DataDirectory $name }
            $bitmap.UriSource = [uri]$path
            $bitmap.EndInit()
            $bitmap
        } catch {}
    }
}
function Get-TrackArt($song) {
    if ($song.customArtwork -and $song.art) { return $song.art }
    if ($song.albumId) {
        $album = Find-Album $song.albumId
        if ($album) { return $album.art }
    }
    $song.art
}
function Set-ArtworkBackground($border, $source) {
    $bitmap = Get-Art $source
    if (-not $bitmap) { return $false }
    $brush = New-Object Windows.Media.ImageBrush($bitmap)
    $brush.Stretch = 'UniformToFill'
    $border.Background = $brush
    $true
}
function New-Artwork($source, $color = '#4C4C4C') {
    $artwork = Read-Layout @'
<Border xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" CornerRadius="9" ClipToBounds="True">
  <Grid>
    <Viewbox Stretch="Fill">
      <Canvas Width="180" Height="126">
        <Ellipse Width="49" Height="49" Canvas.Left="109" Canvas.Top="14" Fill="#79FFFFFF"/>
        <Path Data="M 0,126 L 48,46 L 101,126 Z" Fill="#B80A0A0A"/>
        <Path Data="M 78,126 L 138,65 L 180,126 Z" Fill="#CE0C0C0C"/>
      </Canvas>
    </Viewbox>
  </Grid>
</Border>
'@
    $artwork.Background = $color
    if (Set-ArtworkBackground $artwork $source) {
        $artwork.Child = $null
    } elseif ($source -match '^artist-[a-f0-9]{64}\.jpg$') {
        $icon = New-MusicIcon 'Profile' 24
        $icon.ClearValue([Windows.FrameworkElement]::WidthProperty)
        $icon.ClearValue([Windows.FrameworkElement]::HeightProperty)
        $icon.HorizontalAlignment = 'Stretch'
        $icon.VerticalAlignment = 'Stretch'
        $artwork.Child = $icon
    }
    $artwork
}
function New-Label($value, $size = 14) {
    $label = New-Object Windows.Controls.TextBlock
    $label.Text = $value
    $label.FontSize = $size
    $label.Margin = '0,4,0,12'
    $label.TextWrapping = 'Wrap'
    $label
}
function New-Button($caption, [scriptblock]$handler) {
    $button = New-Object Windows.Controls.Button
    $button.Content = $caption
    $button.Add_Click($handler)
    $button
}
function Save-LibraryChanges($updatedSongs = $script:songs, $updatedAlbums = $script:albums, $updatedPlaylists = $script:playlists, [switch]$FromCloud) {
    if ($script:musicSession -and -not $FromCloud) {
        foreach ($group in @(
            @{kind='song';before=$script:songs;after=$updatedSongs;fields=@('title','artist','albumId','order','liked','likedOrder','audioEffects')},
            @{kind='album';before=$script:albums;after=$updatedAlbums;fields=@('title','artist')},
            @{kind='playlist';before=$script:playlists;after=$updatedPlaylists;fields=@('title','songIds')}
        )) {
            $next = @{}
            foreach ($entry in $group.after) { $next[$entry.id] = $entry }
            foreach ($entry in $group.before) {
                $replacement = $next[$entry.id]
                if (-not $replacement) {
                    Set-PocketCollectionRecord $group.kind $entry.id $null
                    continue
                }
                $changes = @{}
                foreach ($field in $group.fields) {
                    if ((ConvertTo-Json -InputObject $entry.$field -Compress -Depth 8) -cne
                        (ConvertTo-Json -InputObject $replacement.$field -Compress -Depth 8)) {
                        $changes[$field] = $replacement.$field
                    }
                }
                if ($replacement.art -and $replacement.art -ne $entry.art) { $changes['art'] = $replacement.art }
                if ($changes.Count) { Set-PocketCollectionRecord $group.kind $entry.id $changes }
            }
        }
    }
    Write-Library $updatedSongs $updatedAlbums $updatedPlaylists
    $currentId = if ($script:index -ge 0) { $script:queue[$script:index].id }
    $remainingIds = @($updatedSongs.id)
    $changedById = @{}
    foreach ($item in $updatedSongs) { $changedById[$item.id] = $item }
    $script:queue = @($script:queue | Where-Object { $_.id -in $remainingIds } | ForEach-Object { $changedById[$_.id] })
    $script:index = if ($currentId) { [array]::IndexOf(@($script:queue.id), $currentId) } else { -1 }
    $script:songs = @($updatedSongs)
    $script:albums = @($updatedAlbums)
    $script:playlists = @((Get-Content -LiteralPath $db -Raw -Encoding UTF8 | ConvertFrom-Json).playlists | Where-Object { $_ })
    if ($script:index -ge 0) {
        $current = $script:queue[$script:index]
        $NowTitle.Text = $current.title
        $NowArtist.Text = $current.artist
        if (-not (Set-ArtworkBackground $NowArt (Get-TrackArt $current))) { $NowArt.Background = '#383838' }
    } elseif ($currentId) {
        $player.Close()
        $window.FindName('EditPlayingAudio').IsEnabled = $false
        $script:playing = $false
        $Toggle.Content = New-MusicIcon 'Play'
        $NowTitle.Text = 'Nothing playing'
        $NowArtist.Text = ''
        $NowArt.Background = '#383838'
    }
    Render-Page
}
function Choose-Artwork($owner = $window) {
    $picker = New-Object Microsoft.Win32.OpenFileDialog
    $picker.Title = 'Choose Artwork'
    $picker.Filter = 'Image files (*.png, *.jpg, *.jpeg, *.bmp, *.webp)|*.png;*.jpg;*.jpeg;*.bmp;*.webp'
    $picker.CheckFileExists = $true
    if ($picker.ShowDialog($owner)) { $picker.FileName }
}
function Edit-PlaylistCover($id) {
    if ($id -notmatch '^[a-fA-F0-9-]{36}$') { return }
    $name = "playlist-$([guid]::NewGuid()).jpg"
    Edit-LibraryCover $name
    if (-not (Test-Path -LiteralPath (Join-Path $DataDirectory $name))) { return }
    Save-LibraryChanges -updatedPlaylists @(foreach ($entry in $script:playlists) {
        if ($entry.id -eq $id) {
            $entry = $entry.PSObject.Copy()
            $entry | Add-Member NoteProperty art $name -Force
        }
        $entry
    })
}
function Get-ArtistNames([string]$credit) {
    $credit -split ',\s+' | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Sort-Object -Unique
}
function Get-ArtistCoverName([string]$artist) {
    $hash = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($artist.Trim().ToUpperInvariant())
        $key = [BitConverter]::ToString($hash.ComputeHash($bytes)).Replace('-', '')
        "artist-$key.jpg"
    } finally { $hash.Dispose() }
}
function New-LibraryIdentity($art, $title, $subtitle = '', [int]$size = 48, [switch]$Compact) {
    $row = New-Object Windows.Controls.DockPanel
    $cover = New-Artwork $art
    $cover.Width = $cover.Height = $size
    $cover.Margin = '0,0,12,0'
    $null = $row.Children.Add($cover)
    $text = New-Object Windows.Controls.StackPanel
    $text.VerticalAlignment = 'Center'
    $name = New-Label $title 17
    if ($Compact) { $name.FontWeight = "Bold"; $name.Margin = "0" }
    $name.TextWrapping = 'Wrap'
    $null = $text.Children.Add($name)
    if ($subtitle) {
        $byline = New-Label $subtitle 13
        if ($Compact) { $byline.Margin = "0,2,0,0" }
        $byline.Foreground = '#BFBFBF'
        $byline.TextWrapping = 'Wrap'
        $null = $text.Children.Add($byline)
    }
    $null = $row.Children.Add($text)
    $row
}
function Select-PictureCrop($bitmap) {
    $dialog = Read-Layout @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Crop picture" Width="360" SizeToContent="Height" ResizeMode="NoResize"
        WindowStartupLocation="CenterOwner" Background="#262626" Foreground="#F3F3F3" FontFamily="Segoe UI">
  <Window.Resources><!-- SliderStyle --></Window.Resources>
  <StackPanel Margin="20">
    <Image x:Name="CropPreview" Width="224" Height="224" Margin="0,0,0,14"/>
    <TextBlock Text="Zoom"/>
    <Slider x:Name="Zoom" Minimum="1" Maximum="4" Value="1" AutomationProperties.Name="Zoom"/>
    <TextBlock Text="Horizontal position"/>
    <Slider x:Name="CropX" Minimum="0" Maximum="1" Value="0.5" AutomationProperties.Name="Horizontal position"/>
    <TextBlock Text="Vertical position"/>
    <Slider x:Name="CropY" Minimum="0" Maximum="1" Value="0.5" AutomationProperties.Name="Vertical position"/>
    <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,14,0,0">
      <Button Content="Cancel" IsCancel="True" Padding="12,6"/>
      <Button x:Name="ApplyCrop" Content="Use Picture" IsDefault="True" Padding="12,6" Margin="8,0,0,0"/>
    </StackPanel>
  </StackPanel>
</Window>
"@
    $dialog.Owner = $window
    $zoom = $dialog.FindName('Zoom')
    $horizontal = $dialog.FindName('CropX')
    $vertical = $dialog.FindName('CropY')
    $preview = $dialog.FindName('CropPreview')
    $update = {
        $side = [int][math]::Max(1, [math]::Floor([math]::Min($bitmap.PixelWidth, $bitmap.PixelHeight) / $zoom.Value))
        $left = [int][math]::Round(($bitmap.PixelWidth - $side) * $horizontal.Value)
        $top = [int][math]::Round(($bitmap.PixelHeight - $side) * $vertical.Value)
        $preview.Source = [Windows.Media.Imaging.CroppedBitmap]::new($bitmap, [Windows.Int32Rect]::new($left, $top, $side, $side))
    }.GetNewClosure()
    foreach ($slider in $zoom, $horizontal, $vertical) { $slider.Add_ValueChanged($update) }
    & $update
    $dialog.FindName('ApplyCrop').Add_Click({ $dialog.DialogResult = $true }.GetNewClosure())
    if ($dialog.ShowDialog()) { $preview.Source }
}
function Edit-LibraryCover($filename) {
    $source = Choose-Artwork
    if (-not $source) { return }
    $bitmap = Get-Art $source
    if (-not $bitmap) { Show-Notice 'Could not open that image.'; return }
    if ($filename -like 'artist-*') {
        $bitmap = Select-PictureCrop $bitmap
        if (-not $bitmap) { return }
    }
    $target = Join-Path $DataDirectory $filename
    $temp = Join-Path $DataDirectory ([guid]::NewGuid().ToString() + '.tmp')
    try {
        $encoder = New-Object Windows.Media.Imaging.JpegBitmapEncoder
        $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
        $stream = [IO.File]::Create($temp)
        try { $encoder.Save($stream) } finally { $stream.Dispose() }
        if ([IO.File]::Exists($target)) { [IO.File]::Replace($temp, $target, [NullString]::Value) }
        else { [IO.File]::Move($temp, $target) }
        Render-Page
    } catch {
        Show-Notice $_.Exception.Message
    } finally {
        if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
    }
}
function Select-Mp3Files {
    $picker = New-Object Microsoft.Win32.OpenFileDialog
    $picker.Title = 'Browse MP3s'
    $picker.Filter = 'MP3 files (*.mp3)|*.mp3'
    $picker.Multiselect = $true
    $picker.CheckFileExists = $true
    if ($picker.ShowDialog($window)) { $picker.FileNames }
}
function Test-MusicSearch([string]$query, [string[]]$fields) {
    if (-not $query.Trim()) { return $true }
    if ($query -cne $script:lastMusicSearch) {
        $terms = [regex]::Matches($query, '[\p{L}\p{M}\p{N}]+')
        if (-not $terms.Count) { return $false }
        $prefixes = ($terms | ForEach-Object { [regex]::Escape($_.Value) }) -join '[\p{L}\p{M}\p{N}]*[^\p{L}\p{M}\p{N}]+'
        $script:musicSearchPattern = '(?<![\p{L}\p{M}\p{N}])' + $prefixes
        $script:lastMusicSearch = $query
    }
    foreach ($field in $fields) {
        if ($field -match $script:musicSearchPattern) { return $true }
    }
    return $false
}
function Read-LibraryForm($caption, $labels, $values, $choices, $chooseTracks, $chooseArtwork, $prompt = '', $saveCaption = 'Save', $excludedTracks = @()) {
    $form = Read-Layout @'
<ScrollViewer xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
              xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" VerticalScrollBarVisibility="Auto">
  <StackPanel x:Name="FormFields" Margin="24" MaxWidth="580" HorizontalAlignment="Stretch"/>
</ScrollViewer>
'@
    $stack = $form.FindName('FormFields')
    $heading = New-Label $caption 27
    $heading.FontWeight = 'Bold'
    $null = $stack.Children.Add($heading)
    if ($prompt) { $null = $stack.Children.Add((New-Label $prompt)) }
    $state = @{ Accepted = $false }
    $boxes = @()
    for ($i = 0; $i -lt $labels.Count; $i++) {
        $null = $stack.Children.Add((New-Label $labels[$i]))
        $box = New-Object Windows.Controls.TextBox
        $box.Background = '#343434'
        $box.Foreground = '#F5F5F5'
        $box.Padding = '7'
        $box.Text = [string]$values[$i]
        $boxes += $box
        $null = $stack.Children.Add($box)
    }
    $list = New-Object Windows.Controls.ListBox
    $list.MaxHeight = 245
    $list.Background = '#343434'
    $list.Foreground = '#F5F5F5'
    $list.Margin = '0,12,0,0'
    $list.DisplayMemberPath = 'label'
    $trackSelection = @{ Ids = [ordered]@{}; Filtering = $false }
    if ($chooseTracks) {
        $list.ClearValue([Windows.Controls.ItemsControl]::DisplayMemberPathProperty)
        $list.SelectionMode = 'Multiple'
        $list.MaxHeight = 380
        $list.Background = '#242424'
        $list.BorderThickness = '0'
        [Windows.Automation.AutomationProperties]::SetName($list, 'Songs to add')
        $trackSearch = New-Object Windows.Controls.TextBox
        $trackSearch.Style = $window.Resources['SearchField']
        $trackSearch.Margin = '0,0,0,6'
        [Windows.Automation.AutomationProperties]::SetName($trackSearch, 'Search songs')
        $null = $stack.Children.Add((New-Label 'Search songs'))
        $null = $stack.Children.Add($trackSearch)
        $selectionCount = New-Label '0 selected' 13
        $null = $stack.Children.Add($selectionCount)
        $trackRows = foreach ($song in $script:songs) {
            if ($song.id -in $excludedTracks) { continue }
            $row = New-Object Windows.Controls.ListBoxItem
            $row.Tag = $song.id
            $row.Content = New-LibraryIdentity (Get-TrackArt $song) $song.title $song.artist 40 -Compact
            $row.Padding = '8,5'
            [Windows.Automation.AutomationProperties]::SetName($row, "$($song.title), $($song.artist)")
            @{ Row = $row; Search = @($song.title, $song.artist) }
        }
        $list.Add_SelectionChanged({
            param($sender, $eventArgs)
            if ($trackSelection.Filtering) { return }
            foreach ($row in $eventArgs.RemovedItems) { $trackSelection.Ids.Remove([string]$row.Tag) }
            foreach ($row in $eventArgs.AddedItems) { $trackSelection.Ids[[string]$row.Tag] = $true }
            $selectionCount.Text = "$($trackSelection.Ids.Count) selected"
        }.GetNewClosure())
        $filterTracks = {
            $needle = $trackSearch.Text.Trim()
            $trackSelection.Filtering = $true
            try {
                $list.Items.Clear()
                foreach ($entry in $trackRows) {
                    if (-not (Test-MusicSearch $needle $entry.Search)) { continue }
                    $null = $list.Items.Add($entry.Row)
                    $entry.Row.IsSelected = $trackSelection.Ids.Contains([string]$entry.Row.Tag)
                }
            } finally { $trackSelection.Filtering = $false }
        }.GetNewClosure()
        $trackSearch.Add_TextChanged($filterTracks)
        & $filterTracks
        $null = $stack.Children.Add($list)
    } elseif ($null -ne $choices) {
        foreach ($item in $choices) {
            $null = $list.Items.Add([pscustomobject]@{ id = $item.id; label = $item.title })
        }
        $list.SelectedIndex = 0
        $null = $stack.Children.Add($list)
    }
    $artwork = New-Object Windows.Controls.Button
    if ($chooseArtwork) {
        $artwork.Content = 'Choose new artwork'
        $artwork.Margin = '0,12,0,0'
        $artwork.Padding = '10,7'
        $artwork.Add_Click({
            $file = Choose-Artwork
            if ($file) {
                $artwork.Tag = $file
                $artwork.Content = [IO.Path]::GetFileName($file)
            }
        })
        $null = $stack.Children.Add($artwork)
    }
    $message = New-Label ''
    $message.Foreground = '#CCCCCC'
    $null = $stack.Children.Add($message)
    $save = New-Button $saveCaption {
        foreach ($box in $boxes) {
            if (-not $box.Text.Trim()) { $message.Text = 'Fill in each text field.'; return }
        }
        if ($null -ne $choices -and -not $chooseTracks -and $list.SelectedIndex -lt 0) {
            $message.Text = 'Choose an item first.'
            return
        }
        $state.Accepted = $true
        $state.Frame.Continue = $false
    }
    $save.IsDefault = $true
    $save.Padding = '18,8'
    $actions = New-Object Windows.Controls.StackPanel
    $actions.Orientation = 'Horizontal'
    $null = $actions.Children.Add($save)
    $null = $actions.Children.Add((New-Button 'Cancel' { $state.Frame.Continue = $false }))
    $null = $stack.Children.Add($actions)
    if ($SmokeTest -and $script:formTestValues) {
        for ($i = 0; $i -lt $boxes.Count; $i++) { $boxes[$i].Text = $script:formTestValues[$i] }
        if ($chooseTracks -and $list.Items.Count) { $list.SelectedIndex = 0 }
        $accepted = $true
    } else {
        Show-InlinePage $form $state
        $accepted = $state.Accepted
    }
    if ($accepted) {
        [pscustomobject]@{ values = @($boxes | ForEach-Object { $_.Text.Trim() }); ids = @(if ($chooseTracks) { $trackSelection.Ids.Keys } else { $list.SelectedItems | ForEach-Object id }); artwork = $artwork.Tag }
    }
}
function New-Playlist {
    $result = Read-LibraryForm 'Create Playlist' @('Playlist name') @('') $null $true $false
    if (-not $result) { return }
    $playlist = [pscustomobject]@{ id = [guid]::NewGuid().ToString(); title = $result.values[0]; songIds = @($result.ids); pendingPocketUpload = $true }
    Save-LibraryChanges -updatedPlaylists ($script:playlists + $playlist)
    Show-Page 'Playlist' $playlist.id
}
function New-Album {
    $result = Read-LibraryForm 'Create Album' @('Album title','Album artist') @('','') $null $false $true '' 'Create Album'
    if (-not $result) { return }
    $album = [pscustomobject]@{ id = [guid]::NewGuid().ToString(); title = $result.values[0]; artist = $result.values[1]; art = ''; pendingPocketUpload = $true }
    if ($result.artwork) {
        $album.art = $album.id + [IO.Path]::GetExtension($result.artwork)
        [IO.File]::Copy($result.artwork, (Join-Path $DataDirectory $album.art))
    }
    Save-LibraryChanges -updatedAlbums @(@($script:albums) + $album)
    Show-Page 'Album' $album.id
}
function Edit-LibraryItem($item, [switch]$Album) {
    $caption = if ($Album) { 'Edit Album' } else { 'Edit Song' }
    $result = Read-LibraryForm $caption @('Title','Artist') @($item.title,$item.artist) $null $false $true
    if (-not $result) { return }
    $edited = $item.PSObject.Copy()
    $edited.title = $result.values[0]
    $edited.artist = $result.values[1]
    if ($result.artwork) {
        $edited.art = [guid]::NewGuid().ToString() + [IO.Path]::GetExtension($result.artwork)
        [IO.File]::Copy($result.artwork, (Join-Path $DataDirectory $edited.art))
    }
    if ($Album) { Save-LibraryChanges -updatedAlbums @($script:albums | ForEach-Object { if ($_.id -eq $item.id) { $edited } else { $_ } }) }
    else { Save-LibraryChanges -updatedSongs @($script:songs | ForEach-Object { if ($_.id -eq $item.id) { $edited } else { $_ } }) }
}
function Update-PlaylistTracks($id, $songIds, [switch]$Remove) {
    $updated = foreach ($item in $script:playlists) {
        if ($item.id -ne $id) { $item; continue }
        $copy = $item.PSObject.Copy()
        $copy.songIds = if ($Remove) { @($item.songIds | Where-Object { $_ -notin $songIds }) }
                        else { @((@($item.songIds) + @($songIds)) | Where-Object { $_ } | Select-Object -Unique) }
        $copy.songIds = @($copy.songIds | Where-Object { $_ })
        $copy
    }
    Save-LibraryChanges -updatedPlaylists @($updated)
    Render-Page
}
function Get-AudioEditFilter([double]$speed, [int]$reverb) {
    $rate = [int][math]::Round(44100 * $speed)
    $filters = @("aresample=44100", "asetrate=$rate", 'aresample=44100')
    if ($reverb -gt 0) {
        $filters += [MusicApp.LiveAudioPreview]::ReverbFilter($reverb / 100.0)
    }
    $filters -join ','
}
function Initialize-LiveAudioPreview {
    if ('MusicApp.LiveAudioPreview' -as [type]) { return }
    Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;

namespace MusicApp {
    public sealed class LiveAudioPreview : IDisposable {
        private const int SampleRate = 44100;
        private const int BlockFrames = 512;
        private const uint CallbackEvent = 0x50000;
        private const uint InQueue = 0x10;
        private const int FilterTaps = 32, FilterPhases = 128;
        [StructLayout(LayoutKind.Sequential, Pack = 2)]
        private struct Format {
            public ushort Tag, Channels;
            public uint Rate, BytesPerSecond;
            public ushort Alignment, Bits, Extra;
        }
        [StructLayout(LayoutKind.Sequential)]
        private struct Header {
            public IntPtr Data;
            public uint Length, Recorded;
            public UIntPtr User;
            public uint Flags, Loops;
            public IntPtr Next, Reserved;
        }
        [DllImport("winmm.dll")] private static extern uint waveOutOpen(out IntPtr handle, uint device, ref Format format, IntPtr callback, IntPtr instance, uint flags);
        [DllImport("winmm.dll")] private static extern uint waveOutPrepareHeader(IntPtr handle, IntPtr header, uint size);
        [DllImport("winmm.dll")] private static extern uint waveOutUnprepareHeader(IntPtr handle, IntPtr header, uint size);
        [DllImport("winmm.dll")] private static extern uint waveOutWrite(IntPtr handle, IntPtr header, uint size);
        [DllImport("winmm.dll")] private static extern uint waveOutReset(IntPtr handle);
        [DllImport("winmm.dll")] private static extern uint waveOutClose(IntPtr handle);
        [DllImport("avrt.dll", CharSet = CharSet.Unicode)]
        private static extern IntPtr AvSetMmThreadCharacteristics(string taskName, ref uint taskIndex);
        [DllImport("avrt.dll")]
        private static extern bool AvRevertMmThreadCharacteristics(IntPtr handle);

        private readonly float[] samples;
        private readonly float[] output = new float[BlockFrames * 2];
        private const int TailFrames = SampleRate * 6 / 5;
        private readonly float[] history = new float[(TailFrames + 1) * 2];
        private static readonly int[] delays = {
            19, 31, 38, 47, 58, 71, 79, 91, 104, 113, 127, 139, 156, 169, 187, 203,
            224, 247, 269, 294, 318, 347, 379, 411, 449, 488, 531, 577, 628, 681,
            739, 803, 872, 947, 1027, 1113, 1199
        };
        private static readonly int[] taps = Array.ConvertAll(delays, ms => ms * SampleRate / 1000);
        private static readonly double[] gains = Array.ConvertAll(delays, ms => 0.32 * Math.Exp(-ms / 480.0));
        public static string ReverbFilter(double mix) {
            var culture = System.Globalization.CultureInfo.InvariantCulture;
            var levels = Array.ConvertAll(gains, gain => (gain * mix).ToString("0.########", culture));
            return "aformat=sample_fmts=fltp,aecho=1:1:" + String.Join("|", delays) + ":" + String.Join("|", levels) +
                ",alimiter=limit=0.98:level=0";
        }
        private readonly IntPtr[] buffers = new IntPtr[6], headers = new IntPtr[6];
        private readonly AutoResetEvent wake = new AutoResetEvent(false);
        private readonly double[] resample = new double[FilterTaps * FilterPhases];
        private float filterSpeed;
        private readonly uint headerSize = (uint)Marshal.SizeOf(typeof(Header));
        private readonly Thread worker;
        private IntPtr device;
        private volatile bool closing;
        private long position, seek = -1;
        private volatile int first, last;
        private int historyIndex;
        private int tail;
        private const int FadeFrames = 220;
        private int fadeIn = FadeFrames;
        private float wetMix;
        private double cursor;
        private readonly float waveformPeak;
        private volatile bool playing;
        public bool Playing {
            get { return playing; }
            set { playing = value; wake.Set(); }
        }
        public volatile float Speed = 1, Reverb, Volume = 1;
        public string Error { get; private set; }
        public double Duration { get { return samples.Length / (2.0 * SampleRate); } }
        public double Position { get { return Interlocked.Read(ref position) / (double)SampleRate; } }

        public LiveAudioPreview(string path) {
            byte[] bytes = File.ReadAllBytes(path);
            samples = new float[bytes.Length / sizeof(float)];
            Buffer.BlockCopy(bytes, 0, samples, 0, bytes.Length);
            if (samples.Length < 2) throw new InvalidDataException("The preview contains no audio.");
            foreach (float sample in samples) waveformPeak = Math.Max(waveformPeak, Math.Abs(sample));
            last = samples.Length / 2;
            var format = new Format { Tag = 3, Channels = 2, Rate = SampleRate, BytesPerSecond = SampleRate * 8, Alignment = 8, Bits = 32 };
            try {
                Check(waveOutOpen(out device, uint.MaxValue, ref format, wake.SafeWaitHandle.DangerousGetHandle(), IntPtr.Zero, CallbackEvent));
                for (int i = 0; i < headers.Length; i++) {
                    buffers[i] = Marshal.AllocHGlobal(BlockFrames * 8);
                    headers[i] = Marshal.AllocHGlobal((int)headerSize);
                    Marshal.StructureToPtr(new Header { Data = buffers[i], Length = BlockFrames * 8 }, headers[i], false);
                    Check(waveOutPrepareHeader(device, headers[i], headerSize));
                }
                worker = new Thread(Run) { IsBackground = true, Priority = ThreadPriority.AboveNormal };
                worker.Start();
            } catch { ReleaseDevice(); wake.Dispose(); throw; }
        }
        public void SetRange(double start, double end) {
            int frames = samples.Length / 2;
            first = Math.Min(frames - 1, (int)(start * frames));
            last = Math.Max(first + 1, (int)(end * frames));
        }
        public double[] GetWaveform(double start, double span, int bars) {
            var peaks = new double[bars];
            int frames = samples.Length / 2;
            for (int bar = 0; bar < bars; bar++) {
                int from = Math.Min(frames - 1, (int)((start + span * bar / bars) * frames));
                int to = Math.Min(frames, Math.Max(from + 1, (int)((start + span * (bar + 1) / bars) * frames)));
                float peak = 0;
                for (int i = from * 2; i < to * 2; i++) peak = Math.Max(peak, Math.Abs(samples[i]));
                peaks[bar] = waveformPeak > 0 ? peak / waveformPeak : 0;
            }
            return peaks;
        }
        public void Seek(double seconds) {
            long target = Math.Max(first, Math.Min(last, (long)(seconds * SampleRate)));
            Interlocked.Exchange(ref position, target);
            Interlocked.Exchange(ref seek, target);
            wake.Set();
        }
        private static void Check(uint result) {
            if (result != 0) throw new IOException("Windows audio output error " + result + ".");
        }
        private void UpdateResampler(float speed) {
            double cutoff = Math.Min(1.0, 1.0 / speed) * 0.95;
            for (int phase = 0; phase < FilterPhases; phase++) {
                int offset = phase * FilterTaps;
                double sum = 0;
                for (int tap = 0; tap < FilterTaps; tap++) {
                    double distance = tap - (FilterTaps / 2 - 1) - phase / (double)FilterPhases;
                    double angle = Math.PI * distance * cutoff;
                    double sinc = angle == 0 ? cutoff : cutoff * Math.Sin(angle) / angle;
                    double window = 0.5 + 0.5 * Math.Cos(Math.PI * distance / (FilterTaps / 2));
                    sum += resample[offset + tap] = sinc * window;
                }
                for (int tap = 0; tap < FilterTaps; tap++) resample[offset + tap] /= sum;
            }
            filterSpeed = speed;
        }
        private double Sample(double frame, int channel, float speed) {
            int index = (int)frame;
            if (speed == 1 && frame == index)
                return samples[Math.Max(first, Math.Min(last - 1, index)) * 2 + channel];
            int offset = (int)((frame - index) * FilterPhases) * FilterTaps;
            double value = 0;
            for (int tap = 0; tap < FilterTaps; tap++) {
                int source = Math.Max(first, Math.Min(last - 1, index + tap - (FilterTaps / 2 - 1)));
                value += samples[source * 2 + channel] * resample[offset + tap];
            }
            return value;
        }
        private void Render() {
            float speed = Speed, wet = Reverb;
            if (speed != filterSpeed) UpdateResampler(speed);
            for (int i = 0; i < BlockFrames; i++) {
                bool inTail = cursor >= last;
                if (inTail && (tail >= TailFrames || wet <= 0)) {
                    Array.Clear(output, i * 2, output.Length - i * 2);
                    playing = false;
                    break;
                }
                for (int channel = 0; channel < 2; channel++) {
                    double dry = inTail ? 0 : Sample(cursor, channel, speed);
                    history[historyIndex + channel] = (float)dry;
                    double reflections = 0;
                    if (wetMix > 0) {
                        for (int tap = 0; tap < taps.Length; tap++) {
                            int offset = (historyIndex - taps[tap] * 2 + history.Length) % history.Length;
                            reflections += history[offset + channel] * gains[tap];
                        }
                    }
                    double edgeGain = Math.Min((FadeFrames - fadeIn) / (double)FadeFrames,
                        Math.Min(1.0, (last - cursor) / (speed * FadeFrames)));
                    double value = dry * edgeGain + wetMix * reflections;
                    double magnitude = Math.Abs(value);
                    if (wetMix > 0 && magnitude > 0.8)
                        value = Math.Sign(value) * (0.8 + 0.2 * Math.Tanh((magnitude - 0.8) / 0.2));
                    output[i * 2 + channel] = (float)(value * Volume);
                }
                if (fadeIn > 0) fadeIn--;
                wetMix += (wet - wetMix) / 128;
                historyIndex = (historyIndex + 2) % history.Length;
                if (inTail) tail++;
                else cursor = Math.Min(last, cursor + speed);
            }
            Interlocked.Exchange(ref position, (long)cursor);
        }
        private void Run() {
            uint taskIndex = 0;
            IntPtr audioTask = AvSetMmThreadCharacteristics("Pro Audio", ref taskIndex);
            try {
                int nextBuffer = 0;
                while (!closing) {
                    long target = Interlocked.Exchange(ref seek, -1);
                    if (target >= 0) {
                        waveOutReset(device);
                        nextBuffer = 0;
                        cursor = target;
                        historyIndex = 0;
                        tail = 0;
                        fadeIn = FadeFrames;
                        wetMix = Reverb;
                        Array.Clear(history, 0, history.Length);
                    }
                    while (Playing && !closing) {
                        int i = nextBuffer;
                        var header = (Header)Marshal.PtrToStructure(headers[i], typeof(Header));
                        if ((header.Flags & InQueue) != 0) break;
                        Render();
                        Marshal.Copy(output, 0, buffers[i], output.Length);
                        Check(waveOutWrite(device, headers[i], headerSize));
                        nextBuffer = (i + 1) % headers.Length;
                    }
                    wake.WaitOne();
                }
            } catch (Exception error) { Error = error.Message; Playing = false; }
            finally {
                if (audioTask != IntPtr.Zero) AvRevertMmThreadCharacteristics(audioTask);
            }
        }
        private void ReleaseDevice() {
            if (device == IntPtr.Zero) return;
            waveOutReset(device);
            for (int i = 0; i < headers.Length; i++) {
                if (headers[i] != IntPtr.Zero) {
                    waveOutUnprepareHeader(device, headers[i], headerSize);
                    Marshal.FreeHGlobal(headers[i]);
                }
                if (buffers[i] != IntPtr.Zero) Marshal.FreeHGlobal(buffers[i]);
            }
            waveOutClose(device);
            device = IntPtr.Zero;
        }
        public void Dispose() {
            closing = true;
            wake.Set();
            if (worker != null) worker.Join();
            ReleaseDevice();
            wake.Dispose();
        }
    }
}
'@
}
function Open-AudioEditor($song) {
    $ffmpeg = Join-Path $PSScriptRoot 'converter-bin\ffmpeg.exe'
    if (-not [IO.File]::Exists($ffmpeg)) {
        $ffmpeg = (Get-Command ffmpeg -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
    }
    if (-not $ffmpeg) { Show-Notice 'FFmpeg is required to edit audio.'; return }
    $source = Join-Path $DataDirectory $song.file
    if (-not [IO.File]::Exists($source)) { Show-Notice 'The audio file is unavailable on this PC.'; return }
    $editorPage = @{}
    $editor = Read-Layout @'
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
      Background="#202020" TextElement.Foreground="#F5F5F5" TextElement.FontFamily="Segoe UI">
  <Grid.Resources>
    <!-- SliderStyle -->
    <Style TargetType="Button">
      <Setter Property="Padding" Value="12,7"/><Setter Property="Margin" Value="0,0,8,0"/>
      <Setter Property="Background" Value="#414141"/><Setter Property="Foreground" Value="#F5F5F5"/>
      <Setter Property="BorderThickness" Value="0"/>
    </Style>
    <Style TargetType="TextBox">
      <Setter Property="Background" Value="#303030"/><Setter Property="Foreground" Value="#F5F5F5"/>
      <Setter Property="Padding" Value="7,5"/>
    </Style>
  </Grid.Resources>
  <DockPanel Margin="24" MaxWidth="1000">
    <TextBlock DockPanel.Dock="Top" Text="Edit Audio" FontSize="25" FontWeight="Bold" Margin="0,0,0,14"/>
    <StackPanel DockPanel.Dock="Bottom" Margin="0,12,0,0">
      <TextBlock x:Name="EditStatus" TextWrapping="Wrap" Foreground="#CCCCCC" Margin="0,0,0,8"/>
      <StackPanel Orientation="Horizontal">
        <Button x:Name="SaveAudio" Content="Save" IsEnabled="False" FontWeight="Bold"/>
        <Button x:Name="SaveNewAudio" Content="Save as New Song" IsEnabled="False"/>
        <Button x:Name="CancelAudio" Content="Cancel"/>
      </StackPanel>
    </StackPanel>
    <ScrollViewer VerticalScrollBarVisibility="Auto">
      <StackPanel x:Name="AudioFields" IsEnabled="False">
        <TextBlock x:Name="TrimLabel" Text="Trim" FontWeight="SemiBold" Margin="0,0,0,6"/>
        <Grid x:Name="Waveform" Height="92" Background="#303033" ClipToBounds="True" Cursor="SizeWE"
              ToolTip="Drag the handles to trim. Click or drag the waveform to seek." AutomationProperties.Name="Trim waveform">

          <Canvas IsHitTestVisible="False">
            <Path x:Name="WaveBars" Fill="#E3E6EC"><Path.RenderTransform><ScaleTransform/></Path.RenderTransform></Path>
            <Rectangle x:Name="TrimBefore" Fill="#B5202020"/>
            <Rectangle x:Name="TrimAfter" Fill="#B5202020"/>
            <Rectangle x:Name="TrimStart" Fill="#EAEAEA" Width="7" RadiusX="3.5" RadiusY="3.5" Canvas.Top="4"/>
            <Rectangle x:Name="TrimEnd" Fill="#EAEAEA" Width="7" RadiusX="3.5" RadiusY="3.5" Canvas.Top="4"/>
            <Rectangle x:Name="WavePlayhead" Fill="#FFFFFF" Width="2"/>
          </Canvas>
        </Grid>
        <DockPanel Margin="0,9,0,12">
          <Button x:Name="ListenEdit" Background="#ECECEC" Foreground="#202020" Width="36" Height="36" Padding="0"
                  ToolTip="Play preview" AutomationProperties.Name="Play or pause preview">
            <Button.Template>
              <ControlTemplate TargetType="Button">
                <Border x:Name="PreviewCircle" Background="{TemplateBinding Background}" CornerRadius="18">
                  <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                </Border>
                <ControlTemplate.Triggers>
                  <Trigger Property="IsEnabled" Value="False"><Setter TargetName="PreviewCircle" Property="Opacity" Value="0.45"/></Trigger>
                </ControlTemplate.Triggers>
              </ControlTemplate>
            </Button.Template>
            <!-- Icon:Play:20:0 -->
          </Button>
          <Slider x:Name="EditSeek" Minimum="0" Maximum="1" IsMoveToPointEnabled="True" AutomationProperties.Name="Preview position"/>
        </DockPanel>
        <TextBlock x:Name="SpeedLabel" FontWeight="SemiBold"/>
        <Slider x:Name="EditSpeed" Minimum="0.25" Maximum="3" Value="1" TickFrequency="0.05" SmallChange="0.05" IsSnapToTickEnabled="True" AutomationProperties.Name="Speed"/>
        <TextBlock x:Name="ReverbLabel" FontWeight="SemiBold" Margin="0,8,0,0"/>
        <Slider x:Name="EditReverb" Minimum="0" Maximum="100" TickFrequency="1" SmallChange="1" IsSnapToTickEnabled="True" AutomationProperties.Name="Reverb"/>
        <DockPanel Margin="0,16,0,0">
          <StackPanel Width="174" Margin="0,0,15,0">
            <Image x:Name="EditCover" Width="70" Height="70" HorizontalAlignment="Left" Stretch="UniformToFill"/>
            <Button x:Name="PickCover" Content="Choose Cover Art" Margin="0,6,0,0"/>
            <Button x:Name="ReuseCover" Content="Reuse Cover Art" Margin="0,5,0,0"/>
          </StackPanel>
          <StackPanel>
            <TextBlock Text="Title" FontWeight="SemiBold"/>
            <DockPanel Margin="0,4,0,10">
              <Button x:Name="ReuseTitle" DockPanel.Dock="Right" Content="Reuse Title" Margin="7,0,0,0"/>
              <TextBox x:Name="EditTitle" AutomationProperties.Name="Title"/>
            </DockPanel>
            <TextBlock Text="Artists (separate with commas)" FontWeight="SemiBold"/>
            <DockPanel Margin="0,4,0,0">
              <Button x:Name="ReuseArtists" DockPanel.Dock="Right" Content="Reuse Artist(s)" Margin="7,0,0,0"/>
              <TextBox x:Name="EditArtists" AutomationProperties.Name="Artists"/>
            </DockPanel>
          </StackPanel>
        </DockPanel>
      </StackPanel>
    </ScrollViewer>
  </DockPanel>
</Grid>
'@
    $editor.FindName('CancelAudio').Add_Click({ $editorPage.Frame.Continue = $false })
    foreach ($name in 'EditStatus','SaveAudio','SaveNewAudio','AudioFields','TrimLabel','Waveform','WaveBars','TrimBefore','TrimAfter','TrimStart','TrimEnd','WavePlayhead','ListenEdit','EditSeek','SpeedLabel','ReverbLabel','EditSpeed','EditReverb','EditCover','PickCover','ReuseCover','EditTitle','ReuseTitle','EditArtists','ReuseArtists') {
        Set-Variable -Name $name -Value $editor.FindName($name)
    }
    $originalCover = Get-TrackArt $song
    $EditCover.Source = Get-Art $originalCover
    $EditTitle.Text = $song.title
    $EditArtists.Text = $song.artist
    $audioEdit = @{ Start = 0.0; End = 1.0; ViewStart = 0.0; ViewSpan = 1.0; Duration = 0.0; Drag = ''; Cursor = 0.0; Artwork = ''; Process = $null; Seeking = $false }
    $work = [IO.Directory]::CreateDirectory((Join-Path ([IO.Path]::GetTempPath()) ('BogMusic-Edit-' + [guid]::NewGuid()))).FullName
    $renderFile = Join-Path $work 'edit.mp3'
    $pcmFile = Join-Path $work 'preview.pcm'
    $editTimer = [Windows.Threading.DispatcherTimer]::new()
    $editTimer.Interval = [TimeSpan]::FromMilliseconds(100)
    $waveBarCount = 400
    function Update-WaveformBars {
        $peaks = $audioEdit.Live.GetWaveform($audioEdit.ViewStart, $audioEdit.ViewSpan, $waveBarCount)
        $geometry = [Windows.Media.StreamGeometry]::new()
        $path = $geometry.Open()
        try {
            for ($i = 0; $i -lt $peaks.Length; $i++) {
                $half = [math]::Max(1.0, $peaks[$i] * 42)
                $path.BeginFigure([Windows.Point]::new($i, 50 - $half), $true, $true)
                $path.LineTo([Windows.Point]::new($i + 0.72, 50 - $half), $true, $false)
                $path.LineTo([Windows.Point]::new($i + 0.72, 50 + $half), $true, $false)
                $path.LineTo([Windows.Point]::new($i, 50 + $half), $true, $false)
            }
        } finally { $path.Close() }
        $geometry.Freeze()
        $WaveBars.Data = $geometry
    }
    function Update-TrimDisplay {
        $width = $Waveform.ActualWidth
        $height = $Waveform.ActualHeight
        $Waveform.Clip = [Windows.Media.RectangleGeometry]::new([Windows.Rect]::new(0, 0, $width, $height), 12, 12)
        $WaveBars.RenderTransform.ScaleX = $width / $waveBarCount
        $WaveBars.RenderTransform.ScaleY = $height / 100
        $start = $width * ($audioEdit.Start - $audioEdit.ViewStart) / $audioEdit.ViewSpan
        $end = $width * ($audioEdit.End - $audioEdit.ViewStart) / $audioEdit.ViewSpan
        $TrimBefore.Width = [math]::Max(0.0, [math]::Min($width, $start))
        $after = [math]::Max(0.0, [math]::Min($width, $end))
        $TrimAfter.Width = $width - $after
        [Windows.Controls.Canvas]::SetLeft($TrimAfter, $after)
        $TrimStart.Visibility = if ($start -ge 0 -and $start -le $width) { 'Visible' } else { 'Collapsed' }
        $TrimEnd.Visibility = if ($end -ge 0 -and $end -le $width) { 'Visible' } else { 'Collapsed' }
        [Windows.Controls.Canvas]::SetLeft($TrimStart, [math]::Min($start, [math]::Max(0.0, $width - 7)))
        [Windows.Controls.Canvas]::SetLeft($TrimEnd, [math]::Max(0.0, $end - 7))
        $TrimBefore.Height = $TrimAfter.Height = $height
        $TrimStart.Height = $TrimEnd.Height = [math]::Max(0, $height - 8)
        $WavePlayhead.Height = $height
        $cursor = ($audioEdit.Cursor - $audioEdit.ViewStart) / $audioEdit.ViewSpan
        $WavePlayhead.Visibility = if ($cursor -ge 0 -and $cursor -le 1) { 'Visible' } else { 'Collapsed' }
        [Windows.Controls.Canvas]::SetLeft($WavePlayhead, $cursor * [math]::Max(0.0, $width - 2))
        $from = $audioEdit.Start * $audioEdit.Duration
        $to = $audioEdit.End * $audioEdit.Duration
        $TrimLabel.Text = 'Trim  {0:0.00}s – {1:0.00}s' -f $from, $to
    }
    function Update-AudioEditLabels {
        $SpeedLabel.Text = 'Speed  {0:0.00}x' -f $EditSpeed.Value
        $ReverbLabel.Text = 'Reverb  {0:0}%' -f $EditReverb.Value
    }
    function Move-AudioEditCursor([double]$fraction) {
        $audioEdit.Cursor = [math]::Max($audioEdit.Start, [math]::Min($audioEdit.End, $fraction))
        $wasSeeking = $audioEdit.Seeking
        $audioEdit.Seeking = $true
        $EditSeek.Value = ($audioEdit.Cursor - $audioEdit.Start) / ($audioEdit.End - $audioEdit.Start)
        $audioEdit.Seeking = $wasSeeking
        if (-not $wasSeeking -and $audioEdit.Live) { $audioEdit.Live.Seek($audioEdit.Cursor * $audioEdit.Duration) }
        Update-TrimDisplay
    }
    function Set-WaveformPoint($mouse) {
        $point = $audioEdit.ViewStart + $audioEdit.ViewSpan * $mouse.GetPosition($Waveform).X / $Waveform.ActualWidth
        if ($audioEdit.Drag -eq 'Seek') {
            Move-AudioEditCursor $point
            return
        }
        $gap = [math]::Min(1.0, 0.05 / $audioEdit.Duration)
        if ($audioEdit.Drag -eq 'Start') {
            $audioEdit.Start = [math]::Max(0.0, [math]::Min($audioEdit.End - $gap, $point))
        } else {
            $audioEdit.End = [math]::Min(1.0, [math]::Max($audioEdit.Start + $gap, $point))
        }
        if ($audioEdit.Live) { $audioEdit.Live.SetRange($audioEdit.Start, $audioEdit.End) }
        Move-AudioEditCursor $audioEdit.Cursor
    }
    function Set-AudioPreviewPlaying([bool]$playing) {
        $audioEdit.PreviewPlaying = $playing
        $ListenEdit.Content = New-MusicIcon $(if ($playing) { 'Pause' } else { 'Play' })
        $ListenEdit.ToolTip = if ($playing) { 'Pause preview' } else { 'Play preview' }
    }
    function Start-AudioEditProcess($mode, $arguments, $message) {
        $startInfo = [Diagnostics.ProcessStartInfo]::new($ffmpeg, $arguments)
        $startInfo.UseShellExecute = $false
        $startInfo.CreateNoWindow = $true
        $startInfo.RedirectStandardError = $true
        $audioEdit.Process = [Diagnostics.Process]::Start($startInfo)
        $audioEdit.Diagnostics = $audioEdit.Process.StandardError.ReadToEndAsync()
        $audioEdit.Mode = $mode
        $SaveAudio.IsEnabled = $SaveNewAudio.IsEnabled = $false
        $AudioFields.IsEnabled = $false
        $EditStatus.Text = $message
    }
    function Start-AudioEditRender($mode) {
        if ($audioEdit.Process) { return }
        if ($mode -in 'Replace','New' -and -not ($EditTitle.Text.Trim() -and $EditArtists.Text.Trim())) {
            $EditStatus.Text = 'Enter a title and at least one artist.'
            return
        }
        $audioEdit.Live.Playing = $false
        Set-AudioPreviewPlaying $false
        $culture = [Globalization.CultureInfo]::InvariantCulture
        $from = ($audioEdit.Start * $audioEdit.Duration).ToString('0.######', $culture)
        $length = (($audioEdit.End - $audioEdit.Start) * $audioEdit.Duration).ToString('0.######', $culture)
        $filter = Get-AudioEditFilter $EditSpeed.Value $EditReverb.Value
        try {
            Start-AudioEditProcess $mode "-nostdin -hide_banner -loglevel error -y -ss $from -i `"$source`" -af `"atrim=duration=$length,$filter`" -map 0:a:0 -vn -c:a libmp3lame -q:a 0 `"$renderFile`"" 'Rendering audio…'
        } catch { $EditStatus.Text = $_.Exception.Message }
    }
    $Waveform.Add_SizeChanged({ Update-TrimDisplay })
    $Waveform.Add_PreviewMouseWheel({
        param($sender, $eventArgs)
        if (-not $audioEdit.Live -or $sender.ActualWidth -le 0) { return }
        $steps = $eventArgs.Delta / 120.0
        if ([Windows.Input.Keyboard]::Modifiers -band [Windows.Input.ModifierKeys]::Shift) {
            $nextStart = $audioEdit.ViewStart - $steps * $audioEdit.ViewSpan / 4
        } else {
            $anchor = [math]::Max(0.0, [math]::Min(1.0, $eventArgs.GetPosition($sender).X / $sender.ActualWidth))
            $minSpan = [math]::Min(1.0, 0.5 / $audioEdit.Duration)
            $nextSpan = [math]::Max($minSpan, [math]::Min(1.0, $audioEdit.ViewSpan * [math]::Pow(0.75, $steps)))
            $nextStart = $audioEdit.ViewStart + $anchor * ($audioEdit.ViewSpan - $nextSpan)
            $audioEdit.ViewSpan = $nextSpan
        }
        $audioEdit.ViewStart = [math]::Max(0.0, [math]::Min(1.0 - $audioEdit.ViewSpan, $nextStart))
        Update-WaveformBars
        Update-TrimDisplay
        $eventArgs.Handled = $true
    })
    $Waveform.Add_PreviewMouseLeftButtonDown({
        param($sender, $eventArgs)
        if ($audioEdit.Duration -le 0 -or $sender.ActualWidth -le 0) { return }
        $point = $eventArgs.GetPosition($sender).X
        $startDistance = if ($TrimStart.Visibility -eq 'Visible') { [math]::Abs($point - ($audioEdit.Start - $audioEdit.ViewStart) * $sender.ActualWidth / $audioEdit.ViewSpan) } else { [double]::PositiveInfinity }
        $endDistance = if ($TrimEnd.Visibility -eq 'Visible') { [math]::Abs($point - ($audioEdit.End - $audioEdit.ViewStart) * $sender.ActualWidth / $audioEdit.ViewSpan) } else { [double]::PositiveInfinity }
        $audioEdit.Drag = if ($startDistance -le 12 -and $startDistance -le $endDistance) { 'Start' }
            elseif ($endDistance -le 12) { 'End' }
            else { 'Seek' }
        $eventArgs.Handled = $true
        if ($sender.CaptureMouse() -and $audioEdit.Drag -eq 'Seek') { Set-WaveformPoint $eventArgs }
    })
    $Waveform.Add_PreviewMouseMove({
        param($sender, $eventArgs)
        if ($sender.IsMouseCaptured -and $eventArgs.LeftButton -eq 'Pressed') {
            Set-WaveformPoint $eventArgs
            $eventArgs.Handled = $true
        }
    })
    $Waveform.Add_PreviewMouseLeftButtonUp({
        param($sender, $eventArgs)
        if ($sender.IsMouseCaptured) { $sender.ReleaseMouseCapture(); $eventArgs.Handled = $true }
    })
    $Waveform.Add_LostMouseCapture({ $audioEdit.Drag = '' })
    foreach ($control in $EditSpeed,$EditReverb) {
        $control.Add_ValueChanged({
            Update-AudioEditLabels
            if ($audioEdit.Live) {
                $audioEdit.Live.Speed = [single]$EditSpeed.Value
                $audioEdit.Live.Reverb = [single]($EditReverb.Value / 100)
            }
        })
    }
    Update-AudioEditLabels
    $PickCover.Add_Click({
        $path = Choose-Artwork
        if ($path) {
            $bitmap = Get-Art $path
            if ($bitmap) { $audioEdit.Artwork = $path; $EditCover.Source = $bitmap }
            else { $EditStatus.Text = 'This artwork could not be opened.' }
        }
    })
    $ReuseCover.Add_Click({ $audioEdit.Artwork = ''; $EditCover.Source = Get-Art $originalCover })
    $ReuseTitle.Add_Click({ $EditTitle.Text = $song.title })
    $ReuseArtists.Add_Click({ $EditArtists.Text = $song.artist })
    $SaveAudio.Add_Click({ Start-AudioEditRender 'Replace' })
    $SaveNewAudio.Add_Click({ Start-AudioEditRender 'New' })
    $ListenEdit.Add_Click({
        if (-not $audioEdit.Live) { return }
        if (-not $audioEdit.Live.Playing -and $audioEdit.Cursor -ge $audioEdit.End) {
            Move-AudioEditCursor $audioEdit.Start
        }
        $audioEdit.Live.Playing = -not $audioEdit.Live.Playing
        Set-AudioPreviewPlaying $audioEdit.Live.Playing
    })
    $EditSeek.Add_ValueChanged({
        if ($audioEdit.Seeking) { return }
        $audioEdit.Cursor = $audioEdit.Start + ($audioEdit.End - $audioEdit.Start) * $EditSeek.Value
        Update-TrimDisplay
        if ($audioEdit.Live) { $audioEdit.Live.Seek($audioEdit.Cursor * $audioEdit.Duration) }
    })
    $editTimer.Add_Tick({
        if ($audioEdit.Process -and $audioEdit.Process.HasExited -and $audioEdit.Diagnostics.IsCompleted) {
            $code = $audioEdit.Process.ExitCode
            $audioEdit.Process.Dispose()
            $audioEdit.Process = $null
            try {
                $log = $audioEdit.Diagnostics.GetAwaiter().GetResult()
                if ($code) {
                    $detail = ($log -split '\r?\n' | Where-Object { $_.Trim() } | Select-Object -Last 1)
                    throw "FFmpeg could not process the audio. $detail"
                }
                switch ($audioEdit.Mode) {
                    'Waveform' {
                        $audioEdit.Live = [MusicApp.LiveAudioPreview]::new($pcmFile)
                        $audioEdit.Live.Volume = [single]$Volume.Value
                        $script:activeAudioPreview = $audioEdit.Live
                        $audioEdit.Duration = $audioEdit.Live.Duration
                        Update-WaveformBars
                        Update-TrimDisplay
                    }
                    default {
                        $newSong = $audioEdit.Mode -eq 'New'
                        $stem = [guid]::NewGuid().ToString()
                        $edited = if ($newSong) {
                            [pscustomobject]@{ id = $stem; title = ''; artist = ''; file = ''; albumId = ''; order = 1; art = [string]$originalCover }
                        } else { $song.PSObject.Copy() }
                        $edited.title = $EditTitle.Text.Trim()
                        $edited.artist = $EditArtists.Text.Trim()
                        $edited.file = "$stem.mp3"
                        if ($audioEdit.Artwork) {
                            $edited.art = "$stem-track" + [IO.Path]::GetExtension($audioEdit.Artwork)
                            [IO.File]::Copy($audioEdit.Artwork, (Join-Path $DataDirectory $edited.art))
                            $edited | Add-Member NoteProperty customArtwork $true -Force
                        }
                        [IO.File]::Copy($renderFile, (Join-Path $DataDirectory $edited.file))
                        $updated = if ($newSong) { @($script:songs) + $edited } else {
                            $script:songs | ForEach-Object { if ($_.id -eq $song.id) { $edited } else { $_ } }
                        }
                        Save-LibraryChanges -updatedSongs @($updated)
                        if (-not $newSong -and $script:index -ge 0 -and $script:queue[$script:index].id -eq $song.id) {
                            $player.Open([uri](Join-Path $DataDirectory $edited.file))
                            $script:listeningStarted = $false
                        }
                        $editorPage.Frame.Continue = $false
                    }
                }
                $EditStatus.Text = ''
            } catch { $EditStatus.Text = $_.Exception.Message }
            $AudioFields.IsEnabled = $SaveAudio.IsEnabled = $SaveNewAudio.IsEnabled = $audioEdit.Duration -gt 0
        }
        if ($audioEdit.Live) {
            if ($audioEdit.Live.Error) {
                $EditStatus.Text = $audioEdit.Live.Error
                $ListenEdit.IsEnabled = $false
            }
            if ($audioEdit.PreviewPlaying -ne $audioEdit.Live.Playing) {
                if (-not $audioEdit.Live.Playing -and -not $audioEdit.Live.Error) {
                    Move-AudioEditCursor $audioEdit.Start
                }
                Set-AudioPreviewPlaying $audioEdit.Live.Playing
            }
            if (-not $audioEdit.Drag -and $audioEdit.PreviewPlaying) {
                $audioEdit.Seeking = $true
                Move-AudioEditCursor ($audioEdit.Live.Position / $audioEdit.Duration)
                $audioEdit.Seeking = $false
            }
        }
    })
    $playbackControls = @{}
    try {
        foreach ($name in 'Shuffle','Previous','Toggle','Next','Repeat') {
            $control = $window.FindName($name)
            $playbackControls[$name] = $control.IsEnabled
            $control.IsEnabled = $false
        }
        if ($script:playing) {
            $player.Pause()
            $script:playing = $false
            $Toggle.Content = New-MusicIcon 'Play'
        }
        Initialize-LiveAudioPreview
        Start-AudioEditProcess 'Waveform' "-nostdin -hide_banner -loglevel error -y -i `"$source`" -map 0:a:0 -ac 2 -ar 44100 -f f32le `"$pcmFile`"" 'Loading waveform.'
        $editTimer.Start()
        Show-InlinePage $editor $editorPage
    } finally {
        foreach ($name in $playbackControls.Keys) { $window.FindName($name).IsEnabled = $playbackControls[$name] }
        $editTimer.Stop()
        if ($audioEdit.Live) {
            if ($script:activeAudioPreview -eq $audioEdit.Live) { $script:activeAudioPreview = $null }
            $audioEdit.Live.Dispose()
        }
        if ($audioEdit.Process) {
            if (-not $audioEdit.Process.HasExited) { $audioEdit.Process.Kill(); $audioEdit.Process.WaitForExit() }
            $audioEdit.Process.Dispose()
        }
        foreach ($file in $renderFile,$pcmFile) { [IO.File]::Delete($file) }
        [IO.Directory]::Delete($work)
    }
}
function Invoke-SongAction($song, $action) {
    switch ($action) {
        'Favorite' {
            $edited = $song.PSObject.Copy()
            $edited | Add-Member NoteProperty liked (-not [bool]$song.liked) -Force
            Save-LibraryChanges -updatedSongs @($script:songs | ForEach-Object { if ($_.id -eq $song.id) { $edited } else { $_ } })
        }
        'Edit' { Edit-LibraryItem $song }
        'EditAudio' { Open-AudioEditor $song }
        'Remove' {
            $answer = Read-LibraryForm 'Remove Song' @() @() $null $false $false "Remove `"$($song.title)`" from your library and playlists?" 'Remove Song'
            if (-not $answer) { return }
            $updated = foreach ($playlist in $script:playlists) {
                $copy = $playlist.PSObject.Copy()
                $copy.songIds = @($playlist.songIds | Where-Object { $_ -ne $song.id })
                $copy
            }
            Save-LibraryChanges -updatedSongs @($script:songs | Where-Object id -ne $song.id) -updatedPlaylists @($updated)
        }
        'Playlist' {
            if (-not $script:playlists.Count) { Show-Notice 'Create a playlist from the sidebar first.'; return }
            $result = Read-LibraryForm 'Add to Playlist' @() @() $script:playlists $false $false
            if (-not $result) { return }
            $updated = foreach ($playlist in $script:playlists) {
                if ($playlist.id -eq $result.ids[0] -and $song.id -notin $playlist.songIds) {
                    $copy = $playlist.PSObject.Copy()
                    $copy.songIds = @($playlist.songIds) + $song.id
                    $copy
                } else { $playlist }
            }
            Save-LibraryChanges -updatedPlaylists @($updated)
        }
        'Album' {
            if (-not $script:albums.Count) { Show-Notice 'Create an album from the Albums tab first.'; return }
            $caption = if ($song.albumId) { 'Move Song to Another Album' } else { 'Add to Album' }
            $result = Read-LibraryForm $caption @() @() $script:albums $false $false
            if (-not $result -or $song.albumId -eq $result.ids[0]) { return }
            $edited = $song.PSObject.Copy()
            $edited.albumId = $result.ids[0]
            $last = $script:songs | Where-Object albumId -eq $edited.albumId | Measure-Object -Property order -Maximum
            $edited.order = [int]$last.Maximum + 1
            Save-LibraryChanges -updatedSongs @($script:songs | ForEach-Object { if ($_.id -eq $song.id) { $edited } else { $_ } })
        }
    }
}
function New-LibraryContextMenu {
    Read-Layout @'
<ContextMenu xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
             xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
             Foreground="#F4F4F4" FontFamily="Segoe UI" FontSize="13" MinWidth="176">
  <ContextMenu.Template>
    <ControlTemplate TargetType="ContextMenu">
      <Border Background="#2D2D2D" BorderBrush="#494949" BorderThickness="1" CornerRadius="10" Padding="5">
        <ItemsPresenter/>
      </Border>
    </ControlTemplate>
  </ContextMenu.Template>
  <ContextMenu.Resources>
    <Style TargetType="MenuItem">
      <Setter Property="Foreground" Value="#F4F4F4"/>
      <Setter Property="Padding" Value="12,8"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="MenuItem">
            <Border x:Name="Entry" Background="Transparent" CornerRadius="6" Padding="{TemplateBinding Padding}">
              <ContentPresenter ContentSource="Header" RecognizesAccessKey="True"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsHighlighted" Value="True">
                <Setter TargetName="Entry" Property="Background" Value="#454545"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </ContextMenu.Resources>
</ContextMenu>
'@
}
function Add-SongMenu($container, $song, $baseColor = 'Transparent') {
    $menu = New-LibraryContextMenu
    $favorite = if ($song.liked) { 'Remove Favorite' } else { 'Favorite' }
    $labels = [ordered]@{ Favorite = $favorite; Edit = 'Edit'; EditAudio = 'Edit Audio'; Remove = 'Remove'; Playlist = 'Add to Playlist'; Album = 'Add to Album' }
    if ($script:page -eq 'Playlist') { $labels.RemoveFromPlaylist = 'Remove from this playlist' }
    foreach ($action in $labels.Keys) {
        $entry = New-Object Windows.Controls.MenuItem
        $entry.Header = $labels[$action]
        $entry.Tag = @{ Song = $song; Action = $action; PlaylistId = $script:albumId }
        $entry.Add_Click({
            param($sender)
            try {
                if ($sender.Tag.Action -eq 'RemoveFromPlaylist') {
                    Update-PlaylistTracks $sender.Tag.PlaylistId @($sender.Tag.Song.id) -Remove
                } else { Invoke-SongAction $sender.Tag.Song $sender.Tag.Action }
            }
            catch { Show-Notice $_.Exception.Message }
        })
        $null = $menu.Items.Add($entry)
    }
    $highlight = New-Object Windows.Controls.Border
    $highlight.CornerRadius = '8'
    $highlight.Background = $baseColor
    $highlight.ContextMenu = $menu
    $highlight.Child = $container
    $dots = New-Object Windows.Controls.StackPanel
    $dots.Orientation = 'Horizontal'
    foreach ($index in 1..3) {
        $dot = New-Object Windows.Shapes.Ellipse
        $dot.Width = $dot.Height = 4
        $dot.Fill = '#F4F4F4'
        if ($index -lt 3) { $dot.Margin = '0,0,3,0' }
        $null = $dots.Children.Add($dot)
    }
    $more = New-Button $dots {
        param($sender)
        $sender.Tag.PlacementTarget = $sender
        $sender.Tag.Placement = 'Bottom'
        $sender.Tag.IsOpen = $true
    }
    $more.Tag = $menu
    $more.ToolTip = 'Song options'
    [Windows.Automation.AutomationProperties]::SetName($more, 'Song options')
    $more.Background = 'Transparent'
    $more.Visibility = 'Hidden'
    $more.Padding = '0'
    $more.Width = $more.Height = 34
    $more.VerticalAlignment = 'Center'
    $more.Margin = '0,0,6,0'
    $highlight.Tag = @{ Button = $more; Background = $baseColor }
    $highlight.Add_MouseEnter({
        param($sender)
        $sender.Background = '#393939'
        $sender.Tag.Button.Visibility = 'Visible'
    })
    $highlight.Add_MouseLeave({
        param($sender)
        $sender.Background = $sender.Tag.Background
        $sender.Tag.Button.Visibility = 'Hidden'
    })
    $menu.Add_Closed({
        param($sender)
        $sender.ClearValue([Windows.Controls.ContextMenu]::PlacementTargetProperty)
        $sender.ClearValue([Windows.Controls.ContextMenu]::PlacementProperty)
    })
    [Windows.Controls.DockPanel]::SetDock($more, 'Right')
    $null = $container.Children.Insert(0, $more)
    $highlight
}
function Test-SongReady($song) {
    if ($song.file -and [IO.File]::Exists((Join-Path $DataDirectory $song.file))) { return $true }
    if ($song.audioPath) { Show-Notice 'Still syncing, please wait!' }
    else { Show-Notice 'This song is unavailable.' }
    return $false
}
function Play-At($position) {
    if (-not $SmokeTest -and -not $script:musicSession) { return }
    if ($position -lt 0 -or $position -ge $script:queue.Count) { return }
    $song = $script:queue[$position]
    if (-not (Test-SongReady $song)) { return }
    $script:listeningStarted = $false
    $script:index = $position
    $window.FindName('EditPlayingAudio').IsEnabled = $true
    $NowTitle.Text = $song.title
    $NowArtist.Text = $song.artist
    if (-not (Set-ArtworkBackground $NowArt (Get-TrackArt $song))) {
        $NowArt.Background = '#383838'
    }
    $player.Open([uri](Join-Path $DataDirectory $song.file))
    $player.Play()
    $script:playing = $true
    $Toggle.Content = New-MusicIcon 'Pause'
    $song | Add-Member NoteProperty lastPlayed ([datetime]::UtcNow.ToString('o')) -Force
    try { Write-Library $script:songs $script:albums } catch { $NowArtist.ToolTip = 'Listening history could not be saved.' }
}
function Set-UpcomingOrder {
    if ($script:index -lt 0 -or $script:index -ge $script:queue.Count - 1) { return }
    $played = @($script:queue[0..$script:index])
    $upcoming = @($script:queue[($script:index + 1)..($script:queue.Count - 1)])
    if ($script:shuffleEnabled) {
        $upcoming = @($upcoming | Get-Random -Count $upcoming.Count)
    } else {
        $upcoming = @($upcoming | Sort-Object { [array]::IndexOf($script:originalQueueIds, $_.id) })
    }
    $script:queue = $played + $upcoming
}
function Switch-Shuffle {
    $script:shuffleEnabled = -not $script:shuffleEnabled
    Set-UpcomingOrder
    Update-ShuffleControls
}
function Update-ShuffleControls {
    $label = if ($script:shuffleEnabled) { 'Turn shuffle off' } else { 'Turn shuffle on' }
    $mainShuffle = $window.FindName('Shuffle')
    $mainShuffle.Background = if ($script:shuffleEnabled) { '#545454' } else { 'Transparent' }
    foreach ($control in @($mainShuffle, $script:playlistShuffleButton)) {
        if (-not $control) { continue }
        $control.ToolTip = $label
        [Windows.Automation.AutomationProperties]::SetName($control, $label)
    }
    if ($script:playlistShuffleButton) {
        $script:playlistShuffleButton.Foreground = if ($script:shuffleEnabled) { '#43D978' } else { '#FFFFFF' }
        $script:playlistShuffleButton.Background = 'Transparent'
    }
}
function Start-Queue($items, $position, $playlistId = "") {
    if ($position -lt 0 -or $position -ge $items.Count -or -not (Test-SongReady $items[$position])) { return }
    $script:playingPlaylist = $playlistId
    $script:queue = @($items)
    $script:originalQueueIds = @($script:queue.id)
    Play-At $position
    if ($script:shuffleEnabled) { Set-UpcomingOrder }
}
$script:detailPages = @('Artist','Playlist','Album')
$script:pageHistory = [System.Collections.Generic.Stack[object]]::new()
$pageScroll = $window.FindName('PageScroll')
$script:trackRows = $null
$pageScroll.Add_ScrollChanged({
    param($sender, $eventArgs)
    if ($eventArgs.OriginalSource -ne $sender -or -not $script:trackRows -or $sender.ViewportHeight -le 0) { return }
    if ($sender.ScrollableHeight - $sender.VerticalOffset -le $sender.ViewportHeight) {
        Add-TrackRows 32
    }
})
$pageBack = $window.FindName('PageBack')
$pageBack.Add_Click({
    if (-not $script:pageHistory.Count) { return }
    $previous = $script:pageHistory.Pop()
    Show-Page $previous.Page $previous.Id -Returning -SearchText $previous.Search
    if ($script:trackRows -and $previous.TrackRows -gt $script:trackRows.Loaded) {
        Add-TrackRows ($previous.TrackRows - $script:trackRows.Loaded)
    }
    $pageScroll.ScrollToVerticalOffset($previous.Offset)
})
function Show-Page($target, $id = '', [switch]$Returning, $SearchText = '') {
    if (-not $SmokeTest -and -not $script:musicSession) { $target = 'Profile' }
    Stop-InlinePages
    $Notice.Visibility = 'Collapsed'
    if (-not $Returning) {
        if ($target -notin $script:detailPages) { $script:pageHistory.Clear() }
        elseif ($target -ne $script:page -or $id -ne $script:albumId) {
            $script:pageHistory.Push(@{Page=$script:page; Id=$script:albumId; Search=$Query.Text; Offset=$pageScroll.VerticalOffset; TrackRows=$script:trackRows.Loaded})
        }
    }
    if ($target -eq 'Playlist' -and $id -and $script:musicSession) {
        $recent = @(@([pscustomobject]@{id=$id;at=[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()}) +
            @(Get-LocalPlaylistHistory | Where-Object id -ne $id) | Select-Object -First 60)
        $path = Join-Path $DataDirectory "recent-playlists-$($script:musicSession.user.id).json"
        try { [IO.File]::WriteAllText($path, (ConvertTo-Json -InputObject $recent -Compress)) } catch {}
    }
    $script:page = $target
    $pageBack.Visibility = if ($target -in $script:detailPages -and $script:pageHistory.Count) { 'Visible' } else { 'Collapsed' }
    $window.FindName('CreatePlaylist').Visibility = if ($target -eq 'Playlists') { 'Visible' } else { 'Collapsed' }
    $window.FindName('CreateAlbum').Visibility = if ($target -eq 'Albums') { 'Visible' } else { 'Collapsed' }
    if ($target -eq 'Playlists' -and (Test-Path -LiteralPath $db)) {
        $latest = Get-Content -LiteralPath $db -Raw -Encoding UTF8 | ConvertFrom-Json
        $script:playlists = @($latest.playlists | Where-Object { $_ })
    }
    $script:albumId = $id
    $Query.Visibility = if ($target -eq 'Search') { 'Visible' } else { 'Collapsed' }
    $Query.Text = $SearchText
    Render-Page
    $pageScroll.ScrollToTop()
    if ($target -eq 'Search') { $null = $Query.Focus() }
}
$script:musicSession = $null
$musicCloudUrl = 'https://bogs-pc.tailc5f641.ts.net'
$installedVersion = [version]'1.0.0'

function Update-WindowsReleasePrompt {
    if ($script:showingReleasePrompt) { return }
    if ($script:releaseCheck) {
        if (-not $script:releaseCheck.handle.IsCompleted) { return }
        try {
            $release = $script:releaseCheck.worker.EndInvoke($script:releaseCheck.handle)[0]
        } catch {
            $release = $null
        } finally {
            $script:releaseCheck.worker.Dispose()
            $script:releaseCheck = $null
        }
        $version = $null
        if ($release -and [version]::TryParse([string]$release.version, [ref]$version) -and
            $release.sha256 -match '^[a-fA-F0-9]{64}$' -and
            $version -gt $installedVersion -and
            (-not $script:dismissedRelease -or $version -gt $script:dismissedRelease)) {
            $script:dismissedRelease = $version
            $script:showingReleasePrompt = $true
            try { Show-WindowsReleasePrompt $version $release.sha256 }
            finally { $script:showingReleasePrompt = $false }
        }
    }
    $now = [datetime]::UtcNow
    if (-not $window.IsVisible -or ($script:nextReleaseCheck -and $now -lt $script:nextReleaseCheck)) { return }
    $script:nextReleaseCheck = $now.AddSeconds(10)
    $worker = [PowerShell]::Create()
    $null = $worker.AddScript({
        param($url)
        Invoke-RestMethod $url -Headers @{'Cache-Control'='no-cache'} -TimeoutSec 5 -ErrorAction Stop
    }).AddArgument("$musicCloudUrl/windows-update.json")
    $script:releaseCheck = @{worker=$worker;handle=$worker.BeginInvoke()}
}

function Show-WindowsReleasePrompt($version, $sha256) {
    $dialog = [Windows.Window]::new()
    $dialog.Owner = $window
    $dialog.WindowStartupLocation = 'CenterOwner'
    $dialog.ResizeMode = 'NoResize'
    $dialog.SizeToContent = 'Height'
    $dialog.Width = 420
    $dialog.Title = 'Update Available!'
    $dialog.Background = '#242424'
    $dialog.Foreground = '#F4F4F4'
    $panel = [Windows.Controls.StackPanel]::new()
    $panel.Margin = '24'
    $dialog.Content = $panel
    $null = $panel.Children.Add((New-Label 'Update Available!' 24))
    $message = New-Label "BogMusic $version is available. The app will close and reopen after updating." 15
    $message.TextWrapping = 'Wrap'
    $null = $panel.Children.Add($message)
    $buttons = [Windows.Controls.StackPanel]::new()
    $buttons.Orientation = 'Horizontal'
    $buttons.Margin = '0,14,0,0'
    $null = $panel.Children.Add($buttons)
    $update = New-Button 'Update' { param($sender) [Windows.Window]::GetWindow($sender).DialogResult = $true }
    $update.IsDefault = $true
    $null = $buttons.Children.Add($update)
    $later = New-Button 'Remind Me Later' { param($sender) [Windows.Window]::GetWindow($sender).DialogResult = $false }
    $later.IsCancel = $true
    $null = $buttons.Children.Add($later)
    if ($dialog.ShowDialog()) {
        try {
            $stage = Join-Path ([IO.Path]::GetTempPath()) ('BogMusic-Update-' + [guid]::NewGuid().ToString('N'))
            $null = [IO.Directory]::CreateDirectory($stage)
            $updater = Join-Path $stage 'Update-BogMusic.ps1'
            Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'Update-BogMusic.ps1') -Destination $updater -ErrorAction Stop
            $arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$updater`" -InstallFolder `"$PSScriptRoot`" -AppProcessId $PID -ExpectedHash $sha256 -ExpectedVersion $version"
            Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList $arguments -WindowStyle Hidden -ErrorAction Stop
            $window.Close()
        } catch { Show-Notice 'Could not start the BogMusic updater.' }
    }
}
. (Join-Path $PSScriptRoot 'MusicPocketSignIn.ps1')

$script:rememberMusicSession = $false
$musicSessionFile = Join-Path $DataDirectory 'pocketbase-session.dpapi'

function Save-MusicSession {
    if (-not $script:rememberMusicSession) { return }
    $temporary = $musicSessionFile + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    try {
        $protected = ConvertTo-SecureString $script:musicSession.refresh_token -AsPlainText -Force
        [IO.File]::WriteAllText($temporary, (ConvertFrom-SecureString $protected))
        if ([IO.File]::Exists($musicSessionFile)) { [IO.File]::Replace($temporary, $musicSessionFile, [NullString]::Value) }
        else { [IO.File]::Move($temporary, $musicSessionFile) }
    } catch {
        Show-Notice 'Signed in, but Windows could not save your session.'
    } finally {
        if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) }
    }
}

function Restore-MusicSession {
    if (-not (Test-Path -LiteralPath $musicSessionFile)) { return }
    try {
        $protected = ConvertTo-SecureString ([IO.File]::ReadAllText($musicSessionFile))
        $credential = [Net.NetworkCredential]::new('', $protected)
        $script:musicSession = Convert-PocketSession (Invoke-RestMethod "$musicCloudUrl/api/collections/users/auth-refresh" -Method Post -Headers @{Authorization=$credential.Password} -TimeoutSec 5)
        $script:rememberMusicSession = $true
        Open-AccountLibrary
        Save-MusicSession
    } catch {
        $script:musicSession = $null
    }
}

$script:cloudStatus = 'Loading your PocketBase library.'

function Stop-PocketRealtime {
    if (-not $script:pocketRealtime) { return }
    $script:pocketRealtime.cancel.Cancel()
    $script:pocketRealtime.worker.Dispose()
    $script:pocketRealtime.cancel.Dispose()
    $script:pocketRealtime = $null
}

function Update-PocketRealtime {
    $token = $script:musicSession.access_token
    if ($script:pocketRealtime -and ($script:pocketRealtime.token -ne $token -or $script:pocketRealtime.handle.IsCompleted)) {
        Stop-PocketRealtime
    }
    if ($token -and -not $script:pocketRealtime) {
        $cancel = [Threading.CancellationTokenSource]::new()
        $signal = [Collections.Concurrent.ConcurrentQueue[int]]::new()
        $worker = [PowerShell]::Create()
        $null = $worker.AddScript({
            param($origin, $token, $owner, $signal, $cancel)
            $ErrorActionPreference = 'Stop'
            Add-Type -AssemblyName System.Net.Http
            $client = [Net.Http.HttpClient]::new()
            $client.Timeout = [TimeSpan]::FromSeconds(15)
            $route = "$origin/api/realtime"
            try {
                while (-not $cancel.IsCancellationRequested) {
                    $streamResponse = $null
                    try {
                        $streamResponse = $client.GetAsync($route, [Net.Http.HttpCompletionOption]::ResponseHeadersRead, $cancel).GetAwaiter().GetResult()
                        $null = $streamResponse.EnsureSuccessStatusCode()
                        $reader = [IO.StreamReader]::new($streamResponse.Content.ReadAsStreamAsync().GetAwaiter().GetResult())
                        $eventName = ''
                        try {
                            while (-not $cancel.IsCancellationRequested) {
                                $read = $reader.ReadLineAsync()
                                while (-not $read.IsCompleted -and -not $cancel.WaitHandle.WaitOne(200)) {}
                                if ($cancel.IsCancellationRequested) { break }
                                $line = $read.GetAwaiter().GetResult()
                                if ($null -eq $line) { break }
                                if ($line.StartsWith('event:')) { $eventName = $line.Substring(6).Trim(); continue }
                                if (-not $line.StartsWith('data:')) { continue }
                                $data = $line.Substring(5) | ConvertFrom-Json
                                if ($eventName -eq 'PB_CONNECT') {
                                    $request = [Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::Post, $route)
                                    try {
                                        $null = $request.Headers.TryAddWithoutValidation('Authorization', $token)
                                        $json = ConvertTo-Json @{clientId=$data.clientId;subscriptions=@('music_items/*')} -Compress
                                        $request.Content = [Net.Http.StringContent]::new($json, [Text.Encoding]::UTF8, 'application/json')
                                        $response = $client.SendAsync($request, $cancel).GetAwaiter().GetResult()
                                        try { $null = $response.EnsureSuccessStatusCode() }
                                        finally { $response.Dispose() }
                                        $signal.Enqueue(1)
                                    } finally { $request.Dispose() }
                                } elseif ($data.record.owner -eq $owner) {
                                    $signal.Enqueue(1)
                                }
                            }
                        } finally { $reader.Dispose() }
                    } catch {
                        # The usual library poll continues during reconnects.
                    } finally {
                        if ($streamResponse) { $streamResponse.Dispose() }
                    }
                    $null = $cancel.WaitHandle.WaitOne(2000)
                }
            } finally { $client.Dispose() }
        }).AddArgument($musicCloudUrl).AddArgument($token).AddArgument($script:musicSession.user.id).
            AddArgument($signal).AddArgument($cancel.Token)
        $script:pocketRealtime = @{token=$token;worker=$worker;cancel=$cancel;signal=$signal;handle=$worker.BeginInvoke()}
    }
    if ($script:pocketRealtime) {
        $received = 0
        while ($script:pocketRealtime.signal.TryDequeue([ref]$received)) { $script:nextCloudPoll = [datetime]::MinValue }
    }
}

function Update-CloudUpload {
    if ($script:cloudUpload) {
        $job = $script:cloudUpload
        if (-not $job.handle.IsCompleted) { return }
        try {
            $result = $job.worker.EndInvoke($job.handle)[0]
            if ($job.user -eq $script:musicSession.user.id -and $result) {
                $script:pocketDisplayName = $result.displayName
                if ($script:pocketProfileName -and $script:page -eq 'Profile') {
                    $script:pocketProfileName.Text = if ($result.displayName) { $result.displayName } else { ($script:musicSession.user.email -split '@', 2)[0] }
                }
                if ($result.avatarKnown) {
                    $script:pocketAvatar = $result.avatar
                    Update-PocketAvatar
                }
                $script:cloudStatus = if ($result.uploadErrors.Count) {
                    "Upload pending: " + $result.uploadErrors[0]
                } else {
                    "PocketBase library: $($result.song.Count) songs available."
                }
                if ($result.listening.Count) { Merge-CloudListening $result.listening }
                $previousHome = ConvertTo-Json -InputObject @($script:remoteHome.events) -Compress
                $script:remoteHome = @{owner=$job.user;events=@($result.homeEvents)}
                $homeChanged = $previousHome -ne (ConvertTo-Json -InputObject @($result.homeEvents) -Compress)
                $patch = @{}
                $libraryChanged = $false
                foreach ($pair in @(@('song','Songs'), @('album','Albums'), @('playlist','Playlists'))) {
                    $current = Get-Variable $pair[1] -Scope Script -ValueOnly
                    $remote = @{}
                    foreach ($entry in $result[$pair[0]]) { $remote[$entry.id] = $entry }
                    $patch['updated'+$pair[1]] = @(foreach ($entry in $current) {
                        $incoming = $remote[$entry.id]
                        $key = "$($pair[0]):$($entry.id)"
                        if ($incoming -and -not $entry.pendingPocketUpload -and
                            ($entry.pocketRevision -ne $incoming.pocketRevision -or $entry.art -ne $incoming.art)) {
                            if ($entry.lastPlayed) { $incoming | Add-Member NoteProperty lastPlayed $entry.lastPlayed -Force }
                            if ($incoming.artworkPending -and $entry.art) { $incoming | Add-Member NoteProperty art $entry.art -Force }
                            $libraryChanged = $true
                            $incoming
                        } elseif ($entry.pocketRevision -and $key -notin $result.cloudKeys) {
                            $libraryChanged = $true
                        } else { $entry }
                    }) + @($result[$pair[0]] | Where-Object id -notin @($current.id))
                }
                $completedUploads = @(($script:songs + $script:albums + $script:playlists) | Where-Object { $_.id -in $result.uploaded -and $_.PSObject.Properties['pendingPocketUpload'] })
                foreach ($song in $completedUploads) { $song.pendingPocketUpload = $false }
                if ($libraryChanged -or $completedUploads.Count -or $patch.updatedSongs.Count -ne $script:songs.Count -or
                    $patch.updatedAlbums.Count -ne $script:albums.Count -or
                    $patch.updatedPlaylists.Count -ne $script:playlists.Count) {
                    Save-LibraryChanges @patch -FromCloud
                }
                elseif ($homeChanged -and $script:page -eq 'Home') { Render-Page }
            }
        } catch { $script:cloudStatus = 'Could not load the PocketBase library. Music will retry.' }
        finally {
            $job.worker.Dispose()
            $script:cloudUpload = $null
        }
    }
    if ($script:cloudLabel) { $script:cloudLabel.Text = $script:cloudStatus }
    if (-not $script:musicSession) { return }
    $now = [datetime]::UtcNow
    if ($script:lastCloudPollOwner -eq $script:musicSession.user.id -and $now -lt $script:nextCloudPoll) { return }
    $script:lastCloudPollOwner = $script:musicSession.user.id
    $script:nextCloudPoll = $now.AddSeconds(10)
    $worker = [PowerShell]::Create()
    try {
        $listening = ConvertTo-Json -InputObject @((Get-ListeningData).Items.Values) -Depth 4 -Compress
        $null = $worker.AddCommand((Join-Path $PSScriptRoot 'MusicPocketLibrary.ps1')).
            AddArgument($musicCloudUrl).AddArgument($script:musicSession).AddArgument($DataDirectory).
            AddArgument((Get-ListeningDeviceId)).AddArgument($listening)
        $script:cloudUpload = @{worker=$worker;handle=$worker.BeginInvoke();user=$script:musicSession.user.id}
    } catch { $worker.Dispose() }
}

$cloudTimer = New-Object Windows.Threading.DispatcherTimer
$cloudTimer.Interval = [TimeSpan]::FromSeconds(3)
$cloudTimer.Add_Tick({ Complete-PocketSignIn })
$librarySyncTimer = New-Object Windows.Threading.DispatcherTimer
$librarySyncTimer.Interval = [TimeSpan]::FromMilliseconds(500)
$librarySyncTimer.Add_Tick({ Update-PocketRealtime; Update-CloudUpload })
$librarySyncTimer.Add_Tick({ Update-WindowsReleasePrompt })

$script:listening = @{}
$script:lastListeningTick = [DateTime]::UtcNow
$script:lastListeningPosition = 0
$script:listeningStarted = $false
function Get-ListeningDeviceId {
    if (-not $script:listeningDeviceId) {
        $path = Join-Path $libraryRoot 'listening-device.txt'
        if (-not [IO.File]::Exists($path)) {
            [IO.File]::WriteAllText($path, 'listening-' + [guid]::NewGuid().ToString('N'))
        }
        $script:listeningDeviceId = [IO.File]::ReadAllText($path).Trim()
    }
    $script:listeningDeviceId
}
function Get-ListeningData {
    $userId = $script:musicSession.user.id
    if (-not $script:listening.ContainsKey($userId)) {
        $path = Join-Path $DataDirectory "listening-$userId.json"
        $records = @()
        foreach ($historyPath in @((Join-Path $libraryRoot "listening-$userId.json"), $path) | Select-Object -Unique) {
            try { if ([IO.File]::Exists($historyPath)) { $records += @(Get-Content -LiteralPath $historyPath -Raw | ConvertFrom-Json) } } catch {}
        }
        $items = @{}
        foreach ($item in $records) {
            if (-not $item -or -not $item.id -or $item.day -notmatch '^\d{4}-\d{2}-\d{2}$') { continue }
            $plays = 0
            $seconds = 0.0
            $null = [int]::TryParse([string]$item.plays, [ref]$plays)
            $null = [double]::TryParse([string]$item.seconds, [ref]$seconds)
            if ([double]::IsNaN($seconds) -or [double]::IsInfinity($seconds)) { $seconds = 0 }
            $key = "$($item.day):$($item.id)"
            $items[$key] = [pscustomobject]@{
                day = $item.day; id = $item.id; title = $item.title; artist = $item.artist
                plays = [math]::Max([int]$items[$key].plays, $plays)
                seconds = [math]::Max([double]$items[$key].seconds, $seconds)
            }
        }
        $remotePath = Join-Path $DataDirectory "listening-synced-$userId.json"
        $remote = @()
        try { if ([IO.File]::Exists($remotePath)) { $remote = @(Get-Content -LiteralPath $remotePath -Raw | ConvertFrom-Json) } } catch {}
        $script:listening[$userId] = @{ Path = $path; Items = $items; Dirty = $false; Remote = $remote; RemotePath = $remotePath }
    }
    $script:listening[$userId]
}
function Merge-CloudListening($rows) {
    $data = Get-ListeningData
    $deviceId = Get-ListeningDeviceId
    $remote = @()
    foreach ($row in $rows) {
        foreach ($item in $row.payload.items) {
            if (-not $item.id -or $item.day -notmatch '^\d{4}-\d{2}-\d{2}$') { continue }
            if ($row.item_id -ne $deviceId) { $remote += $item; continue }
            $key = "$($item.day):$($item.id)"
            $local = $data.Items[$key]
            if (-not $local) { $data.Items[$key] = $item; $data.Dirty = $true }
            elseif ($item.seconds -gt $local.seconds -or $item.plays -gt $local.plays) {
                $local.seconds = [math]::Max([double]$local.seconds, [double]$item.seconds)
                $local.plays = [math]::Max([int]$local.plays, [int]$item.plays)
                $data.Dirty = $true
            }
        }
    }
    $cacheContents = ConvertTo-Json -InputObject @($remote) -Compress
    if ($cacheContents -ne (ConvertTo-Json -InputObject @($data.Remote) -Compress)) {
        $data.Remote = $remote
        $temp = $data.RemotePath + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
        try {
            [IO.File]::WriteAllText($temp, $cacheContents)
            if ([IO.File]::Exists($data.RemotePath)) { [IO.File]::Replace($temp, $data.RemotePath, [NullString]::Value) }
            else { [IO.File]::Move($temp, $data.RemotePath) }
        } catch {} finally { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
    }
    if ($script:page -eq 'Profile' -and $script:profileStatsGrid) { Update-ProfileStats $script:profileStatsGrid }
}
function Save-ListeningData {
    foreach ($data in $script:listening.Values) {
        if (-not $data.Dirty) { continue }
        $temp = $data.Path + '.tmp'
        try {
            [IO.File]::WriteAllText($temp, (ConvertTo-Json -InputObject @($data.Items.Values) -Depth 4))
            if ([IO.File]::Exists($data.Path)) { [IO.File]::Replace($temp, $data.Path, [NullString]::Value) }
            else { [IO.File]::Move($temp, $data.Path) }
            $data.Dirty = $false
        } catch {}
    }
}
function Update-ListeningData($seconds) {
    $now = [DateTime]::UtcNow
    $elapsed = ($now - $script:lastListeningTick).TotalSeconds
    $delta = $seconds - $script:lastListeningPosition
    $script:lastListeningTick = $now
    $script:lastListeningPosition = $seconds
    if (-not $script:musicSession -or -not $script:playing -or $script:index -lt 0 -or
        $delta -le 0 -or $delta -gt $elapsed + 0.3) { return }
    $song = $script:queue[$script:index]
    if (-not $song) { return }
    $data = Get-ListeningData
    $day = (Get-Date).ToString('yyyy-MM-dd')
    $key = "${day}:$($song.id)"
    if (-not $data.Items.ContainsKey($key)) {
        $data.Items[$key] = [pscustomobject]@{ day=$day; id=$song.id; title=$song.title; artist=$song.artist; seconds=0; plays=0 }
    }
    $item = $data.Items[$key]
    $item.seconds += [math]::Min($delta, 1)
    if (-not $script:listeningStarted) { $item.plays++; $script:listeningStarted = $true }
    $data.Dirty = $true
}
$cloudTimer.Add_Tick({ Save-ListeningData })

function Update-ProfileStats($statsGrid) {
    $statsGrid.Children.Clear()
    $data = Get-ListeningData
    $stats = @(
        foreach ($record in (@($data.Items.Values) + @($data.Remote))) {
            if (-not $record -or -not $record.id) { continue }
            $plays = 0
            $seconds = 0.0
            $null = [int]::TryParse([string]$record.plays, [ref]$plays)
            $null = [double]::TryParse([string]$record.seconds, [ref]$seconds)
            if ([double]::IsNaN($seconds) -or [double]::IsInfinity($seconds)) { $seconds = 0 }
            [pscustomobject]@{
                id = [string]$record.id; day = [string]$record.day
                title = [string]$record.title; artist = [string]$record.artist
                plays = [math]::Max(0, $plays); seconds = [math]::Max(0.0, $seconds)
            }
        }
    )
    $cutoff = (Get-Date).Date.AddDays(-6).ToString('yyyy-MM-dd')
    $topSong = $stats | Where-Object { $_.plays -gt 0 -and $_.title } | Group-Object id | Sort-Object { ($_.Group | Measure-Object plays -Sum).Sum } -Descending | Select-Object -First 1
    $topRecord = if ($topSong) { $topSong.Group | Sort-Object day -Descending | Select-Object -First 1 }
    $topTrack = if ($topRecord) { $script:songs | Where-Object id -eq $topRecord.id | Select-Object -First 1 }
    $artistPlays = foreach ($record in ($stats | Where-Object { $_.plays -gt 0 })) {
        foreach ($artist in (Get-ArtistNames $record.artist)) {
            [pscustomobject]@{ artist = $artist; plays = $record.plays }
        }
    }
    $topArtist = $artistPlays | Group-Object artist | Sort-Object { ($_.Group | Measure-Object plays -Sum).Sum } -Descending | Select-Object -First 1 -ExpandProperty Name
    foreach ($stat in @(
        @{ Label='Most played song'; Value=$topRecord.title
           Identity=if ($topRecord) {
               if ($topTrack) { New-LibraryIdentity (Get-TrackArt $topTrack) $topTrack.title $topTrack.artist -Compact }
               else { New-LibraryIdentity $null $topRecord.title $topRecord.artist -Compact }
           } },
        @{ Label='Most played artist'; Value=$topArtist
           Identity=if ($topArtist) { New-LibraryIdentity (Get-ArtistCoverName $topArtist) $topArtist -Compact } },
        @{ Label='Total listening hours'; Value=('{0:F2} h' -f (($stats | Measure-Object seconds -Sum).Sum / 3600)) },
        @{ Label='Listening hours in the past 7 days'; Value=('{0:F2} h' -f (($stats | Where-Object { $_.day -ge $cutoff } | Measure-Object seconds -Sum).Sum / 3600)) }
    )) {
        $label = New-Label $stat.Label 13
        $label.Foreground = '#BFBFBF'
        $value = New-Label $(if ($stat.Value) { $stat.Value } else { 'No listening yet' }) 17
        $value.FontWeight = 'Bold'
        $value.TextWrapping = 'Wrap'
        $value.Margin = '0,0,0,10'
        $tile = New-Object Windows.Controls.Border
        $tile.Background = '#343434'
        $tile.CornerRadius = '12'
        $tile.Margin = '4'
        $tile.Padding = '16'
        $tile.MinHeight = 84
        $tile.Child = New-Object Windows.Controls.StackPanel
        $label.TextWrapping = 'Wrap'
        $null = $tile.Child.Children.Add($label)
        if ($stat.Identity) { $null = $tile.Child.Children.Add($stat.Identity) }
        else { $null = $tile.Child.Children.Add($value) }
        $null = $statsGrid.Children.Add($tile)
    }
}
function Show-MusicProfile {
    $Heading.Text = 'Profile'
    if (-not $script:musicSession -and -not $SmokeTest) { $Heading.Visibility = 'Collapsed' }
    $card = New-Object Windows.Controls.Border
    $card.Background = '#262626'
    $card.CornerRadius = '14'
    $card.Padding = '28'
    $card.MaxWidth = if ($script:musicSession) { 1120 } else { 580 }
    $card.HorizontalAlignment = 'Stretch'
    $panel = New-Object Windows.Controls.StackPanel
    $card.Child = $panel
    $null = $Content.Children.Add($card)
    if (-not $script:musicSession) {
        $brand = New-Label 'BogMusic' 42
        $brand.FontWeight = 'Bold'
        $brand.TextAlignment = 'Center'
        $null = $panel.Children.Add($brand)
        $entry = New-Button 'Continue with Google' { Start-PocketSignIn }
        $entry.HorizontalContentAlignment = 'Center'
        $entry.MinHeight = 60
        $null = $panel.Children.Add($entry)
        return
    }
    $user = $script:musicSession.user
    $name = New-Object Windows.Controls.TextBox
    $name.MaxLength = 160
    $name.Margin = '0,4,0,12'
    $name.Text = if ($script:pocketDisplayName) { $script:pocketDisplayName } else { ($user.email -split '@', 2)[0] }
    $avatar = New-Object Windows.Controls.Border
    $avatar.Width = $avatar.Height = 144
    $avatar.CornerRadius = '72'
    $avatar.Background = '#414141'
    $avatar.Child = New-MusicIcon 'Profile' 72
    $script:pocketAvatarControl = $avatar
    Update-PocketAvatar
    if ($user.name) { $name.Text = $user.name }
    $avatarButton = New-Button $avatar {
        $source = Choose-Artwork
        if (-not $source) { return }
        $image = Get-Art $source
        if (-not $image) { Show-Notice 'Could not open that image.'; return }
        $image = Select-PictureCrop $image
        if (-not $image) { return }
        $temporary = Join-Path $DataDirectory ([guid]::NewGuid().ToString() + '.tmp')
        try {
            $encoder = New-Object Windows.Media.Imaging.JpegBitmapEncoder
            $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($image))
            $stream = [IO.File]::Create($temporary)
            try { $encoder.Save($stream) } finally { $stream.Dispose() }
            $id = $script:musicSession.user.id
            $avatarPath = "$id/avatar-$([guid]::NewGuid()).jpg"
            Update-PocketProfile -Avatar $temporary
            Show-Page 'Profile'
        } catch { Show-Notice 'Could not save your profile picture.' }
        finally { if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) } }
    }
    $avatarButton.Background = 'Transparent'
    $avatarButton.Padding = '0'
    $avatarButton.HorizontalAlignment = 'Center'
    $avatarButton.ToolTip = 'Change profile picture'
    [Windows.Automation.AutomationProperties]::SetName($avatarButton, $avatarButton.ToolTip)
    $null = $panel.Children.Add($avatarButton)
    $username = New-Label $name.Text 40
    $script:pocketProfileName = $username
    $username.FontWeight = 'Bold'
    $username.HorizontalAlignment = 'Center'
    $username.TextWrapping = 'Wrap'
    $nameButton = New-Button $username {
        param($sender)
        $sender.Tag.Panel.Visibility = 'Visible'
        $sender.Tag.Field.Focus() | Out-Null
        $sender.Tag.Field.SelectAll()
    }
    $nameButton.Background = 'Transparent'
    $nameButton.HorizontalAlignment = 'Center'
    $nameButton.ToolTip = 'Edit display name'
    [Windows.Automation.AutomationProperties]::SetName($nameButton, "Edit display name: $($name.Text)")
    $null = $panel.Children.Add($nameButton)
    $statsGrid = New-Object Windows.Controls.Primitives.UniformGrid
    $statsGrid.Columns = 2
    $statsGrid.Margin = '0,16,0,16'
    $null = $panel.Children.Add($statsGrid)
    $script:profileStatsGrid = $statsGrid
    Update-ProfileStats $statsGrid
    $null = $panel.Children.Add((New-Label $user.email))
    $script:cloudLabel = New-Label $script:cloudStatus
    $script:cloudLabel.TextWrapping = 'Wrap'
    $null = $panel.Children.Add($script:cloudLabel)
    $nameEditor = New-Object Windows.Controls.StackPanel
    $nameEditor.Visibility = 'Collapsed'
    $nameEditor.MaxWidth = 520
    $nameEditor.Margin = '0,12,0,8'
    $nameButton.Tag = @{ Panel = $nameEditor; Field = $name }
    $null = $panel.Children.Add($nameEditor)
    $null = $nameEditor.Children.Add((New-Label 'Display name'))
    [Windows.Automation.AutomationProperties]::SetName($name, 'Display name')
    $null = $nameEditor.Children.Add($name)
    $save = New-Button 'Save Name' {
        param($sender)
        $displayName = $sender.Tag.Text.Trim()
        if (-not $displayName) { Show-Notice 'Enter a display name.'; return }
        try {
            Update-PocketProfile -Name $displayName
            $script:pocketDisplayName = $displayName
            Show-Page 'Profile'
            Show-Notice 'Name saved.'
        } catch { Show-Notice 'Could not save your name.' }
    }
    $save.Tag = $name
    $save.HorizontalAlignment = 'Left'
    $null = $nameEditor.Children.Add($save)
    $cancelName = New-Button 'Cancel' {
        param($sender)
        $sender.Tag.Panel.Visibility = 'Collapsed'
        $sender.Tag.Field.Text = $sender.Tag.Original
        $sender.Tag.Button.Focus() | Out-Null
    }
    $cancelName.Tag = @{ Panel = $nameEditor; Field = $name; Original = $name.Text; Button = $nameButton }
    $cancelName.HorizontalAlignment = 'Left'
    $null = $nameEditor.Children.Add($cancelName)
}

function Show-MusicSettings {
    $logout = New-Button 'Log Out' { Disconnect-MusicAccount }
    $logout.HorizontalAlignment = 'Left'
    $null = $Content.Children.Add($logout)
}

function Disconnect-MusicAccount {
    try {
        if ([IO.File]::Exists($musicSessionFile)) { [IO.File]::Delete($musicSessionFile) }
    } catch { Show-Notice 'Could not remove the saved sign-in. Try again.'; return }
    $script:rememberMusicSession = $false
    $script:pocketAvatar = $null
    $script:pocketDisplayName = $null
    $script:pocketProfileName = $null
    $script:pocketAvatarControl = $null
    $script:pocketAvatarRendered = $null
    $script:musicSession = $null
    $script:authForm = $null
    $script:DataDirectory = $libraryRoot
    $script:db = Join-Path $libraryRoot 'library.json'
    $script:songs = @()
    $script:albums = @()
    $script:playlists = @()
    $script:pageHistory.Clear()
    $player.Close()
    $script:playing = $false
    $script:index = -1
    $script:queue = @()
    $window.FindName('EditPlayingAudio').IsEnabled = $false
    $NowTitle.Text = 'Nothing playing'
    $NowArtist.Text = ''
    $NowArt.Background = '#383838'
    $Toggle.Content = New-MusicIcon 'Play'
    if ($script:cloudUpload) {
        $script:cloudUpload.worker.Dispose()
        $script:cloudUpload = $null
    }
    $script:cloudUploaded = @{}
    $script:cloudMedia = @{}
    $script:cloudMediaOwner = $null
    $script:cloudStatus = 'Waiting to sync.'
    Show-Page 'Profile'
}


$script:trackSortModes = @{}
$trackSort = $window.FindName('TrackSort')
$trackSortMenu = New-LibraryContextMenu
$trackSortMenu.MinWidth = 220
$trackSortMenu.FontSize = 16
foreach ($mode in 'Title','Artist','Custom') {
    $item = [Windows.Controls.MenuItem]::new()
    $item.Header = $mode
    $item.Padding = '16,12'
    $item.Add_Click({
        param($sender)
        $script:trackSortModes[(Get-TrackSortKey)] = $(if ($sender.Header -eq 'Custom') { 'Custom order' } else { [string]$sender.Header })
        Render-Page
    })
    $null = $trackSortMenu.Items.Add($item)
}
$openTrackSort = {
    param($sender)
    $trackSortMenu.PlacementTarget = $sender
    $trackSortMenu.Placement = 'Custom'
    $trackSortMenu.CustomPopupPlacementCallback = {
        param($popupSize, $targetSize, $offset)
        $target = $trackSortMenu.PlacementTarget
        $windowRight = $window.TranslatePoint([Windows.Point]::new($window.ActualWidth, 0), $target).X
        $left = [math]::Min($targetSize.Width, $windowRight) - $popupSize.Width - 24
        [Windows.Controls.Primitives.CustomPopupPlacement[]]@(
            [Windows.Controls.Primitives.CustomPopupPlacement]::new(
                [Windows.Point]::new($left, $targetSize.Height + 4), 'Horizontal')
        )
    }
    $trackSortMenu.IsOpen = $true
}
$trackSort.Add_Click($openTrackSort)
function Add-CollectionSort($heading) {
    $label = (Get-TrackSortMode)
    $stack = [Windows.Controls.StackPanel]::new()
    $stack.Orientation = 'Horizontal'
    $text = [Windows.Controls.TextBlock]::new()
    $text.Text = $label
    $text.VerticalAlignment = 'Center'
    $null = $stack.Children.Add($text)
    $icon = [Windows.Shapes.Path]::new()
    $icon.Data = [Windows.Media.Geometry]::Parse('M1,2 H3 M6,2 H16 M1,7 H3 M6,7 H16 M1,12 H3 M6,12 H16')
    $icon.Stroke = [Windows.Media.Brushes]::White
    $icon.StrokeThickness = 1.5
    $icon.Margin = '8,0,0,0'
    $icon.VerticalAlignment = 'Center'
    $null = $stack.Children.Add($icon)
    $sort = New-Button $stack $openTrackSort
    $sort.Height = 46
    $sort.Background = 'Transparent'
    [Windows.Automation.AutomationProperties]::SetName($sort, "Sort by $label")
    [Windows.Controls.DockPanel]::SetDock($sort, 'Right')
    $null = $heading.Children.Add($sort)
}
function Get-TrackSortKey { "$($script:page):$($script:albumId)" }
function Get-TrackSortMode {
    if ($script:page -eq 'All Songs') { return 'Alphabetical' }
    $mode = $script:trackSortModes[(Get-TrackSortKey)]
    if ($mode) { $mode } else { 'Custom order' }
}
function Sort-TrackView($songs) {
    switch (Get-TrackSortMode) {
        { $_ -in 'Alphabetical','Title' } { $songs | Sort-Object title, artist }
        'Custom order' { if ($script:page -eq 'Liked Songs') { $songs | Sort-Object @{Expression={ if ($_.likedOrder) { $_.likedOrder } else { [int]::MaxValue } }} } else { $songs } }
        'Artist' { $songs | Sort-Object artist, title }
        default { $songs }
    }
}
function Move-CollectionTrack($page, $collectionId, $sourceId, $targetId, $after, $displayedIds) {
    if ($sourceId -eq $targetId -or $script:page -ne $page -or $script:albumId -ne $collectionId) { return }
    if ($page -eq 'Album') {
        $memberIds = @($script:songs | Where-Object albumId -eq $collectionId | Sort-Object order | ForEach-Object id)
    } elseif ($page -eq 'Liked Songs') {
        $memberIds = @($script:songs | Where-Object liked | ForEach-Object id)
    } else {
        $playlist = $script:playlists | Where-Object id -eq $collectionId | Select-Object -First 1
        $memberIds = @($playlist.songIds)
    }
    if ($sourceId -notin $memberIds -or $targetId -notin $memberIds) { return }
    $ids = [Collections.Generic.List[string]]::new()
    foreach ($id in @($displayedIds) + $memberIds) {
        if ($id -and $id -in $memberIds -and -not $ids.Contains($id)) { $ids.Add($id) }
    }
    $null = $ids.Remove($sourceId)
    $ids.Insert(($ids.IndexOf($targetId) + [int]$after), $sourceId)
    $script:trackSortModes[(Get-TrackSortKey)] = 'Custom order'
    if ($page -in 'Album','Liked Songs') {
        $orderField = if ($page -eq 'Album') { 'order' } else { 'likedOrder' }
        $positions = @{}
        for ($i = 0; $i -lt $ids.Count; $i++) { $positions[$ids[$i]] = $i + 1 }
        $updated = foreach ($song in $script:songs) {
            if (-not $positions.ContainsKey($song.id)) { $song; continue }
            $copy = $song.PSObject.Copy()
            $copy | Add-Member NoteProperty $orderField $positions[$song.id] -Force
            $copy
        }
        Save-LibraryChanges -updatedSongs @($updated)
    } else {
        $copy = $playlist.PSObject.Copy()
        $copy.songIds = $ids.ToArray()
        Save-LibraryChanges -updatedPlaylists @($script:playlists | ForEach-Object {
            if ($_.id -eq $collectionId) { $copy } else { $_ }
        })
    }
}
function Get-LocalPlaylistHistory {
    if (-not $script:musicSession) { return }
    $path = Join-Path $DataDirectory "recent-playlists-$($script:musicSession.user.id).json"
    try {
        if ([IO.File]::Exists($path)) {
            $rank = 60
            foreach ($entry in (Get-Content -LiteralPath $path -Raw | ConvertFrom-Json)) {
                if ($entry -is [string]) { [pscustomobject]@{id=$entry;at=$rank--} }
                else { $entry }
            }
        }
    } catch {}
}
function Get-RemoteHomeEvents($kind) {
    if ($script:musicSession -and $script:remoteHome.owner -eq $script:musicSession.user.id) {
        $script:remoteHome.events | Where-Object kind -eq $kind
    }
}
function Get-RecentPlaylistIds {
    @(Get-LocalPlaylistHistory) + @(Get-RemoteHomeEvents 'playlists') |
        Sort-Object at -Descending | Select-Object -ExpandProperty id -Unique
}
function Add-HomeCollection($label, $cards, $emptyText) {
    $heading = New-Label $label 20
    $heading.FontWeight = 'SemiBold'
    $heading.Margin = '0,18,0,8'
    $null = $Content.Children.Add($heading)
    if (-not $cards.Count) {
        $hint = New-Label $emptyText 13
        $hint.Foreground = '#BABABA'
        $null = $Content.Children.Add($hint)
        return
    }
    Add-CollectionCards $cards
}
function Set-PocketCollectionRecord($kind, $id, $changes) {
    if (-not $script:musicSession) { return }
    if ($script:cloudUpload) {
        $script:cloudUpload.worker.Dispose()
        $script:cloudUpload = $null
    }
    $owner = $script:musicSession.user.id
    $headers = @{Authorization=$script:musicSession.access_token}
    $route = "$musicCloudUrl/api/collections/music_items/records"
    $filter = [uri]::EscapeDataString("owner = '$owner' && kind = '$kind' && itemKey = '$id'")
    $record = (Invoke-RestMethod ("${route}?filter=$filter") -Headers $headers -TimeoutSec 8).items | Select-Object -First 1
    if (-not $record) { return }
    $route += '/' + $record.id
    if ($null -eq $changes) {
        $null = Invoke-RestMethod $route -Method Delete -Headers $headers -TimeoutSec 8
        return
    }
    $payload = @{}
    foreach ($property in $record.payload.PSObject.Properties) { $payload[$property.Name] = $property.Value }
    foreach ($key in $changes.Keys) { $payload[$key] = $changes[$key] }
    if ($changes.art) {
        $payload.Remove('art')
        $payload.Remove('artPath')
        Add-Type -AssemblyName System.Net.Http
        $client = [Net.Http.HttpClient]::new()
        $form = [Net.Http.MultipartFormDataContent]::new()
        try {
            $client.Timeout = [TimeSpan]::FromSeconds(20)
            $null = $client.DefaultRequestHeaders.TryAddWithoutValidation('Authorization', $script:musicSession.access_token)
            $form.Add([Net.Http.StringContent]::new((ConvertTo-Json $payload -Depth 12 -Compress)), 'payload')
            $image = [Net.Http.StreamContent]::new([IO.File]::OpenRead((Join-Path $DataDirectory $changes.art)))
            $form.Add($image, 'artwork', $changes.art)
            $request = [Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::new('PATCH'), $route)
            $request.Content = $form
            try {
                $response = $client.SendAsync($request).GetAwaiter().GetResult()
                try { $null = $response.EnsureSuccessStatusCode() }
                finally { $response.Dispose() }
            } finally { $request.Dispose() }
        } finally {
            $form.Dispose()
            $client.Dispose()
        }
        return
    }
    $body = @{payload=$payload} | ConvertTo-Json -Depth 12
    $null = Invoke-RestMethod $route -Method Patch -Headers $headers -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($body)) -TimeoutSec 8
}

function Invoke-CollectionMenuAction($kind, $id, $action) {
    $item = switch ($kind) {
        'Artist' { @{title=$id} }
        'Album' { Find-Album $id }
        'Playlist' { $script:playlists | Where-Object id -eq $id | Select-Object -First 1 }
    }
    if (-not $item) { return }
    $changes = $null
    if ($action -eq 'Delete') {
        if ($kind -eq 'Artist') { return }
        $choice = [Windows.MessageBox]::Show($window, "Delete '$($item.title)'? Its songs will stay in your library.", "Delete $kind", 'YesNo', 'Warning', 'No')
        if ($choice -ne 'Yes') { return }
    } else {
        $result = Read-LibraryForm "$action $kind" @('Name') @($item.title) $null $false $false
        if (-not $result) { return }
        $name = $result.values[0].Trim()
        if (-not $name -or ($kind -eq 'Artist' -and $name.Contains(','))) { Show-Notice 'Enter a valid name.'; return }
        $changes = @{title=$name}
    }
    if ($kind -eq 'Artist' -or ($kind -eq 'Album' -and $action -eq 'Delete')) {
        $songs = foreach ($song in $script:songs) {
            $songChanges = $null
            if ($kind -eq 'Artist' -and $id -in (Get-ArtistNames $song.artist)) {
                $names = Get-ArtistNames $song.artist
                $songChanges = @{artist=(@($names | ForEach-Object { if ($_ -eq $id) { $name } else { $_ } } | Select-Object -Unique) -join ', ')}
            } elseif ($kind -eq 'Album' -and $song.albumId -eq $id) {
                $songChanges = @{albumId=''; album=''}
            }
            if ($songChanges) {
                Set-PocketCollectionRecord 'song' $song.id $songChanges
                $song = $song.PSObject.Copy()
                foreach ($key in $songChanges.Keys) { $song | Add-Member NoteProperty $key $songChanges[$key] -Force }
            }
            $song
        }
        Save-LibraryChanges -updatedSongs @($songs)
    }
    if ($kind -eq 'Artist') { return }
    if ($script:cloudUpload) {
        $script:cloudUpload.worker.Dispose()
        $script:cloudUpload = $null
    }
    Set-PocketCollectionRecord $kind.ToLowerInvariant() $id $changes
    if ($changes) {
        $item.title = $changes.title
        Save-LibraryChanges
    } elseif ($kind -eq 'Album') {
        Save-LibraryChanges -updatedAlbums @($script:albums | Where-Object id -ne $id)
    } else {
        Save-LibraryChanges -updatedPlaylists @($script:playlists | Where-Object id -ne $id)
    }
}

function Add-CollectionMenu($button, $kind, $id) {
    if ($kind -notin 'Album','Playlist','Artist') { return }
    $menu = New-LibraryContextMenu
    $actions = if ($kind -eq 'Artist') { 'Edit' } else { 'Rename','Delete' }
    foreach ($action in $actions) {
        $entry = [Windows.Controls.MenuItem]::new()
        $entry.Header = $action
        $entry.Tag = @{Kind=$kind; Id=$id; Action=$action}
        $entry.Add_Click({
            param($sender)
            try { Invoke-CollectionMenuAction $sender.Tag.Kind $sender.Tag.Id $sender.Tag.Action }
            catch { Show-Notice 'Could not finish the change. Try again.' }
        })
        $null = $menu.Items.Add($entry)
    }
    $button.ContextMenu = $menu
}

function Add-CollectionOptionsButton($actions, $kind, $id) {
    $dots = [Windows.Controls.StackPanel]::new()
    $dots.Orientation = 'Horizontal'
    foreach ($index in 1..3) {
        $dot = [Windows.Shapes.Ellipse]::new()
        $dot.Width = $dot.Height = 4
        $dot.Fill = '#F4F4F4'
        if ($index -lt 3) { $dot.Margin = '0,0,3,0' }
        $null = $dots.Children.Add($dot)
    }
    $button = New-Button $dots {
        param($sender)
        $sender.ContextMenu.PlacementTarget = $sender
        $sender.ContextMenu.Placement = 'Bottom'
        $sender.ContextMenu.IsOpen = $true
    }
    $button.Width = $button.Height = 46
    $button.Padding = '0'
    $button.Margin = '0'
    $button.HorizontalContentAlignment = 'Center'
    $button.VerticalAlignment = 'Center'
    $button.Background = 'Transparent'
    $button.ToolTip = 'Collection settings'
    [Windows.Automation.AutomationProperties]::SetName($button, 'Collection settings')
    Add-CollectionMenu $button $kind $id
    if ($id -eq 'liked-songs') {
        foreach ($item in $button.ContextMenu.Items) { $item.IsEnabled = $false; $item.Opacity = 0.5 }
    }
    $null = $actions.Children.Add($button)
}

function Add-CollectionCards($cards) {
    $tiles = [Windows.Controls.WrapPanel]::new()
    foreach ($card in $cards) {
        $isSong = $card.Page -eq 'Song'
        if ($isSong) {
            $identity = New-LibraryIdentity $card.Art $card.Title $card.Subtitle 58 -Compact
        } else {
            $identity = [Windows.Controls.StackPanel]::new()
            $identity.Width = 176
            $cover = New-Artwork $card.Art
            $cover.Width = $cover.Height = $identity.Width
            $null = $identity.Children.Add($cover)
            $name = New-Label $card.Title 16
            $name.FontWeight = 'SemiBold'
            $name.Margin = '0,9,0,0'
            $name.TextWrapping = 'NoWrap'
            $name.TextTrimming = 'CharacterEllipsis'
            $null = $identity.Children.Add($name)
            if ($card.Subtitle) {
                $subtitle = New-Label $card.Subtitle 13
                $subtitle.Foreground = '#BFBFBF'
                $subtitle.Margin = '0,3,0,0'
                $subtitle.TextWrapping = 'NoWrap'
                $subtitle.TextTrimming = 'CharacterEllipsis'
                $null = $identity.Children.Add($subtitle)
            }
        }
        $button = New-Button $identity {
            param($sender)
            if ($sender.Tag.Page -eq 'Song') { Start-Queue @($sender.Tag.Song) 0 }
            else { Show-Page $sender.Tag.Page $sender.Tag.Id }
        }
        $button.Tag = $card
        Add-CollectionMenu $button $card.Page $card.Id
        $button.HorizontalContentAlignment = 'Stretch'
        $button.ToolTip = $card.Title
        [Windows.Automation.AutomationProperties]::SetName($button, $card.Title)
        if ($isSong) {
            $button.Width = 224
            $button.MinHeight = 76
            $row = [Windows.Controls.DockPanel]::new()
            $highlight = Add-SongMenu $row $card.Song '#303030'
            $button.Margin = '0'
            $button.Background = 'Transparent'
            $null = $row.Children.Add($button)
            $highlight.Margin = '0,0,8,8'
            $null = $tiles.Children.Add($highlight)
        } else {
            $null = $tiles.Children.Add($button)
        }
    }
    $null = $Content.Children.Add($tiles)
}
function Render-Page {
    if (-not $script:musicSession) { $window.FindName('SidebarAvatar').Background = $null }
    $script:trackRows = $null
    $trackSort.Visibility = 'Collapsed'
    $trackSort.Content = 'Sort: ' + (Get-TrackSortMode)
    $script:playlistShuffleButton = $null
    $script:playlistPlayButton = $null
    $Content.Children.Clear()
    $unlocked = $SmokeTest -or [bool]$script:musicSession
    $window.FindName('PlaybackBar').Visibility = if ($unlocked) { 'Visible' } else { 'Collapsed' }
    $window.FindName("Sidebar").Visibility = if ($unlocked) { "Visible" } else { "Collapsed" }
    $Content.VerticalAlignment = if ($unlocked) { 'Top' } else { 'Center' }
    $Import.IsEnabled = $unlocked
    $navigation = @{ Home = 'Home'; Search = 'Search'; Liked = 'Liked Songs'; AllSongs = 'All Songs'; Albums = 'Albums'; Artists = 'Artists'; Playlists = 'Playlists'; Profile = 'Profile'; Settings = 'Settings' }
    foreach ($key in $navigation.Keys) {
        $window.FindName($key).IsEnabled = $unlocked -or $key -eq 'Profile'
        $window.FindName($key).Background = if ($script:page -eq $navigation[$key]) { '#454545' } else { 'Transparent' }
    }
    $visibleSongs = @($script:songs)
    if ($script:page -eq "All Songs") { $visibleSongs = @(Sort-TrackView $visibleSongs) }
    $visibleAlbums = @($script:albums)
    $visiblePlaylists = @($script:playlists)
    $Heading.Text = $script:page
    $Heading.Visibility = 'Visible'
    if ($script:page -eq 'Profile') { Show-MusicProfile; return }
    if ($script:page -eq 'Settings') { Show-MusicSettings; return }
    if ($script:page -eq 'Home') {
        $Heading.Text = 'Your Music'
        $shortcuts = New-Object Windows.Controls.Primitives.UniformGrid
        $shortcuts.Columns = 2
        $shortcuts.Margin = '0,0,-9,10'
        foreach ($shortcut in @(@{ Label = 'Liked Songs'; Color = '#505050'; Icon = 'Heart' }, @{ Label = 'Recently Added'; Color = '#484848'; Icon = 'Tracks' })) {
            $layout = New-Object Windows.Controls.DockPanel
            $icon = New-MusicIcon $shortcut.Icon 20 '0,0,11,0'
            $null = $layout.Children.Add($icon)
            $arrow = New-MusicIcon 'Right' 15 '8,0,0,0'
            [Windows.Controls.DockPanel]::SetDock($arrow, 'Right')
            $null = $layout.Children.Add($arrow)
            $label = New-Label $shortcut.Label 14
            $label.Margin = '0'
            $label.FontWeight = 'SemiBold'
            $null = $layout.Children.Add($label)
            $button = New-Button $layout { param($sender) Show-Page $sender.Tag }
            $button.Tag = $shortcut.Label
            $button.Background = $shortcut.Color
            $button.Height = 51
            $button.HorizontalContentAlignment = 'Stretch'
            $null = $shortcuts.Children.Add($button)
        }
        $null = $Content.Children.Add($shortcuts)
        $playedAt = @{}
        foreach ($event in (Get-RemoteHomeEvents 'songs')) {
            $playedAt[$event.id] = [math]::Max([long]$playedAt[$event.id], [long]$event.at)
        }
        foreach ($song in ($visibleSongs | Where-Object lastPlayed)) {
            $time = ([DateTimeOffset]$song.lastPlayed).ToUnixTimeMilliseconds()
            $playedAt[$song.id] = [math]::Max([long]$playedAt[$song.id], $time)
        }
        $played = @($visibleSongs | Where-Object { $playedAt.ContainsKey($_.id) } |
            Sort-Object { $playedAt[$_.id] } -Descending)
        $songCards = @(foreach ($song in @($played | Select-Object -First 8)) {
            @{Page='Song'; Song=$song; Art=(Get-TrackArt $song); Title=$song.title; Subtitle=$song.artist}
        })
        Add-HomeCollection 'Recently played' $songCards 'Songs you play will appear here.'

        $albumCards = @(foreach ($id in @($played.albumId | Where-Object { $_ } | Select-Object -Unique)) {
            $album = Find-Album $id
            if ($album) { @{Page='Album'; Id=$id; Art=$album.art; Title=$album.title; Subtitle=$album.artist} }
        })
        Add-HomeCollection "Albums you've listened to" @($albumCards | Select-Object -First 8) 'Play an album track to see its album here.'

        $playlistCards = @(foreach ($id in Get-RecentPlaylistIds) {
            $playlist = $visiblePlaylists | Where-Object id -eq $id | Select-Object -First 1
            if (-not $playlist) { continue }
            $art = if ($playlist.art) { $playlist.art } else { "playlist-$id.jpg" }
            if (-not (Test-Path -LiteralPath (Join-Path $DataDirectory $art))) {
                $first = $visibleSongs | Where-Object id -eq @($playlist.songIds)[0] | Select-Object -First 1
                $art = Get-TrackArt $first
            }
            @{Page='Playlist'; Id=$id; Art=$art; Title=$playlist.title; Subtitle="$(@($playlist.songIds).Count) tracks"}
        })
        Add-HomeCollection 'Recently opened playlists' @($playlistCards | Select-Object -First 8) 'Open a playlist to see it here.'

        $artists = @()
        if ($script:musicSession) {
            $history = Get-ListeningData
            $artistListening = foreach ($record in (@($history.Items.Values) + @($history.Remote) | Where-Object { $_.seconds -gt 0 })) {
                foreach ($artist in (Get-ArtistNames $record.artist)) {
                    [pscustomobject]@{ artist = $artist; seconds = $record.seconds }
                }
            }
            $artists = @($artistListening |
                Group-Object artist | Sort-Object -Property @{Expression={ ($_.Group | Measure-Object seconds -Sum).Sum }; Descending=$true} |
                Select-Object -ExpandProperty Name)
        }
        $libraryArtists = @($visibleSongs | ForEach-Object { Get-ArtistNames $_.artist })
        $recentArtists = @($played | ForEach-Object { Get-ArtistNames $_.artist })
        $artistCards = @(foreach ($artist in @(@($artists) + $recentArtists | Where-Object { $_ -and $_ -in $libraryArtists } | Select-Object -Unique -First 8)) {
            @{Page='Artist'; Id=$artist; Art=(Get-ArtistCoverName $artist); Title=$artist; Subtitle=''}
        })
        Add-HomeCollection 'Artists you listen to' $artistCards 'Your most-listened artists will appear here.'
        return
    }
    if ($script:page -eq 'Recently Added') {
        $visibleSongs = @($visibleSongs | Select-Object -Last 8)
        [array]::Reverse($visibleSongs)
    }
    if ($script:page -eq 'Liked Songs') { $visibleSongs = @($visibleSongs | Where-Object liked) }
    if ($script:page -in 'Artists','Search') {
        $artists = @($visibleSongs | ForEach-Object { Get-ArtistNames $_.artist } | Sort-Object -Unique)
        if ($script:page -eq 'Search') {
            $artistQuery = $Query.Text.Trim()
            $artists = @($artists | Where-Object {
                $artistQuery -and $_.IndexOf($artistQuery, [StringComparison]::OrdinalIgnoreCase) -ge 0
            })
            if ($artists.Count) { $null = $Content.Children.Add((New-Label 'Artists' 19)) }
        }
        if ($script:page -eq 'Artists') {
            $cards = @(foreach ($artist in $artists) {
                @{Page='Artist'; Id=$artist; Art=(Get-ArtistCoverName $artist); Title=$artist; Subtitle=''}
            })
            Add-CollectionCards $cards
            return
        }
        foreach ($artist in $artists) {
            $row = New-LibraryIdentity (Get-ArtistCoverName $artist) $artist
            $button = New-Button $row { param($sender) Show-Page 'Artist' $sender.Tag }
            [Windows.Automation.AutomationProperties]::SetName($button, $artist)
            $button.Tag = $artist
            Add-CollectionMenu $button Artist $artist
            $button.HorizontalContentAlignment = 'Left'
            $null = $Content.Children.Add($button)
        }
    }
    if ($script:page -eq 'Artist') {
        $artist = $script:albumId
        $Heading.Visibility = 'Collapsed'
        $visibleSongs = @($visibleSongs | Where-Object { $artist -in (Get-ArtistNames $_.artist) })
        $filename = Get-ArtistCoverName $artist
        $cover = New-Artwork $filename
        $cover.Width = $cover.Height = 160
        $cover.CornerRadius = '80'
        $cover.Clip = [Windows.Media.EllipseGeometry]::new([Windows.Point]::new(80,80),80,80)
        $edit = New-Button $cover { param($sender) Edit-LibraryCover $sender.Tag }
        $edit.Tag = $filename
        $edit.Background = 'Transparent'
        $edit.Padding = '0'
        $edit.Margin = '0,0,0,8'
        $edit.ToolTip = 'Change artist picture'
        $edit.HorizontalAlignment = 'Left'
        [Windows.Automation.AutomationProperties]::SetName($edit, 'Change artist picture')
        $null = $Content.Children.Add($edit)
        $artistName = New-Label $artist 30
        $artistName.FontWeight = 'Bold'
        $null = $Content.Children.Add($artistName)
    }
    if ($script:page -eq 'Search') {
        $needle = $Query.Text.Trim()
        if (-not $needle) {
            $null = $Content.Children.Add((New-Label 'Search for a song, artist, album, or playlist.'))
            return
        }
        $visibleSongs = @($visibleSongs | Where-Object { Test-MusicSearch $needle @($_.title, $_.artist) })
        $visibleAlbums = @($visibleAlbums | Where-Object { Test-MusicSearch $needle @($_.title, $_.artist) })
        $visiblePlaylists = @($visiblePlaylists | Where-Object { Test-MusicSearch $needle @($_.title) })
        if (-not ($visibleSongs.Count + $visibleAlbums.Count + $visiblePlaylists.Count + $artists.Count)) { $null = $Content.Children.Add((New-Label 'No matches.')) }
    }
    if ($script:page -in 'Search','Playlists' -and $visiblePlaylists.Count) {
        if ($script:page -eq 'Search') { $null = $Content.Children.Add((New-Label 'Playlists' 19)) }
        $cards = @(foreach ($playlist in $visiblePlaylists) {
            $firstSong = $script:songs | Where-Object { $_.id -eq @($playlist.songIds)[0] } | Select-Object -First 1
            $art = if ($playlist.art) { $playlist.art } else { "playlist-$($playlist.id).jpg" }
            if (-not (Test-Path -LiteralPath (Join-Path $DataDirectory $art))) { $art = Get-TrackArt $firstSong }
            @{Page='Playlist'; Id=$playlist.id; Art=$art; Title=$playlist.title; Subtitle="$(@($playlist.songIds).Count) tracks"}
        })
        Add-CollectionCards $cards
    }
    if ($script:page -eq 'Playlists') {
        if (-not $visiblePlaylists.Count) { $null = $Content.Children.Add((New-Label 'Use Create Playlist to make your first playlist.')) }
        return
    }
    $likedPlaylist = $script:page -eq 'Liked Songs'
    if ($script:page -eq 'Playlist' -or $likedPlaylist) {
        $playlist = $script:playlists | Where-Object id -eq $script:albumId | Select-Object -First 1
        if ($likedPlaylist) { $playlist = @{id='liked-songs'; title='Liked Songs'; songIds=@($visibleSongs.id)} }
        $Heading.Text = $playlist.title
        $visibleSongs = @(foreach ($id in $playlist.songIds) { $script:songs | Where-Object id -eq $id })
        $Heading.Visibility = 'Collapsed'
        $cover = if ($playlist.art) { $playlist.art } else { "playlist-$($playlist.id).jpg" }
        if (-not (Test-Path -LiteralPath (Join-Path $DataDirectory $cover))) {
            $cover = if ($visibleSongs.Count) { Get-TrackArt $visibleSongs[0] }
        }
        $visibleSongs = @(Sort-TrackView $visibleSongs)
        $header = New-Object Windows.Controls.DockPanel
        $header.Background = '#393939'
        $header.Margin = '0,0,0,16'
        $image = New-Artwork $cover
        $image.Width = 142
        $image.Height = 142
        if ($likedPlaylist) {
            $image.Child = New-MusicIcon 'Heart' 70
            $image.Margin = '16,16,20,16'
            $null = $header.Children.Add($image)
        } else {
            $button = New-Button $image { param($sender) Edit-PlaylistCover $sender.Tag }
            $button.Tag = $playlist.id
            $button.Padding = '0'
            $button.Margin = '16,16,20,16'
            $button.ToolTip = 'Change playlist cover'
            [Windows.Automation.AutomationProperties]::SetName($button, $button.ToolTip)
            $null = $header.Children.Add($button)
        }
        $details = New-Object Windows.Controls.StackPanel
        $details.VerticalAlignment = 'Center'
        $details.Margin = '0,12,16,12'
        $null = $details.Children.Add((New-Label 'Playlist' 13))
        $title = New-Label $playlist.title 34
        $title.FontWeight = 'Bold'
        $title.TextWrapping = 'Wrap'
        $null = $details.Children.Add($title)
        $null = $details.Children.Add((New-Label ("{0} tracks" -f $visibleSongs.Count) 14))
        $null = $header.Children.Add($details)
        $actions = New-Object Windows.Controls.StackPanel
        $actions.Orientation = 'Horizontal'
        $actions.Margin = '16,0,16,16'
        $play = New-Button (New-MusicIcon 'Play') {
            param($sender)
            if ($script:playingPlaylist -eq $sender.Tag.Id -and $script:index -ge 0) {
                $Toggle.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            } else { Start-Queue $sender.Tag.Songs 0 $sender.Tag.Id }
            Update-PlaylistControls
        }
        $play.Template = Read-Layout @"
<ControlTemplate xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" TargetType="Button">
  <Grid><Ellipse Fill="{TemplateBinding Background}"/><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Grid>
</ControlTemplate>
"@
        $play.Background = $Toggle.Background
        $play.Foreground = $Toggle.Foreground
        $play.Width = $play.Height = 46
        $play.Padding = '0'
        $play.Margin = '0,0,10,0'
        $play.Tag = @{Id=$playlist.id; Songs=$visibleSongs}
        $play.IsEnabled = $visibleSongs.Count -gt 0
        $script:playlistPlayButton = $play
        $null = $actions.Children.Add($play)
        $shuffle = New-Button (New-MusicIcon 'Shuffle' 24) { Switch-Shuffle }
        $script:playlistShuffleButton = $shuffle
        Update-ShuffleControls
        $null = $actions.Children.Add($shuffle)
        Add-CollectionOptionsButton $actions 'Playlist' $playlist.id
        $shuffle.Width = $shuffle.Height = 46
        $shuffle.Padding = '0'
        $shuffle.Margin = '0,0,6,0'
        $hero = New-Object Windows.Controls.StackPanel
        $hero.Background = $header.Background
        $hero.Margin = $header.Margin
        $header.Margin = '0'
        $null = $hero.Children.Add($header)
        $null = $hero.Children.Add($actions)
        $null = $Content.Children.Add($hero)
        Update-PlaylistControls
    }
    if ($script:page -eq 'Album') {
        $album = Find-Album $script:albumId
        $Heading.Text = ''
        $Heading.Visibility = 'Collapsed'
        $visibleSongs = @($script:songs | Where-Object albumId -eq $album.id | Sort-Object order)
        $visibleSongs = @(Sort-TrackView $visibleSongs)
        $header = New-Object Windows.Controls.DockPanel
        $header.Background = '#393939'
        $header.Margin = '0,0,0,16'
        $image = New-Artwork $album.art
        $image.Width = 142
        $image.Height = 142
        $button = New-Button $image { param($sender) try { Edit-LibraryItem $sender.Tag -Album } catch { Show-Notice $_.Exception.Message } }
        $button.Tag = $album
        $button.Padding = '0'
        $button.Margin = '16,16,20,16'
        $button.ToolTip = 'Edit album'
        [Windows.Automation.AutomationProperties]::SetName($button, $button.ToolTip)
        $null = $header.Children.Add($button)
        $details = New-Object Windows.Controls.StackPanel
        $details.VerticalAlignment = 'Center'
        $details.Margin = '0,12,16,12'
        $null = $details.Children.Add((New-Label 'Album' 13))
        $title = New-Label $album.title 34
        $title.FontWeight = 'Bold'
        $title.TextWrapping = 'Wrap'
        $null = $details.Children.Add($title)
        $null = $details.Children.Add((New-Label ("{0} tracks" -f $visibleSongs.Count) 14))
        $null = $header.Children.Add($details)
        $actions = New-Object Windows.Controls.StackPanel
        $actions.Orientation = 'Horizontal'
        $actions.Margin = '16,0,16,16'
        $play = New-Button (New-MusicIcon 'Play') {
            param($sender)
            if ($script:playingPlaylist -eq $sender.Tag.Id -and $script:index -ge 0) {
                $Toggle.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            } else { Start-Queue $sender.Tag.Songs 0 $sender.Tag.Id }
            Update-PlaylistControls
        }
        $play.Template = Read-Layout @"
<ControlTemplate xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" TargetType="Button">
  <Grid><Ellipse Fill="{TemplateBinding Background}"/><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Grid>
</ControlTemplate>
"@
        $play.Background = $Toggle.Background
        $play.Foreground = $Toggle.Foreground
        $play.Width = $play.Height = 46
        $play.Padding = '0'
        $play.Margin = '0,0,10,0'
        $play.Tag = @{Id=("album:" + $album.id); Kind="album"; Songs=$visibleSongs}
        $play.IsEnabled = $visibleSongs.Count -gt 0
        $script:playlistPlayButton = $play
        $null = $actions.Children.Add($play)
        $shuffle = New-Button (New-MusicIcon 'Shuffle' 24) { Switch-Shuffle }
        $script:playlistShuffleButton = $shuffle
        Update-ShuffleControls
        $null = $actions.Children.Add($shuffle)
        Add-CollectionOptionsButton $actions 'Album' $album.id
        $shuffle.Width = $shuffle.Height = 46
        $shuffle.Padding = '0'
        $shuffle.Margin = '0,0,6,0'
        $hero = New-Object Windows.Controls.StackPanel
        $hero.Background = $header.Background
        $hero.Margin = $header.Margin
        $header.Margin = '0'
        $null = $hero.Children.Add($header)
        $null = $hero.Children.Add($actions)
        Update-PlaylistControls
        $null = $Content.Children.Add($hero)
    }
    if ($script:page -in 'Search','Albums','Home' -and $visibleAlbums.Count) {
        $null = $Content.Children.Add((New-Label 'Albums' 19))
        $grid = New-Object Windows.Controls.WrapPanel
        foreach ($album in $visibleAlbums) {
            $tile = New-Object Windows.Controls.StackPanel
            $tile.Width = 135
            $image = New-Object Windows.Controls.Image
            $image.Height = 122
            $image.Source = Get-Art $album.art
            $null = $tile.Children.Add($image)
            $null = $tile.Children.Add((New-Label $album.title 15))
            $button = New-Button $tile { param($sender) Show-Page 'Album' $sender.Tag }
            $button.Tag = $album.id
            Add-CollectionMenu $button Album $album.id
            $null = $grid.Children.Add($button)
        }
        $null = $Content.Children.Add($grid)
    }
    if ($script:page -eq 'Albums') {
        if (-not $visibleAlbums.Count) { $null = $Content.Children.Add((New-Label 'Use Create Album to make your first album.')) }
        return
    }
    if ($script:page -in 'Album','Playlist','Liked Songs') {
        $songsHeading = [Windows.Controls.DockPanel]::new()
        Add-CollectionSort $songsHeading
        $songsLabel = New-Label 'Songs' 19
        $songsLabel.VerticalAlignment = 'Center'
        $null = $songsHeading.Children.Add($songsLabel)
        $null = $Content.Children.Add($songsHeading)
    } elseif ($visibleSongs.Count) { $null = $Content.Children.Add((New-Label 'Songs' 19)) }
    if (-not $visibleSongs.Count) { return }
    $script:trackRows = @{
        Songs = $visibleSongs
        Loaded = 0
        Collection = $script:page -in 'Album','Playlist','Liked Songs' -and (Get-TrackSortMode) -eq 'Custom order'
        DisplayedIds = if ($script:page -in 'Album','Playlist','Liked Songs') { $visibleSongs.id }
    }
    Add-TrackRows 32
}
function Add-TrackRows([int]$count) {
    $rows = $script:trackRows
    $visibleSongs = $rows.Songs
    $end = [math]::Min($rows.Loaded + $count, $visibleSongs.Count)
    for ($i = $rows.Loaded; $i -lt $end; $i++) {
        $song = $visibleSongs[$i]
        $row = New-Object Windows.Controls.DockPanel
        $highlight = Add-SongMenu $row $song
        $track = New-Object Windows.Controls.DockPanel
        if ($rows.Collection) {
            $number = New-Label ($i + 1) 13
            $number.Width = 27
            $number.Foreground = '#BEBEBE'
            $null = $track.Children.Add($number)
        }
        $thumbnail = New-Artwork (Get-TrackArt $song)
        $thumbnail.Width = 40
        $thumbnail.Height = 40
        $thumbnail.CornerRadius = '5'
        $thumbnail.Margin = '0,0,11,0'
        $null = $track.Children.Add($thumbnail)
        $details = New-Object Windows.Controls.StackPanel
        $details.VerticalAlignment = 'Center'
        $title = New-Label $song.title 14
        $title.Margin = '0'
        $title.FontWeight = 'SemiBold'
        $artist = New-Label $song.artist 12
        $artist.Margin = '0'
        $artist.Foreground = '#BEBEBE'
        $null = $details.Children.Add($title)
        $null = $details.Children.Add($artist)
        $null = $track.Children.Add($details)
        $button = New-Button $track {
            param($sender)
            Start-Queue $sender.Tag.Items $sender.Tag.Index $sender.Tag.PlaylistId
        }
        $button.Tag = @{ Items = $visibleSongs; Index = $i; PlaylistId = $(if ($script:page -eq 'Playlist') { $script:albumId } elseif ($script:page -eq 'Album') { "album:" + $script:albumId } elseif ($script:page -eq 'Liked Songs') { 'liked-songs' }) }
        $button.HorizontalContentAlignment = 'Stretch'
        $button.Background = 'Transparent'
        $button.Margin = '0'
        $null = $row.Children.Add($button)
        $outline = New-Object Windows.Controls.Border
        if ($rows.Collection) {
            $layers = [Windows.Controls.Grid]::new()
            $null = $layers.Children.Add($highlight)
            $line = [Windows.Controls.Border]::new()
            $line.Background = '#E8E8E8'
            $line.Height = 3
            $line.CornerRadius = '1.5'
            $line.Visibility = 'Collapsed'
            $line.IsHitTestVisible = $false
            $null = $layers.Children.Add($line)
            $outline.Child = $layers
            $outline.AllowDrop = $true
            $outline.Tag = @{ Page = $script:page; CollectionId = $script:albumId; SongId = $song.id; DisplayedIds = $rows.DisplayedIds; Line = $line }
            $outline.Add_DragOver({
                param($sender, $eventArgs)
                $isSong = $eventArgs.Data.GetDataPresent('BogMusicCollectionSong')
                $eventArgs.Effects = if ($isSong) { 'Move' } else { 'None' }
                if ($isSong -and $script:playlistDragPopup) {
                    $cursor = $eventArgs.GetPosition($window)
                    $script:playlistDragPopup.HorizontalOffset = $cursor.X + 16
                    $script:playlistDragPopup.VerticalOffset = $cursor.Y + 14
                    $script:playlistDragPopup.IsOpen = $true
                    if ($script:playlistDropLine -and $script:playlistDropLine -ne $sender.Tag.Line) {
                        $script:playlistDropLine.Visibility = 'Collapsed'
                    }
                    $script:playlistDropLine = $sender.Tag.Line
                    $script:playlistDropLine.VerticalAlignment = if ($eventArgs.GetPosition($sender).Y -ge $sender.ActualHeight / 2) { 'Bottom' } else { 'Top' }
                    $script:playlistDropLine.Visibility = if ($eventArgs.Data.GetData('BogMusicCollectionSong') -eq $sender.Tag.SongId) { 'Collapsed' } else { 'Visible' }
                }
                $eventArgs.Handled = $true
            })
            $outline.Add_DragLeave({
                param($sender, $eventArgs)
                $sender.Tag.Line.Visibility = 'Collapsed'
            })
            $outline.Add_Drop({
                param($sender, $eventArgs)
                if (-not $eventArgs.Data.GetDataPresent('BogMusicCollectionSong')) { return }
                $eventArgs.Handled = $true
                $sourceId = $eventArgs.Data.GetData('BogMusicCollectionSong')
                $after = $eventArgs.GetPosition($sender).Y -ge $sender.ActualHeight / 2
                try { Move-CollectionTrack $sender.Tag.Page $sender.Tag.CollectionId $sourceId $sender.Tag.SongId $after $sender.Tag.DisplayedIds }
                catch { Show-Notice $_.Exception.Message }
            })
            $button.Add_PreviewMouseLeftButtonDown({
                param($sender, $eventArgs)
                $sender.Tag.DragStart = $eventArgs.GetPosition($sender)
            })
            $button.Add_PreviewMouseMove({
                param($sender, $eventArgs)
                if ($eventArgs.LeftButton -ne 'Pressed' -or -not $sender.Tag.ContainsKey('DragStart')) { return }
                $point = $eventArgs.GetPosition($sender)
                if ([math]::Abs($point.Y - $sender.Tag.DragStart.Y) -lt [Windows.SystemParameters]::MinimumVerticalDragDistance -and
                    [math]::Abs($point.X - $sender.Tag.DragStart.X) -lt [Windows.SystemParameters]::MinimumHorizontalDragDistance) { return }
                $sender.Tag.Remove('DragStart')
                $data = [Windows.DataObject]::new('BogMusicCollectionSong', [string]$sender.Tag.Items[$sender.Tag.Index].id)
                $eventArgs.Handled = $true
                $art = New-Artwork (Get-TrackArt $sender.Tag.Items[$sender.Tag.Index])
                $art.Width = $art.Height = 56
                $art.Opacity = 0.9
                $popup = [Windows.Controls.Primitives.Popup]::new()
                $popup.PlacementTarget = $window
                $popup.Placement = 'Relative'
                $popup.AllowsTransparency = $true
                $popup.IsHitTestVisible = $false
                $popup.Child = $art
                $script:playlistDragPopup = $popup
                try {
                    $null = [Windows.DragDrop]::DoDragDrop($sender, $data, [Windows.DragDropEffects]::Move)
                } finally {
                    $popup.IsOpen = $false
                    $script:playlistDragPopup = $null
                    if ($script:playlistDropLine) { $script:playlistDropLine.Visibility = 'Collapsed' }
                    $script:playlistDropLine = $null
                }
            })
        } else { $outline.Child = $highlight }
        $null = $Content.Children.Add($outline)
        $rows.Loaded++
    }
}
function Open-Import($destinationAlbum = '') {
    if (-not $SmokeTest -and -not $script:musicSession) { Show-Page 'Profile'; return }
    Stop-InlinePages
    $state = @{ Accepted = $false }
    $dialog = Read-Layout @'
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Background="#1D1D1D" TextElement.Foreground="#F3F3F3" TextElement.FontFamily="Segoe UI" AllowDrop="True">
  <Grid.Resources>
    <!-- SliderStyle -->
    <Style TargetType="Button">
      <Setter Property="Background" Value="#454545"/><Setter Property="Foreground" Value="#F5F5F5"/>
      <Setter Property="Padding" Value="12,7"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Border Background="{TemplateBinding Background}" CornerRadius="8" Padding="{TemplateBinding Padding}"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
        <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter Property="Opacity" Value="0.8"/></Trigger><Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.42"/></Trigger></ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="TextBox">
      <Setter Property="Background" Value="#2B2B2B"/><Setter Property="Foreground" Value="White"/><Setter Property="CaretBrush" Value="White"/><Setter Property="Padding" Value="8,5"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="TextBox"><Border CornerRadius="6" Background="{TemplateBinding Background}" BorderBrush="#515151" BorderThickness="1" Padding="{TemplateBinding Padding}"><ScrollViewer x:Name="PART_ContentHost"/></Border></ControlTemplate></Setter.Value></Setter>
    </Style>
  </Grid.Resources>
  <Grid x:Name="ImportEditor" Margin="17">
    <Grid.ColumnDefinitions><ColumnDefinition Width="1*" MinWidth="185"/><ColumnDefinition Width="3*"/></Grid.ColumnDefinitions>
    <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
    <DockPanel Grid.ColumnSpan="2" Margin="0,0,0,16">
      <Button x:Name="CancelImport" DockPanel.Dock="Right" Content="Cancel"/>
      <TextBlock x:Name="ImportHeading" Text="Import Songs" FontSize="26" FontWeight="Bold"/>
    </DockPanel>
    <Border Grid.Row="1" Grid.RowSpan="2" Margin="0,0,18,0" Background="#282828" CornerRadius="10" Padding="9" BorderBrush="#353535" BorderThickness="1">
      <DockPanel>
        <StackPanel DockPanel.Dock="Bottom">
          <Button x:Name="RemoveDraft" Content="Remove selected song" IsEnabled="False" Margin="0,0,0,7" ToolTip="Remove this song from the import batch"/>
          <Button x:Name="Browse" Content="+ Browse MP3s"/>
          <Button x:Name="ImportYouTube" Content="Import from YouTube" Margin="0,7,0,0"/>
          <TextBlock Text="Or drop MP3s here" Foreground="#BEBEBE" Margin="0,9,0,2" HorizontalAlignment="Center"/>
        </StackPanel>
        <ListBox x:Name="Files" SelectionMode="Extended" Background="Transparent" Foreground="#F3F3F3" BorderThickness="0" ScrollViewer.HorizontalScrollBarVisibility="Disabled">
          <ListBox.ItemContainerStyle><Style TargetType="ListBoxItem"><Setter Property="Padding" Value="10,9"/><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBoxItem"><Border x:Name="Selection" CornerRadius="6" Background="Transparent" Padding="{TemplateBinding Padding}"><ContentPresenter/></Border><ControlTemplate.Triggers><Trigger Property="IsSelected" Value="True"><Setter TargetName="Selection" Property="Background" Value="#4A4A4A"/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style></ListBox.ItemContainerStyle>
          <ListBox.ItemTemplate><DataTemplate><DockPanel><TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE8D6;" Margin="0,0,12,0"/><TextBlock Text="{Binding filename}" TextTrimming="CharacterEllipsis"/></DockPanel></DataTemplate></ListBox.ItemTemplate>
        </ListBox>
      </DockPanel>
    </Border>
    <ScrollViewer Grid.Row="1" Grid.Column="1" VerticalScrollBarVisibility="Auto">
      <StackPanel x:Name="Fields" IsEnabled="False">
        <Border Background="#2B2B2B" BorderBrush="#3B3B3B" BorderThickness="1" CornerRadius="10" Padding="12,8" Margin="0,0,0,12">
          <DockPanel>
            <Button x:Name="Preview" DockPanel.Dock="Left" Background="#ECECEC" Foreground="#202020" Width="34" Height="34" Padding="0" ToolTip="Preview selected MP3" AutomationProperties.Name="Preview selected MP3" Margin="0,0,14,0"><!-- Icon:Play:20:0 --></Button>
            <StackPanel>
              <TextBlock x:Name="PreviewName" Text="Select an MP3 to preview" FontWeight="SemiBold"/>
              <DockPanel Margin="0,5,0,0">
                <TextBlock x:Name="PreviewElapsed" Text="0:00" Margin="0,0,7,0"/>
                <TextBlock x:Name="PreviewDuration" DockPanel.Dock="Right" Text="0:00" Margin="7,0,0,0"/>
                <Slider x:Name="PreviewSeek" Minimum="0" Maximum="1" IsMoveToPointEnabled="True" AutomationProperties.Name="Preview position"/>
              </DockPanel>
            </StackPanel>
          </DockPanel>
        </Border>
        <DockPanel Margin="0,0,0,12">
          <StackPanel DockPanel.Dock="Left" Width="122" Margin="0,0,16,0">
            <Border Background="#343434" CornerRadius="8" Height="99" Margin="0,0,0,6">
              <Grid><TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xEB9F;" HorizontalAlignment="Center" VerticalAlignment="Center" Foreground="#BBBBBB" FontSize="23"/><Image x:Name="TrackImage" Stretch="UniformToFill"/></Grid>
            </Border>
            <Button x:Name="TrackArt" Content="Choose Artwork" Padding="5,6"/>
          </StackPanel>
          <StackPanel x:Name="TrackDetails">
            <TextBlock Text="Title *" FontWeight="SemiBold"/>
            <TextBox x:Name="TrackTitle" Margin="0,4,41,10"/>
            <TextBlock Text="Artist *" FontWeight="SemiBold"/>
            <DockPanel Margin="0,4,0,0">
              <Button x:Name="AddTrackArtist" DockPanel.Dock="Right" Width="36" Padding="0" Margin="5,0,0,0" ToolTip="Add another artist" AutomationProperties.Name="Add another artist"><!-- Icon:Add:17:0 --></Button>
              <TextBox x:Name="TrackArtist" AutomationProperties.Name="Artist 1"/>
            </DockPanel>
            <StackPanel x:Name="ExtraTrackArtists" Margin="0,0,41,0"/>
          </StackPanel>
        </DockPanel>
        <Border Height="1" Background="#414141" Margin="0,0,0,11"/>
        <DockPanel x:Name="ReleaseDetails">
          <StackPanel DockPanel.Dock="Left" Width="204" Margin="0,0,12,0">
          <TextBlock Text="Release Type" FontWeight="SemiBold" Margin="0,0,0,5"/>
          <RadioButton x:Name="SingleChoice" Content="Single" Foreground="#F3F3F3" GroupName="Release" IsChecked="True" Margin="0,3"/>
          <RadioButton x:Name="ExistingChoice" Content="Add to existing album" Foreground="#F3F3F3" GroupName="Release" Margin="0,3"/>
          <RadioButton x:Name="NewChoice" Content="Create new album" Foreground="#F3F3F3" GroupName="Release" Margin="0,3"/>
        <ComboBox x:Name="Release" SelectedIndex="0" Visibility="Collapsed">
          <ComboBoxItem Content="Single"/>
          <ComboBoxItem Content="Add to existing album"/>
          <ComboBoxItem Content="Create new album"/>
        </ComboBox>
          </StackPanel>
          <StackPanel>
        <ComboBox x:Name="Existing" DisplayMemberPath="title" SelectedValuePath="id" Visibility="Collapsed" Margin="0,8,0,0" AutomationProperties.Name="Existing album"/>
          </StackPanel>
        </DockPanel>
        <StackPanel x:Name="NewAlbum" Visibility="Collapsed" MaxWidth="640" HorizontalAlignment="Stretch" Margin="0,16,0,0">
          <TextBlock Text="Album title *" FontWeight="SemiBold" Margin="0,0,0,4"/>
          <TextBox x:Name="AlbumTitle"/>
          <TextBlock Text="Album artist *" FontWeight="SemiBold" Margin="0,8,0,4"/>
          <TextBox x:Name="AlbumArtist"/>
          <StackPanel Orientation="Horizontal" Margin="0,8,0,0">
            <Image x:Name="AlbumImage" Width="42" Height="42" Stretch="UniformToFill" Margin="0,0,8,0"/>
            <Button x:Name="AlbumArt" Content="Choose Album Artwork *" VerticalAlignment="Center"/>
            <Button x:Name="AutoAlbumArt" Content="Auto Cover" Margin="6,0,0,0" VerticalAlignment="Center"/>
          </StackPanel>
          <TextBlock Text="Songs to include" FontWeight="SemiBold" Margin="0,12,0,4"/>
          <StackPanel x:Name="AlbumTracks"/>
        </StackPanel>
      </StackPanel>
    </ScrollViewer>
    <StackPanel Grid.Row="2" Grid.Column="1" Margin="0,12,0,0">
      <TextBlock x:Name="Status" Foreground="#CCCCCC" TextWrapping="Wrap"/>
      <Button x:Name="Commit" Content="Add to Library" Padding="16,9" Background="#ECECEC" Foreground="#202020" FontWeight="Bold" IsEnabled="False"/>
    </StackPanel>
  </Grid>
  <Grid x:Name="YouTubePanel" Visibility="Collapsed" Margin="24" MaxWidth="850">
    <DockPanel>
      <StackPanel DockPanel.Dock="Top">
        <Button x:Name="YouTubeBack" Content="Back to Import Songs" HorizontalAlignment="Left"/>
        <TextBlock Text="Import from YouTube" FontSize="26" FontWeight="Bold" Margin="0,16,0,8"/>
        <TextBlock Text="YouTube links" FontWeight="SemiBold"/>
        <TextBlock Text="Add up to 30 video or playlist links." Foreground="#BEBEBE" Margin="0,4,0,4"/>
        <CheckBox x:Name="YouTubeAutoFill" Content="Auto-match song title, artists, and artwork" ToolTip="Uncheck to use the YouTube video title and enter artists and artwork yourself." IsChecked="True" Foreground="#F3F3F3" Margin="0,8,0,4"/>
      </StackPanel>
      <StackPanel DockPanel.Dock="Bottom" Margin="0,12,0,0">
        <TextBlock x:Name="YouTubeStatus" TextWrapping="Wrap" Margin="0,0,0,8"/>
        <Button x:Name="YouTubeConvert" Content="Convert to MP3" IsEnabled="False"/>
      </StackPanel>
      <ScrollViewer VerticalScrollBarVisibility="Auto">
        <StackPanel x:Name="YouTubeLinks"/>
      </ScrollViewer>
    </DockPanel>
  </Grid>
</Grid>
'@
    foreach ($name in 'ImportEditor','YouTubeBack','YouTubeStatus','YouTubeConvert','AlbumTracks','ImportHeading','CancelImport','Browse','ImportYouTube','YouTubePanel','YouTubeLinks','RemoveDraft','Files','Fields','Preview','PreviewName','PreviewSeek','PreviewElapsed','PreviewDuration','TrackTitle','TrackArtist','AddTrackArtist','ExtraTrackArtists','TrackArt','TrackImage','Release','SingleChoice','ExistingChoice','NewChoice','Existing','NewAlbum','AlbumTitle','AlbumArtist','AlbumArt','AutoAlbumArt','AlbumImage','Commit','Status') {
        Set-Variable -Name $name -Value $dialog.FindName($name)
    }
    $YouTubeAutoFill = $dialog.FindName('YouTubeAutoFill')
    $script:drafts = New-Object System.Collections.ObjectModel.ObservableCollection[object]
    $TrackDetails = $dialog.FindName('TrackDetails')
    $ReleaseDetails = $dialog.FindName('ReleaseDetails')
    $Files.ItemsSource = $script:drafts
    $script:currentDraft = $null
    $script:loadingDraft = $false
    $script:previewActive = $false
    $script:updatingPreview = $false
    $previewPlayer = New-Object Windows.Media.MediaPlayer
    $previewPlayer.Volume = $Volume.Value
    function Get-MatchTitle([string]$value) {
        $value = $value -replace '(?i)\s*[\[(](?:official\s+)?(?:music video|video|audio|visuali[sz]er|lyric video|lyrics)[\])]\s*$', ''
        $value = $value -replace '(?i)\s*[\[(]?\s*\b(?:feat\.?|ft\.?)\s+.*$', ''
        $value = $value -replace '(?i)\s*(?:\(with\s+[^()]+\)|\[with\s+[^\[\]]+\])\s*$', ''
        ($value.ToLowerInvariant() -replace '[^\p{L}\p{N}]+', ' ').Trim()
    }
    $catalog = @{ LastRequest = [DateTime]::MinValue; Cache = @{}; Covers = @{} }
    function Search-ImportCatalog($entity, $field, $title, $artist) {
        $key = "$entity|${title}|$artist"
        if ($catalog.Cache.ContainsKey($key)) { return $catalog.Cache[$key] }
        $escape = { param($text) $text -replace '([+\-!(){}\[\]^"~*?:\\/&|])', '\$1' }
        $query = [uri]::EscapeDataString(('{0}:"{1}" AND artist:"{2}"' -f $field, (& $escape $title), (& $escape $artist)))
        $delay = 1100 - ([DateTime]::UtcNow - $catalog.LastRequest).TotalMilliseconds
        if ($delay -gt 0) { Start-Sleep -Milliseconds ([int][math]::Ceiling($delay)) }
        $catalog.LastRequest = [DateTime]::UtcNow
        $result = Invoke-RestMethod -Uri "https://musicbrainz.org/ws/2/${entity}?query=$query&fmt=json&limit=20" -UserAgent 'BogMusic/1.0 (https://bogmusic.netlify.app/)' -TimeoutSec 4
        $catalog.Cache[$key] = $result
        $result
    }
    function Find-ImportRecording([string]$title, [string]$trackName, [string]$artistName) {
        $parts = $title -split '\s+[-\u2013\u2014]\s+', 2
        $trackKey = Get-MatchTitle $(if ($trackName) { $trackName } else { $parts[-1] })
        $artistKey = Get-MatchTitle $(if ($artistName) { $artistName } elseif ($parts.Count -eq 2) { $parts[0] })
        if (-not ($trackKey -and $artistKey)) { return }
        $result = Search-ImportCatalog 'recording' 'recording' $trackKey $artistKey
        $matches = @($result.recordings | Where-Object {
            (Get-MatchTitle $_.title) -eq $trackKey -and
            @($_.'artist-credit' | Where-Object { (Get-MatchTitle $_.name) -eq $artistKey }).Count
        } | Group-Object id | ForEach-Object { $_.Group[0] })
        if ($matches.Count -eq 1) { return $matches[0] }
        $official = @($matches | Where-Object { @($_.releases | Where-Object status -eq 'Official').Count })
        if ($official.Count) { $matches = $official }
        $credits = @($matches | Group-Object { $_.'artist-credit'.name -join ', ' })
        if ($credits.Count -eq 1) {
            $recording = $matches[0].PSObject.Copy()
            $releases = @($matches | ForEach-Object { $_.releases } | Where-Object { $_.id } |
                Group-Object id | ForEach-Object { $_.Group[0] })
            $recording | Add-Member NoteProperty releases $releases -Force
            return $recording
        }
    }
    function Get-ImportCover($release) {
        if ([string]$release.id -notmatch '^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$') { return }
        if ($catalog.Covers.ContainsKey($release.id)) { return $catalog.Covers[$release.id] }
        if (-not $conversion.Directory) {
            $conversion.Directory = [IO.Directory]::CreateDirectory((Join-Path ([IO.Path]::GetTempPath()) ("BogMusic-" + [guid]::NewGuid()))).FullName
        }
        $path = Join-Path $conversion.Directory ($release.id + '.jpg')
        try {
            Invoke-WebRequest -Uri "https://coverartarchive.org/release/$($release.id)/front-500" -UseBasicParsing -OutFile $path -TimeoutSec 5
            if (Get-Art $path) { $catalog.Covers[$release.id] = $path; return $path }
        } catch {}
        $catalog.Covers[$release.id] = $null
    }
    function Add-ImportFiles($paths, $displayName = '', $suggestedTitle = '', $suggestedArtist = '', $suggestedArtwork = '') {
        foreach ($path in $paths) {
            if ([IO.Path]::GetExtension($path) -ne '.mp3' -or -not [IO.File]::Exists($path) -or $path -in $script:drafts.path) { continue }
            $script:drafts.Add([pscustomobject]@{
                path = $path; filename = if ($displayName) { $displayName } else { [IO.Path]::GetFileName($path) }; id = [guid]::NewGuid().ToString()
                title = $suggestedTitle; artist = $suggestedArtist; artwork = $suggestedArtwork; release = [int][bool]$destinationAlbum; albumId = $destinationAlbum
                albumTitle = ''; albumArtist = ''; albumArtwork = ''
            })
        }
        if ($Files.SelectedIndex -lt 0 -and $script:drafts.Count) { $Files.SelectedIndex = 0 }
        $Commit.IsEnabled = $script:drafts.Count -gt 0
    }
    function Add-TrackArtistField([string]$value = '') {
        $field = [Windows.Controls.TextBox]::new()
        $field.Text = $value
        $field.Margin = '0,5,0,0'
        [Windows.Automation.AutomationProperties]::SetName($field, "Artist $($ExtraTrackArtists.Children.Count + 2)")
        $null = $ExtraTrackArtists.Children.Add($field)
        $field
    }
    $AddTrackArtist.Add_Click({
        $field = Add-TrackArtistField
        $field.BringIntoView()
        $null = $field.Focus()
    })
    function Save-DraftFields {
        if (-not $script:currentDraft -or $script:loadingDraft) { return }
        $draft = $script:currentDraft
        $draft.title = $TrackTitle.Text.Trim()
        $draft.artist = @((@($TrackArtist) + @($ExtraTrackArtists.Children)) | ForEach-Object { $_.Text.Trim() } | Where-Object { $_ }) -join ', '
        $draft.release = $Release.SelectedIndex
        $draft.albumId = [string]$Existing.SelectedValue
        $draft.albumTitle = $AlbumTitle.Text.Trim()
        $draft.albumArtist = $AlbumArtist.Text.Trim()
    }
    function Show-ReleaseFields($chosen) {
        $Commit.Content = if ($Release.SelectedIndex -eq 2) { 'Create Album with Selected Songs' } else { 'Add to Library' }
        $NewAlbum.Visibility = if ($Release.SelectedIndex -eq 2) { 'Visible' } else { 'Collapsed' }
        $Existing.Visibility = if ($Release.SelectedIndex -eq 1) { 'Visible' } else { 'Collapsed' }
        if ($Release.SelectedIndex -eq 1) {
            $draftAlbums = @($script:drafts | Where-Object {
                $_.release -eq 2 -and $_.albumTitle -and $_.id -ne $script:currentDraft.id
            } | ForEach-Object { [pscustomobject]@{ id = $_.id; title = "$($_.albumTitle) (new)" } })
            $Existing.ItemsSource = @($script:albums) + $draftAlbums
            $Existing.SelectedValue = $chosen
        }
    }
    $Browse.Add_Click({
        $paths = Select-Mp3Files
        if ($paths) { Add-ImportFiles $paths }
    })
    $conversion = @{ Workers = @(); Serial = $false; Directory = $null; Output = $null; Added = 0; Failed = 0; FirstDraft = -1 }
    $links = [Collections.Generic.List[object]]::new()
    $addLink = [Windows.Controls.Button]::new()
    $addLink.Content = New-MusicIcon 'Add' 17
    $addLink.Width = 36
    $addLink.Padding = '0'
    $addLink.Margin = '5,0,0,0'
    $addLink.ToolTip = 'Add another YouTube link'
    [Windows.Automation.AutomationProperties]::SetName($addLink, $addLink.ToolTip)
    function Add-YouTubeLink {
        if ($links.Count -ge 30) { return }
        $row = [Windows.Controls.DockPanel]::new()
        $row.Margin = '0,6,0,0'
        $field = [Windows.Controls.TextBox]::new()
        $field.MaxLength = 2048
        [Windows.Automation.AutomationProperties]::SetName($field, "YouTube link $($links.Count + 1)")
        if (-not $links.Count) {
            [Windows.Controls.DockPanel]::SetDock($addLink, 'Right')
            $null = $row.Children.Add($addLink)
        } else {
            $spacer = [Windows.Controls.Border]::new()
            $spacer.Width = $addLink.Width
            $spacer.Margin = $addLink.Margin
            [Windows.Controls.DockPanel]::SetDock($spacer, 'Right')
            $null = $row.Children.Add($spacer)
        }
        $field.Add_TextChanged({
            $YouTubeConvert.IsEnabled = -not $conversionTimer.IsEnabled -and
                @($links | Where-Object { $_.Text.Trim() }).Count -gt 0
        })
        $links.Add($field)
        $null = $row.Children.Add($field)
        $null = $YouTubeLinks.Children.Add($row)
        $addLink.IsEnabled = $links.Count -lt 30
        $field.BringIntoView()
        $null = $field.Focus()
    }
    $addLink.Add_Click({ Add-YouTubeLink })
    $conversionTimer = [Windows.Threading.DispatcherTimer]::new()
    $conversionTimer.Interval = [TimeSpan]::FromMilliseconds(250)
    function Start-NextYouTubeConversion {
        while ($conversion.Pending.Count) {
            $entry = $conversion.Pending.Dequeue()
            $stem = Join-Path $conversion.Directory ([guid]::NewGuid().ToString())
            $trackStem = $stem + '-%(playlist_index)06d-%(id)s'
            $template = $trackStem + '.%(ext)s'
            $titleTemplate = $trackStem + '.mp3.title.json'
            $mode = if ($entry.Playlist) { '--yes-playlist --no-abort-on-error' } else { '--no-playlist' }
            $arguments = $conversion.Arguments + " $mode --print-to-file after_move:%(.{title,track,artist,channel})j `"$titleTemplate`" --output `"$template`" -- $($entry.Url)"
            try {
                $conversion.Workers = @()
                $parts = if ($entry.Playlist -and -not $conversion.Serial) { '1::2', '2::2' } else { 'all' }
                foreach ($part in $parts) {
                    $workerArguments = $arguments
                    $log = $stem + '-' + $conversion.Workers.Count
                    if ($part -ne 'all') { $workerArguments = $workerArguments.Insert($workerArguments.LastIndexOf(" -- "), " --playlist-items $part") }
                    try {
                        $process = Start-Process -FilePath $conversion.Executable -ArgumentList $workerArguments -WindowStyle Hidden -RedirectStandardOutput ($log + '.log') -RedirectStandardError ($log + '.errors.log') -PassThru
                        $conversion.Workers += @{ Process = $process; Log = $log }
                    } catch {
                        $conversion.LastError = 'A converter process could not start.'
                    }
                }
                if (-not $conversion.Workers.Count) { throw 'No converter process started.' }
                $conversion.WorkerStartFailed = $conversion.Workers.Count -lt @($parts).Count
                $conversion.Output = $stem
                $conversion.TrackCount = 0
                $conversion.ProgressClock = [Diagnostics.Stopwatch]::StartNew()
                $conversion.Entry = $entry
                $number = ++$conversion.Processed
                $YouTubeStatus.Text = "Converting link $number of $($conversion.Total) to MP3."
                return
            } catch {
                $conversion.Failed++
            }
        }
        $conversionTimer.Stop()
        $YouTubeBack.IsEnabled = $YouTubeLinks.IsEnabled = $YouTubeAutoFill.IsEnabled = $true
        $YouTubeConvert.IsEnabled = @($links | Where-Object { $_.Text.Trim() }).Count -gt 0
        $Commit.IsEnabled = $script:drafts.Count -gt 0
        if ($conversion.Added) { $Files.SelectedIndex = $conversion.FirstDraft }
        $Status.Text = "$($conversion.Added) MP3s ready."
        if ($conversion.Failed -eq 1) { $Status.Text += ' 1 link did not finish converting.' }
        elseif ($conversion.Failed -gt 1) { $Status.Text += " $($conversion.Failed) links did not finish converting." }
        if ($conversion.AutoFill -and $conversion.Added) { $Status.Text += " Catalog matched $($conversion.MetadataMatched) of $($conversion.Added)." }
        if ($conversion.MetadataErrors) { $Status.Text += " $($conversion.MetadataErrors) catalog lookups failed." }
        if ($conversion.LastError) { $Status.Text += " $($conversion.LastError)" }
        $YouTubeStatus.Text = $Status.Text
        if (-not $conversion.Failed) {
            foreach ($field in $links) { $field.Clear() }
            Close-YouTubePage

        }
    }
    $conversionTimer.Add_Tick({
        if ($conversion.Entry.Playlist -and -not $conversion.TrackCount) {
            $counts = @(foreach ($worker in $conversion.Workers) {
                $line = Select-String -LiteralPath ($worker.Log + '.log') -Pattern '\bDownloading (\d+) items(?: of (\d+))?' -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($line) { $line.Matches[0] }
            })
            $fullCount = $counts | Where-Object { $_.Groups[2].Success } | Select-Object -First 1
            if ($fullCount) { $conversion.TrackCount = [int]$fullCount.Groups[2].Value }
            elseif ($counts.Count -eq $conversion.Workers.Count) {
                foreach ($count in $counts) { $conversion.TrackCount += [int]$count.Groups[1].Value }
            }
            if ($conversion.TrackCount) { $conversion.ProgressClock.Restart() }
        }
        if (@($conversion.Workers | Where-Object { -not $_.Process.HasExited }).Count) {
            if ($conversion.Entry.Playlist) {
                $prefix = Split-Path -Leaf $conversion.Output
                $ready = @(Get-ChildItem -LiteralPath $conversion.Directory -File -Filter ($prefix + '-*.mp3.title.json')).Count
                if ($conversion.TrackCount) {
                    $message = "Playlist: $ready of $($conversion.TrackCount) tracks ready"
                    if ($ready -ge 2 -and $ready -lt $conversion.TrackCount) {
                        $seconds = [math]::Max(1, [math]::Ceiling($conversion.ProgressClock.Elapsed.TotalSeconds * ($conversion.TrackCount - $ready) / $ready))
                        $message += if ($seconds -lt 60) { " | about $seconds sec left" }
                            else { " | about $([math]::Ceiling($seconds / 60)) min left" }
                    }
                    $YouTubeStatus.Text = $message
                } elseif ($ready) {
                    $YouTubeStatus.Text = "Playlist: $ready tracks ready"
                } else {
                    $YouTubeStatus.Text = 'Reading YouTube playlist...'
                }
            }
            return
        }
        $exitCode = [int]$conversion.WorkerStartFailed
        $linkError = $null
        foreach ($worker in $conversion.Workers) {
            if ($worker.Process.ExitCode -ne 0) { $exitCode = $worker.Process.ExitCode }
            $worker.Process.Dispose()
            $errorsLog = $worker.Log + '.errors.log'
            if (Select-String -LiteralPath $errorsLog -Pattern 'HTTP Error 429|Too Many Requests|rate.limit' -Quiet -ErrorAction SilentlyContinue) {
                $conversion.Serial = $true
            }
            $lastError = Select-String -LiteralPath $errorsLog -Pattern '^ERROR:' -ErrorAction SilentlyContinue | Select-Object -Last 1
            if ($lastError) { $linkError = $lastError.Line }
            elseif ($worker.Process -and $exitCode -ne 0 -and (Test-Path -LiteralPath $errorsLog)) {
                $detail = Get-Content -LiteralPath $errorsLog -Tail 10 | Where-Object { $_.Trim() } | Select-Object -Last 1
                if ($detail) { $linkError = $detail }
            }
        }
        $conversion.Workers = @()
        $convertedFiles = @(Get-ChildItem -LiteralPath $conversion.Directory -File -Filter ((Split-Path -Leaf $conversion.Output) + '-*.mp3') |
            Where-Object Length -gt 0 | Sort-Object Name)
        foreach ($file in $convertedFiles) {
            if (-not $conversion.Added) { $conversion.FirstDraft = $script:drafts.Count }
            $metadata = $null
            $title = ''
            try {
                $titleFile = $file.FullName + '.title.json'
                if ([IO.File]::Exists($titleFile)) {
                    $metadata = [IO.File]::ReadAllText($titleFile).Trim() | ConvertFrom-Json
                    $title = [string]$metadata.title
                }
            } catch {}
            $name = if ($title) { $title } else { $file.BaseName.Substring($file.BaseName.Length - 11) }
            if (-not $conversion.AutoFill) {
                Add-ImportFiles @($file.FullName) $name $title
                $conversion.Added++
                $Commit.IsEnabled = $false
                continue
            }
            $artist = ''
            $artwork = ''
            try {
                $artistHint = [string]$metadata.artist
                if (-not $artistHint -and $metadata.channel -match '^(.+) - Topic$') { $artistHint = $Matches[1] }
                if ($metadata.track -and $artistHint) {
                    $title = $metadata.track
                    $artist = $artistHint
                }
                $searchArtist = $artistHint
                if (-not $searchArtist -and $title -notmatch '\s+[-\u2013\u2014]\s+') {
                    $searchArtist = [string]$metadata.channel
                }
                $track = Find-ImportRecording $title $metadata.track $searchArtist
                if ($track) {
                    $conversion.MetadataMatched++
                    $title = $track.title
                    $artist = $track.'artist-credit'.name -join ', '
                    $releases = @($track.releases | Where-Object {
                        $_.status -eq 'Official' -and $_.id
                    } | Sort-Object @{Expression={ $_.'release-group'.'primary-type' -ne 'Album' }}, date)
                    foreach ($release in ($releases | Select-Object -First 4)) {
                        $artwork = Get-ImportCover $release
                        if ($artwork) { break }
                    }
                }
            } catch { $conversion.MetadataErrors++ }
            Add-ImportFiles @($file.FullName) $name $title $artist $artwork
            $conversion.Added++
            $Commit.IsEnabled = $false
        }
        if ($convertedFiles.Count) { $conversion.Entry.Field.Clear() }
        $countKnown = $conversion.Entry.Playlist -and $conversion.TrackCount -gt 0
        $incomplete = if ($countKnown) { $convertedFiles.Count -lt $conversion.TrackCount }
            else { -not $convertedFiles.Count -or ($conversion.Entry.Playlist -and $exitCode -ne 0) }
        if ($incomplete) {
            if ($linkError) { $conversion.LastError = $linkError }
            $conversion.Failed++
        }
        Start-NextYouTubeConversion
    })
    function Close-YouTubePage {
        $YouTubePanel.Visibility = 'Collapsed'
        $ImportEditor.Visibility = 'Visible'
        $null = $ImportYouTube.Focus()
    }
    $YouTubeBack.Add_Click({ Close-YouTubePage })
    $ImportYouTube.Add_Click({
        $ImportEditor.Visibility = 'Collapsed'
        $YouTubePanel.Visibility = 'Visible'
        if (-not $links.Count) { Add-YouTubeLink }
        else { $null = $links[0].Focus() }
    })
    $YouTubeConvert.Add_Click({
        $pending = [Collections.Generic.Queue[object]]::new()
        foreach ($field in $links) {
            $link = $field.Text.Trim()
            if (-not $link) { continue }
            if ($link -match '^https://(?:(?:www\.|m\.)?youtube\.com/watch\?v=|youtu\.be/)([A-Za-z0-9_-]{11})(?:[?&#].*)?$') {
                $pending.Enqueue(@{ Url = 'https://www.youtube.com/watch?v=' + $Matches[1]; Playlist = $false; Field = $field })
            } elseif ($link -match '^https://(?:www\.|m\.)?youtube\.com/playlist\?list=([A-Za-z0-9_-]+)(?:[&#].*)?$') {
                $pending.Enqueue(@{ Url = 'https://www.youtube.com/playlist?list=' + $Matches[1]; Playlist = $true; Field = $field })
            } else {
                $YouTubeStatus.Text = 'Paste a YouTube video or playlist link.'
                $null = $field.Focus()
                return
            }
        }
        if (-not $pending.Count) { $YouTubeStatus.Text = 'Paste at least one YouTube link.'; return }
        $downloader = Get-Command yt-dlp -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        $executable = $downloader.Source
        $prefix = ''
        $localDownloader = Join-Path $PSScriptRoot 'converter-tools\run_youtube_downloader.py'
        $python = Get-Command python -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $executable -and $python -and (Test-Path -LiteralPath $localDownloader)) {
            $executable = $python.Source
            $prefix = '"' + $localDownloader + '" '
        }
        $ffmpeg = Join-Path $PSScriptRoot 'converter-bin\ffmpeg.exe'
        if (-not (Test-Path -LiteralPath $ffmpeg)) {
            $ffmpeg = (Get-Command ffmpeg -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
        }
        if (-not $executable -or -not $ffmpeg) {
            $YouTubeStatus.Text = 'Install yt-dlp and FFmpeg to convert YouTube links.'
            return
        }
        $runtime = if (Get-Command node -CommandType Application -ErrorAction SilentlyContinue) { '--js-runtimes node ' } else { '' }
        try {
            if (-not $conversion.Directory) {
                $conversion.Directory = [IO.Directory]::CreateDirectory((Join-Path ([IO.Path]::GetTempPath()) ("BogMusic-" + [guid]::NewGuid()))).FullName
            }
            $conversion.Executable = $executable
            $conversion.Arguments = "${prefix}${runtime}--ffmpeg-location `"$ffmpeg`" --ignore-config --no-cache-dir --no-progress --socket-timeout 15 --extract-audio --audio-format mp3 --audio-quality 192K"
            $conversion.Pending = $pending
            $conversion.Total = $pending.Count
            $conversion.AutoFill = [bool]$YouTubeAutoFill.IsChecked
            $conversion.MetadataMatched = 0
            $conversion.MetadataErrors = 0
            $conversion.LastError = $null
            $conversion.Added = $conversion.Failed = $conversion.Processed = 0
            $YouTubeBack.IsEnabled = $YouTubeLinks.IsEnabled = $YouTubeAutoFill.IsEnabled = $YouTubeConvert.IsEnabled = $Commit.IsEnabled = $false
            $conversionTimer.Start()
            Start-NextYouTubeConversion
        } catch { $YouTubeStatus.Text = 'Could not start the YouTube converter.' }
    })
    $CancelImport.Add_Click({ $state.Frame.Continue = $false })
    $dialog.Add_Drop({
        if ($Files.SelectedItems.Count -gt 1) { return }
        if ($_.Data.GetDataPresent([Windows.DataFormats]::FileDrop)) {
            Add-ImportFiles ($_.Data.GetData([Windows.DataFormats]::FileDrop))
        }
    })
    $Files.Add_SelectionChanged({
        Save-DraftFields
        $multiple = $Files.SelectedItems.Count -gt 1
        $draft = $Files.SelectedItem
        $script:currentDraft = if (-not $multiple) { $draft }
        $script:loadingDraft = $true
        try {
            $previewPlayer.Close()
            $script:previewActive = $false
            $Preview.Content = New-MusicIcon 'Play'
            $PreviewName.Text = if ($draft) { $draft.filename } else { 'Select an MP3 to preview' }
            $PreviewElapsed.Text = '0:00'
            $PreviewDuration.Text = '0:00'
            $PreviewSeek.Value = 0
            $Fields.IsEnabled = [bool]$draft
            $RemoveDraft.IsEnabled = [bool]$draft -and -not $multiple
            $CancelImport.IsEnabled = $Browse.IsEnabled = $ImportYouTube.IsEnabled = -not $multiple
            $TrackDetails.IsEnabled = $ReleaseDetails.IsEnabled = $NewAlbum.IsEnabled = -not $multiple
            $Preview.IsEnabled = $PreviewSeek.IsEnabled = -not $multiple
            $Commit.IsEnabled = $script:drafts.Count -gt 0 -and -not $multiple -and -not $conversionTimer.IsEnabled
            if ($multiple) {
                $PreviewName.Text = "$($Files.SelectedItems.Count) songs selected"
                $TrackImage.Source = $null
                return
            }
            if (-not $draft) {
                $TrackTitle.Clear()
                $TrackArtist.Clear()
                $ExtraTrackArtists.Children.Clear()
                $TrackImage.Source = $null
                $Existing.Visibility = $NewAlbum.Visibility = 'Collapsed'
                $Release.SelectedIndex = 0
                $SingleChoice.IsChecked = $true
                return
            }
            $TrackTitle.Text = $draft.title
            $ExtraTrackArtists.Children.Clear()
            $credits = ([string]$draft.artist) -split ',\s+'
            $TrackArtist.Text = $credits[0]
            foreach ($credit in ($credits | Select-Object -Skip 1)) {
                $null = Add-TrackArtistField $credit
            }
            $AlbumTitle.Text = $draft.albumTitle
            $AlbumArtist.Text = $draft.albumArtist
            $TrackImage.Source = Get-Art $draft.artwork
            $AlbumImage.Source = Get-Art $draft.albumArtwork
            $Release.SelectedIndex = $draft.release
            @($SingleChoice, $ExistingChoice, $NewChoice)[$draft.release].IsChecked = $true
            Show-ReleaseFields $draft.albumId
            $previewPlayer.Open([uri]$draft.path)
        } finally { $script:loadingDraft = $false }
    })
    $RemoveDraft.Add_Click({
        $selected = $Files.SelectedIndex
        if ($selected -lt 0) { return }
        $removed = $script:drafts[$selected]
        $script:drafts.RemoveAt($selected)
        $dependent = @($script:drafts | Where-Object { $_.release -eq 1 -and $_.albumId -eq $removed.id })
        foreach ($draft in $dependent) { $draft.albumId = '' }
        if ($script:drafts.Count) {
            $Files.SelectedIndex = [math]::Min($selected, $script:drafts.Count - 1)
            if ($dependent.Count) { Show-ReleaseFields $script:currentDraft.albumId }
        }
        $Commit.IsEnabled = $script:drafts.Count -gt 0
        $Status.Text = if ($dependent.Count) { 'Choose a release type or album for the songs assigned to the removed album.' } else { '' }
    })
    $Release.Add_SelectionChanged({
        if (-not $script:loadingDraft -and $script:currentDraft) {
            Show-ReleaseFields $script:currentDraft.albumId
        }
    })
    $SingleChoice.Add_Checked({ if (-not $script:loadingDraft) { $Release.SelectedIndex = 0 } })
    $ExistingChoice.Add_Checked({ if (-not $script:loadingDraft) { $Release.SelectedIndex = 1 } })
    $NewChoice.Add_Checked({
        if ($script:loadingDraft) { return }
        $Release.SelectedIndex = 2
        $AlbumTracks.Children.Clear()
        foreach ($item in $script:drafts) {
            $check = [Windows.Controls.CheckBox]::new()
            $check.Content = if ($item -eq $script:currentDraft -and $TrackTitle.Text.Trim()) { $TrackTitle.Text.Trim() }
                elseif ($item.title) { $item.title } else { $item.filename }
            $check.Foreground = '#F3F3F3'
            $check.Margin = '0,4'
            $check.Tag = $item
            $check.IsChecked = $item -eq $script:currentDraft
            $null = $AlbumTracks.Children.Add($check)
        }
    })
    $TrackArt.Add_Click({
        $selected = @($Files.SelectedItems)
        $path = Choose-Artwork
        if ($path) {
            foreach ($draft in $selected) { $draft.artwork = $path }
            $TrackImage.Source = Get-Art $path
            if ($selected.Count -gt 1) { $Status.Text = "Artwork applied to $($selected.Count) songs." }
        }
    })
    $AlbumArt.Add_Click({
        $path = Choose-Artwork
        if ($path) { $script:currentDraft.albumArtwork = $path; $AlbumImage.Source = Get-Art $path }
    })
    $AutoAlbumArt.Add_Click({
        $title = $AlbumTitle.Text.Trim()
        $artist = $AlbumArtist.Text.Trim()
        if (-not ($title -and $artist)) {
            $Status.Text = 'Enter the album title and artist first.'
            return
        }
        try {
            $result = Search-ImportCatalog 'release' 'release' $title $artist
            $matches = @($result.releases | Where-Object {
                $_.title -eq $title -and $_.status -eq 'Official' -and $artist -in $_.'artist-credit'.name
            } | Sort-Object date)
            foreach ($release in ($matches | Select-Object -First 3)) {
                $path = Get-ImportCover $release
                if ($path) {
                    $script:currentDraft.albumArtwork = $path
                    $AlbumImage.Source = Get-Art $path
                    $Status.Text = "Cover found for $title by $artist."
                    return
                }
            }
            $Status.Text = 'No cover found for that title and artist. You can choose artwork manually.'
        } catch {
            $Status.Text = 'Cover lookup failed. Try again or choose artwork manually.'
        }
    })
    $Preview.Add_Click({
        if ($script:previewActive) {
            $previewPlayer.Pause()
            $script:previewActive = $false
            $Preview.Content = New-MusicIcon 'Play'
        } else {
            if ($script:playing) { $player.Pause(); $script:playing = $false; $Toggle.Content = New-MusicIcon 'Play' }
            $previewPlayer.Play()
            $script:previewActive = $true
            $Preview.Content = New-MusicIcon 'Pause'
        }
    })
    $previewPlayer.Add_MediaEnded({
        $previewPlayer.Position = [TimeSpan]::Zero
        $previewPlayer.Pause()
        $script:previewActive = $false
        $Preview.Content = New-MusicIcon 'Play'
    })
    $previewPlayer.Add_MediaFailed({ $Status.Text = 'This MP3 could not be previewed.' })
    $PreviewSeek.Add_ValueChanged({
        if (-not $script:updatingPreview -and -not $script:loadingDraft -and $previewPlayer.NaturalDuration.HasTimeSpan) {
            $previewPlayer.Position = [TimeSpan]::FromSeconds($PreviewSeek.Value * $previewPlayer.NaturalDuration.TimeSpan.TotalSeconds)
        }
    })
    $previewTimer = New-Object Windows.Threading.DispatcherTimer
    $previewTimer.Interval = [TimeSpan]::FromMilliseconds(200)
    $previewTimer.Add_Tick({
        if ($previewPlayer.NaturalDuration.HasTimeSpan -and $previewPlayer.NaturalDuration.TimeSpan.TotalSeconds -gt 0) {
            $script:updatingPreview = $true
            $PreviewSeek.Value = $previewPlayer.Position.TotalSeconds / $previewPlayer.NaturalDuration.TimeSpan.TotalSeconds
            $PreviewElapsed.Text = Format-Time $previewPlayer.Position.TotalSeconds
            $PreviewDuration.Text = Format-Time $previewPlayer.NaturalDuration.TimeSpan.TotalSeconds
            $script:updatingPreview = $false
        }
    })
    $Commit.Add_Click({
        if ($conversionTimer.IsEnabled) { return }
        Save-DraftFields
        try {
            if ($Release.SelectedIndex -eq 2) {
                $selected = @($AlbumTracks.Children | Where-Object { $_.IsChecked -and $_.Tag -in $script:drafts } | ForEach-Object Tag)
                if (-not $selected.Count) { throw 'Select the songs to include in the album.' }
                $owner = $script:currentDraft
                $batch = @(foreach ($item in $selected) {
                    $copy = $item.PSObject.Copy()
                    $copy.artwork = ''
                    if (-not $copy.artist) { $copy.artist = $owner.albumArtist }
                    if ($item -eq $selected[0]) {
                        $copy.release = 2
                        $copy.albumTitle = $owner.albumTitle
                        $copy.albumArtist = $owner.albumArtist
                        $copy.albumArtwork = $owner.albumArtwork
                    } else {
                        $copy.release = 1
                        $copy.albumId = $selected[0].id
                    }
                    $copy
                })
                Commit-Batch $batch
                $SingleChoice.IsChecked = $true
                $owner.release = 0
                $Files.SelectedIndex = -1
                foreach ($item in $selected) { $null = $script:drafts.Remove($item) }
                if ($script:drafts.Count) {
                    $Files.SelectedIndex = 0
                    $Status.Text = 'Album created. Your remaining songs are ready to edit.'
                    return
                }
            } else {
                $batch = @($script:drafts | ForEach-Object { $_ })
                Commit-Batch $batch
            }
            $state.Accepted = $true
            $state.Frame.Continue = $false
        } catch { $Status.Text = $_.Exception.Message }
    })
    $previewTimer.Start()
    try {
        if ($SmokeTest) {
            if ($ImportHeading.Text -ne 'Import Songs') { throw 'Import layout failed.' }
            Add-ImportFiles @((Join-Path $DataDirectory 'sample.mp3'), (Join-Path $DataDirectory 'other.mp3'))
            if ($Files.Items.Count -ne 2 -or $PreviewName.Text -ne 'sample.mp3') { throw 'File selection did not update the preview.' }
            $TrackTitle.Text = 'Midnight'
            $TrackArtist.Text = 'Example Artist'
            $NewChoice.IsChecked = $true
            if ($NewAlbum.Visibility -ne 'Visible') { throw 'New album fields did not appear.' }
            $AlbumTitle.Text = 'After Hours'
            $AlbumArtist.Text = 'Example Artist'
            Save-SmokePreview $dialog 'import.png'
            $Files.SelectedIndex = 1
            $ExistingChoice.IsChecked = $true
            if ($Existing.Items.Count -lt 1 -or $script:drafts[0].title -ne 'Midnight') { throw 'Import draft details were lost.' }
            $TrackTitle.Text = 'Far Away'
            $Existing.SelectedValue = $script:drafts[0].id
            $Files.SelectedIndex = 0
            $RemoveDraft.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            if ($Files.Items.Count -ne 1 -or $TrackTitle.Text -ne 'Far Away' -or $Existing.SelectedIndex -ne -1 -or -not $Status.Text) {
                throw 'Removing a draft did not preserve the remaining song and clear its deleted album.'
            }
            $RemoveDraft.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            if ($Files.Items.Count -or $Fields.IsEnabled -or $Commit.IsEnabled -or $RemoveDraft.IsEnabled -or
                -not (Test-Path -LiteralPath (Join-Path $DataDirectory 'sample.mp3'))) {
                throw 'Removing the final draft left import controls enabled or deleted the original file.'
            }
            return
        }
        Show-InlinePage $dialog $state
        if ($state.Accepted) { Render-Page }
    } finally {
        $previewTimer.Stop()
        $previewPlayer.Close()
        $conversionTimer.Stop()
        foreach ($worker in $conversion.Workers) {
            if (-not $worker.Process.HasExited) { Stop-Process -Id $worker.Process.Id -ErrorAction SilentlyContinue }
            $worker.Process.Dispose()
        }
        if ($conversion.Directory) {
            Get-ChildItem -LiteralPath $conversion.Directory -File | Remove-Item -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $conversion.Directory -ErrorAction SilentlyContinue
        }
    }
}
function Commit-Batch($batch) {
    if (-not $batch.Count) { return }
    $validAlbums = @($script:albums.id) + @($batch | Where-Object release -eq 2 | ForEach-Object id)
    foreach ($draft in $batch) {
        if (-not ($draft.title -and $draft.artist)) { throw "Enter a title and artist for $($draft.filename)." }
        if ($draft.release -eq 1 -and (-not $draft.albumId -or $draft.albumId -notin $validAlbums)) {
            throw "Select an album for $($draft.filename)."
        }
        if ($draft.release -eq 2 -and -not ($draft.albumTitle -and $draft.albumArtist -and $draft.albumArtwork)) {
            throw "Enter an album title, album artist, and album artwork for $($draft.filename)."
        }
    }
    $copied = New-Object 'System.Collections.Generic.List[string]'
    function Copy-Media($source, $stem) {
        if (-not $source) { return '' }
        $name = $stem + [IO.Path]::GetExtension($source)
        $destination = Join-Path $DataDirectory $name
        $copied.Add($destination)
        [IO.File]::Copy($source, $destination)
        $name
    }
    try {
        $updatedAlbums = @($script:albums)
        $updatedSongs = @($script:songs)
        foreach ($draft in $batch | Where-Object release -eq 2) {
            $updatedAlbums += [pscustomobject]@{
                id = $draft.id; title = $draft.albumTitle; artist = $draft.albumArtist
                art = (Copy-Media $draft.albumArtwork ($draft.id + '-album'))
            }
        }
        foreach ($draft in $batch) {
            $albumId = switch ($draft.release) { 1 { $draft.albumId } 2 { $draft.id } default { '' } }
            $order = 1
            if ($albumId) {
                $last = $updatedSongs | Where-Object albumId -eq $albumId | Measure-Object -Property order -Maximum
                if ($last.Count) { $order = [int]$last.Maximum + 1 }
            }
            $updatedSongs += [pscustomobject]@{
                id = $draft.id; title = $draft.title; artist = $draft.artist; albumId = $albumId
                pendingPocketUpload = $true
                order = $order; file = (Copy-Media $draft.path $draft.id)
                art = (Copy-Media $draft.artwork ($draft.id + '-track'))
            }
        }
        Write-Library $updatedSongs $updatedAlbums
        $script:songs = $updatedSongs
        $script:albums = $updatedAlbums
        $script:nextCloudPoll = [datetime]::MinValue
    } catch {
        foreach ($path in $copied) { if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -ErrorAction SilentlyContinue } }
        throw
    }
}
function Format-Time($seconds) {
    $time = [TimeSpan]::FromSeconds([math]::Max(0, $seconds))
    '{0}:{1:00}' -f [math]::Floor($time.TotalMinutes), $time.Seconds
}
$window.FindName('Home').Add_Click({ Show-Page 'Home' })
$Search.Add_Click({ Show-Page 'Search' })
$AllSongs.Add_Click({ Show-Page 'All Songs' })
$window.FindName('Albums').Add_Click({ Show-Page 'Albums' })
$window.FindName('Liked').Add_Click({ Show-Page 'Liked Songs' })
$window.FindName('Artists').Add_Click({ Show-Page 'Artists' })
$window.FindName('Profile').Add_Click({ Show-Page 'Profile' })
$window.FindName('Playlists').Add_Click({ Show-Page 'Playlists' })
$window.FindName('CreatePlaylist').Add_Click({
    Stop-InlinePages
    try { New-Playlist }
    catch { Show-Notice $_.Exception.Message }
})
$window.FindName('CreateAlbum').Add_Click({
    Stop-InlinePages
    try { New-Album }
    catch { Show-Notice $_.Exception.Message }
})
$window.FindName('Settings').Add_Click({ Show-Page 'Settings' })
$Import.Add_Click({ Open-Import })
$window.FindName('EditPlayingAudio').Add_Click({
    if ($script:index -ge 0 -and $script:index -lt $script:queue.Count) {
        try { Open-AudioEditor $script:queue[$script:index] }
        catch { Show-Notice $_.Exception.Message }
    }
})
$Query.Add_TextChanged({ if ($script:page -eq 'Search') { Render-Page } })
$Previous.Add_Click({ Play-At ($script:index - 1) })
function Advance-Queue([switch]$ManualSkip) {
    if ($script:index -lt 0) { return }
    if ($script:repeatEnabled -and -not $ManualSkip) { Play-At $script:index; return }
    if ($script:index + 1 -lt $script:queue.Count) {
        Play-At ($script:index + 1)
    } elseif ($script:shuffleEnabled -and $ManualSkip) {
        $lastTrack = $script:queue[$script:index]
        $script:queue = @($script:queue | Get-Random -Count $script:queue.Count)
        if ($script:queue.Count -gt 1 -and $script:queue[0].id -eq $lastTrack.id) {
            $swap = Get-Random -Minimum 1 -Maximum $script:queue.Count
            $script:queue[0] = $script:queue[$swap]
            $script:queue[$swap] = $lastTrack
        }
        Play-At 0
    } else {
        $player.Stop()
        $script:playing = $false
        $Toggle.Content = New-MusicIcon 'Play'
    }
}
$Next.Add_Click({ Advance-Queue -ManualSkip })
$window.FindName('Shuffle').Add_Click({ Switch-Shuffle })
$window.FindName('Repeat').Add_Click({
    param($sender)
    $script:repeatEnabled = -not $script:repeatEnabled
    $sender.Background = if ($script:repeatEnabled) { '#545454' } else { 'Transparent' }
})
$Toggle.Add_Click({
    if ($script:index -lt 0) { return }
    if ($script:playing) { $player.Pause(); $Toggle.Content = New-MusicIcon 'Play' }
    else { $player.Play(); $Toggle.Content = New-MusicIcon 'Pause' }
    $script:playing = -not $script:playing
})
function New-TaskbarIcon([string]$name) {
    $geometry = [Windows.Media.Geometry]::Parse($musicIcons[$name])
    $ink = [Windows.Media.Brushes]::White
    $outline = [Windows.Media.Pen]::new([Windows.Media.Brushes]::Black, 4)
    $outline.LineJoin = 'Round'
    $drawing = [Windows.Media.DrawingGroup]::new()
    $drawing.Children.Add([Windows.Media.GeometryDrawing]::new(
        [Windows.Media.Brushes]::Transparent, $null,
        [Windows.Media.RectangleGeometry]::new([Windows.Rect]::new(0, 0, 24, 24))))
    $drawing.Children.Add([Windows.Media.GeometryDrawing]::new($null, $outline, $geometry))
    $stroke = [Windows.Media.Pen]::new($ink, 2)
    $stroke.StartLineCap = $stroke.EndLineCap = $stroke.LineJoin = 'Round'
    $glyph = if ($name -eq 'Play') {
        [Windows.Media.GeometryDrawing]::new($ink, $null, $geometry)
    } else {
        [Windows.Media.GeometryDrawing]::new($null, $stroke, $geometry)
    }
    $drawing.Children.Add($glyph)
    $image = [Windows.Media.DrawingImage]::new($drawing)
    $image.Freeze()
    $image
}
$taskbar = [Windows.Shell.TaskbarItemInfo]::new()
$taskbarPrevious = [Windows.Shell.ThumbButtonInfo]::new()
$taskbarToggle = [Windows.Shell.ThumbButtonInfo]::new()
$taskbarNext = [Windows.Shell.ThumbButtonInfo]::new()
$taskbarPrevious.Description = 'Previous track'
$taskbarNext.Description = 'Next track'
$taskbarPrevious.ImageSource = New-TaskbarIcon 'Previous'
$taskbarNext.ImageSource = New-TaskbarIcon 'Next'
$taskbarPlayIcon = New-TaskbarIcon 'Play'
$taskbarPauseIcon = New-TaskbarIcon 'Pause'
$taskbarPrevious.Add_Click({ $Previous.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent)) })
$taskbarToggle.Add_Click({ $Toggle.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent)) })
$taskbarNext.Add_Click({ $Next.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent)) })
foreach ($button in $taskbarPrevious, $taskbarToggle, $taskbarNext) {
    $taskbar.ThumbButtonInfos.Add($button)
}
$window.TaskbarItemInfo = $taskbar
function Update-PlaylistControls {
    $button = $script:playlistPlayButton
    if (-not $button) { return }
    $pause = $script:playing -and $script:playingPlaylist -eq $button.Tag.Id -and $script:index -ge 0
    $kind = if ($button.Tag.ContainsKey('Kind')) { $button.Tag.Kind } else { 'playlist' }
    $label = if ($pause) { "Pause $kind" } else { "Play $kind" }
    if ($button.ToolTip -eq $label) { return }
    $button.ToolTip = $label
    $button.Content = New-MusicIcon $(if ($pause) { 'Pause' } else { 'Play' })
    [Windows.Automation.AutomationProperties]::SetName($button, $label)
}
function Update-TaskbarControls {
    $hasTrack = [bool]$script:musicSession -and $script:index -ge 0 -and $script:index -lt $script:queue.Count
    $taskbarPrevious.IsEnabled = $hasTrack -and $script:index -gt 0
    $taskbarToggle.IsEnabled = $hasTrack
    $taskbarNext.IsEnabled = $hasTrack -and ($script:index + 1 -lt $script:queue.Count -or $script:shuffleEnabled)
    $taskbarToggle.Description = if ($hasTrack -and $script:playing) { 'Pause' } else { 'Play' }
    $taskbarToggle.ImageSource = if ($hasTrack -and $script:playing) { $taskbarPauseIcon } else { $taskbarPlayIcon }
}
Update-TaskbarControls
$Volume.Add_ValueChanged({
    $player.Volume = $Volume.Value
    if ($script:activeAudioPreview) { $script:activeAudioPreview.Volume = [single]$Volume.Value }
})
$Progress.Add_ValueChanged({
    if (-not $script:updatingProgress -and $player.NaturalDuration.HasTimeSpan) {
        $player.Position = [TimeSpan]::FromSeconds($Progress.Value * $player.NaturalDuration.TimeSpan.TotalSeconds)
    }
})
$player.Add_MediaEnded({ Advance-Queue })
$player.Add_MediaFailed({
    $script:playing = $false
    $Toggle.Content = New-MusicIcon 'Play'
    Show-Notice 'Windows could not play this audio file.'
})
$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(200)
$timer.Add_Tick({
    Update-TaskbarControls
    Update-PlaylistControls
    $length = if ($player.NaturalDuration.HasTimeSpan) { $player.NaturalDuration.TimeSpan.TotalSeconds } else { 0 }
    $elapsedSeconds = $player.Position.TotalSeconds
    Update-ListeningData $elapsedSeconds
    $Elapsed.Text = Format-Time $elapsedSeconds
    $Duration.Text = Format-Time $length
    $script:updatingProgress = $true
    $Progress.Value = if ($length -gt 0) { $elapsedSeconds / $length } else { 0 }
    $script:updatingProgress = $false
})
if (-not $SmokeTest) {
    Restore-MusicSession
}
Show-Page 'Home'
if ($SmokeTest) {
    Show-Page 'Profile'
    if ($Heading.Text -ne 'Profile' -or $Content.Children.Count -ne 1 -or $Content.Children[0].Child.Children.Count -ne 2) { throw 'Profile sign-in controls failed to render.' }
    Show-Page 'Home'
    if ($Heading.Text -ne 'Your Music' -or $Query.Visibility -ne 'Collapsed') { throw 'Unexpected Home layout.' }
    Save-SmokePreview $window 'home.png'
    $playIcon = $Toggle.Content.Child.Children[0]
    if (-not $playIcon.Fill -or $playIcon.Data.ToString() -ne ([Windows.Media.Geometry]::Parse($musicIcons.Play)).ToString()) {
        throw 'Play icon did not appear.'
    }
    $Toggle.Content = New-MusicIcon 'Pause'
    $pauseIcon = $Toggle.Content.Child.Children[0]
    if (-not $pauseIcon.Stroke -or $pauseIcon.Data.ToString() -ne ([Windows.Media.Geometry]::Parse($musicIcons.Pause)).ToString()) {
        throw 'Pause icon did not replace play.'
    }
    $Toggle.Content = New-MusicIcon 'Play'
    Show-Page 'Search'
    if ($Query.Visibility -ne 'Visible') { throw 'Search field did not appear.' }
    $sample = Join-Path $DataDirectory 'sample.mp3'
    $cover = Join-Path $DataDirectory 'sample.png'
    Set-Content -LiteralPath $sample -Value 'Sample for file-copy validation'
    Set-Content -LiteralPath (Join-Path $DataDirectory 'other.mp3') -Value 'Second file for draft validation'
    Copy-Item -LiteralPath (Join-Path $DataDirectory 'home.png') -Destination $cover
    Open-Import
    $first = [pscustomobject]@{
        id = [guid]::NewGuid().ToString(); path = $sample; filename = 'sample.mp3'; title = 'Midnight'
        artist = 'Example'; artwork = ''; release = 2; albumId = ''; albumTitle = 'After Hours'
        albumArtist = 'Example'; albumArtwork = $cover
    }
    $second = $first.PSObject.Copy()
    $second.id = [guid]::NewGuid().ToString()
    $second.title = 'Far Away'
    $second.release = 1
    $second.albumId = $first.id
    Commit-Batch @($first, $second)
    Show-Page 'Album' $first.id
    $songHighlight = ($Content.Children | Where-Object { $_ -is [Windows.Controls.Border] -and $_.Tag.Line } | Select-Object -First 1).Child.Children[0]
    $optionsButton = $songHighlight.Tag.Button
    if ($optionsButton.Parent -ne $songHighlight.Child -or $optionsButton.Content.Children.Count -ne 3 -or
        $songHighlight.ContextMenu.Items.Count -ne 5) {
        throw 'The song options are missing or outside the row highlight.'
    }
    $NowTitle.Text = $first.title
    $NowArtist.Text = $first.artist
    $null = Set-ArtworkBackground $NowArt (Get-TrackArt ($script:songs | Where-Object id -eq $first.id))
    Save-SmokePreview $window 'album.png'
    $items = @($script:songs | Where-Object albumId -eq $first.id | Sort-Object order)
    if ($items.Count -ne 2 -or $script:page -ne 'Album') { throw 'Batch import failed.' }
    Move-CollectionTrack 'Album' $first.id $items[0].id $items[1].id $true $items.id
    $persisted = Get-Content -LiteralPath $db -Raw | ConvertFrom-Json
    $order = @($persisted.songs | Where-Object albumId -eq $first.id | Sort-Object order)
    if ($order[0].title -ne 'Far Away') { throw 'Track order was not saved.' }
    Show-Page 'Search'
    $Query.Text = 'Far Away'
    if ($Content.Children.Count -ne 2) { throw 'Search results were incorrect.' }
    $script:formTestValues = @('Night Drive')
    New-Playlist
    if ($Heading.Text -ne 'Night Drive' -or $script:playlists[0].songIds.Count -ne 1) { throw 'Playlist creation failed.' }
    $script:formTestValues = @('Use first playlist')
    Invoke-SongAction $script:songs[1] 'Playlist'
    Invoke-SongAction $script:songs[1] 'Playlist'
    if ($script:playlists[0].songIds.Count -ne 2) { throw 'Adding songs to a playlist failed or created a duplicate.' }
    $script:formTestValues = @('Midnight Edit', 'Example Artist')
    Edit-LibraryItem $script:songs[0]
    $script:formTestValues = @('After Hours Deluxe', 'Example Artist')
    Edit-LibraryItem $script:albums[0] -Album
    Invoke-SongAction $script:songs[0] 'Favorite'
    Show-Page 'Search'
    $Query.Text = 'Night Drive'
    if ($Content.Children.Count -ne 2) { throw 'Playlist did not appear in search.' }
    $stored = Get-Content -LiteralPath $db -Raw | ConvertFrom-Json
    if ($stored.songs[0].title -ne 'Midnight Edit' -or -not $stored.songs[0].liked -or
        $stored.albums[0].title -ne 'After Hours Deluxe' -or $stored.playlists[0].songIds.Count -ne 2) {
        throw 'Library edits were not saved.'
    }
    $script:formTestValues = $null
    $script:inlineTestError = $null
    $null = $window.Dispatcher.BeginInvoke([action]{
        try {
            $fields = $InlineHost.Content.FindName('FormFields')
            ($fields.Children | Where-Object { $_ -is [Windows.Controls.TextBox] } | Select-Object -First 1).Text = 'Inline Playlist'
            $fields.Children[$fields.Children.Count - 1].Children[0].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
        } catch { $script:inlineTestError = $_; Stop-InlinePages }
    })
    New-Playlist
    if ($script:inlineTestError) { throw $script:inlineTestError }
    if ($Heading.Text -ne 'Inline Playlist' -or $InlineHost.Visibility -ne 'Collapsed') { throw 'Inline playlist creation failed.' }
    'Home, search, import, playlists, editing, favorites, and inline playlist creation passed.'
    return
}
$timer.Start()
$cloudTimer.Start()
$librarySyncTimer.Start()
try {
    $app = New-Object Windows.Application
    $null = $app.Run($window)
}
finally {
    $timer.Stop()
    $cloudTimer.Stop()
    $librarySyncTimer.Stop()
    if ($script:releaseCheck) { $script:releaseCheck.worker.Dispose() }
    Stop-PocketRealtime
    Save-ListeningData
    if ($script:cloudUpload) { $script:cloudUpload.worker.Dispose() }
    $player.Close()
}
