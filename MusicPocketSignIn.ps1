function Convert-PocketSession($result) {
    if (-not $result.record.verified -or $result.record.id -notmatch '^[a-z0-9]{15}$' -or -not $result.token) {
        throw 'PocketBase did not return a verified account.'
    }
    @{ user=$result.record; access_token=$result.token; refresh_token=$result.token }
}

function Start-PocketSignIn {
    if ($script:pocketSignIn) { Show-Notice 'Finish Google sign-in in your browser.'; return }
    $socket = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
    $socket.Start()
    $port = $socket.LocalEndpoint.Port
    $nonce = [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')
    $listener = $socket
    try {
        $script:pocketSignIn = @{listener=$listener; nonce=$nonce; task=$listener.AcceptTcpClientAsync(); until=[DateTime]::UtcNow.AddMinutes(5)}
        Start-Process "$musicCloudUrl/desktop-sign-in.html#${port}:$nonce"
        Show-Notice 'Finish Google sign-in in your browser.'
    } catch {
        $listener.Stop()
        $script:pocketSignIn = $null
        Show-Notice 'Could not open Google sign-in.'
    }
}

function Complete-PocketSignIn {
    $job = $script:pocketSignIn
    if (-not $job) { return }
    if (-not $job.task.IsCompleted -and [DateTime]::UtcNow -lt $job.until) { return }
    try {
        if (-not $job.task.IsCompleted) { throw 'Sign-in timed out.' }
        $connection = $job.task.GetAwaiter().GetResult()
        $connection.ReceiveTimeout = 1000
        $stream = $connection.GetStream()
        $reader = [IO.StreamReader]::new($stream)
        if ($reader.ReadLine() -cne "POST /desktop/$($job.nonce)/ HTTP/1.1") { throw 'Invalid callback.' }
        $headers = @{}
        for ($i=0; $i -lt 40; $i++) {
            $line = $reader.ReadLine()
            if (-not $line) { break }
            $key,$value = $line -split ':',2
            $headers[$key] = $value.Trim()
        }
        $length = 0
        if ($headers.Origin -cne $musicCloudUrl -or
            -not [int]::TryParse($headers['Content-Length'], [ref]$length) -or $length -lt 1 -or $length -gt 8192) {
            throw 'Invalid callback.'
        }
        $buffer = New-Object char[] $length
        if ($reader.ReadBlock($buffer,0,$length) -ne $length -or (-join $buffer) -notmatch '^token=([A-Za-z0-9_.-]+)$') {
            throw 'Invalid callback.'
        }
        $session = Convert-PocketSession (Invoke-RestMethod "$musicCloudUrl/api/collections/users/auth-refresh" -Method Post -Headers @{Authorization=$Matches[1]} -TimeoutSec 8)
        $script:musicSession = $session
        Open-AccountLibrary
        $script:rememberMusicSession = $true
        Save-MusicSession
        $bytes = [Text.Encoding]::ASCII.GetBytes("HTTP/1.1 200 OK`r`nContent-Type: text/plain`r`nConnection: close`r`n`r`nSigned in. Return to Bog Music.")
        $stream.Write($bytes, 0, $bytes.Length)
        Show-Page 'Home'
        $signedIn = $true
    } catch {
        Show-Notice 'Google sign-in did not finish. Try again.'
    } finally {
        if ($connection) { $connection.Dispose() }
        $job.listener.Stop()
        $script:pocketSignIn = $null
    }
    if ($signedIn) { Show-MobileWelcome }
}

function Show-MobileWelcome {
    $marker = Join-Path $DataDirectory "mobile-welcome-$($script:musicSession.user.id).seen"
    if ([IO.File]::Exists($marker)) { return }

    $dialog = [Windows.Window]::new()
    $dialog.Owner = $window
    $dialog.WindowStartupLocation = 'CenterOwner'
    $dialog.ResizeMode = 'NoResize'
    $dialog.SizeToContent = 'Height'
    $dialog.Width = 460
    $dialog.Title = 'Use the mobile version!'
    $dialog.Background = '#242424'
    $dialog.Foreground = '#F4F4F4'
    $panel = [Windows.Controls.StackPanel]::new()
    $panel.Margin = '24'
    $dialog.Content = $panel
    $title = New-Label 'Use the mobile version!' 24
    $title.FontWeight = 'Bold'
    $null = $panel.Children.Add($title)
    $null = $panel.Children.Add((New-Label 'Take your BogMusic library with you on iPhone.' 15))
    $buttons = [Windows.Controls.StackPanel]::new()
    $buttons.Orientation = 'Horizontal'
    $buttons.Margin = '0,14,0,0'
    $null = $panel.Children.Add($buttons)
    $show = [Windows.Controls.Button]::new()
    $show.Content = 'Show me how!'
    $show.Padding = '12,7'
    $show.Margin = '0,0,8,0'
    $show.IsDefault = $true
    $show.Add_Click({ param($sender) [Windows.Window]::GetWindow($sender).DialogResult = $true })
    $null = $buttons.Children.Add($show)
    $close = [Windows.Controls.Button]::new()
    $close.Content = 'Close'
    $close.Padding = '12,7'
    $close.IsCancel = $true
    $null = $buttons.Children.Add($close)
    $showGuide = $dialog.ShowDialog()
    try { [IO.File]::WriteAllText($marker, '') } catch {}
    if (-not $showGuide) { return }

    $guide = [Windows.Window]::new()
    $guide.Owner = $window
    $guide.WindowStartupLocation = 'CenterOwner'
    $guide.ResizeMode = 'NoResize'
    $guide.SizeToContent = 'Height'
    $guide.Width = 460
    $guide.Title = 'Get BogMusic on iPhone'
    $guide.Background = $dialog.Background
    $guide.Foreground = $dialog.Foreground
    $instructions = [Windows.Controls.StackPanel]::new()
    $instructions.Margin = '24'
    $guide.Content = $instructions
    $null = $instructions.Children.Add((New-Label 'Get BogMusic on iPhone' 24))
    $null = $instructions.Children.Add((New-Label '1. Open this link in Safari on your iPhone.' 15))
    $link = [Windows.Controls.TextBox]::new()
    $link.Text = $musicCloudUrl.TrimEnd('/') + '/'
    $link.IsReadOnly = $true
    $link.Margin = '0,4,0,4'
    $null = $instructions.Children.Add($link)
    $null = $instructions.Children.Add((New-Label '2. Tap Share, then Add to Home Screen.' 15))
    $signInStep = New-Label '3. Open BogMusic and sign in with the same Google account.' 15
    $signInStep.TextWrapping = 'Wrap'
    $null = $instructions.Children.Add($signInStep)
    $done = [Windows.Controls.Button]::new()
    $done.Content = 'Close'
    $done.IsCancel = $true
    $done.Padding = '12,7'
    $done.Margin = '0,12,0,0'
    $done.HorizontalAlignment = 'Left'
    $null = $instructions.Children.Add($done)
    $null = $guide.ShowDialog()
}

function Update-PocketAvatar {
    $sidebar = $window.FindName('SidebarAvatar')
    $photo = $script:pocketAvatar
    if ($photo -ne $script:pocketAvatarRendered) {
        $sidebar.Background = $null
        if ($photo) { $null = Set-ArtworkBackground $sidebar $photo }
        $script:pocketAvatarRendered = $photo
    }
    $avatar = $script:pocketAvatarControl
    if ($avatar -and $script:page -eq 'Profile') {
        if ($sidebar.Background) {
            $avatar.Background = $sidebar.Background
            $avatar.Child = $null
        } elseif (-not $avatar.Child) {
            $avatar.Background = '#414141'
            $avatar.Child = New-MusicIcon 'Profile' 72
        }
    }
}

function Update-PocketProfile([string]$Name,[string]$Avatar) {
    $owner = $script:musicSession.user.id
    $records = "$musicCloudUrl/api/collections/music_items/records"
    $headers = @{Authorization=$script:musicSession.access_token}
    $filter = [uri]::EscapeDataString("owner = '$owner' && kind = 'settings' && itemKey = 'account-profile'")
    $profile = (Invoke-RestMethod ("${records}?filter=$filter") -Headers $headers -TimeoutSec 8).items | Select-Object -First 1
    $payload = @{}
    foreach ($property in $profile.payload.PSObject.Properties) { $payload[$property.Name] = $property.Value }
    if ($Avatar) {
        Add-Type -AssemblyName System.Net.Http
        $filename = 'avatar-' + [guid]::NewGuid().ToString('N') + '.jpg'
        $form = [Net.Http.MultipartFormDataContent]::new()
        $http = [Net.Http.HttpClient]::new()
        try {
            $http.Timeout = [TimeSpan]::FromSeconds(20)
            $null = $http.DefaultRequestHeaders.TryAddWithoutValidation('Authorization',$headers.Authorization)
            foreach ($field in @{owner=$owner;kind='settings';itemKey="file:$filename"}.GetEnumerator()) {
                $form.Add([Net.Http.StringContent]::new($field.Value), $field.Key)
            }
            $part = [Net.Http.StreamContent]::new([IO.File]::OpenRead($Avatar))
            $part.Headers.ContentType = [Net.Http.Headers.MediaTypeHeaderValue]::new('image/jpeg')
            $form.Add($part,'artwork',$filename)
            $response = $http.PostAsync($records,$form).GetAwaiter().GetResult()
            $null = $response.EnsureSuccessStatusCode()
            $media = $response.Content.ReadAsStringAsync().GetAwaiter().GetResult() | ConvertFrom-Json
            $payload.avatar_path = "$owner/$filename"
        } finally { $form.Dispose(); $http.Dispose() }
    }
    if ($Name) { $payload.display_name = $Name }
    if (-not $payload.display_name) {
        $payload.display_name = ($script:musicSession.user.email -split '@', 2)[0]
    }
    $body = @{payload=$payload}
    $route = $records
    $method = 'Post'
    if ($profile) {
        $route += '/' + $profile.id
        $method = 'Patch'
    } else {
        $body.owner = $owner
        $body.kind = 'settings'
        $body.itemKey = 'account-profile'
    }
    $null = Invoke-RestMethod $route -Method $method -Headers $headers -ContentType application/json -Body ([Text.Encoding]::UTF8.GetBytes(($body | ConvertTo-Json -Depth 8))) -TimeoutSec 8
    if ($Avatar) {
        [IO.File]::Copy($Avatar, (Join-Path $DataDirectory $media.artwork), $true)
        $script:pocketAvatar = $media.artwork
        Update-PocketAvatar
    }
    if ($Name) { $script:musicSession.user.name = $Name }
}
