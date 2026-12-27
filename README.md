# Video Downloader

Generated using Diavuno IT AI services.

A single-file Windows program (`Video Downloader.bat`) that puts a simple window around
[yt-dlp](https://github.com/yt-dlp/yt-dlp). Double-click it to run.

- On first run it downloads yt-dlp, ffmpeg and Deno into `%LOCALAPPDATA%\DiavunoDL`.
- "Save as defaults" writes your choices onto the `$Defaults` line inside the file itself.
  Keep that line blank (`$Defaults = ''`) in Git, because it contains your folder path.
- History of what the program did: `%LOCALAPPDATA%\DiavunoDL\app.log`
- Exit codes: 0 = closed normally, 10 = failed and showed a message, anything else = could not start.
