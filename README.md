# Video Downloader

*Generated using Diavuno IT AI services.*

A simple Windows window around [yt-dlp](https://github.com/yt-dlp/yt-dlp). Paste a link, click Download. It is one file, with nothing to install.

![The Video Downloader window](docs/screenshot.png)

> **Only download what you have the right to download, and use this at your own risk.** See [Copyright and disclaimer](#copyright-and-disclaimer).

## Getting started

1. Download `Video Downloader.bat` and put it anywhere, such as your Desktop.
2. Double-click it.
3. The first time, it downloads three helper programs (yt-dlp, ffmpeg and Deno). This can take a few minutes.
4. Copy a video link, click **Paste**, then click **Download**.

**You need:** 64-bit Windows 10 or 11, and an internet connection. It uses the Windows PowerShell 5.1 that comes with Windows.

## What it does

- **List of links:** add as many as you like; they download one after another
- **Previews:** title, picture and length before you download
- **Hard quality limit:** choose 360p up to 4K, and nothing above your choice is ever downloaded
- **Audio only:** saves an MP3 instead of a video
- **Whole playlists:** each goes in its own folder, with an optional progress bar per video
- **English subtitles:** placed inside the video file when the site has them
- **Skip videos I already downloaded:** remembers finished videos
- **Stop and continue:** picks up where it left off
- **Tags:** adds the title, date, source link and cover art to each file
- **Dark and light mode**

## If something goes wrong

| What you see | What to try |
|---|---|
| A site stops working | Click **Update yt-dlp**, then **Retry** |
| "Already downloaded, so it was skipped" | Click **Download again**, for example to get a different quality |
| "Nothing is available at or below that quality" | Choose a higher quality |
| Setup failed | Check the internet connection and whether antivirus blocked a file, then click **Download** |
| Anything else | Click **Show details**, then **Copy**, to get the technical text |

## Good to know

- **Save as defaults** writes your choices onto the `$Defaults` line inside the `.bat` file. That includes your save folder's path, so reset the line to `$Defaults = '' #DEFAULTS` before sharing or committing the file.
- Helper programs and logs are kept in `%LOCALAPPDATA%\DiavunoDL`. The history is in `app.log`.
- To uninstall, delete the `.bat` file and that folder. Your downloaded videos are not touched.
- Exit codes: `0` closed normally, `10` failed and showed a message, anything else means it could not start.

## Copyright and disclaimer

**Copyrighted material.** Most videos and music online belong to someone. Only download content that you own, that you have permission to download, that is in the public domain, or that its license or the law where you live allows. Many websites also restrict downloading in their terms of service. Checking and following those rules is your responsibility.

This program does not remove copy protection (DRM). Please do not use it to pirate, resell or re-upload other people's work.

**Use at your own risk.** This software is provided "as is", without warranty of any kind. To the extent the law allows, Diavuno LLC is not responsible for any damage, data loss, account action or legal claim that results from using it.

This project is not affiliated with or endorsed by YouTube, yt-dlp, FFmpeg, Deno or any website it may work with.

## Credits

The real work is done by [yt-dlp](https://github.com/yt-dlp/yt-dlp), [FFmpeg](https://ffmpeg.org) and [Deno](https://deno.com). They are downloaded from their own project pages on GitHub when the program first runs, are not included here, and have their own licenses.

## License

This program is released under the [MIT License](LICENSE). That covers this program only, not the helper programs it downloads or any video you download with it.
