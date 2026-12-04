param(
    [Parameter(Mandatory)][string]$InstallFolder,
    [Parameter(Mandatory)][int]$AppProcessId,
    [Parameter(Mandatory)][ValidatePattern('^[a-fA-F0-9]{64}$')][string]$ExpectedHash,
    [Parameter(Mandatory)][version]$ExpectedVersion
)

$ErrorActionPreference = 'Stop'
$archive = Join-Path $PSScriptRoot 'BogMusic-Windows.zip'
$files = @('MusicApp.ps1', 'MusicPocketLibrary.ps1', 'MusicPocketSignIn.ps1',
    'bog-music-icon.png', 'Start-Music.exe', 'Update-BogMusic.ps1')
$replaced = [Collections.Generic.List[string]]::new()
$launcher = Join-Path $InstallFolder 'Start-Music.exe'
$app = Get-Process -Id $AppProcessId -ErrorAction SilentlyContinue
$appClosed = $false
try {
    if ($app -and -not $app.WaitForExit(30000)) { throw 'BogMusic is still running.' }
    $appClosed = $true
    Invoke-WebRequest 'https://bogs-pc.tailc5f641.ts.net/BogMusic-Windows.zip' -UseBasicParsing -OutFile $archive -TimeoutSec 180
    if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne $ExpectedHash) {
        throw 'The download does not match the published update.'
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($archive)
    try {
        foreach ($name in $files) {
            $entry = $zip.GetEntry($name)
            if (-not $entry -or -not $entry.Length) { throw "The update is missing $name." }
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, (Join-Path $PSScriptRoot "new-$name"))
        }
    } finally { $zip.Dispose() }
    $scriptText = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'new-MusicApp.ps1'))
    if ($scriptText -notmatch '(?m)^\$installedVersion = \[version\]''([^'']+)''' -or [version]$Matches[1] -ne $ExpectedVersion) {
        throw 'The downloaded app has a different version.'
    }
    foreach ($name in $files) {
        $target = Join-Path $InstallFolder $name
        if ([IO.File]::Exists($target)) { [IO.File]::Copy($target, (Join-Path $PSScriptRoot "old-$name")) }
        $incoming = Join-Path $InstallFolder ('.bog-update-' + [guid]::NewGuid().ToString('N'))
        try {
            [IO.File]::Copy((Join-Path $PSScriptRoot "new-$name"), $incoming)
            if ([IO.File]::Exists($target)) { [IO.File]::Replace($incoming, $target, [NullString]::Value) }
            else { [IO.File]::Move($incoming, $target) }
            $replaced.Add($name)
        } finally { if ([IO.File]::Exists($incoming)) { [IO.File]::Delete($incoming) } }
    }
    Start-Process -FilePath $launcher -WorkingDirectory $InstallFolder
} catch {
    $reason = $_.Exception.Message
    $restored = $true
    foreach ($name in $replaced) {
        $backup = Join-Path $PSScriptRoot "old-$name"
        $target = Join-Path $InstallFolder $name
        try {
            if ([IO.File]::Exists($backup)) { [IO.File]::Copy($backup, $target, $true) }
            else { [IO.File]::Delete($target) }
        } catch { $restored = $false }
    }
    if ($appClosed -and $restored -and [IO.File]::Exists($launcher)) {
        try { Start-Process -FilePath $launcher -WorkingDirectory $InstallFolder } catch {}
    }
    Add-Type -AssemblyName PresentationFramework
    if (-not $restored) { $reason += "`nBackups are available in $PSScriptRoot." }
    $null = [Windows.MessageBox]::Show($reason, 'BogMusic update failed')
}
