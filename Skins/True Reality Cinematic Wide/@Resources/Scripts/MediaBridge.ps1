# TRUE REALITY // CINEMATIC HUD SUITE - media bridge
# Reads Windows' Global System Media Transport Controls (the same source as
# the Windows 11 media flyout): Spotify, browsers, Media Player, VLC, etc.
# Writes the session to a cache file and executes play/pause/next/prev
# commands the Media module writes to a command file.  Single instance.
param(
  [string]$Out,
  [string]$Cmd,
  [string]$CoverDir,
  [string]$Settings
)
$ErrorActionPreference = 'SilentlyContinue'
$created = $false
$mutex = New-Object System.Threading.Mutex($true, 'Local\TR_CINEMATIC_MEDIA', [ref]$created)
if (-not $created) { exit }

Add-Type -AssemblyName System.Runtime.WindowsRuntime
Add-Type -AssemblyName System.Drawing
$utf8 = New-Object System.Text.UTF8Encoding($false)
$inv = [Globalization.CultureInfo]::InvariantCulture
$asTaskG = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Await($op, [type]$t) {
  $task = $asTaskG.MakeGenericMethod($t).Invoke($null, @($op))
  if ($task.Wait(3000)) { return $task.Result } else { return $null }
}
[Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime] | Out-Null
[Windows.Storage.Streams.IRandomAccessStreamWithContentType, Windows.Storage.Streams, ContentType = WindowsRuntime] | Out-Null
$T_MGR = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]
$T_PROPS = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties]
$mgr = Await ($T_MGR::RequestAsync()) $T_MGR

function AppName([string]$id) {
  switch -Regex ($id) {
    'spotify' { 'SPOTIFY'; break }
    'ZuneMusic|Media\.Player' { 'MEDIA PLAYER'; break }
    'chrome' { 'CHROME'; break }
    'msedge' { 'EDGE'; break }
    '308046B0AF4A39CB|firefox' { 'FIREFOX'; break }
    'vlc' { 'VLC'; break }
    'foobar' { 'FOOBAR2000'; break }
    'AppleMusic|iTunes' { 'APPLE MUSIC'; break }
    'opera' { 'OPERA'; break }
    'brave' { 'BRAVE'; break }
    default { if ($id) { (($id -split '[!\\]')[-1] -replace '\.exe$', '').ToUpper() } else { '--' } }
  }
}
function Clean([string]$s) { if ($s) { ($s -replace '[\r\n]+', ' ').Trim() } else { '' } }

$lastKey = ''
$coverPath = ''
$flip = 0
$lastWrite = ''
$lastCheck = [DateTime]::MinValue
$lastPoll = [DateTime]::MinValue
$lastBeat = [DateTime]::MinValue
$lastCmdStamp = $null

while ($true) {
  $now = Get-Date
  if (($now - $lastCheck).TotalSeconds -ge 10) {
    $lastCheck = $now
    if (-not (Get-Process Rainmeter -ErrorAction SilentlyContinue)) { break }
    if ($Settings -and (Test-Path $Settings)) {
      $ini = [IO.File]::ReadAllText($Settings)
      if ($ini -notmatch '(?m)^\[True Reality Cinematic Wide\\Media\]\s*\r?\nActive=1') { break }
    }
  }

  # ------------------------------------------------ commands from the skin
  $cmdStamp = if ($Cmd -and (Test-Path $Cmd)) { (Get-Item -LiteralPath $Cmd).LastWriteTimeUtc } else { $null }
  if ($cmdStamp -and $cmdStamp -ne $lastCmdStamp) {
    $lastCmdStamp = $cmdStamp
    $session = if ($mgr) { $mgr.GetCurrentSession() } else { $null }
    $c = [IO.File]::ReadAllText($Cmd)
    if ($c -match 'Cmd=(\w+)') {
      $verb = $Matches[1]
      [IO.File]::WriteAllText($Cmd, "[Bridge]`r`nCmd=`r`n")
      $lastCmdStamp = (Get-Item -LiteralPath $Cmd).LastWriteTimeUtc
      if ($session) {
        switch ($verb) {
          'toggle' { $null = Await ($session.TryTogglePlayPauseAsync()) ([bool]) }
          'next' { $null = Await ($session.TrySkipNextAsync()) ([bool]) }
          'prev' { $null = Await ($session.TrySkipPreviousAsync()) ([bool]) }
          'stop' { $null = Await ($session.TryStopAsync()) ([bool]) }
        }
        $lastPoll = [DateTime]::MinValue
      }
    }
  }

  # ------------------------------------------------ session snapshot (1 Hz)
  if (($now - $lastPoll).TotalMilliseconds -ge 900) {
    $lastPoll = $now
    $session = if ($mgr) { $mgr.GetCurrentSession() } else { $null }
    $status = 'NONE'; $app = '--'; $title = ''; $artist = ''; $album = ''; $pos = 0; $dur = 0
    if ($session) {
      $app = AppName $session.SourceAppUserModelId
      $pi = $session.GetPlaybackInfo()
      $status = ([string]$pi.PlaybackStatus).ToUpper()
      $p = Await ($session.TryGetMediaPropertiesAsync()) $T_PROPS
      if ($p) {
        $title = Clean $p.Title; $artist = Clean $p.Artist; $album = Clean $p.AlbumTitle
        $key = "$app|$title|$artist|$album"
        if ($key -ne $lastKey) {
          $lastKey = $key
          $coverPath = ''
          if ($p.Thumbnail) {
            $st = Await ($p.Thumbnail.OpenReadAsync()) ([Windows.Storage.Streams.IRandomAccessStreamWithContentType])
            if ($st) {
              try {
                $net = [System.IO.WindowsRuntimeStreamExtensions]::AsStreamForRead($st)
                $bmp = [System.Drawing.Image]::FromStream($net)
                $flip = 1 - $flip
                $dest = Join-Path $CoverDir ("cover_{0}.png" -f $flip)
                $bmp.Save($dest, [System.Drawing.Imaging.ImageFormat]::Png)
                $bmp.Dispose(); $net.Dispose()
                $coverPath = $dest
              } catch { $coverPath = '' }
            }
          }
        }
      }
      $tl = $session.GetTimelineProperties()
      if ($tl) {
        $dur = ($tl.EndTime - $tl.StartTime).TotalSeconds
        $pos = $tl.Position.TotalSeconds
        if ($status -eq 'PLAYING' -and $tl.LastUpdatedTime.Year -gt 2000) {
          $pos += ([DateTimeOffset]::Now - $tl.LastUpdatedTime).TotalSeconds
        }
        if ($dur -gt 0 -and $pos -gt $dur) { $pos = $dur }
        if ($pos -lt 0) { $pos = 0 }
      }
    }
    $txt = @(
      "TS=$([DateTimeOffset]::Now.ToUnixTimeSeconds())", "STATUS=$status", "APP=$app", "TITLE=$title", "ARTIST=$artist", "ALBUM=$album",
      ("POS=" + ([math]::Floor($pos)).ToString($inv)), ("DUR=" + ([math]::Floor($dur)).ToString($inv)),
      "COVER=$coverPath", "END=1"
    ) -join "`n"
    $body = ($txt -split "`n", 2)[1]
    if ($body -ne $lastWrite -or ($now - $lastBeat).TotalSeconds -ge 5) {
      $lastWrite = $body
      $lastBeat = $now
      [IO.File]::WriteAllText("$Out.tmp", $txt + "`n", $utf8)
      Move-Item -LiteralPath "$Out.tmp" -Destination $Out -Force
    }
  }
  Start-Sleep -Milliseconds 200
}
$mutex.ReleaseMutex()
