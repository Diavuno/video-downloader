@echo off
REM Generated using Diavuno IT AI services
REM Video Downloader: a window around yt-dlp. Double-click to run.
REM "Save as defaults" stores your choices on the DEFAULTS line inside this file.
REM The next line must stay ONE line so the file can safely rewrite itself while running.
set "SELF=%~f0" & powershell -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -Command "$t=[IO.File]::ReadAllText($env:SELF); iex $t.Substring($t.LastIndexOf('#PSSTART'))" || (echo ERROR: see message above. & pause) & exit /b
#PSSTART
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$Defaults = '' #DEFAULTS
#LOGIC
# ---- Settings (stored as base64 text so any folder name is safe) ----
function Get-Settings([string]$blob) {
    $s = @{ Folder = (Join-Path $HOME 'Downloads'); Quality = 'Best available'; AudioOnly = $false; Playlist = $false; BarLimit = 5 }
    if ($blob) {
        try {
            $j = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($blob)) | ConvertFrom-Json
            foreach ($k in @($s.Keys)) { if ($null -ne $j.$k) { $s[$k] = $j.$k } }
        } catch { }   # damaged line: fall back to the built-in defaults
    }
    return $s
}
function Save-Settings([string]$path, [hashtable]$s) {
    $blob = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($s | ConvertTo-Json -Compress)))
    $text = [IO.File]::ReadAllText($path)
    $rx = New-Object Text.RegularExpressions.Regex("(?m)^\`$Defaults = '[^']*' #DEFAULTS")
    if (-not $rx.IsMatch($text)) { throw 'DEFAULTS line not found in this file.' }
    $new = $rx.Replace($text, ('$$Defaults = ''' + $blob + ''' #DEFAULTS'), 1)
    [IO.File]::WriteAllText($path, $new, (New-Object Text.UTF8Encoding($false)))
}
# ---- Turns the choices in the window into yt-dlp arguments ----
function Get-YtArgs([hashtable]$s, [string]$url) {
    $a = @('--newline', '--no-mtime', '--windows-filenames', '-P', $s.Folder, '--encoding', 'utf-8')
    # Fill in the file's Properties > Details (title, artist, date, link) and add cover art
    $a += @('--embed-metadata', '--embed-thumbnail', '--convert-thumbnails', 'jpg')
    # Machine-readable lines the window uses to draw progress bars (they start with @)
    $a += @('--no-quiet', '--progress', '--progress-delta', '0.5',
        '--print', 'before_dl:@S|%(playlist_index|1)s|%(n_entries|1)s|%(requested_formats.:.format_id|)j|%(title).80B',
        '--progress-template', 'download:@P|%(info.format_id)s|%(progress._percent_str)s',
        '--print', 'after_move:@D|%(playlist_index|1)s')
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
    }
    if ($s.Playlist) {
        $a += @('--yes-playlist', '--ignore-errors', '-o', '%(playlist_title,title)s/%(playlist_index|0)s - %(title).120B [%(id)s].%(ext)s')
    } else {
        # -I 1 also stops a pure playlist link from grabbing everything
        $a += @('--no-playlist', '-I', '1', '-o', '%(title).150B [%(id)s].%(ext)s')
    }
    return $a + @('--', $url)
}
# Windows command-line quoting (handles spaces and a trailing backslash such as D:\)
function Format-Arg([string]$x) { '"' + (($x -replace '(\\*)"', '$1$1\"') -replace '(\\+)$', '$1$1') + '"' }

# ---- Progress tracking: feed every yt-dlp output line to Update-Progress ----
function New-Progress { @{ Count = 0; Index = 0; Parts = 1; Part = 0; Format = ''; File = 0; Videos = @{} } }
function Update-Progress($p, [string]$line) {
    if ($line -match '^@S\|(\d+)\|(\d+)\|([^|]*)\|(.*)$') {          # a video is starting
        $p.Index = [int]$Matches[1]; $p.Count = [int]$Matches[2]; $title = $Matches[4]
        $p.Parts = [Math]::Max(1, [regex]::Matches($Matches[3], '"[^"]*"').Count)   # video + audio = 2 parts
        $p.Part = 0; $p.Format = ''; $p.File = 0
        $p.Videos[$p.Index] = @{ Title = $title; Percent = 0; Done = $false }
    } elseif ($line -match '^@P\|([^|]*)\|\s*([\d.]+)%') {             # download percentage
        $fmt = $Matches[1]; $pct = [Math]::Min(100.0, [double]::Parse($Matches[2], [Globalization.CultureInfo]::InvariantCulture))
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
    }
}
function Get-TotalPercent($p) {
    if ($p.Count -lt 1) { return 0 }
    $v = $p.Videos[$p.Index]; $cur = 0; if ($v) { $cur = $v.Percent }
    return [int][Math]::Min(100, [Math]::Floor((($p.Index - 1) * 100 + $cur) / $p.Count))
}
#ENDLOGIC

try {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    [Windows.Forms.Application]::EnableVisualStyles()
    $Tools = Join-Path $env:LOCALAPPDATA 'DiavunoDL'
    New-Item -ItemType Directory -Force -Path $Tools | Out-Null
    $env:PATH = "$Tools;$env:PATH"
    $OutLog = Join-Path $Tools 'output.log'
    $ErrLog = Join-Path $Tools 'errors.log'
    $script:job = $null

    # ---- Window ----
    $f = New-Object Windows.Forms.Form
    $f.Text = 'Video Downloader - Diavuno IT'; $f.ClientSize = '640,640'; $f.StartPosition = 'CenterScreen'
    $f.Font = New-Object Drawing.Font('Segoe UI', 10)
    function Add-Ctl($type, $x, $y, $w, $h, $text) {
        $c = New-Object "Windows.Forms.$type"
        $c.SetBounds($x, $y, $w, $h); $c.Text = $text; $f.Controls.Add($c); return $c
    }
    $null   = Add-Ctl Label 12 14 80 24 'Video link'
    $url    = Add-Ctl TextBox 100 12 440 26 ''
    $paste  = Add-Ctl Button 548 11 80 28 'Paste'
    $null   = Add-Ctl Label 12 52 80 24 'Save to'
    $folder = Add-Ctl TextBox 100 50 440 26 ''
    $browse = Add-Ctl Button 548 49 80 28 'Browse'
    $null   = Add-Ctl Label 12 90 80 24 'Quality'
    $qual   = Add-Ctl ComboBox 100 88 170 26 ''
    $qual.DropDownStyle = 'DropDownList'
    [void]$qual.Items.AddRange(@('Best available', '2160p (4K)', '1440p', '1080p', '720p', '480p', '360p'))
    $audio  = Add-Ctl CheckBox 290 88 150 26 'Audio only (MP3)'
    $plist  = Add-Ctl CheckBox 450 88 180 26 'Whole playlist'
    $go     = Add-Ctl Button 100 164 140 36 'Download'
    $stop   = Add-Ctl Button 248 164 90 36 'Stop'
    $save   = Add-Ctl Button 346 164 150 36 'Save as defaults'
    $open   = Add-Ctl Button 504 164 124 36 'Open folder'
    $null   = Add-Ctl Label 12 130 360 24 'Separate bar for each video when there are up to'
    $limit  = Add-Ctl NumericUpDown 376 128 60 26 ''
    $limit.Minimum = 0; $limit.Maximum = 50; $limit.Value = 1
    $null   = Add-Ctl Label 444 130 190 24 'videos (0 = never)'
    $status = Add-Ctl Label 12 210 616 24 'Ready.'
    $null   = Add-Ctl Label 12 240 90 22 'Current file'
    $fileBar = Add-Ctl ProgressBar 108 240 520 20 ''
    $null   = Add-Ctl Label 12 268 90 22 'Total'
    $totalBar = Add-Ctl ProgressBar 108 268 520 20 ''
    $rows   = Add-Ctl Panel 12 296 616 176 ''
    $rows.AutoScroll = $true
    $box    = Add-Ctl TextBox 12 480 616 148 ''
    $box.Multiline = $true; $box.ReadOnly = $true; $box.ScrollBars = 'Vertical'
    $box.Font = New-Object Drawing.Font('Consolas', 9)
    $script:bars = @{}; $script:prog = New-Progress; $script:pos = 0; $script:partial = ''
    $script:activity = New-Object Collections.Generic.List[string]

    # Reads only what yt-dlp has written since last time
    function Read-NewLines {
        if (-not (Test-Path $OutLog)) { return }
        $fs = [IO.File]::Open($OutLog, 'Open', 'Read', 'ReadWrite')
        try {
            [void]$fs.Seek($script:pos, 'Begin')
            $buf = New-Object byte[] ($fs.Length - $script:pos)
            $n = $fs.Read($buf, 0, $buf.Length); $script:pos += $n
        } finally { $fs.Close() }
        $all = $script:partial + [Text.Encoding]::UTF8.GetString($buf, 0, $n)
        $lines = $all -split "`r?`n"
        $script:partial = $lines[-1]
        if ($lines.Count -gt 1) { $lines[0..($lines.Count - 2)] }
    }
    function Show-Progress {
        foreach ($line in @(Read-NewLines)) {
            Update-Progress $script:prog $line
            if ($line -and $line -notmatch '^@') { $script:activity.Add($line) }
        }
        while ($script:activity.Count -gt 60) { $script:activity.RemoveAt(0) }
        $p = $script:prog
        $fileBar.Value = [int]$p.File; $totalBar.Value = Get-TotalPercent $p
        if ($p.Index) { $status.Text = "Video $($p.Index) of $($p.Count): $($p.Videos[$p.Index].Title)" }
        # One row per video, only for 2..limit videos
        if ($p.Count -gt 1 -and $p.Count -le $limit.Value -and $script:bars.Count -eq 0) {
            foreach ($i in 1..$p.Count) {
                $l = New-Object Windows.Forms.Label; $l.SetBounds(0, ($i - 1) * 34, 300, 30); $l.Text = "Video $i - waiting"
                $l.AutoEllipsis = $true; $l.UseMnemonic = $false
                $b = New-Object Windows.Forms.ProgressBar; $b.SetBounds(308, ($i - 1) * 34, 284, 20)
                $rows.Controls.Add($l); $rows.Controls.Add($b); $script:bars[$i] = @($l, $b)
            }
        }
        foreach ($i in @($script:bars.Keys)) {
            $v = $p.Videos[$i]; $l = $script:bars[$i][0]
            if ($v) { $l.Text = "$i. $($v.Title)"; $script:bars[$i][1].Value = $v.Percent }
            # a video that was passed over without finishing
            if ($i -lt $p.Index -and (-not $v -or -not $v.Done)) { $l.Text = "$i. FAILED or skipped" }
        }
        $err = @(Get-Content $ErrLog -Tail 8 -ErrorAction SilentlyContinue)
        $text = (@($script:activity | Select-Object -Last 30) + $err) -join "`r`n"
        if ($box.Text -ne $text) { $box.Text = $text; $box.SelectionStart = $box.TextLength; $box.ScrollToCaret() }
    }
    function Reset-Progress {
        $script:prog = New-Progress; $script:pos = 0; $script:partial = ''; $script:activity.Clear()
        $script:bars = @{}; $rows.Controls.Clear(); $rows.AutoScrollPosition = '0,0'
        $fileBar.Value = 0; $totalBar.Value = 0; $box.Text = ''
        Remove-Item $OutLog, $ErrLog -Force -ErrorAction SilentlyContinue
    }

    $s = Get-Settings $Defaults
    $folder.Text = $s.Folder; $audio.Checked = [bool]$s.AudioOnly; $plist.Checked = [bool]$s.Playlist
    $limit.Value = [Math]::Max(0, [Math]::Min(50, [int]$s.BarLimit)); $qual.SelectedItem = $s.Quality; if ($qual.SelectedIndex -lt 0) { $qual.SelectedIndex = 0 }
    $qual.Enabled = -not $audio.Checked; $stop.Enabled = $false

    function Get-Choices { @{ Folder = $folder.Text.Trim(); Quality = [string]$qual.SelectedItem; AudioOnly = $audio.Checked; Playlist = $plist.Checked; BarLimit = [int]$limit.Value } }
    function Show-Problem($m) { $status.Text = $m; [void][Windows.Forms.MessageBox]::Show($m, 'Video Downloader', 'OK', 'Error') }

    # Downloads any missing helper programs from their official GitHub releases
    function Install-Tools {
        $need = @(
            @{ Exe = 'yt-dlp.exe'; Url = 'https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe' },
            @{ Exe = 'ffmpeg.exe'; Url = 'https://github.com/yt-dlp/FFmpeg-Builds/releases/latest/download/ffmpeg-master-latest-win64-gpl.zip' },
            @{ Exe = 'deno.exe';   Url = 'https://github.com/denoland/deno/releases/latest/download/deno-x86_64-pc-windows-msvc.zip' })
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        foreach ($n in $need) {
            if (Test-Path (Join-Path $Tools $n.Exe)) { continue }
            $status.Text = "First run: downloading $($n.Exe). The window may pause for a few minutes..."; $f.Refresh()
            $tmp = Join-Path $Tools 'download.tmp'
            Invoke-WebRequest -UseBasicParsing -Uri $n.Url -OutFile $tmp
            if ($n.Url.EndsWith('.zip')) {
                $x = Join-Path $Tools 'unzip'
                Move-Item -Force $tmp "$tmp.zip"
                Expand-Archive -Force "$tmp.zip" $x
                Get-ChildItem $x -Recurse -Filter *.exe | Move-Item -Force -Destination $Tools
                Remove-Item -Recurse -Force $x, "$tmp.zip"
            } else { Move-Item -Force $tmp (Join-Path $Tools $n.Exe) }
            if (-not (Test-Path (Join-Path $Tools $n.Exe))) { throw "$($n.Exe) did not install." }
        }
    }

    $paste.Add_Click({ $url.Text = ([Windows.Forms.Clipboard]::GetText()).Trim() })
    $browse.Add_Click({
        $d = New-Object Windows.Forms.FolderBrowserDialog
        $d.SelectedPath = $folder.Text
        if ($d.ShowDialog() -eq 'OK') { $folder.Text = $d.SelectedPath }
    })
    $audio.Add_CheckedChanged({ $qual.Enabled = -not $audio.Checked })
    $save.Add_Click({
        try { Save-Settings $env:SELF (Get-Choices); $status.Text = 'Defaults saved.' }
        catch { Show-Problem "Could not save defaults: $_" }
    })
    $open.Add_Click({ if (Test-Path -LiteralPath $folder.Text) { Start-Process explorer.exe (Format-Arg $folder.Text) } })

    $timer = New-Object Windows.Forms.Timer; $timer.Interval = 700
    $timer.Add_Tick({
        if (-not $script:job) { return }
        $done = $script:job.HasExited     # check first, so the last lines are not missed
        try { Show-Progress } catch { $status.Text = "Progress display problem: $_" }
        if ($done) {
            $code = $script:job.ExitCode; $script:job = $null; $timer.Stop()
            $go.Enabled = $true; $stop.Enabled = $false
            foreach ($i in @($script:bars.Keys)) {
                $v = $script:prog.Videos[$i]
                if (-not $v -or -not $v.Done) { $script:bars[$i][0].Text = "$i. FAILED or skipped" }
            }
            $lines = @(Get-Content $ErrLog -ErrorAction SilentlyContinue)
            if ($code -eq 0 -and -not ($lines -match 'Requested format is not available')) { $status.Text = 'Done.'; $totalBar.Value = 100; $fileBar.Value = 100 }
            elseif ($lines -match 'Requested format is not available') { $status.Text = 'Nothing at or below that quality for at least one video. Choose a higher one.' }
            else { $status.Text = "Finished with errors (code $code). See the text below or $ErrLog" }
        }
    })
    $go.Add_Click({
        try {
            $u = $url.Text.Trim(); $c = Get-Choices
            if ($u -notmatch '^https?://\S+$') { Show-Problem 'Paste a link that starts with http:// or https://'; return }
            if (-not (Test-Path -LiteralPath $c.Folder -PathType Container)) { Show-Problem 'That save folder does not exist.'; return }
            $go.Enabled = $false
            Reset-Progress
            Install-Tools
            $line = (Get-YtArgs $c $u | ForEach-Object { Format-Arg $_ }) -join ' '
            $script:job = Start-Process (Join-Path $Tools 'yt-dlp.exe') -ArgumentList $line -NoNewWindow -PassThru -RedirectStandardOutput $OutLog -RedirectStandardError $ErrLog
            $null = $script:job.Handle    # needed so the exit code can be read later
            $stop.Enabled = $true; $status.Text = 'Downloading...'; $timer.Start()
        } catch { $go.Enabled = $true; Show-Problem "Failed: $_" }
    })
    function Stop-Job2 { if ($script:job -and -not $script:job.HasExited) { & taskkill.exe /T /F /PID $script:job.Id | Out-Null } }
    $stop.Add_Click({ Stop-Job2; $status.Text = 'Stopped.' })
    $f.Add_FormClosing({ Stop-Job2 })

    # Keep yt-dlp current, since video sites change often (skipped quietly if offline)
    $f.Add_Shown({
        $y = Join-Path $Tools 'yt-dlp.exe'
        if (Test-Path $y) { $status.Text = 'Checking for updates...'; $f.Refresh(); try { & $y -U 2>&1 | Out-Null } catch { }; $status.Text = 'Ready.' }
    })
    [void]$f.ShowDialog()
} catch {
    Add-Type -AssemblyName System.Windows.Forms
    [void][Windows.Forms.MessageBox]::Show("$_", 'Video Downloader failed', 'OK', 'Error')
    exit 1
}
