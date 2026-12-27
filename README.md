# Video Downloader

**A free, general-purpose video downloading tool for Windows 10 and 11.** Paste a link from any of hundreds of websites, and it saves the video as MP4, or just the sound as MP3, to your computer. It is a portable video downloader with a simple window (GUI) for yt-dlp, so there are no commands to type.

## How to download

1. **[Click here to download the ZIP file](https://github.com/Diavuno/video-downloader/archive/refs/heads/main.zip)**
2. Open your Downloads folder, right-click the ZIP file and choose **Extract All**
3. Open the extracted folder and double-click **Video Downloader**

You do not need a GitHub account. Windows may warn you because the file came from the internet and is not digitally signed. If you trust it, click **More info**, then **Run anyway**, or just **Run**. The program is a plain text file, so anyone can read what it does before running it.

## About

*Generated using Diavuno IT AI services.*

Video Downloader is a simple video downloading tool, built on [yt-dlp](https://github.com/yt-dlp/yt-dlp). Paste a link, click Download. It is one file, with nothing to install.

**Works with many sources, not just one site.** It can download from hundreds of websites, including video, audio, news, education and social media sites, as well as direct links to video files. See [Which sites work](#which-sites-work).

![The Video Downloader window](docs/screenshot.png)

> **For lawful use only. Do not use this program to infringe copyright.** Only download content that you own, that you have permission to download, or that the law allows you to download. Use at your own risk. See [Copyright and disclaimer](#copyright-and-disclaimer).

## Getting started

1. [Download it](#how-to-download) and put `Video Downloader.bat` anywhere, such as your Desktop.
2. Double-click it.
3. The first time, it shows a short notice about lawful use. Click **I agree** to continue. Nothing is downloaded before you agree, and **Exit** closes the program.
4. It then downloads three portable helper programs (yt-dlp, ffmpeg and Deno). This can take a few minutes. See [The helper programs](#the-helper-programs).
5. Copy a video link, click **Paste**, then click **Download**.

**You need:** 64-bit Windows 10 or 11, and an internet connection. It uses the Windows PowerShell 5.1 that comes with Windows.

## What it does

- **List of links:** add as many as you like, and download up to 5 at the same time
- **Previews:** title, picture and length before you download
- **Hard quality limit:** choose 360p up to 4K, and nothing above your choice is ever downloaded
- **Audio only:** saves an MP3 instead of a video
- **Whole playlists:** each goes in its own folder, with an optional progress bar per video
- **English subtitles:** placed inside the video file when the site has them
- **Skip videos I already downloaded:** remembers finished videos
- **Stop and continue:** picks up where it left off
- **Tags:** adds the title, date, source link and cover art to each file
- **Live count:** shows how many links are downloading, waiting, done and failed
- **Save and load jobs:** keep a list and its choices in a text file you can edit in Notepad
- **Continue where you left off:** if you close with unfinished links, it offers to continue or start fresh next time
- **Light, dark or system theme**

## Where your videos go

- They are saved in the folder shown next to **Save to**, which is your Downloads folder until you change it.
- Videos are saved as MP4 and audio as MP3. File names use the video's title and ID.
- Playlists go in a folder named after the playlist, with the videos numbered in order.

## Saving and editing jobs

Click **Save job** to keep your list and its choices, and **Load job** to open it again. You can also drag a job file onto the window. A job is a plain text file, so you can edit it in Notepad:

```
[Settings]
Save to = C:\Users\Me\Videos
Quality = 1080p
Audio only = no

[Waiting]
https://example.com/video-one
https://example.com/video-two | Titles after the line are optional

[Done]
https://example.com/video-three | Finished video | C:\Users\Me\Videos\Finished video.mp4
```

- Put one link on each line. Settings you leave out stay as they are in the window.
- If something in the file is not understood, the program tells you which line.
- Any text file with links in it works, even without the headings.
- Job files contain your folder names, so check them before sharing.

Your current list is also saved by itself every few seconds. If the program or the computer stops, you can continue the next time you open it.

## Downloading several at the same time

Set **Links to download at the same time** from 1 to 5. It starts at 1. A higher number is not always faster, because your internet connection is shared between them, and some sites slow down or block people who download a lot at once. If downloads start failing, go back to 1.

## Which sites work

It can work with the sites yt-dlp supports; see [their list](https://github.com/yt-dlp/yt-dlp/blob/master/supportedsites.md). Being on that list does not mean a site allows downloading, so check its terms first. Sites change often, so some may stop working until yt-dlp is updated.

**What it does not do:**

- Remove copy protection (DRM)
- Sign in to accounts, so private, members-only and age-restricted videos will not work
- Download several videos of one playlist at the same time. Videos inside a playlist download in order, but several links can run together

## Privacy

This program has no accounts, ads or tracking of its own. It connects to GitHub for the helper programs and their updates, and to the sites whose links you give it. Its settings, logs and lists of videos stay on your computer.

## The helper programs

On first launch, the program downloads three helpers from their GitHub pages:

| Helper | What it is for | Files |
|---|---|---|
| yt-dlp | Finds and downloads the video | `yt-dlp.exe` |
| ffmpeg | Joins video and sound, makes MP3s, adds tags | `ffmpeg.exe`, `ffprobe.exe` |
| Deno | Runs the JavaScript that some sites, such as YouTube, require | `deno.exe` |

**Where they are saved:** `%LOCALAPPDATA%\DiavunoDL`, which is normally `C:\Users\<your name>\AppData\Local\DiavunoDL`. To open it, paste `%LOCALAPPDATA%\DiavunoDL` into the File Explorer address bar.

**They are portable, not installed:**

- No administrator rights are needed
- They do not appear in Windows' list of installed apps, and nothing is added to the Start menu
- The Windows PATH setting is not changed; only this program is told where they are
- Each Windows user on a computer gets their own copy
- They take up about 450 MB

They are downloaded once and then reused. If one goes missing, it is downloaded again the next time the program opens. yt-dlp is checked for updates once a day; ffmpeg and Deno stay at the version first downloaded.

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
- Logs are kept in the same folder as the helper programs. The history is in `app.log`.
- To remove everything, close the program, then delete the `.bat` file and the `%LOCALAPPDATA%\DiavunoDL` folder. Your downloaded videos are not touched. yt-dlp may also leave a small cache in `.cache\yt-dlp` in your user folder, which is safe to delete.
- Exit codes: `0` closed normally, `10` failed and showed a message, anything else means it could not start.

## Copyright and disclaimer

![The notice shown on first launch](docs/first-launch.png)

**For lawful use only. Do not use this program to infringe copyright.** Most videos and music online are protected by copyright.

**Generally fine to download:**

- Videos you made or own
- Videos whose owner has given you permission
- Works in the public domain
- Works under a license that allows it, such as many Creative Commons licenses

**Do not use it to:**

- Copy movies, shows, music or other work without the right to do so
- Re-upload, share or sell other people's work without permission
- Get around copy protection, paywalls or other access controls

**You are responsible for how you use it.** That includes following copyright law where you live and the terms of service of each website. Many sites restrict downloading in their terms, even when copyright would not be a problem.

**Use at your own risk.** This software is provided "as is", without warranty of any kind. To the extent the law allows, Diavuno LLC is not responsible for any damage, data loss, account action or legal claim that results from using it.

This project is not affiliated with or endorsed by YouTube, yt-dlp, FFmpeg, Deno or any website it may work with. Nothing here is legal advice.

## Credits

The real work is done by [yt-dlp](https://github.com/yt-dlp/yt-dlp), [FFmpeg](https://ffmpeg.org) and [Deno](https://deno.com). They are downloaded from their own project pages on GitHub when the program first runs, are not included here, and have their own licenses.

## License

This program is released under the [MIT License](LICENSE). That covers this program only, not the helper programs it downloads or any video you download with it.

## Versions

- **2.3:** download up to 5 links at the same time, with the speed and time left for each; **Download** now always continues stopped links
- **2.2:** save and load jobs, continue the last job, live count, and a light, dark or system theme choice
- **2.1:** first-launch notice, and a lawful-use reminder at the bottom of the window
- **2.0:** new look, list of links, previews, retry, subtitles, plain-English errors
- **1.0:** first version
