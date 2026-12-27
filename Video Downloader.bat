@echo off
REM Generated using Diavuno IT AI services
REM Video Downloader 2.2: a window around yt-dlp. Double-click to run.
REM FOR LAWFUL USE ONLY. Do not use this program to infringe copyright.
REM Only download content that you own or have permission to download.
REM Provided as is, without warranty. Use at your own risk.
REM "Save as defaults" stores your choices on the DEFAULTS line inside this file.
REM Exit codes: 0 = closed normally, 10 = failed and already showed a message, anything else = could not start.
REM The next line must stay ONE line so the file can safely rewrite itself while running.
set "SELF=%~f0" & powershell -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -Command "try { $t=[IO.File]::ReadAllText($env:SELF); iex $t.Substring($t.LastIndexOf('#PSSTART')) } catch { Add-Type -AssemblyName PresentationFramework; [void][Windows.MessageBox]::Show([string]$_, 'Video Downloader could not start', 'OK', 'Error'); exit 10 }" || (if not errorlevel 10 (echo ERROR: Video Downloader could not start. See the message above. & pause) else if errorlevel 11 (echo ERROR: Video Downloader could not start. See the message above. & pause)) & exit /b
#PSSTART
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$Defaults = '' #DEFAULTS
$AppVersion = '2.2'
#LOGIC
# =====================================================================================
#  PART 1 - LOGIC (no window code in here, so it can be tested by itself)
# =====================================================================================
# How many links may download at the same time. 1 = one after another, and the choice stays hidden.
# Planned for version 2.3: set this to 5 to switch the feature on.
$MaxAtOnce = 1
$QualityChoices = @('Best available', '2160p (4K)', '1440p', '1080p', '720p', '480p', '360p')

