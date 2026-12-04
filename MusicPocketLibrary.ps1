param($origin, $session, $folder)
$ErrorActionPreference = 'Stop'
$listeningDevice, $listeningJson = $args
$headers = @{ Authorization=$session.access_token }
$rows = @()
$page = 1
do {
    $batch = Invoke-RestMethod "$origin/api/collections/music_items/records?page=$page&perPage=200&sort=id" -Headers $headers -TimeoutSec 10
    $rows += @($batch.items | Where-Object owner -eq $session.user.id)
    $page++
} while ($page -le $batch.totalPages)
$uploaded = @()
$uploadErrors = @()
if ($listeningDevice -and $listeningJson -ne '[]') {
    try {
        $remote = $rows | Where-Object { $_.kind -eq 'playback' -and $_.itemKey -eq $listeningDevice } | Select-Object -First 1
        $daily = @{}
        foreach ($entry in $remote.payload.items) { $daily["$($entry.day):$($entry.id)"] = $entry }
        $changed = $false
        foreach ($entry in ($listeningJson | ConvertFrom-Json)) {
            $key = "$($entry.day):$($entry.id)"
            $saved = $daily[$key]
            if ($saved -and $saved.seconds -ge $entry.seconds -and $saved.plays -ge $entry.plays) { continue }
            $entry.seconds = [math]::Max([double]$saved.seconds, [double]$entry.seconds)
            $entry.plays = [math]::Max([int]$saved.plays, [int]$entry.plays)
            $daily[$key] = $entry
            $changed = $true
        }
        if ($changed) {
            $route = "$origin/api/collections/music_items/records"
            $body = @{payload=@{items=@($daily.Values)}}
            $method = 'Patch'
            if ($remote) { $route += '/' + $remote.id }
            else {
                $method = 'Post'
                $body += @{owner=$session.user.id;kind='playback';itemKey=$listeningDevice}
            }
            $null = Invoke-RestMethod $route -Method $method -Headers $headers -ContentType 'application/json' -Body (ConvertTo-Json $body -Depth 6 -Compress) -TimeoutSec 10
        }
    } catch {
        $uploadErrors += 'Listening stats will retry.'
    }
}
$db = Join-Path $folder 'library.json'
$historyRows = @($rows | Where-Object { $_.kind -eq 'settings' -and $_.itemKey -like 'home-history:*' })
$historyKey = "home-history:$listeningDevice"
$historyRecord = $historyRows | Where-Object itemKey -eq $historyKey | Select-Object -First 1
$homeEvents = @($historyRows | ForEach-Object { $_.payload.events } | Where-Object { $_.id -and $_.kind -in 'songs','playlists' })
$library = if (Test-Path -LiteralPath $db) { Get-Content -LiteralPath $db -Raw -Encoding UTF8 | ConvertFrom-Json }
if ($listeningDevice) {
    try {
        $events = @(foreach ($song in ($library.songs | Where-Object lastPlayed | Sort-Object lastPlayed -Descending | Select-Object -First 60)) {
            @{kind='songs';id=$song.id;at=([DateTimeOffset]$song.lastPlayed).ToUnixTimeMilliseconds()}
        })
        $playlistPath = Join-Path $folder "recent-playlists-$($session.user.id).json"
        if (Test-Path -LiteralPath $playlistPath) {
            $rank = 60
            $events += @(foreach ($entry in (Get-Content -LiteralPath $playlistPath -Raw -Encoding UTF8 | ConvertFrom-Json)) {
                if ($entry -is [string]) { @{kind='playlists';id=$entry;at=$rank--} }
                else { @{kind='playlists';id=$entry.id;at=[long]$entry.at} }
            })
        }
        $fingerprint = ConvertTo-Json -InputObject @($events | ForEach-Object { "$($_.kind):$($_.id):$($_.at)" }) -Compress
        if ($events.Count -and $fingerprint -ne $historyRecord.payload.fingerprint) {
            $route = "$origin/api/collections/music_items/records"
            $body = @{payload=@{events=$events;fingerprint=$fingerprint}}
            $method = 'Patch'
            if ($historyRecord) { $route += '/' + $historyRecord.id }
            else {
                $method = 'Post'
                $body += @{owner=$session.user.id;kind='settings';itemKey=$historyKey}
            }
            $null = Invoke-RestMethod $route -Method $method -Headers $headers -ContentType 'application/json' -Body (ConvertTo-Json $body -Depth 6 -Compress) -TimeoutSec 10
        }
    } catch {
        $uploadErrors += 'Home history will retry.'
    }
}
if (Test-Path -LiteralPath $db) {
    $pending = @($library.songs | Where-Object pendingPocketUpload)
    $pendingAlbums = @($library.albums | Where-Object pendingPocketUpload)
    $pendingPlaylists = @($library.playlists | Where-Object pendingPocketUpload)
    if ($pending.Count -or $pendingAlbums.Count -or $pendingPlaylists.Count) {
        Add-Type -AssemblyName System.Net.Http
        $records = "$origin/api/collections/music_items/records"
        $http = [Net.Http.HttpClient]::new()
        $http.Timeout = [TimeSpan]::FromMinutes(5)
        $null = $http.DefaultRequestHeaders.TryAddWithoutValidation('Authorization', $session.access_token)
        $known = @{}
        foreach ($row in $rows) { $known["$($row.kind):$($row.itemKey)"] = $row }
        function Send-PocketImport($kind, $item) {
            $key = "${kind}:$($item.id)"
            if ($known.ContainsKey($key)) { return }
            $form = [Net.Http.MultipartFormDataContent]::new()
            try {
                $payload = @{}
                foreach ($property in $item.PSObject.Properties) {
                    if ($property.Name -notin 'pendingPocketUpload','file','art','audioPath','artPath','cloudOwner','pocketRevision','lastPlayed') {
                        $payload[$property.Name] = $property.Value
                    }
                }
                $fields = @{owner=$session.user.id; kind=$kind; itemKey=$item.id; payload=($payload | ConvertTo-Json -Depth 12 -Compress)}
                foreach ($field in $fields.GetEnumerator()) {
                    $form.Add([Net.Http.StringContent]::new([string]$field.Value), $field.Key)
                }
                foreach ($field in @(@('audio', $item.file), @('artwork', $item.art))) {
                    $name = [string]$field[1]
                    if (-not $name) { continue }
                    if ([IO.Path]::GetFileName($name) -ne $name) { throw 'Invalid media filename.' }
                    $path = Join-Path $folder $name
                    if ($field[0] -eq 'artwork' -and -not [IO.File]::Exists($path)) { continue }
                    $mime = @{'.mp3'='audio/mpeg'; '.jpg'='image/jpeg'; '.jpeg'='image/jpeg'; '.png'='image/png'; '.webp'='image/webp'}[[IO.Path]::GetExtension($name).ToLowerInvariant()]
                    if (-not $mime) { throw 'Unsupported media format.' }
                    $part = [Net.Http.StreamContent]::new([IO.File]::OpenRead($path))
                    $part.Headers.ContentType = [Net.Http.Headers.MediaTypeHeaderValue]::new($mime)
                    $form.Add($part, $field[0], $name)
                }
                $response = $http.PostAsync($records, $form).GetAwaiter().GetResult()
                try {
                    if (-not $response.IsSuccessStatusCode) { throw "Server returned HTTP $([int]$response.StatusCode)." }
                    $known[$key] = $response.Content.ReadAsStringAsync().GetAwaiter().GetResult() | ConvertFrom-Json
                } finally { $response.Dispose() }
            } finally { $form.Dispose() }
        }
        try {
            foreach ($pair in @(@('album', $pendingAlbums), @('playlist', $pendingPlaylists))) {
                foreach ($item in $pair[1]) {
                    try {
                        Send-PocketImport $pair[0] $item
                        $uploaded += $item.id
                    } catch {
                        $uploadErrors += "$($item.title) ($($_.Exception.Message)). Music will retry."
                    }
                }
            }
            foreach ($song in $pending) {
                try {
                    if (-not $song.file) { throw 'Missing MP3.' }
                    $album = if ($song.albumId) { $library.albums | Where-Object id -eq $song.albumId | Select-Object -First 1 }
                    if ($album) { Send-PocketImport 'album' $album }
                    Send-PocketImport 'song' $song
                    $uploaded += $song.id
                } catch {
                    $uploadErrors += "$($song.title) ($($_.Exception.Message)). Music will retry."
                }
            }
        } finally { $http.Dispose() }
    }
}
$token = $null
function Receive-PocketFile($row, $filename) {
    if (-not $filename -or [IO.Path]::GetFileName($filename) -ne $filename) { return }
    $target = Join-Path $folder $filename
    if (-not [IO.File]::Exists($target)) {
        if (-not $script:token) {
            $script:token = (Invoke-RestMethod "$origin/api/files/token" -Method Post -Headers $headers -TimeoutSec 10).token
        }
        $tmp = $target + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
        try {
            $path = [uri]::EscapeDataString($filename)
            Invoke-WebRequest "$origin/api/files/$($row.collectionId)/$($row.id)/${path}?token=$script:token" -UseBasicParsing -OutFile $tmp -TimeoutSec 45
            if (-not [IO.File]::Exists($target)) { [IO.File]::Move($tmp,$target) }
        } finally { [IO.File]::Delete($tmp) }
    }
    $filename
}
$result = @{song=@(); album=@(); playlist=@(); listening=@(); uploaded=$uploaded; uploadErrors=$uploadErrors; homeEvents=$homeEvents}
$result.cloudKeys = @($rows | Where-Object { $_.kind -in 'song','album','playlist' } | ForEach-Object { "$($_.kind):$($_.itemKey)" })
$mediaByKey = @{}
foreach ($row in $rows) { $mediaByKey[$row.itemKey] = $row }
function Resolve-PocketMedia($path) {
    if ($path -notlike "$($session.user.id)/*") { return }
    $parts = $path -split '/',4
    if ($parts[1] -eq 'record') { return $rows | Where-Object id -eq $parts[2] | Select-Object -First 1 }
    $mediaByKey['file:' + $parts[1]]
}
$profile = $rows | Where-Object { $_.kind -eq 'settings' -and $_.itemKey -eq 'account-profile' } | Select-Object -First 1
$avatarPath = [string]$profile.payload.avatar_path
$result.displayName = [string]$profile.payload.display_name
$result.avatarKnown = -not $avatarPath
if ($avatarPath -like "$($session.user.id)/*") {
    $key = 'file:' + ($avatarPath -split '/',2)[1]
    $photo = $rows | Where-Object { $_.kind -eq 'settings' -and $_.itemKey -ceq $key } | Select-Object -First 1
    if ($photo.artwork) {
        try {
            $result.avatar = Receive-PocketFile $photo $photo.artwork
            $result.avatarKnown = [bool]$result.avatar
        } catch {}
    }
}