# ---- Settings (stored as base64 text so any folder name is safe) ----
function Get-Settings([string]$blob) {
    $s = @{ Folder = (Join-Path $HOME 'Downloads'); Quality = 'Best available'; AudioOnly = $false; Playlist = $false
            BarLimit = 5; AtOnce = 1; Subtitles = $false; SkipDuplicates = $false; Theme = 'Auto' }
    if ($blob) {
        try {
            $j = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($blob)) | ConvertFrom-Json
            foreach ($k in @($s.Keys)) { if ($null -ne $j.$k) { $s[$k] = $j.$k } }
        } catch { }   # damaged line: fall back to the built-in defaults
    }
    return Repair-Settings $s
}
# Never trust a stored value blindly: anything out of range goes back to a safe choice
function Repair-Settings([hashtable]$s) {
    if ($QualityChoices -notcontains $s.Quality) { $s.Quality = 'Best available' }
    if (@('Auto', 'Dark', 'Light') -notcontains $s.Theme) { $s.Theme = 'Auto' }
    $n = 0; if (-not [int]::TryParse("$($s.BarLimit)", [ref]$n)) { $n = 5 }
    $s.BarLimit = [Math]::Max(0, [Math]::Min(50, $n))
    $n = 0; if (-not [int]::TryParse("$($s.AtOnce)", [ref]$n)) { $n = 1 }
    $s.AtOnce = [Math]::Max(1, [Math]::Min($MaxAtOnce, $n))
    foreach ($k in 'AudioOnly', 'Playlist', 'Subtitles', 'SkipDuplicates') { $s[$k] = [bool]$s[$k] }
    return $s
}
function Save-Settings([string]$path, [hashtable]$s) {
    $blob = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($s | ConvertTo-Json -Compress)))
    $text = [IO.File]::ReadAllText($path)
    $rx = New-Object Text.RegularExpressions.Regex("(?m)^\`$Defaults = '[^']*' #DEFAULTS")
    if (-not $rx.IsMatch($text)) { throw 'DEFAULTS line not found in this file.' }
    $new = $rx.Replace($text, ('$$Defaults = ''' + $blob + ''' #DEFAULTS'), 1)
    if ($new -ceq $text) { return }   # nothing changed, so do not touch the file
    [IO.File]::WriteAllText($path, $new, (New-Object Text.UTF8Encoding($false)))
    if ([IO.File]::ReadAllText($path) -cne $new) { throw 'The file did not save correctly. Keep a copy of the original.' }
}

# ---- Saved jobs: a plain text file with the choices and the links, made to be read and edited in Notepad ----
$JobSettings = [ordered]@{ 'Save to' = 'Folder'; 'Quality' = 'Quality'; 'Audio only' = 'AudioOnly'; 'Whole playlist' = 'Playlist'
    'English subtitles' = 'Subtitles'; 'Skip already downloaded' = 'SkipDuplicates' }
if ($MaxAtOnce -gt 1) { $JobSettings['Links at the same time'] = 'AtOnce' }
function ConvertTo-Job([hashtable]$choices, $items) {
    $t = @('# Video Downloader job', '#', '# You can edit this file in Notepad, then click Load job.',
        '#   - One link per line. To add a video, paste its link on a new line under [Waiting].',
        '#   - Anything after the | sign is only for reading. You do not need to type it.',
        '#   - To download something again, move its line from [Done] to [Waiting]. If the old file is',
        '#     still in the folder, the program then offers a Download again button.',
        '#   - Lines that start with # are notes and are ignored.', '', '[Settings]')
    foreach ($k in $JobSettings.Keys) {
        $v = $choices[$JobSettings[$k]]; if ($v -is [bool]) { if ($v) { $v = 'yes' } else { $v = 'no' } }
        $t += "$k = $v"
    }
    foreach ($part in 'Waiting', 'Done') {
        $t += '', "[$part]"
        foreach ($i in $items) {
            $done = $i.State -eq 'Done' -or $i.State -eq 'Existing'       # anything unfinished starts again as Waiting
            if ($done -ne ($part -eq 'Done')) { continue }
            $line = $i.Url
            if ($i.Title) { $line += ' | ' + ($i.Title -replace '[|\r\n]', '-') }
            if ($done) {
                if (-not $i.Title) { $line += ' | ' }
                $where = $i.File; if ($i.IsList -or -not $where) { $where = $i.Folder }
                $line += " | $where"
            }
            $t += $line
        }
    }
    return ($t -join "`r`n") + "`r`n"
}
# Reads a job, or any text file with links in it. People edit these files, and one could come from
# someone else, so everything is checked. Problems are listed instead of being ignored.
function ConvertFrom-Job([string]$text, [hashtable]$choices) {
    $s = $choices.Clone(); $items = New-Object Collections.ArrayList; $notes = @(); $part = 'Waiting'; $n = 0
    foreach ($line in ($text -split "`r?`n")) {
        $n++; $line = $line.Trim(); if (-not $line -or $line.StartsWith('#')) { continue }
        if ($line -match '^\[\s*(\w+)\s*\]$') {
            $part = $Matches[1]
            if (@('Settings', 'Waiting', 'Done') -notcontains $part) { $notes += "Line ${n}: [$part] is not a known section, so its links count as waiting."; $part = 'Waiting' }
            continue
        }
        if ($line -match '^https?://') {
            $f = @($line -split '\s*\|\s*'); $url = $f[0].Trim()
            if ($url -notmatch '^https?://[^\s"<>]+$') { $notes += "Line ${n}: the link is not valid, so it was left out."; continue }
            $x = @{ Url = $url; Title = ''; State = 'Waiting'; Folder = ''; File = ''; IsList = $false }
            if ($f.Count -gt 1) { $x.Title = $f[1].Trim() }
            if ($part -eq 'Done') {
                $x.State = 'Done'; $where = ''; if ($f.Count -gt 2) { $where = $f[2].Trim() }
                # Play may only ever open a video or a sound file, never a program
                if ($where -match '\.(mp4|mp3)$') { $x.File = $where; $x.Folder = $where -replace '[\\/][^\\/]*$', '' } else { $x.Folder = $where; $x.IsList = $true }
            }
            [void]$items.Add($x); continue
        }
        if ($part -eq 'Settings' -and $line -match '^([^=]+?)\s*=\s*(.*)$') {
            $k = $Matches[1]; $v = $Matches[2].Trim(); $key = $null
            foreach ($q in $JobSettings.Keys) { if ($q -eq $k) { $key = $JobSettings[$q] } }
            if (-not $key) { $notes += "Line ${n}: '$k' is not a known setting."; continue }
            if ($s[$key] -is [bool]) {
                if ($v -match '^(yes|y|true|on|1)$') { $s[$key] = $true } elseif ($v -match '^(no|n|false|off|0)$') { $s[$key] = $false }
                else { $notes += "Line ${n}: '$k' should be yes or no." }
            } elseif ($key -eq 'Quality') {
                $hit = @($QualityChoices | Where-Object { $v -and ($_ -eq $v -or ($_ -split '[ p]')[0] -eq ($v -replace '\s*p$', '') -or ($_ -match '4K' -and $v -eq '4K') -or ($_ -eq 'Best available' -and $v -eq 'Best')) })
                if ($hit.Count) { $s.Quality = $hit[0] } else { $notes += "Line ${n}: quality '$v' is not one of: $($QualityChoices -join ', ')." }
            } elseif ($key -eq 'AtOnce') {
                if ($v -match '^\d$' -and [int]$v -ge 1 -and [int]$v -le $MaxAtOnce) { $s.AtOnce = [int]$v } else { $notes += "Line ${n}: '$k' should be a number from 1 to $MaxAtOnce." }
            } else { $s[$key] = $v }
            continue
        }
        $notes += "Line ${n} was not understood: $line"
    }
    return @{ Settings = (Repair-Settings $s); Items = $items; Notes = $notes }
}

# ---- Counts for the line above the list, such as "2 downloading, 5 waiting, 1 done" ----
function Get-CountText($states) {
    $parts = @()
    foreach ($g in @(@('Downloading', 'downloading'), @('Waiting', 'waiting'), @('Done', 'done'), @('Existing', 'already had'), @('Stopped', 'stopped'), @('Failed', 'failed'))) {
        $n = @($states | Where-Object { $_ -eq $g[0] }).Count; if ($n) { $parts += "$n $($g[1])" }
    }
    return $parts -join ', '
}
# ---- Adds up speeds such as "485.90KiB/s" when several downloads run together ----
function Get-SpeedBytes([string]$text) {
    if ($text -notmatch '^\s*([\d.]+)\s*([KMGT]?)i?B/s') { return 0.0 }
    return [double]::Parse($Matches[1], [Globalization.CultureInfo]::InvariantCulture) * [Math]::Pow(1024, ' KMGT'.IndexOf("$($Matches[2]) "[0]))
}
function Format-Speed([double]$bytes) {
    foreach ($u in 'GiB', 'MiB', 'KiB') {
        $size = [Math]::Pow(1024, @{ KiB = 1; MiB = 2; GiB = 3 }[$u])
        if ($bytes -ge $size) { return ($bytes / $size).ToString('0.00', [Globalization.CultureInfo]::InvariantCulture) + "$u/s" }
    }
    return "$([int]$bytes)B/s"
}

# ---- Finds every web link in pasted or dropped text, in order, without repeats ----
function Find-Links([string]$text) {
    $seen = @{}
    foreach ($m in [regex]::Matches($text, 'https?://[^\s"<>]+')) {
        $u = $m.Value.TrimEnd(',', ';')
        if (-not $seen.ContainsKey($u)) { $seen[$u] = $true; $u }
    }
}

# ---- Turns the choices in the window into yt-dlp arguments ----
# Archive = file that remembers finished videos ('' = off). Force = download again even if it exists.
function Get-YtArgs([hashtable]$s, [string]$url, [string]$Archive = '', [bool]$Force = $false) {
    $a = @('--newline', '--no-mtime', '--windows-filenames', '-P', $s.Folder, '--encoding', 'utf-8')
    # Fill in the file's Properties > Details (title, artist, date, link) and add cover art
    $a += @('--embed-metadata', '--embed-thumbnail', '--convert-thumbnails', 'jpg')
    # Machine-readable lines the window uses to draw progress bars (they start with @)
    $a += @('--no-quiet', '--progress', '--progress-delta', '0.5',
        '--print', 'before_dl:@S|%(playlist_index|1)s|%(n_entries|1)s|%(requested_formats.:.format_id|)j|%(title).80B',
        '--progress-template', 'download:@P|%(info.format_id)s|%(progress._percent_str)s|%(progress._speed_str)s|%(progress._eta_str)s',
        '--print', 'after_move:@D|%(playlist_index|1)s',
        '--print', 'after_move:@F|%(filepath)s')
    if ($s.AudioOnly) {
        $a += @('-f', 'ba/b', '-x', '--audio-format', 'mp3', '--audio-quality', '0')
    } else {
        $fmt = 'bv*+ba/b'
        if ($s.Quality -match '^(\d+)p') {
            # Hard limit: the best version at or below the choice, never above it.
            # The first two entries handle vertical videos, where "1080p" means 1080 wide.
            $n = $Matches[1]
            $fmt = "bv*[aspect_ratio<1][width<=$n]+ba/b[aspect_ratio<1][width<=$n]/bv*[height<=$n]+ba/b[height<=$n]"
        }
        # MP4 so Windows can read the details; at equal resolution prefer the most compatible codecs
        $a += @('-f', $fmt, '-S', 'res,vcodec:h264,acodec:aac', '--merge-output-format', 'mp4', '--remux-video', 'mp4')
        # English subtitles inside the MP4: the uploader's own when there are any, otherwise automatic ones
        if ($s.Subtitles) { $a += @('--write-subs', '--write-auto-subs', '--sub-langs', 'en,en-US,en-GB', '--embed-subs', '--compat-options', 'no-keep-subs') }
    }
    if ($s.Playlist) {
        $a += @('--yes-playlist', '--ignore-errors', '-o', '%(playlist_title,title)s/%(playlist_index|0)s - %(title).120B [%(id)s].%(ext)s')
    } else {
        # -I 1 also stops a pure playlist link from grabbing everything
        $a += @('--no-playlist', '-I', '1', '-o', '%(title).150B [%(id)s].%(ext)s')
    }
    if ($Force) { $a += '--force-overwrites' }
    elseif ($Archive) { $a += @('--download-archive', $Archive) }
    return $a + @('--', $url)
}
# Asks for the title, length and picture only; no video is downloaded
function Get-PreviewArgs([bool]$playlist, [string]$url, [string]$thumbDir, [string]$id) {
    $a = @('--skip-download', '--no-simulate', '--no-warnings', '--encoding', 'utf-8', '--socket-timeout', '20', '-I', '1',
        '--write-thumbnail', '--convert-thumbnails', 'jpg', '--no-write-playlist-metafiles',
        '-P', $thumbDir, '-o', "$id.%(ext)s",
        '--print', '@I|%(.{title,uploader,duration,playlist_title,playlist_count,live_status})j')
    if ($playlist) { $a += '--yes-playlist' } else { $a += '--no-playlist' }
    return $a + @('--', $url)
}
# Windows command-line quoting (handles spaces and a trailing backslash such as D:\)
function Format-Arg([string]$x) { '"' + (($x -replace '(\\*)"', '$1$1\"') -replace '(\\+)$', '$1$1') + '"' }
function Format-Length($seconds) {
    if (-not $seconds) { return '' }
    $t = [TimeSpan]::FromSeconds([double]$seconds)
    if ($t.TotalHours -ge 1) { return '{0}:{1:00}:{2:00}' -f [Math]::Floor($t.TotalHours), $t.Minutes, $t.Seconds }
    return '{0}:{1:00}' -f $t.Minutes, $t.Seconds
}

# ---- Progress tracking: feed every yt-dlp output line to Update-Progress ----
function New-Progress { @{ Count = 0; Index = 0; Parts = 1; Part = 0; Format = ''; File = 0; Videos = @{}; Skipped = 0; LastFile = ''; Speed = ''; Eta = '' } }
function Update-Progress($p, [string]$line) {
    if ($line -match '^@S\|(\d+)\|(\d+)\|([^|]*)\|(.*)$') {          # a video is starting
        $p.Index = [int]$Matches[1]; $p.Count = [int]$Matches[2]; $title = $Matches[4]
        $p.Parts = [Math]::Max(1, [regex]::Matches($Matches[3], '"[^"]*"').Count)   # video + audio = 2 parts
        $p.Part = 0; $p.Format = ''; $p.File = 0; $p.Speed = ''; $p.Eta = ''
        $p.Videos[$p.Index] = @{ Title = $title; Percent = 0; Done = $false; Existing = $false }
    } elseif ($line -match '^@P\|([^|]*)\|\s*([\d.]+)%(?:\|([^|]*)\|(.*))?$') {   # download percentage, speed, time left
        $fmt = $Matches[1]; $pct = [Math]::Min(100.0, [double]::Parse($Matches[2], [Globalization.CultureInfo]::InvariantCulture))
        $p.Speed = "$($Matches[3])".Trim(); $p.Eta = "$($Matches[4])".Trim()
        foreach ($k in 'Speed', 'Eta') { if ($p[$k] -match 'Unknown|N/A|^NA$') { $p[$k] = '' } }
        if ($p.Format -and $fmt -ne $p.Format) { $p.Part++; $p.File = 0 }
        $p.Format = $fmt
        $p.File = [int][Math]::Max($p.File, [Math]::Floor($pct))       # never jumps backwards
        $v = $p.Videos[$p.Index]
        if ($v -and -not $v.Done) {   # 99 until the file is merged/converted and in place
            $v.Percent = [int][Math]::Max($v.Percent, [Math]::Min(99, [Math]::Floor(($p.Part * 100 + $p.File) / $p.Parts)))
        }
    } elseif ($line -match '^@D\|(\d+)') {                             # a video is finished
        $v = $p.Videos[[int]$Matches[1]]
        if ($v) { $v.Percent = 100; $v.Done = $true; $p.File = 100 }
        $p.Speed = ''; $p.Eta = ''
    } elseif ($line -match '^@F\|(.+)$') {                             # where the finished file is
        $p.LastFile = $Matches[1]
    } elseif ($line -match 'has already been recorded in the archive') {   # skipped: downloaded some time before
        $p.Skipped++
    } elseif ($line -match '^\[download\] (.+) has already been downloaded$') {
        # A finished file is already in the folder. (Leftover pieces such as "name.f137.mp4" do not count.)
        $v = $p.Videos[$p.Index]
        if ($v -and $Matches[1] -notmatch '\.f[^.\\/]+\.[^.]+$') { $v.Existing = $true }
    }
}
function Get-TotalPercent($p) {
    if ($p.Count -lt 1) { return 0 }
    $v = $p.Videos[$p.Index]; $cur = 0; if ($v) { $cur = $v.Percent }
    return [int][Math]::Min(100, [Math]::Floor((($p.Index - 1) * 100 + $cur) / $p.Count))
}

# ---- Turns yt-dlp's technical errors into plain English ----
function Get-FriendlyError([string]$text) {
    $known = @(
        @('Requested format is not available', 'Nothing is available at or below that quality. Choose a higher quality.'),
        @('confirm you.{0,8}re not a bot', 'The site is asking for proof that you are not a robot. Wait a while and try again.'),
        @('confirm your age|age.restricted', 'This video is age-restricted and needs a signed-in account, which this program does not use.'),
        @('Private video|video is private', 'This video is private.'),
        @('members.only|Join this channel', 'This video is for paying channel members only.'),
        @('DRM', 'This video is copy-protected (DRM) and cannot be downloaded.'),
        @('Premieres in|live event will begin|This live event', 'This video has not started yet. Try again after it airs.'),
        @('not available in your country|geo.?restrict|blocked it in your country', 'This video is blocked in your country.'),
        @('Video unavailable|has been removed|no longer available|account.{0,30}terminated', 'This video is unavailable or has been removed.'),
        @('Unsupported URL', 'This page is not supported, or there is no video on it.'),
        @('HTTP Error 429|Too Many Requests', 'The site says there were too many requests. Wait an hour or so and try again.'),
        @('No space left|Errno 28|not enough space', 'The disk is full. Free up some space or choose another folder.'),
        @('Permission denied|Errno 13|WinError 5\b|WinError 32', 'Windows would not let the file be saved. It may be open in another program, or the folder may be protected.'),
        @('Unable to download video subtitles', 'The subtitles could not be downloaded. Untick Subtitles and retry.'),
        @('HTTP Error 404', 'The link leads to a page that does not exist (404).'),
        @('HTTP Error 403|nsig|Unable to extract|Signature extraction', 'The site refused the download. Click "Update yt-dlp", then retry.'),
        @('getaddrinfo|Name or service not known|Failed to resolve|timed out|Connection refused|Connection reset|Network is unreachable|urlopen error', 'Could not reach the site. Check the internet connection and the link.'),
        @('ffmpeg not found|ffprobe and ffmpeg|ffprobe not found', 'A helper program (ffmpeg) is missing. Close and reopen this program to reinstall it.'))
    foreach ($k in $known) { if ($text -match $k[0]) { return $k[1] } }
    $first = [regex]::Match($text, '(?m)^ERROR:\s*(.+?)\r?$')
    if ($first.Success) { return $first.Groups[1].Value }
    return 'Something went wrong. Click "Show details" for the technical information.'
}

# ---- Decides how one link ended. Success is only reported when a file was really saved. ----
function Get-Outcome($p, [int]$code, [string]$errText) {
    $done = @($p.Videos.Values | Where-Object { $_.Done -and -not $_.Existing }).Count
    $old = $p.Skipped + @($p.Videos.Values | Where-Object { $_.Existing }).Count
    $hasError = ($code -ne 0) -or ($errText -match '(?m)^ERROR')
    if (-not $hasError) {
        if ($done) {
            $m = 'Saved'; if ($p.Count -gt 1) { $m = "Saved $done videos" }
            if ($old) { $m += " ($old already downloaded)" }
            return @{ State = 'Done'; Message = $m }
        }
        if ($old) { return @{ State = 'Existing'; Message = 'Already downloaded, so it was skipped' } }
        return @{ State = 'Failed'; Message = 'yt-dlp finished without saving a file. Click "Show details".' }
    }
    $why = Get-FriendlyError $errText
    if ($done + $old) { $why = "Only $($done + $old) of $([Math]::Max($p.Count, $done + $old + 1)) videos saved. $why" }
    return @{ State = 'Failed'; Message = $why }
}
#ENDLOGIC

# =====================================================================================
#  PART 2 - THE WINDOW'S LOOK (XAML: Microsoft's layout language for desktop windows)
# =====================================================================================
$Themes = @{
    Dark  = @{ Bg = '#15181D'; Card = '#1E2229'; Field = '#282D37'; Hover = '#333A46'; Line = '#363D4A'; Text = '#E9ECF1'; Muted = '#9DA6B5'
               Accent = '#35B8A6'; AccentHover = '#4CCBBA'; AccentText = '#06201C'; Good = '#4CC38A'; Bad = '#F0817A'; Warn = '#E5B454' }
    Light = @{ Bg = '#F1F3F7'; Card = '#FFFFFF'; Field = '#F4F6F9'; Hover = '#E6EAF0'; Line = '#CFD6E0'; Text = '#1B2027'; Muted = '#566070'
               Accent = '#0F7F71'; AccentHover = '#0C6A5E'; AccentText = '#FFFFFF'; Good = '#177A4B'; Bad = '#BC3329'; Warn = '#855900' }
}
$WindowXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Video Downloader - Diavuno IT" Width="860" Height="804" MinWidth="780" MinHeight="624"
        WindowStartupLocation="CenterScreen" WindowStyle="SingleBorderWindow" AllowDrop="True" UseLayoutRounding="True" SnapsToDevicePixels="True"
        FontFamily="Segoe UI, Open Sans" FontSize="13.5" Background="{DynamicResource Bg}" Foreground="{DynamicResource Text}">
  <WindowChrome.WindowChrome>
    <WindowChrome CaptionHeight="46" ResizeBorderThickness="6" GlassFrameThickness="0,0,0,1" CornerRadius="0" UseAeroCaptionButtons="False"/>
  </WindowChrome.WindowChrome>
  <Window.TaskbarItemInfo><TaskbarItemInfo/></Window.TaskbarItemInfo>
  <Window.Resources>
    <!-- Buttons -->
    <Style TargetType="Button">
      <Setter Property="Background" Value="{DynamicResource Field}"/><Setter Property="Foreground" Value="{DynamicResource Text}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource Line}"/><Setter Property="Padding" Value="14,7"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Border x:Name="b" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" CornerRadius="6" Padding="{TemplateBinding Padding}">
            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
            <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="{DynamicResource Accent}"/></Trigger>
            <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.4"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <Style x:Key="Primary" TargetType="Button">
      <Setter Property="Background" Value="{DynamicResource Accent}"/><Setter Property="Foreground" Value="{DynamicResource AccentText}"/>
      <Setter Property="FontWeight" Value="SemiBold"/><Setter Property="FontSize" Value="15"/><Setter Property="Cursor" Value="Hand"/><Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Border x:Name="b" Background="{TemplateBinding Background}" BorderBrush="{DynamicResource Accent}" BorderThickness="2" CornerRadius="7" Padding="24,8">
            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="{DynamicResource AccentHover}"/></Trigger>
            <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="{DynamicResource Text}"/></Trigger>
            <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.4"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <Style x:Key="Quiet" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
      <Setter Property="Background" Value="Transparent"/><Setter Property="BorderBrush" Value="Transparent"/>
      <Setter Property="Foreground" Value="{DynamicResource Muted}"/><Setter Property="Padding" Value="9,4"/>
    </Style>
    <Style x:Key="Chrome" TargetType="Button" BasedOn="{StaticResource Quiet}">
      <Setter Property="Width" Value="42"/><Setter Property="Height" Value="32"/><Setter Property="Padding" Value="0"/>
      <Setter Property="WindowChrome.IsHitTestVisibleInChrome" Value="True"/><Setter Property="IsTabStop" Value="False"/>
    </Style>
    <!-- Text boxes -->
    <Style TargetType="TextBox">
      <Setter Property="Background" Value="{DynamicResource Field}"/><Setter Property="Foreground" Value="{DynamicResource Text}"/>
      <Setter Property="CaretBrush" Value="{DynamicResource Text}"/><Setter Property="SelectionBrush" Value="{DynamicResource Accent}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource Line}"/><Setter Property="Padding" Value="8,2"/><Setter Property="VerticalContentAlignment" Value="Center"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="TextBox">
          <Border x:Name="b" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" CornerRadius="6">
            <ScrollViewer x:Name="PART_ContentHost" Margin="{TemplateBinding Padding}" VerticalAlignment="{TemplateBinding VerticalContentAlignment}"/>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="{DynamicResource Accent}"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <!-- Check boxes -->
    <Style TargetType="CheckBox">
      <Setter Property="Foreground" Value="{DynamicResource Text}"/><Setter Property="Cursor" Value="Hand"/><Setter Property="VerticalAlignment" Value="Center"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="CheckBox">
          <StackPanel x:Name="p" Orientation="Horizontal" Background="Transparent">
            <Border x:Name="b" Width="19" Height="19" CornerRadius="4" BorderThickness="1.5" BorderBrush="{DynamicResource Muted}" Background="{DynamicResource Field}">
              <Path x:Name="c" Data="M 3,8 L 6.5,11.5 L 13,4.5" Stroke="{DynamicResource AccentText}" StrokeThickness="2.2" Visibility="Collapsed"/>
            </Border>
            <ContentPresenter Margin="8,0,0,0" VerticalAlignment="Center"/>
          </StackPanel>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="{DynamicResource Accent}"/></Trigger>
            <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="{DynamicResource Text}"/></Trigger>
            <Trigger Property="IsChecked" Value="True">
              <Setter TargetName="c" Property="Visibility" Value="Visible"/><Setter TargetName="b" Property="Background" Value="{DynamicResource Accent}"/>
              <Setter TargetName="b" Property="BorderBrush" Value="{DynamicResource Accent}"/>
            </Trigger>
            <Trigger Property="IsEnabled" Value="False"><Setter TargetName="p" Property="Opacity" Value="0.4"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <!-- Progress bars -->
    <Style TargetType="ProgressBar">
      <Setter Property="Height" Value="8"/><Setter Property="Maximum" Value="100"/><Setter Property="Foreground" Value="{DynamicResource Accent}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="ProgressBar">
          <Grid>
            <Border x:Name="PART_Track" CornerRadius="4" Background="{DynamicResource Hover}"/>
            <Border x:Name="PART_Indicator" CornerRadius="4" HorizontalAlignment="Left" Background="{TemplateBinding Foreground}"/>
          </Grid>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <!-- Drop-down list -->
    <Style TargetType="ComboBoxItem">
      <Setter Property="Foreground" Value="{DynamicResource Text}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="ComboBoxItem">
          <Border x:Name="b" Padding="10,7" CornerRadius="4" Background="Transparent"><ContentPresenter/></Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsHighlighted" Value="True"><Setter TargetName="b" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
            <Trigger Property="IsSelected" Value="True"><Setter Property="Foreground" Value="{DynamicResource Accent}"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <Style TargetType="ComboBox">
      <Setter Property="Foreground" Value="{DynamicResource Text}"/><Setter Property="Cursor" Value="Hand"/><Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="ComboBox">
          <Grid x:Name="g">
            <ToggleButton Focusable="False" ClickMode="Press" IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}">
              <ToggleButton.Template><ControlTemplate TargetType="ToggleButton">
                <Border x:Name="b" Background="{DynamicResource Field}" BorderBrush="{DynamicResource Line}" BorderThickness="1" CornerRadius="6">
                  <Path HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,12,0" Data="M 0,0 L 4.5,4.5 L 9,0" Stroke="{DynamicResource Muted}" StrokeThickness="1.6"/>
                </Border>
                <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="{DynamicResource Accent}"/></Trigger></ControlTemplate.Triggers>
              </ControlTemplate></ToggleButton.Template>
            </ToggleButton>
            <ContentPresenter IsHitTestVisible="False" Margin="11,0,30,0" VerticalAlignment="Center" Content="{TemplateBinding SelectionBoxItem}"/>
            <Popup x:Name="PART_Popup" Placement="Bottom" AllowsTransparency="True" IsOpen="{TemplateBinding IsDropDownOpen}">
              <Border Margin="0,4,0,0" Padding="4" MinWidth="{TemplateBinding ActualWidth}" Background="{DynamicResource Card}" BorderBrush="{DynamicResource Line}" BorderThickness="1" CornerRadius="6">
                <StackPanel IsItemsHost="True"/>
              </Border>
            </Popup>
          </Grid>
          <ControlTemplate.Triggers><Trigger Property="IsEnabled" Value="False"><Setter TargetName="g" Property="Opacity" Value="0.4"/></Trigger></ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <!-- Slim scroll bars -->
    <Style x:Key="PageBtn" TargetType="RepeatButton"><Setter Property="Focusable" Value="False"/><Setter Property="IsTabStop" Value="False"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="RepeatButton"><Border Background="Transparent"/></ControlTemplate></Setter.Value></Setter></Style>
    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="11"/><Setter Property="MinWidth" Value="11"/><Setter Property="Background" Value="Transparent"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="ScrollBar">
          <Track x:Name="PART_Track" IsDirectionReversed="True">
            <Track.DecreaseRepeatButton><RepeatButton Command="ScrollBar.PageUpCommand" Style="{StaticResource PageBtn}"/></Track.DecreaseRepeatButton>
            <Track.IncreaseRepeatButton><RepeatButton Command="ScrollBar.PageDownCommand" Style="{StaticResource PageBtn}"/></Track.IncreaseRepeatButton>
            <Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb"><Border Background="Transparent"><Border Margin="3,0,0,0" CornerRadius="4" Background="{DynamicResource Muted}" Opacity="0.55"/></Border></ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
          </Track>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <Style TargetType="ToolTip">
      <Setter Property="Background" Value="{DynamicResource Card}"/><Setter Property="Foreground" Value="{DynamicResource Text}"/><Setter Property="BorderBrush" Value="{DynamicResource Line}"/>
    </Style>
  </Window.Resources>

  <Grid x:Name="Root" Background="{DynamicResource Bg}">
    <Grid.RowDefinitions>
      <RowDefinition Height="46"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/>
      <RowDefinition Height="*" MinHeight="90"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/>
    </Grid.RowDefinitions>

    <!-- Title bar -->
    <DockPanel Margin="18,0,8,0">
      <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center">
        <ComboBox x:Name="Theme" Width="136" Height="30" Margin="0,0,10,0" WindowChrome.IsHitTestVisibleInChrome="True" ToolTip="System follows your Windows setting. Click Save as defaults to keep your choice."/>
        <Button x:Name="Min" Style="{DynamicResource Chrome}" ToolTip="Minimize"><Path Data="M 0,5 H 10" Stroke="{DynamicResource Text}" StrokeThickness="1.2"/></Button>
        <Button x:Name="Max" Style="{DynamicResource Chrome}" ToolTip="Maximize or restore"><Path Data="M 0.5,0.5 H 9.5 V 9.5 H 0.5 Z" Stroke="{DynamicResource Text}" StrokeThickness="1.2"/></Button>
        <Button x:Name="Close" Style="{DynamicResource Chrome}" ToolTip="Close"><Path Data="M 0,0 L 10,10 M 10,0 L 0,10" Stroke="{DynamicResource Text}" StrokeThickness="1.2"/></Button>
      </StackPanel>
      <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
        <Border Width="24" Height="24" CornerRadius="6" Background="{DynamicResource Accent}">
          <Path Data="M 12,5 V 14 M 8,10.5 L 12,14.5 L 16,10.5 M 7,18.5 H 17" Stroke="{DynamicResource AccentText}" StrokeThickness="2.2"/>
        </Border>
        <TextBlock Text="Video Downloader" FontSize="15" FontWeight="SemiBold" Margin="10,0,0,0" VerticalAlignment="Center"/>
        <TextBlock Text="Diavuno IT" Foreground="{DynamicResource Muted}" Margin="9,1,0,0" VerticalAlignment="Center"/>
      </StackPanel>
    </DockPanel>

    <!-- Link -->
    <Grid Grid.Row="1" Margin="20,8,20,0">
      <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
      <TextBox x:Name="Url" Height="44" FontSize="15" Padding="12,2"/>
      <TextBlock x:Name="Hint" Text="Type a link here, click Paste, or drag links into this window" FontSize="15" Foreground="{DynamicResource Muted}" Margin="16,0" VerticalAlignment="Center" IsHitTestVisible="False"/>
      <Button x:Name="AddLink" Grid.Column="1" Content="Add" Height="44" Margin="8,0,0,0" MinWidth="70" ToolTip="Add the typed link to the list below"/>
      <Button x:Name="Paste" Grid.Column="2" Content="Paste" Height="44" Margin="8,0,0,0" MinWidth="110" FontWeight="SemiBold" ToolTip="Add every link you have copied to the list below"/>
    </Grid>

    <!-- Options -->
    <Border Grid.Row="2" Margin="20,12,20,0" Padding="16,14" CornerRadius="10" Background="{DynamicResource Card}">
      <StackPanel>
        <Grid>
          <Grid.ColumnDefinitions><ColumnDefinition Width="62"/><ColumnDefinition/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="158"/></Grid.ColumnDefinitions>
          <TextBlock Text="Save to" VerticalAlignment="Center" Foreground="{DynamicResource Muted}"/>
          <TextBox x:Name="Folder" Grid.Column="1" Height="34"/>
          <Button x:Name="Browse" Grid.Column="2" Content="Browse" Height="34" Padding="12,0" Margin="8,0,0,0"/>
          <Button x:Name="OpenFolder" Grid.Column="3" Content="Open" Height="34" Padding="12,0" Margin="6,0,0,0" ToolTip="Open this folder"/>
          <TextBlock Grid.Column="4" Text="Quality" VerticalAlignment="Center" Foreground="{DynamicResource Muted}" Margin="20,0,10,0"/>
          <ComboBox x:Name="Quality" Grid.Column="5" Height="34" ToolTip="A hard limit: nothing above this is ever downloaded"/>
        </Grid>
        <WrapPanel Margin="0,14,0,0">
          <CheckBox x:Name="Audio" Content="Audio only (MP3)" Margin="0,0,24,0"/>
          <CheckBox x:Name="Playlist" Content="Whole playlist" Margin="0,0,24,0" ToolTip="Download every video in a playlist link, into its own folder"/>
          <CheckBox x:Name="Subs" Content="English subtitles" Margin="0,0,24,0" ToolTip="Adds English subtitles inside the video file when the site has them"/>
          <CheckBox x:Name="Skip" Content="Skip videos I already downloaded" ToolTip="Remembers finished videos, even if you moved or deleted the file"/>
        </WrapPanel>
        <Grid Margin="0,8,0,0">
          <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
          <TextBlock x:Name="AtOnceLabel" Text="Links to download at the same time" VerticalAlignment="Center" Foreground="{DynamicResource Muted}"/>
          <StackPanel x:Name="AtOnceBox" Grid.Column="1" Orientation="Horizontal" Margin="12,0,10,0">
            <Button x:Name="Fewer" Content="-" Width="28" Height="28" Padding="0"/>
            <TextBox x:Name="AtOnce" Width="42" Height="28" Padding="4,2" Margin="4,0" HorizontalContentAlignment="Center" MaxLength="1"/>
            <Button x:Name="Extra" Content="+" Width="28" Height="28" Padding="0"/>
          </StackPanel>
          <TextBlock x:Name="AtOnceHint" Grid.Column="2" Text="(1 to 5)" VerticalAlignment="Center" Foreground="{DynamicResource Muted}" ToolTip="More is not always faster, and some sites slow down or block people who download a lot at once"/>
          <TextBlock Grid.Row="1" Text="Playlists: separate bar per video, up to" VerticalAlignment="Center" Foreground="{DynamicResource Muted}" Margin="0,6,0,0"/>
          <StackPanel Grid.Row="1" Grid.Column="1" Orientation="Horizontal" Margin="12,6,10,0">
            <Button x:Name="Less" Content="-" Width="28" Height="28" Padding="0"/>
            <TextBox x:Name="Limit" Width="42" Height="28" Padding="4,2" Margin="4,0" HorizontalContentAlignment="Center" MaxLength="2"/>
            <Button x:Name="More" Content="+" Width="28" Height="28" Padding="0"/>
          </StackPanel>
          <TextBlock Grid.Row="1" Grid.Column="2" Text="videos (0 = never)" VerticalAlignment="Center" Foreground="{DynamicResource Muted}" Margin="0,6,0,0"/>
          <Button x:Name="Save" Grid.Row="1" Grid.Column="3" Content="Save as defaults" Height="30" Padding="12,0" VerticalAlignment="Bottom" ToolTip="Start with these choices next time"/>
        </Grid>
      </StackPanel>
    </Border>

    <!-- List header -->
    <DockPanel Grid.Row="3" Margin="20,12,20,6" MinHeight="30">
      <Button x:Name="LoadJob" DockPanel.Dock="Right" Content="Load job" Style="{DynamicResource Quiet}" ToolTip="Open a saved list and its choices"/>
      <Button x:Name="SaveJob" DockPanel.Dock="Right" Content="Save job" Style="{DynamicResource Quiet}" ToolTip="Save this list and its choices to a file, to finish or repeat later"/>
      <Button x:Name="Clear" DockPanel.Dock="Right" Content="Clear finished" Style="{DynamicResource Quiet}"/>
      <Button x:Name="RetryAll" DockPanel.Dock="Right" Content="Retry failed" Style="{DynamicResource Quiet}"/>
      <TextBlock x:Name="ListTitle" Text="Your list" FontSize="15" FontWeight="SemiBold" VerticalAlignment="Center"/>
      <TextBlock x:Name="Counts" Margin="10,1,10,0" VerticalAlignment="Center" Foreground="{DynamicResource Muted}" TextTrimming="CharacterEllipsis"/>
    </DockPanel>

    <!-- The list -->
    <Grid Grid.Row="4" Margin="20,0,20,0">
      <Border x:Name="Empty" CornerRadius="10" BorderThickness="1" BorderBrush="{DynamicResource Line}">
        <StackPanel VerticalAlignment="Center" HorizontalAlignment="Center">
          <TextBlock Text="No videos yet" FontSize="16" FontWeight="SemiBold" HorizontalAlignment="Center"/>
          <TextBlock Text="Copy a video link, then click Paste. You can add as many as you like." Foreground="{DynamicResource Muted}" Margin="0,5,0,0"/>
        </StackPanel>
      </Border>
      <ScrollViewer x:Name="Scroll" VerticalScrollBarVisibility="Auto" Focusable="False"><StackPanel x:Name="List"/></ScrollViewer>
    </Grid>

    <!-- Technical details (hidden until asked for) -->
    <Grid x:Name="DetailsPanel" Grid.Row="5" Margin="20,10,20,0" Height="140" Visibility="Collapsed">
      <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
      <TextBox x:Name="Details" IsReadOnly="True" FontFamily="Consolas, Liberation Mono" FontSize="12" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto" VerticalContentAlignment="Stretch" Padding="8,6"/>
      <Button x:Name="Copy" Grid.Column="1" Content="Copy" Padding="12,5" VerticalAlignment="Top" Margin="8,0,0,0" ToolTip="Copy these details, for example to ask for help"/>
    </Grid>

    <!-- Progress -->
    <Border Grid.Row="6" Margin="20,12,20,0" Padding="16,12" CornerRadius="10" Background="{DynamicResource Card}">
      <Grid>
        <Grid.ColumnDefinitions><ColumnDefinition Width="86"/><ColumnDefinition/><ColumnDefinition Width="48"/></Grid.ColumnDefinitions>
        <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="24"/><RowDefinition Height="20"/></Grid.RowDefinitions>
        <DockPanel Grid.ColumnSpan="3" Margin="0,0,0,4">
          <TextBlock x:Name="Speed" DockPanel.Dock="Right" Foreground="{DynamicResource Muted}" Margin="12,0,0,0"/>
          <TextBlock x:Name="Status" Text="Ready." TextTrimming="CharacterEllipsis"/>
        </DockPanel>
        <TextBlock x:Name="FileLabel" Grid.Row="1" Text="Current file" Foreground="{DynamicResource Muted}" VerticalAlignment="Center"/>
        <ProgressBar x:Name="FileBar" Grid.Row="1" Grid.Column="1"/>
        <TextBlock x:Name="FilePct" Grid.Row="1" Grid.Column="2" Text="0%" TextAlignment="Right" VerticalAlignment="Center"/>
        <TextBlock Grid.Row="2" Text="Total" Foreground="{DynamicResource Muted}" VerticalAlignment="Center"/>
        <ProgressBar x:Name="TotalBar" Grid.Row="2" Grid.Column="1"/>
        <TextBlock x:Name="TotalPct" Grid.Row="2" Grid.Column="2" Text="0%" TextAlignment="Right" VerticalAlignment="Center"/>
      </Grid>
    </Border>

    <!-- Actions -->
    <DockPanel Grid.Row="7" Margin="20,12,20,0" LastChildFill="False">
      <Button x:Name="Go" Content="Download" Style="{DynamicResource Primary}" MinWidth="170" Height="44"/>
      <Button x:Name="Stop" Content="Stop" Height="44" MinWidth="90" Margin="10,0,0,0" IsEnabled="False"/>
      <Button x:Name="ShowDetails" DockPanel.Dock="Right" Content="Show details" Style="{DynamicResource Quiet}" VerticalAlignment="Center"/>
      <Button x:Name="Update" DockPanel.Dock="Right" Content="Update yt-dlp" Style="{DynamicResource Quiet}" VerticalAlignment="Center" ToolTip="Get the newest yt-dlp. Try this first when a site stops working."/>
    </DockPanel>

    <!-- Copyright notice: always visible -->
    <TextBlock Grid.Row="8" Margin="20,10,20,14" FontSize="12.5" TextAlignment="Center" TextWrapping="Wrap" Foreground="{DynamicResource Muted}"><Run FontWeight="SemiBold" Foreground="{DynamicResource Warn}">For lawful use only. Do not use this program to infringe copyright.</Run> Use at your own risk.</TextBlock>
  </Grid>
</Window>
'@
# First-launch notice. The program does nothing, not even setup, until it is agreed to.
$TermsXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Before you start" Width="520" SizeToContent="Height" WindowStyle="None" ResizeMode="NoResize" ShowInTaskbar="False" WindowStartupLocation="CenterOwner"
        UseLayoutRounding="True" FontFamily="Segoe UI, Open Sans" FontSize="14" Background="{DynamicResource Card}" Foreground="{DynamicResource Text}">
  <Border BorderBrush="{DynamicResource Accent}" BorderThickness="1" Padding="28,24">
    <StackPanel>
      <TextBlock Text="Before you start" FontSize="21" FontWeight="SemiBold"/>
      <TextBlock Text="For lawful use only. Do not use this program to infringe copyright." FontWeight="SemiBold" Foreground="{DynamicResource Warn}" TextWrapping="Wrap" Margin="0,14,0,0"/>
      <TextBlock TextWrapping="Wrap" Margin="0,12,0,0" Text="Only download content that you own, that you have permission to download, or that the law allows you to download."/>
      <TextBlock TextWrapping="Wrap" Margin="0,10,0,0" Text="You are responsible for following copyright law and the terms of each website you use."/>
      <TextBlock TextWrapping="Wrap" Margin="0,10,0,0" Text="This program is provided as is, without warranty of any kind. You use it at your own risk."/>
      <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,22,0,0">
        <Button x:Name="Decline" Content="Exit" IsCancel="True" MinWidth="90" Height="42" Margin="0,0,10,0"/>
        <Button x:Name="Agree" Content="I agree" Style="{DynamicResource Primary}" Height="42" MinWidth="130"/>
      </StackPanel>
    </StackPanel>
  </Border>
</Window>
'@
# Shown at launch when the last list was not finished
$ResumeXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Continue your last job?" Width="460" SizeToContent="Height" WindowStyle="None" ResizeMode="NoResize" ShowInTaskbar="False" WindowStartupLocation="CenterOwner"
        UseLayoutRounding="True" FontFamily="Segoe UI, Open Sans" FontSize="14" Background="{DynamicResource Card}" Foreground="{DynamicResource Text}">
  <Border BorderBrush="{DynamicResource Accent}" BorderThickness="1" Padding="28,24">
    <StackPanel>
      <TextBlock Text="Continue your last job?" FontSize="21" FontWeight="SemiBold"/>
      <TextBlock x:Name="Info" TextWrapping="Wrap" Margin="0,12,0,0"/>
      <TextBlock Text="Starting fresh gives you an empty list. Files you already downloaded are kept." TextWrapping="Wrap" Foreground="{DynamicResource Muted}" Margin="0,8,0,0"/>
      <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,22,0,0">
        <Button x:Name="Fresh" Content="Start fresh" MinWidth="110" Height="42" Margin="0,0,10,0"/>
        <Button x:Name="Continue" Content="Continue" Style="{DynamicResource Primary}" Height="42" MinWidth="130" IsDefault="True"/>
      </StackPanel>
    </StackPanel>
  </Border>
</Window>
'@
# One line of the list. A new copy is made for each link.
$RowXaml = @'
<Border xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Background="{DynamicResource Card}" CornerRadius="10" Padding="12,10" Margin="0,0,0,8">
  <Grid>
    <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <Grid.RowDefinitions><RowDefinition/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
    <Border Width="112" Height="63" CornerRadius="6" Background="{DynamicResource Field}">
      <Grid>
        <Path x:Name="NoThumb" Data="M 0,0 L 16,9 L 0,18 Z" Fill="{DynamicResource Muted}" Opacity="0.6" HorizontalAlignment="Center" VerticalAlignment="Center"/>
        <Border x:Name="Thumb" CornerRadius="6"/>
        <Border x:Name="LengthBox" Visibility="Collapsed" HorizontalAlignment="Right" VerticalAlignment="Bottom" Margin="4" Padding="5,1" CornerRadius="4" Background="#D9000000"><TextBlock x:Name="Length" Foreground="White" FontSize="11"/></Border>
      </Grid>
    </Border>
    <StackPanel Grid.Column="1" Margin="14,0" VerticalAlignment="Center">
      <TextBlock x:Name="Title" FontSize="14.5" FontWeight="SemiBold" TextTrimming="CharacterEllipsis"/>
      <TextBlock x:Name="Sub" Foreground="{DynamicResource Muted}" FontSize="12.5" Margin="0,2,0,0" TextTrimming="CharacterEllipsis"/>
      <TextBlock x:Name="State" FontSize="12.5" Margin="0,3,0,0" TextWrapping="Wrap"/>
      <ProgressBar x:Name="Bar" Height="6" Margin="0,6,0,0" Visibility="Collapsed"/>
    </StackPanel>
    <StackPanel Grid.Column="2" Orientation="Horizontal" VerticalAlignment="Center">
      <Button x:Name="Play" Content="Play" Padding="12,5" Visibility="Collapsed"/>
      <Button x:Name="Show" Content="Folder" Padding="12,5" Margin="6,0,0,0" Visibility="Collapsed" ToolTip="Show the file in its folder"/>
      <Button x:Name="Retry" Content="Retry" Padding="12,5" Margin="6,0,0,0" Visibility="Collapsed"/>
      <Button x:Name="Remove" Style="{DynamicResource Quiet}" Width="30" Height="30" Padding="0" Margin="4,0,0,0" ToolTip="Remove from the list (files are kept)"><Path Data="M 0,0 L 9,9 M 9,0 L 0,9" Stroke="{DynamicResource Muted}" StrokeThickness="1.4"/></Button>
    </StackPanel>
    <StackPanel x:Name="Videos" Grid.Row="1" Grid.ColumnSpan="3" Margin="0,8,0,0" Visibility="Collapsed"/>
  </Grid>
</Border>
'@

# =====================================================================================
#  PART 3 - THE PROGRAM
# =====================================================================================
$script:mutex = $null
try {
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing

    # ---- Only one copy at a time, because two copies would fight over the same log files ----
    $first = $false
    $script:mutex = New-Object Threading.Mutex($true, 'Local\DiavunoVideoDownloader', [ref]$first)
    if (-not $first) {
        $script:mutex.Dispose(); $script:mutex = $null
        $shown = $false      # bring the open window to the front; if Windows refuses, just say so
        try { $shown = (New-Object -ComObject WScript.Shell).AppActivate('Video Downloader - Diavuno IT') } catch { }
        if (-not $shown) {
            [void][Windows.MessageBox]::Show('Video Downloader is already open.', 'Video Downloader', 'OK', 'Information')
        }
        exit 0
    }

    # ---- Working files ----
    $Tools = Join-Path $env:LOCALAPPDATA 'DiavunoDL'
    $Thumbs = Join-Path $Tools 'thumbs'
    New-Item -ItemType Directory -Force -Path $Tools, $Thumbs, (Join-Path $Tools 'logs') | Out-Null
    $env:PATH = "$Tools;$env:PATH"
    $Yt = Join-Path $Tools 'yt-dlp.exe'
    $Logs = Join-Path $Tools 'logs'              # yt-dlp's output and errors, one pair of files per link
    $AppLog = Join-Path $Tools 'app.log'         # history of what this program did
    $UpdateStamp = Join-Path $Tools 'last-update.txt'
    $LastJob = Join-Path $Tools 'last-job.txt'             # the list, saved by itself
    $PreviousJob = Join-Path $Tools 'previous-job.txt'     # the list from before the last Start fresh
    $TermsFile = Join-Path $Tools 'terms-accepted.txt'     # remembers that this Windows user agreed to the notice
    $TermsVersion = '1'                                    # raise this if the notice changes, and everyone is asked again
    Get-ChildItem -LiteralPath $Thumbs, $Logs -File | Remove-Item -Force -ErrorAction SilentlyContinue
    if ((Test-Path $AppLog) -and (Get-Item $AppLog).Length -gt 1MB) { Move-Item -Force $AppLog "$AppLog.old" }
    function Write-Log([string]$text) {
        # The log must never be the reason a download fails, so problems writing it only show in the details box
        try { [IO.File]::AppendAllText($AppLog, "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  $text`r`n") }
        catch { $script:activity.Add("Could not write app.log: $_") }
    }

    # ---- State ----
    $script:items = New-Object Collections.ArrayList       # every link in the list
    $script:run = New-Object Collections.ArrayList         # ids that count toward the Total bar
    $script:activity = New-Object Collections.Generic.List[string]
    $script:nextId = 0; $script:running = $false; $script:inTick = $false
    $script:jobs = New-Object Collections.ArrayList        # the downloads in progress, one entry per link
    $script:lastJobText = ''; $script:beats = 0
    $script:busy = $null                                   # the entry being worked on, so a problem is blamed on the right link
    $script:peek = $null; $script:peekItem = $null         # the preview in progress
    $script:setup = $null; $script:updater = $null; $script:manualUpdate = $false; $script:toolsReady = $false
    $script:notify = $null; $script:closing = $false; $script:ready = $false

    # ---- Build the window ----
    $win = [Windows.Markup.XamlReader]::Parse($WindowXaml)
    $ui = @{}
    foreach ($m in [regex]::Matches($WindowXaml, 'x:Name="(\w+)"')) {
        $c = $win.FindName($m.Groups[1].Value); if ($c) { $ui[$m.Groups[1].Value] = $c }
    }
    $win.Height = [Math]::Min(804, [Windows.SystemParameters]::WorkArea.Height - 16)

    function Show-Problem([string]$text) {
        Write-Log "PROBLEM: $text"
        [void][Windows.MessageBox]::Show($win, $text, 'Video Downloader', 'OK', 'Warning')
    }
    # Runs a button's code; any failure is shown instead of being lost
    function Invoke-Safe([scriptblock]$Body) { try { & $Body } catch { Show-Problem "Something went wrong: $_" } }
    function Set-Status([string]$text, [string]$color = 'Text') {
        $ui.Status.Text = $text; $ui.Status.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, $color)
    }
    function Set-Shown($control, [bool]$yes) { if ($yes) { $control.Visibility = 'Visible' } else { $control.Visibility = 'Collapsed' } }

    # ---- Colors ----
    $ThemeNames = [ordered]@{ 'System theme' = 'Auto'; 'Light theme' = 'Light'; 'Dark theme' = 'Dark' }
    function Set-Theme([string]$name) {
        $script:theme = $name; $real = $name
        if ($name -eq 'Auto') {       # follow the Windows setting
            $v = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name AppsUseLightTheme -ErrorAction SilentlyContinue
            $real = 'Dark'; if ($v -and $v.AppsUseLightTheme -eq 1) { $real = 'Light' }
        }
        $conv = New-Object Windows.Media.BrushConverter
        foreach ($k in $Themes[$real].Keys) { $win.Resources[$k] = $conv.ConvertFromString($Themes[$real][$k]) }
    }

    # ---- Program icon, drawn here so no extra file is needed ----
    function New-AppIcon {
        $dv = New-Object Windows.Media.DrawingVisual; $dc = $dv.RenderOpen()
        $conv = New-Object Windows.Media.BrushConverter
        $dc.DrawRoundedRectangle($conv.ConvertFromString('#35B8A6'), $null, (New-Object Windows.Rect(0, 0, 64, 64)), 14, 14)
        $pen = New-Object Windows.Media.Pen($conv.ConvertFromString('#06201C'), 6)
        $dc.DrawGeometry($null, $pen, [Windows.Media.Geometry]::Parse('M 32,12 V 38 M 20,28 L 32,40 L 44,28 M 17,51 H 47')); $dc.Close()
        $bmp = New-Object Windows.Media.Imaging.RenderTargetBitmap(64, 64, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
        $bmp.Render($dv); return $bmp
    }
    $icon = New-AppIcon; $win.Icon = $icon

    # Windows notification, only when the window is not in front
    function Send-Notification([string]$title, [string]$text) {
        if ($win.IsActive) { return }
        try {
            if (-not $script:notify) {
                $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder
                $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($icon))
                $ms = New-Object IO.MemoryStream; $enc.Save($ms)
                $script:notify = New-Object Windows.Forms.NotifyIcon
                $script:notify.Icon = [Drawing.Icon]::FromHandle((New-Object Drawing.Bitmap($ms)).GetHicon())
                $script:notify.Text = 'Video Downloader'
                $script:notify.Add_BalloonTipClicked({ $win.WindowState = 'Normal'; [void]$win.Activate() })
            }
            $script:notify.Visible = $true
            $script:notify.ShowBalloonTip(6000, $title, $text, 'None')
        } catch { Write-Log "Notification failed: $_" }     # nice to have, so it must not break a download
    }

    # ---- Choices ----
    function Get-Limit { $n = 0; if (-not [int]::TryParse($ui.Limit.Text, [ref]$n)) { $n = 5 }; return [Math]::Max(0, [Math]::Min(50, $n)) }
    function Get-AtOnce { $n = 0; if (-not [int]::TryParse($ui.AtOnce.Text, [ref]$n)) { $n = 1 }; return [Math]::Max(1, [Math]::Min($MaxAtOnce, $n)) }
    function Get-Choices {
        @{ Folder = $ui.Folder.Text.Trim(); Quality = [string]$ui.Quality.SelectedItem; AudioOnly = [bool]$ui.Audio.IsChecked; Playlist = [bool]$ui.Playlist.IsChecked
           BarLimit = (Get-Limit); AtOnce = (Get-AtOnce); Subtitles = [bool]$ui.Subs.IsChecked; SkipDuplicates = [bool]$ui.Skip.IsChecked; Theme = $script:theme }
    }

    # ---- Opening files and folders (avoids Start-Process, which trips over [ ] in file names) ----
    function Open-Path([string]$path, [string]$arguments = '') {
        $i = New-Object Diagnostics.ProcessStartInfo($path); $i.Arguments = $arguments; $i.UseShellExecute = $true
        [void][Diagnostics.Process]::Start($i)
    }
    function Show-InFolder($it) {
        if ($it.File -and (Test-Path -LiteralPath $it.File)) { Open-Path 'explorer.exe' "/select,$(Format-Arg $it.File)" }
        elseif (Test-Path -LiteralPath $it.Folder) { Open-Path 'explorer.exe' (Format-Arg $it.Folder) }
        else { Show-Problem 'That folder is not there any more.' }
    }

    # =================================================================================
    #  The list
    # =================================================================================
    function Get-Item2([int]$id) { foreach ($i in $script:items) { if ($i.Id -eq $id) { return $i } } }
    function Update-Header {
        $n = $script:items.Count
        if ($n) { $ui.ListTitle.Text = "Your list ($n)" } else { $ui.ListTitle.Text = 'Your list' }
        $ui.Counts.Text = Get-CountText @($script:items | ForEach-Object { $_.State })
        Set-Shown $ui.Empty ($n -eq 0); Set-Shown $ui.SaveJob ($n -gt 0)
        $bad = @($script:items | Where-Object { $_.State -eq 'Failed' -or $_.State -eq 'Stopped' }).Count
        Set-Shown $ui.RetryAll ($bad -gt 0); $ui.RetryAll.Content = "Retry failed ($bad)"
        Set-Shown $ui.Clear (@($script:items | Where-Object { $_.State -eq 'Done' -or $_.State -eq 'Existing' }).Count -gt 0)
    }
    function Set-State($it, [string]$state, [string]$text) {
        $it.State = $state; $r = $it.Row
        $color = @{ Waiting = 'Muted'; Downloading = 'Accent'; Done = 'Good'; Existing = 'Warn'; Failed = 'Bad'; Stopped = 'Warn' }[$state]
        $r.State.Text = $text; $r.State.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, $color)
        Set-Shown $r.Bar ($state -eq 'Downloading')
        Set-Shown $r.Play ($state -eq 'Done' -and $it.File -and -not $it.IsList)
        Set-Shown $r.Show ($state -eq 'Done' -or $state -eq 'Existing')
        Set-Shown $r.Retry (@('Failed', 'Stopped', 'Existing') -contains $state)
        if ($state -eq 'Existing') { $r.Retry.Content = 'Download again' } else { $r.Retry.Content = 'Retry' }
        Set-Shown $r.Remove ($state -ne 'Downloading')
        Update-Header
    }
    function Reset-Item($it, [bool]$force) {
        $it.Force = $force; $it.Percent = 0; $it.File = ''; $it.Row.Bar.Value = 0
        $it.Row.Videos.Children.Clear(); $it.Bars = @{}; Set-Shown $it.Row.Videos $false
        Set-State $it 'Waiting' 'Waiting'
        if ($script:running -and -not $script:run.Contains($it.Id)) { [void]$script:run.Add($it.Id) }
    }
    function Add-Link([string]$link) {
        foreach ($i in $script:items) { if ($i.Url -ceq $link) { return $false } }     # already in the list
        $script:nextId++
        $root = [Windows.Markup.XamlReader]::Parse($RowXaml); $row = @{ Root = $root }
        foreach ($m in [regex]::Matches($RowXaml, 'x:Name="(\w+)"')) { $row[$m.Groups[1].Value] = $root.FindName($m.Groups[1].Value) }
        $it = @{ Id = $script:nextId; Url = $link; Row = $row; State = 'Waiting'; Percent = 0; File = ''; Folder = ''; Force = $false; IsList = $false; NeedPreview = $true; Bars = @{} }
        $row.Title.Text = $link; $row.Sub.Text = 'Looking up the title...'; $root.ToolTip = $link
        foreach ($b in 'Play', 'Show', 'Retry', 'Remove') { $row[$b].Tag = $it.Id }
        $row.Play.Add_Click({ param($s, $e) Invoke-Safe {
            $i = Get-Item2 $s.Tag
            if (Test-Path -LiteralPath $i.File) { Open-Path $i.File } else { Show-Problem 'That file has been moved or deleted.' } } })
        $row.Show.Add_Click({ param($s, $e) Invoke-Safe { Show-InFolder (Get-Item2 $s.Tag) } })
        $row.Retry.Add_Click({ param($s, $e) Invoke-Safe {
            $i = Get-Item2 $s.Tag; Reset-Item $i ($i.State -eq 'Existing'); Start-Queue } })
        $row.Remove.Add_Click({ param($s, $e) Invoke-Safe {
            $i = Get-Item2 $s.Tag; $ui.List.Children.Remove($i.Row.Root); $script:items.Remove($i); $script:run.Remove($i.Id); Update-Header } })
        [void]$ui.List.Children.Add($root); [void]$script:items.Add($it)
        Set-State $it 'Waiting' 'Waiting'
        if ($script:running) { [void]$script:run.Add($it.Id) }
        return $true
    }
    # ---- Jobs: the list and its choices, saved as a text file ----
    function Get-JobText {
        $list = @(foreach ($i in $script:items) {
            $t = $i.Row.Title.Text; if ($t -eq $i.Url) { $t = '' }
            @{ Url = $i.Url; Title = $t; State = $i.State; Folder = $i.Folder; File = $i.File; IsList = $i.IsList }
        })
        return ConvertTo-Job (Get-Choices) $list
    }
    function Write-Job([string]$path, [string]$text) {
        # Written next to the old file first, so a full disk can never destroy an earlier save.
        # The UTF-8 mark at the start makes Notepad show accented letters correctly.
        $part = "$path.new"; [IO.File]::WriteAllText($part, $text, (New-Object Text.UTF8Encoding($true)))
        if ([IO.File]::ReadAllText($part) -cne $text) { throw 'The job did not save correctly.' }
        if ([IO.File]::Exists($path)) { [IO.File]::Delete($path) }
        [IO.File]::Move($part, $path)
    }
    function Open-Job([string]$path) {
        if ((Get-Item -LiteralPath $path).Length -gt 5MB) { throw 'That file is too big to be a job file.' }
        $job = ConvertFrom-Job ([IO.File]::ReadAllText($path)) (Get-Choices); $s = $job.Settings
        if (-not $job.Items.Count) { throw 'There are no web links in that file.' }
        $ui.Folder.Text = $s.Folder; $ui.Quality.SelectedItem = $s.Quality; $ui.AtOnce.Text = [string]$s.AtOnce
        $ui.Audio.IsChecked = $s.AudioOnly; $ui.Playlist.IsChecked = $s.Playlist; $ui.Subs.IsChecked = $s.Subtitles; $ui.Skip.IsChecked = $s.SkipDuplicates
        $ui.Quality.IsEnabled = -not $s.AudioOnly; $ui.Subs.IsEnabled = -not $s.AudioOnly
        $new = 0
        foreach ($i in $job.Items) {
            if (-not (Add-Link $i.Url)) { continue }          # already in the list
            $new++; $it = $script:items[$script:items.Count - 1]
            $it.Folder = $i.Folder; $it.File = $i.File; $it.IsList = $i.IsList
            if ($i.Title) { $it.Row.Title.Text = $i.Title }
            if ($i.State -eq 'Done') { $it.NeedPreview = $false; $it.Row.Sub.Text = ([uri]$i.Url).Host; Set-State $it 'Done' 'Saved' }
        }
        $text = "Job loaded: $new added"; $old = $job.Items.Count - $new; if ($old) { $text += ", $old already in the list" }
        Write-Log "$text ($path)"; Set-Status "$text. Click Download when you are ready."
        if ($job.Notes.Count) { Show-Problem ("The job was loaded, but some lines need a look:`n`n" + ((@($job.Notes) | Select-Object -First 12) -join "`n")) }
    }
    # The list is also saved by itself every few seconds, so it can be continued after closing, a crash or a restart
    function Save-LastJob {
        $text = Get-JobText; if ($text -ceq $script:lastJobText) { return }
        Write-Job $LastJob $text; $script:lastJobText = $text
    }
    # At launch: offer to continue the last list when something in it was not finished
    function Resume-LastJob {
        if (-not (Test-Path $LastJob)) { return }
        $job = ConvertFrom-Job ([IO.File]::ReadAllText($LastJob)) (Get-Choices)
        $wait = @($job.Items | Where-Object { $_.State -eq 'Waiting' }).Count; $done = $job.Items.Count - $wait
        if (-not $wait) { return }
        $dlg = [Windows.Markup.XamlReader]::Parse($ResumeXaml)
        $dlg.Resources.MergedDictionaries.Add($win.Resources); $dlg.Owner = $win
        $text = "1 link was not finished"; if ($wait -gt 1) { $text = "$wait links were not finished" }; if ($done) { $text += ", and $done already done" }
        $dlg.FindName('Info').Text = "$text."
        $dlg.FindName('Continue').Add_Click({ param($s, $e) [Windows.Window]::GetWindow($s).DialogResult = $true })
        $dlg.FindName('Fresh').Add_Click({ param($s, $e) $w = [Windows.Window]::GetWindow($s); $w.Tag = 'fresh'; $w.DialogResult = $false })
        [void]$dlg.ShowDialog()
        if ($dlg.Tag -eq 'fresh') {
            Copy-Item -LiteralPath $LastJob -Destination $PreviousJob -Force      # kept once more, in case of a wrong click
            Write-Log 'Started fresh. The old list is in previous-job.txt'; return
        }
        Open-Job $LastJob
    }
    # Adds every link found in some text. Returns $false when there was no link in it.
    function Add-Text([string]$text) {
        $links = @(Find-Links $text)
        if (-not $links.Count) { return $false }
        $new = 0; foreach ($l in $links) { if (Add-Link $l) { $new++ } }
        if (-not $new) { Set-Status 'That link is already in the list.' 'Warn' }
        elseif (-not $script:running) { Set-Status "Added $new. Click Download when you are ready." }
        $ui.Scroll.ScrollToEnd()
        return $true
    }

    # =================================================================================
    #  First-time setup: runs in the background so the window never freezes
    # =================================================================================
    $SetupScript = {
        param($sync, $Tools)
        $ErrorActionPreference = 'Stop'
        try {
            Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            $need = @(
                @{ Exe = @('yt-dlp.exe'); Test = '--version'; Url = 'https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe' },
                @{ Exe = @('ffmpeg.exe', 'ffprobe.exe'); Test = '-version'; Url = 'https://github.com/yt-dlp/FFmpeg-Builds/releases/latest/download/ffmpeg-master-latest-win64-gpl.zip' },
                @{ Exe = @('deno.exe'); Test = '--version'; Url = 'https://github.com/denoland/deno/releases/latest/download/deno-x86_64-pc-windows-msvc.zip' })
            foreach ($n in $need) {
                if (-not @($n.Exe | Where-Object { -not (Test-Path (Join-Path $Tools $_)) }).Count) { continue }   # already installed
                $name = $n.Exe[0]; $tmp = Join-Path $Tools 'download.tmp'
                $sync.Text = "First-time setup: downloading $name"; $sync.Percent = 0
                $req = [Net.HttpWebRequest]::Create($n.Url); $req.UserAgent = 'DiavunoVideoDownloader'; $req.Timeout = 30000; $req.ReadWriteTimeout = 60000
                $res = $req.GetResponse(); $total = $res.ContentLength; $in = $res.GetResponseStream(); $out = [IO.File]::Create($tmp)
                try {
                    $buf = New-Object byte[] 262144; $got = 0L
                    while (($k = $in.Read($buf, 0, $buf.Length)) -gt 0) {
                        $out.Write($buf, 0, $k); $got += $k
                        if ($total -gt 0) { $sync.Percent = [int]($got * 100 / $total) }
                        if ($sync.Cancel) { throw 'Setup was cancelled.' }
                    }
                } finally { $out.Close(); $in.Close(); $res.Close() }
                if ($total -gt 0 -and $got -ne $total) { throw "The download of $name was cut short. Check the internet connection." }
                $sync.Text = "First-time setup: installing $name"
                # Files get their final name only when complete, so a crash can never leave half a program behind
                if ($n.Url.EndsWith('.zip')) {
                    $zip = [IO.Compression.ZipFile]::OpenRead($tmp)
                    try {
                        foreach ($x in $n.Exe) {
                            $entry = @($zip.Entries | Where-Object { $_.Name -eq $x })[0]
                            if (-not $entry) { throw "$x was not inside the downloaded file." }
                            $part = Join-Path $Tools "$x.new"
                            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $part, $true)
                            Move-Item -Force $part (Join-Path $Tools $x)
                        }
                    } finally { $zip.Dispose() }
                    Remove-Item -Force $tmp
                } else { Move-Item -Force $tmp (Join-Path $Tools $name) }
                # Health check: each program must really start
                foreach ($x in $n.Exe) {
                    $p = New-Object Diagnostics.Process
                    $p.StartInfo.FileName = Join-Path $Tools $x; $p.StartInfo.Arguments = $n.Test
                    $p.StartInfo.UseShellExecute = $false; $p.StartInfo.CreateNoWindow = $true; $p.StartInfo.RedirectStandardOutput = $true
                    [void]$p.Start(); [void]$p.StandardOutput.ReadToEnd(); $p.WaitForExit()
                    if ($p.ExitCode -ne 0) { Remove-Item -Force (Join-Path $Tools $x); throw "$x was downloaded but does not run (code $($p.ExitCode)). Antivirus may be blocking it." }
                }
            }
        } catch { $sync.Error = [string]$_ }
        $sync.Done = $true
    }
    function Test-Tools { foreach ($x in 'yt-dlp.exe', 'ffmpeg.exe', 'ffprobe.exe', 'deno.exe') { if (-not (Test-Path (Join-Path $Tools $x))) { return $false } }; return $true }
    function Start-Setup {
        if ($script:setup) { return }
        $sync = [hashtable]::Synchronized(@{ Text = 'First-time setup'; Percent = 0; Done = $false; Error = ''; Cancel = $false })
        $ps = [PowerShell]::Create(); [void]$ps.AddScript($SetupScript.ToString()).AddArgument($sync).AddArgument($Tools)
        $script:setup = @{ Sync = $sync; Shell = $ps; Handle = $ps.BeginInvoke() }
        Write-Log 'Setup started'
    }

    # ---- Starting yt-dlp ----
    function Start-Yt([string[]]$arguments, [string]$out, [string]$err) {
        $line = ($arguments | ForEach-Object { Format-Arg $_ }) -join ' '
        $p = Start-Process $Yt -ArgumentList $line -NoNewWindow -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
        $null = $p.Handle      # needed so the exit code can be read later
        return $p
    }
    function Stop-Yt($p) { if ($p -and -not $p.HasExited) { & taskkill.exe /T /F /PID $p.Id | Out-Null } }
    function Read-Text([string]$path) {
        if (-not (Test-Path $path)) { return '' }
        $fs = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
        try { return (New-Object IO.StreamReader($fs, [Text.Encoding]::UTF8)).ReadToEnd() } finally { $fs.Close() }
    }

    # ---- yt-dlp updates: by itself once a day, or when the button is clicked ----
    function Show-Version { if (Test-Path $Yt) { $v = (Get-Item $Yt).VersionInfo.FileVersion; if ($v) { $ui.Update.Content = "Update yt-dlp ($v)" } } }
    function Start-Update([bool]$manual) {
        $script:manualUpdate = $manual; $ui.Update.IsEnabled = $false
        if (-not $script:running) { Set-Status 'Checking for a newer yt-dlp...' }
        $script:updater = Start-Yt @('-U') (Join-Path $Tools 'update.log') (Join-Path $Tools 'update-errors.log')
    }
    function Complete-Update {
        $code = $script:updater.ExitCode; $script:updater = $null; $ui.Update.IsEnabled = $true
        $e = (Read-Text (Join-Path $Tools 'update-errors.log')).Trim(); $o = (Read-Text (Join-Path $Tools 'update.log')).Trim()
        foreach ($l in ("$o`n$e" -split "`r?`n")) { if ($l) { $script:activity.Add($l) } }
        Write-Log "Update finished, code $code. $e"
        Show-Version
        if ($code -eq 0) {
            [IO.File]::WriteAllText($UpdateStamp, (Get-Date -Format 'yyyy-MM-dd'))
            $t = 'yt-dlp is up to date.'; if ($o -match 'Updated yt-dlp to') { $t = 'yt-dlp was updated to the newest version.' }
            if (-not $script:running) { Set-Status $t }
        } else {
            if (-not $script:running) { Set-Status 'Could not check for a newer yt-dlp. Downloads may still work.' 'Warn' }
            if ($script:manualUpdate) { Show-Problem "yt-dlp could not be updated.`n`n$e" }
        }
    }

    # =================================================================================
    #  Previews: title, length and picture
    # =================================================================================
    function Start-Preview {
        $it = $script:items | Where-Object { $_.NeedPreview -and $_.State -eq 'Waiting' } | Select-Object -First 1
        if (-not $it) { return }
        $it.NeedPreview = $false; $script:peekItem = $it
        $script:peek = Start-Yt (Get-PreviewArgs ([bool]$ui.Playlist.IsChecked) $it.Url $Thumbs "$($it.Id)") (Join-Path $Tools 'preview.log') (Join-Path $Tools 'preview-errors.log')
    }
    function Complete-Preview {
        $it = $script:peekItem; $script:peek = $null; $script:peekItem = $null
        $m = [regex]::Match((Read-Text (Join-Path $Tools 'preview.log')), '(?m)^@I\|(.+?)\r?$')
        if (-not $m.Success) {
            $e = Read-Text (Join-Path $Tools 'preview-errors.log')
            $it.Row.Sub.Text = "No preview: $(Get-FriendlyError $e)"
            if ($e) { $script:activity.Add($e.Trim()) }
            return      # the download is still tried, and reports its own result
        }
        $j = $m.Groups[1].Value | ConvertFrom-Json
        $title = $j.title; $parts = @(); if ($j.uploader) { $parts += $j.uploader }
        $it.IsList = [bool]($ui.Playlist.IsChecked -and $j.playlist_title)
        if ($it.IsList) { $title = $j.playlist_title; if ($j.playlist_count) { $parts += "Playlist, $($j.playlist_count) videos" } else { $parts += 'Playlist' } }
        if ($j.live_status -eq 'is_live') { $parts += 'LIVE now: this download would run until the stream ends' }
        if ($title) { $it.Row.Title.Text = $title }
        if (-not $parts.Count) { $parts = @(([uri]$it.Url).Host) }
        $it.Row.Sub.Text = $parts -join '  -  '
        $len = Format-Length $j.duration
        $it.Row.Length.Text = $len; Set-Shown $it.Row.LengthBox ($len -and -not $it.IsList)
        $pic = Get-ChildItem -LiteralPath $Thumbs -Filter "$($it.Id).*" | Select-Object -First 1
        if ($pic) {
            try {
                $bmp = New-Object Windows.Media.Imaging.BitmapImage; $bmp.BeginInit()
                $bmp.CacheOption = 'OnLoad'; $bmp.DecodePixelWidth = 280; $bmp.UriSource = [uri]$pic.FullName; $bmp.EndInit()
                $br = New-Object Windows.Media.ImageBrush($bmp); $br.Stretch = 'UniformToFill'
                $it.Row.Thumb.Background = $br; Set-Shown $it.Row.NoThumb $false
            } catch { Write-Log "Picture for $($it.Url) could not be shown: $_" }
        }
    }

    # =================================================================================
    #  Downloads, one link after another
    # =================================================================================
    function Start-Queue {
        if ($script:running) { return }        # already going: new links are picked up by themselves
        if (-not (Test-Tools)) {               # setup is needed first; waiting links start by themselves afterwards
            $script:toolsReady = $false; Start-Setup
            if (-not $script:items.Count) { return }
        }
        $c = Get-Choices
        # Nothing new in the list: Download carries on with whatever was stopped
        if (-not @($script:items | Where-Object { $_.State -eq 'Waiting' }).Count) {
            foreach ($i in @($script:items | Where-Object { $_.State -eq 'Stopped' })) { Reset-Item $i $i.Force }
        }
        if (-not @($script:items | Where-Object { $_.State -eq 'Waiting' }).Count) { Show-Problem 'There is nothing waiting to download. Copy a video link, then click Paste.'; return }
        if (-not $c.Folder) { Show-Problem 'Choose a folder to save to.'; return }
        if (-not (Test-Path -LiteralPath $c.Folder -PathType Container)) {
            if ([Windows.MessageBox]::Show($win, "This folder does not exist:`n$($c.Folder)`n`nCreate it?", 'Video Downloader', 'YesNo', 'Question') -ne 'Yes') { return }
            [void][IO.Directory]::CreateDirectory($c.Folder)
        }
        $script:run.Clear(); foreach ($i in $script:items) { if ($i.State -eq 'Waiting') { [void]$script:run.Add($i.Id) } }
        $script:running = $true; $ui.Go.IsEnabled = $false; $ui.Stop.IsEnabled = $true
        $ui.FileBar.Value = 0; $ui.TotalBar.Value = 0; $ui.FilePct.Text = '0%'; $ui.TotalPct.Text = '0%'
        Set-Status 'Starting...'
    }
    function Start-Next {
        $it = $script:items | Where-Object { $_.State -eq 'Waiting' } | Select-Object -First 1
        if (-not $it) { return }
        $c = Get-Choices      # uses whatever is selected at the moment this link starts
        $j = @{ Item = $it; Proc = $null; Prog = (New-Progress); Pos = 0; Out = (Join-Path $Logs "$($it.Id)-output.log"); Err = (Join-Path $Logs "$($it.Id)-errors.log") }
        $script:busy = $j
        Remove-Item $j.Out, $j.Err -Force -ErrorAction SilentlyContinue
        $it.Folder = $c.Folder; $it.NeedPreview = $false; $it.IsList = $c.Playlist
        # MP3s and videos are remembered separately, so having one does not block the other
        $archive = ''
        if ($c.SkipDuplicates) { $kind = 'video'; if ($c.AudioOnly) { $kind = 'audio' }; $archive = Join-Path $Tools "downloaded-$kind.txt" }
        Write-Log "Start: $($it.Url) quality=$($c.Quality) audio=$($c.AudioOnly) playlist=$($c.Playlist) folder=$($c.Folder)"
        $script:activity.Add("--- $($it.Url)")
        $j.Proc = Start-Yt (Get-YtArgs $c $it.Url $archive $it.Force) $j.Out $j.Err
        [void]$script:jobs.Add($j)
        Set-State $it 'Downloading' 'Starting...'
        $script:busy = $null
    }
    # Reads only what yt-dlp has written since last time
    function Read-NewLines($j, [bool]$last) {
        if (-not (Test-Path $j.Out)) { return }
        $fs = [IO.File]::Open($j.Out, 'Open', 'Read', 'ReadWrite')
        try {
            [void]$fs.Seek($j.Pos, 'Begin')
            $buf = New-Object byte[] ($fs.Length - $j.Pos)
            $n = $fs.Read($buf, 0, $buf.Length)
        } finally { $fs.Close() }
        # Stop at the last complete line, so a letter such as an accented e is never cut in half
        if (-not $last) { while ($n -gt 0 -and $buf[$n - 1] -ne 10) { $n-- } }
        $j.Pos += $n
        if ($n) { [Text.Encoding]::UTF8.GetString($buf, 0, $n) -split "`r?`n" }
    }
    function Show-Progress($j, [bool]$last) {
        $it = $j.Item; $p = $j.Prog; $r = $it.Row
        foreach ($line in @(Read-NewLines $j $last)) {
            if (-not $line) { continue }
            Update-Progress $p $line
            if ($line -notmatch '^@') { $script:activity.Add($line) }
        }
        $it.Percent = Get-TotalPercent $p; $it.File = $p.LastFile; $r.Bar.Value = $it.Percent
        if ($p.Index -and $p.Videos[$p.Index]) {
            $v = $p.Videos[$p.Index]; $text = "Downloading, $($it.Percent)%"
            if ($p.Count -gt 1) { $text = "Video $($p.Index) of $($p.Count): $($v.Title)" }
            elseif ($v.Percent -ge 99) { $text = 'Finishing up: joining and tagging the file' }
            # With several downloads running, each line shows its own speed and time left
            if ($script:jobs.Count -gt 1 -and $v.Percent -lt 99) { foreach ($x in $p.Speed, $(if ($p.Eta) { "$($p.Eta) left" })) { if ($x) { $text += "   $x" } } }
            $r.State.Text = $text
            if ($p.Count -le 1 -and $r.Title.Text -eq $it.Url) { $r.Title.Text = $v.Title }
        }
        # Playlists: one bar per video, only for 2..limit videos
        if ($p.Count -gt 1 -and $p.Count -le (Get-Limit) -and $it.Bars.Count -eq 0) {
            foreach ($n in 1..$p.Count) {
                $g = New-Object Windows.Controls.Grid; $g.Margin = '0,3,0,3'
                foreach ($w in '1*', '260') { $cd = New-Object Windows.Controls.ColumnDefinition; $cd.Width = (New-Object Windows.GridLengthConverter).ConvertFromString($w); $g.ColumnDefinitions.Add($cd) }
                $t = New-Object Windows.Controls.TextBlock; $t.Text = "$n. Waiting"; $t.FontSize = 12.5; $t.TextTrimming = 'CharacterEllipsis'; $t.Margin = '0,0,14,0'
                $b = New-Object Windows.Controls.ProgressBar; $b.Height = 6; [Windows.Controls.Grid]::SetColumn($b, 1)
                [void]$g.Children.Add($t); [void]$g.Children.Add($b); [void]$r.Videos.Children.Add($g); $it.Bars[$n] = @($t, $b)
            }
            Set-Shown $r.Videos $true
        }
        foreach ($n in @($it.Bars.Keys)) {
            $v = $p.Videos[$n]; $t = $it.Bars[$n][0]
            if ($v) { $t.Text = "$n. $($v.Title)"; $it.Bars[$n][1].Value = $v.Percent }
            # a video that was passed over without finishing
            if (($last -or $n -lt $p.Index) -and (-not $v -or -not $v.Done)) {
                $t.Text = "$n. FAILED or skipped"; $t.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'Bad')
            }
        }
    }
    # The box at the bottom: one download shows its details, several show their average and combined speed
    function Show-Summary {
        $n = $script:jobs.Count; if (-not $n) { return }
        $file = 0; $bytes = 0.0
        foreach ($j in $script:jobs) { $file += $j.Prog.File; $bytes += Get-SpeedBytes $j.Prog.Speed }
        $file = [int][Math]::Floor($file / $n)
        $ui.FileBar.Value = $file; $ui.FilePct.Text = "$file%"
        if ($n -eq 1) {
            $p = $script:jobs[0].Prog; $ui.FileLabel.Text = 'Current file'
            $speed = @(); if ($p.Speed) { $speed += $p.Speed }; if ($p.Eta) { $speed += "$($p.Eta) left" }
            $ui.Speed.Text = $speed -join '   '
            if ($p.Index -and $p.Videos[$p.Index]) { Set-Status "Downloading: $($p.Videos[$p.Index].Title)" }
        } else {
            $ui.FileLabel.Text = 'Current files'; $ui.Speed.Text = ''
            if ($bytes -gt 0) { $ui.Speed.Text = "$(Format-Speed $bytes) in total" }
            $wait = @($script:items | Where-Object { $_.State -eq 'Waiting' }).Count
            $text = "Downloading $n at the same time"; if ($wait) { $text += ", $wait waiting" }
            Set-Status $text
        }
    }
    function Show-Total {
        if (-not $script:run.Count) { return }
        $sum = 0
        foreach ($id in $script:run) {
            $i = Get-Item2 $id
            if ($i -and $i.State -eq 'Downloading') { $sum += $i.Percent } elseif (-not $i -or $i.State -ne 'Waiting') { $sum += 100 }
        }
        $t = [int][Math]::Floor($sum / $script:run.Count)
        $ui.TotalBar.Value = $t; $ui.TotalPct.Text = "$t%"
        $win.TaskbarItemInfo.ProgressState = 'Normal'; $win.TaskbarItemInfo.ProgressValue = $t / 100
    }
    function Complete-Item($j) {
        $it = $j.Item; $code = $j.Proc.ExitCode
        $err = Read-Text $j.Err
        foreach ($l in ($err -split "`r?`n")) { if ($l) { $script:activity.Add($l) } }
        $script:jobs.Remove($j); $ui.Speed.Text = ''
        $o = Get-Outcome $j.Prog $code $err
        $it.IsList = $j.Prog.Count -gt 1      # a single video keeps its Play button even with Whole playlist ticked
        Set-State $it $o.State $o.Message
        Write-Log "$($o.State): $($it.Url) code=$code $($o.Message)"
        if ($err -match '(?m)^ERROR') { Write-Log "yt-dlp said: $($err.Trim())" }
    }
    function Complete-Queue {
        $script:running = $false; $ui.Go.IsEnabled = $true; $ui.Stop.IsEnabled = $false; $ui.Speed.Text = ''; $ui.FileLabel.Text = 'Current file'
        $all = @($script:run | ForEach-Object { Get-Item2 $_ } | Where-Object { $_ })
        $ok = @($all | Where-Object { $_.State -eq 'Done' }).Count; $old = @($all | Where-Object { $_.State -eq 'Existing' }).Count
        $bad = @($all | Where-Object { $_.State -eq 'Failed' }).Count
        $parts = @(); if ($ok) { $parts += "$ok finished" }; if ($old) { $parts += "$old already downloaded" }; if ($bad) { $parts += "$bad failed" }
        $text = ($parts -join ', ') + '.'
        if ($bad) {
            Set-Status "$text The reason is shown in the list." 'Bad'; $win.TaskbarItemInfo.ProgressState = 'Error'
            Send-Notification 'Some downloads failed' $text
        } else {
            Set-Status $text 'Good'; $win.TaskbarItemInfo.ProgressState = 'None'
            $ui.FileBar.Value = 100; $ui.FilePct.Text = '100%'
            Send-Notification 'Downloads finished' $text
        }
        $ui.TotalBar.Value = 100; $ui.TotalPct.Text = '100%'
    }
    function Stop-Queue([string]$why) {
        $script:running = $false
        foreach ($j in @($script:jobs)) { Stop-Yt $j.Proc; Set-State $j.Item 'Stopped' 'Stopped. It will continue where it left off.' }
        $script:jobs.Clear(); $ui.FileLabel.Text = 'Current file'
        $ui.Go.IsEnabled = $true; $ui.Stop.IsEnabled = $false; $ui.Speed.Text = ''; $win.TaskbarItemInfo.ProgressState = 'None'
        Write-Log "Stopped. $why"
    }

    # ---- The heartbeat: runs about twice a second and moves everything along ----
    function Step-Program {
        if ($script:setup) {
            $s = $script:setup.Sync; Set-Status $s.Text; $ui.FileBar.Value = $s.Percent; $ui.FilePct.Text = "$($s.Percent)%"
            if (-not $s.Done) { return }
            $script:setup.Shell.Dispose(); $script:setup = $null; $ui.FileBar.Value = 0; $ui.FilePct.Text = '0%'
            if ($s.Error) {
                Set-Status 'Setup did not finish. Click Download to try again.' 'Bad'
                if ($script:running) { Stop-Queue 'Setup failed.' }
                Show-Problem "Setup failed: $($s.Error)`n`nCheck the internet connection, then click Download to try again."
                return
            }
            [IO.File]::WriteAllText($UpdateStamp, (Get-Date -Format 'yyyy-MM-dd'))     # just installed, so it is current
            Write-Log 'Setup finished'; Show-Version; Set-Status 'Setup finished. Ready.'
        }
        if (-not $script:toolsReady) { $script:toolsReady = Test-Tools; if (-not $script:toolsReady) { return } }
        if ($script:updater) { if ($script:updater.HasExited) { Complete-Update } else { return } }     # yt-dlp cannot be used while it is being replaced

        if ($script:peek -and $script:peek.HasExited) { Complete-Preview }
        if (-not $script:peek) { Start-Preview }

        if ($script:running) {
            foreach ($j in @($script:jobs)) {
                $script:busy = $j
                $done = $j.Proc.HasExited          # check first, so the last lines are not missed
                Show-Progress $j $done
                if ($done) { Complete-Item $j }
            }
            $script:busy = $null
            # Start one more per heartbeat until enough are running, so sites are not hit all at once
            if ($script:jobs.Count -lt (Get-AtOnce)) { Start-Next }
            if ($script:jobs.Count) { Show-Summary; Show-Total } else { Complete-Queue }
        }
        # Every few seconds, remember the list
        $script:beats++; if ($script:beats % 7 -eq 0) { Save-LastJob }
        # The details box
        while ($script:activity.Count -gt 200) { $script:activity.RemoveAt(0) }
        if ($ui.DetailsPanel.Visibility -eq 'Visible') {
            $text = $script:activity -join "`r`n"
            if ($ui.Details.Text -cne $text) { $ui.Details.Text = $text; $ui.Details.ScrollToEnd() }
        }
    }
    $timer = New-Object Windows.Threading.DispatcherTimer; $timer.Interval = [TimeSpan]::FromMilliseconds(450)
    $timer.Add_Tick({
        if ($script:inTick -or $script:closing) { return }       # a message box is open, or the window is closing
        $script:inTick = $true
        try { Step-Program }
        catch {
            $why = "$_"; Write-Log "ERROR: $why $($_.ScriptStackTrace)"
            if ($script:busy) {      # blame the link that had the problem; the others are only stopped
                Stop-Yt $script:busy.Proc; $script:jobs.Remove($script:busy); Set-State $script:busy.Item 'Failed' $why; $script:busy = $null
            }
            if ($script:running) { Stop-Queue $why }
            Set-Status "Stopped because of a problem: $why" 'Bad'; Show-Problem "Stopped because of a problem: $why"
        }
        finally { $script:inTick = $false }
    })

    # =================================================================================
    #  Buttons
    # =================================================================================
    $ui.Paste.Add_Click({ Invoke-Safe {
        if (-not (Add-Text ([Windows.Clipboard]::GetText()))) { Show-Problem 'There is no web link on the clipboard. Copy the video link first, then click Paste.' } } })
    function Add-Typed {
        $t = $ui.Url.Text.Trim(); if (-not $t) { return $true }
        if (-not (Add-Text $t)) { Show-Problem 'That is not a web link. It should start with http:// or https://'; return $false }
        $ui.Url.Text = ''; return $true
    }
    $ui.AddLink.Add_Click({ Invoke-Safe { [void](Add-Typed) } })
    $ui.Url.Add_KeyDown({ param($s, $e) if ($e.Key -eq 'Return') { $e.Handled = $true; Invoke-Safe { [void](Add-Typed) } } })
    $ui.Url.Add_TextChanged({ Set-Shown $ui.Hint ($ui.Url.Text -eq '') })
    $ui.Go.Add_Click({ Invoke-Safe { if (Add-Typed) { Start-Queue } } })
    $ui.Stop.Add_Click({ Invoke-Safe { Stop-Queue 'Stop button'; Set-Status 'Stopped. Click Download to continue.' 'Warn' } })
    $ui.Browse.Add_Click({ Invoke-Safe {
        $d = New-Object Windows.Forms.FolderBrowserDialog; $d.SelectedPath = $ui.Folder.Text
        if ($d.ShowDialog() -eq 'OK') { $ui.Folder.Text = $d.SelectedPath } } })
    $ui.OpenFolder.Add_Click({ Invoke-Safe {
        if (Test-Path -LiteralPath $ui.Folder.Text) { Open-Path 'explorer.exe' (Format-Arg $ui.Folder.Text) } else { Show-Problem 'That folder does not exist yet.' } } })
    $ui.Audio.Add_Click({ $on = -not $ui.Audio.IsChecked; $ui.Quality.IsEnabled = $on; $ui.Subs.IsEnabled = $on })
    $ui.Playlist.Add_Click({ foreach ($i in $script:items) { if ($i.State -eq 'Waiting') { $i.NeedPreview = $true } } })     # one video or all: look it up again
    $ui.Less.Add_Click({ $ui.Limit.Text = [string][Math]::Max(0, (Get-Limit) - 1) })
    $ui.More.Add_Click({ $ui.Limit.Text = [string][Math]::Min(50, (Get-Limit) + 1) })
    $ui.Fewer.Add_Click({ $ui.AtOnce.Text = [string][Math]::Max(1, (Get-AtOnce) - 1) })
    $ui.Extra.Add_Click({ $ui.AtOnce.Text = [string][Math]::Min($MaxAtOnce, (Get-AtOnce) + 1) })
    $ui.AtOnce.Add_LostFocus({ $ui.AtOnce.Text = [string](Get-AtOnce) })
    $ui.Limit.Add_LostFocus({ $ui.Limit.Text = [string](Get-Limit) })
    $ui.Save.Add_Click({ Invoke-Safe { Save-Settings $env:SELF (Get-Choices); Write-Log 'Defaults saved'; Set-Status 'Defaults saved.' 'Good' } })
    $ui.Theme.Add_SelectionChanged({ Invoke-Safe { if ($ui.Theme.SelectedItem) { Set-Theme $ThemeNames[[string]$ui.Theme.SelectedItem] } } })
    # If Windows switches between light and dark, System follows as soon as this window is used again
    $win.Add_Activated({ if ($script:theme -eq 'Auto') { Set-Theme 'Auto' } })
    $ui.Update.Add_Click({ Invoke-Safe {
        if ($script:setup -or -not $script:toolsReady) { Show-Problem 'Setup has not finished yet.' }
        elseif ($script:peek -or $script:running) { Show-Problem 'Wait until downloads and previews are finished, then update.' }
        else { Start-Update $true } } })
    $ui.RetryAll.Add_Click({ Invoke-Safe {
        foreach ($i in @($script:items | Where-Object { $_.State -eq 'Failed' -or $_.State -eq 'Stopped' })) { Reset-Item $i $i.Force }
        Start-Queue } })
    $ui.Clear.Add_Click({ Invoke-Safe {
        foreach ($i in @($script:items | Where-Object { $_.State -eq 'Done' -or $_.State -eq 'Existing' })) { $ui.List.Children.Remove($i.Row.Root); $script:items.Remove($i) }
        Update-Header } })
    # ---- Save and load a job ----
    $JobFilter = 'Text files (*.txt)|*.txt|All files (*.*)|*.*'
    $ui.SaveJob.Add_Click({ Invoke-Safe {
        $d = New-Object Microsoft.Win32.SaveFileDialog
        $d.Title = 'Save job'; $d.Filter = $JobFilter; $d.DefaultExt = '.txt'; $d.FileName = "Video job $(Get-Date -Format 'yyyy-MM-dd')"
        if ($d.ShowDialog($win) -ne $true) { return }
        Write-Job $d.FileName (Get-JobText)
        Write-Log "Job saved: $($d.FileName)"; Set-Status "Job saved: $([IO.Path]::GetFileName($d.FileName))" 'Good' } })
    $ui.LoadJob.Add_Click({ Invoke-Safe {
        if ($script:running) { Show-Problem 'Wait until the downloads are finished, or click Stop, before loading a job.'; return }
        $d = New-Object Microsoft.Win32.OpenFileDialog; $d.Title = 'Load job'; $d.Filter = $JobFilter
        if ($d.ShowDialog($win) -ne $true) { return }
        Open-Job $d.FileName } })
    $ui.ShowDetails.Add_Click({
        $open = $ui.DetailsPanel.Visibility -ne 'Visible'; Set-Shown $ui.DetailsPanel $open
        if ($open) { $ui.ShowDetails.Content = 'Hide details'; $ui.Details.Text = $script:activity -join "`r`n"; $win.UpdateLayout(); $ui.Details.ScrollToEnd() } else { $ui.ShowDetails.Content = 'Show details' }
    })
    $ui.Copy.Add_Click({ Invoke-Safe { if ($ui.Details.Text) { [Windows.Clipboard]::SetText($ui.Details.Text); Set-Status 'Details copied.' 'Good' } } })
    $ui.Min.Add_Click({ $win.WindowState = 'Minimized' })
    $ui.Max.Add_Click({ if ($win.WindowState -eq 'Maximized') { $win.WindowState = 'Normal' } else { $win.WindowState = 'Maximized' } })
    $ui.Close.Add_Click({ $win.Close() })
    # A maximized window hangs over the screen edge by a few pixels; this keeps everything visible
    $win.Add_StateChanged({ if ($win.WindowState -eq 'Maximized') { $ui.Root.Margin = '7' } else { $ui.Root.Margin = '0' } })

    # ---- Drag links (or saved internet shortcuts) onto the window ----
    $win.Add_PreviewDragOver({ param($s, $e)
        if ($e.Data.GetDataPresent('UnicodeText') -or $e.Data.GetDataPresent('FileDrop')) { $e.Effects = 'Copy, Link' } else { $e.Effects = 'None' }
        $e.Handled = $true })
    $win.Add_PreviewDrop({ param($s, $e) $e.Handled = $true; Invoke-Safe {
        $t = ''
        if ($e.Data.GetDataPresent('FileDrop')) {
            $drop = @($e.Data.GetData('FileDrop'))
            if ($drop.Count -eq 1 -and $drop[0] -match '\.txt$' -and -not $script:running) { Open-Job $drop[0]; return }      # a job file
            foreach ($file in $e.Data.GetData('FileDrop')) { if ($file -match '\.(url|txt)$') { $t += "`n" + [IO.File]::ReadAllText($file) } }
        } else { $t = [string]$e.Data.GetData('UnicodeText') }
        if (-not (Add-Text $t)) { Show-Problem 'There was no web link in what you dropped.' } } })

    # ---- First-launch notice: returns $true once this Windows user has agreed ----
    function Confirm-Terms {
        if ((Read-Text $TermsFile).StartsWith("$TermsVersion ")) { return $true }
        $dlg = [Windows.Markup.XamlReader]::Parse($TermsXaml)
        $dlg.Resources.MergedDictionaries.Add($win.Resources); $dlg.Owner = $win      # same colors and buttons as the main window
        $dlg.FindName('Agree').Add_Click({ param($s, $e) [Windows.Window]::GetWindow($s).DialogResult = $true })
        if ($dlg.ShowDialog() -ne $true) { Write-Log 'Notice declined, closing'; return $false }
        [IO.File]::WriteAllText($TermsFile, "$TermsVersion accepted $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
        Write-Log "Notice accepted (version $TermsVersion)"
        return $true
    }

    # ---- Start and finish ----
    $s = Get-Settings $Defaults
    foreach ($q in $QualityChoices) { [void]$ui.Quality.Items.Add($q) }
    $ui.Quality.SelectedItem = $s.Quality; $ui.Folder.Text = $s.Folder; $ui.Limit.Text = [string]$s.BarLimit; $ui.AtOnce.Text = [string]$s.AtOnce
    $ui.Audio.IsChecked = $s.AudioOnly; $ui.Playlist.IsChecked = $s.Playlist; $ui.Subs.IsChecked = $s.Subtitles; $ui.Skip.IsChecked = $s.SkipDuplicates
    $ui.Quality.IsEnabled = -not $s.AudioOnly; $ui.Subs.IsEnabled = -not $s.AudioOnly
    foreach ($n in $ThemeNames.Keys) { [void]$ui.Theme.Items.Add($n); if ($ThemeNames[$n] -eq $s.Theme) { $ui.Theme.SelectedItem = $n } }     # also applies the colors
    foreach ($c in $ui.AtOnceLabel, $ui.AtOnceBox, $ui.AtOnceHint) { Set-Shown $c ($MaxAtOnce -gt 1) }
    Update-Header

    $win.Add_ContentRendered({ Invoke-Safe {
        Write-Log "Opened, version $AppVersion"
        if (-not (Confirm-Terms)) { $win.Close(); return }
        Resume-LastJob
        $script:ready = $true
        $script:toolsReady = Test-Tools
        if (-not $script:toolsReady) { Start-Setup }
        else {
            Show-Version
            # Video sites change often, so look for a newer yt-dlp once a day
            if ((Read-Text $UpdateStamp).Trim() -ne (Get-Date -Format 'yyyy-MM-dd')) { Start-Update $false }
        }
        $timer.Start() } })
    $win.Add_Closing({ param($s, $e)
        if ($script:running -and [Windows.MessageBox]::Show($win, 'A download is still running. Stop it and close?', 'Video Downloader', 'YesNo', 'Question') -ne 'Yes') { $e.Cancel = $true; return }
        $script:closing = $true; $timer.Stop()
        # Only once the launch questions are answered, so closing early cannot wipe the last list
        if ($script:ready) { try { Save-LastJob } catch { Write-Log "The list could not be saved: $_" } }
        foreach ($j in @($script:jobs)) { Stop-Yt $j.Proc }
        Stop-Yt $script:peek
        if ($script:setup) { $script:setup.Sync.Cancel = $true }
        if ($script:notify) { $script:notify.Dispose() }
        Write-Log 'Closed'
    })
    [void]$win.ShowDialog()
    if ($script:mutex) { $script:mutex.ReleaseMutex(); $script:mutex.Dispose() }
    exit 0
} catch {
    # Anything that stops the program ends up here: say so, write it down, and return an error code
    $why = "$_"
    try { [IO.File]::AppendAllText((Join-Path $env:LOCALAPPDATA 'DiavunoDL\app.log'), "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  FATAL: $why $($_.ScriptStackTrace)`r`n") } catch { }
    Add-Type -AssemblyName System.Windows.Forms
    [void][Windows.Forms.MessageBox]::Show($why, 'Video Downloader failed', 'OK', 'Error')
    exit 10
}