foreach ($row in $rows) {
    $payload = $row.payload
    if ($row.kind -eq 'playback') { $result.listening += [pscustomobject]@{item_id=$row.itemKey;payload=$payload}; continue }
    if ($row.kind -notin 'song','album','playlist' -or -not $payload) { continue }
    $payload | Add-Member NoteProperty id $row.itemKey -Force
    $revision = ConvertTo-Json -InputObject @($payload, $row.audio, $row.artwork) -Depth 16 -Compress
    $payload | Add-Member NoteProperty pocketRevision $revision -Force
    $cover = if ($payload.artPath) { Resolve-PocketMedia $payload.artPath } else { $row }
    if ($cover.artwork) {
        try { $payload | Add-Member NoteProperty art (Receive-PocketFile $cover $cover.artwork) -Force }
        catch { $payload | Add-Member NoteProperty artworkPending $true -Force }
    }
    if ($row.kind -eq 'song') {
        $media = $row
        if (-not $row.audio -and $payload.audioPath -like "$($session.user.id)/*") {
            $media = Resolve-PocketMedia $payload.audioPath
        }
        if (-not $media.audio) { continue }
        try { $payload | Add-Member NoteProperty file (Receive-PocketFile $media $media.audio) -Force }
        catch { continue }
    }
    $result[$row.kind] += $payload
}
$result
