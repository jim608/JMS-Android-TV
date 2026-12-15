# JMS for Android TV and Google TV

[繁體中文](README.md) · **English**

JMS is a Jellyfin client for Android TV and Google TV. Use your remote to browse movies, anime and series, pick up where you left off or watch a favourite season again.

[Download the .75 prerelease APK](https://github.com/jim608/JMS-Android-TV/releases/download/v0.12.1-jms.75/JMS-Android-TV-0.12.1-jms.75-universal.apk) · [Release notes and SHA256SUMS.txt](https://github.com/jim608/JMS-Android-TV/releases/tag/v0.12.1-jms.75) · [Download for TV](https://github.com/jim608/JMS-Android-TV/releases) · [Installation and updates](docs/JMS_ANDROID_TV.md#installation-and-updates) · [Changelog](CHANGELOG.en.md) · [Report an issue](https://github.com/jim608/JMS-Android-TV/issues)

## Install on your TV

1. Check that your TV or streaming box runs Android 7.0 or later and supports ARMv7 or ARM64. Have your Jellyfin server address and account ready.
2. Download the file ending in `-universal.apk` from [TV releases](https://github.com/jim608/JMS-Android-TV/releases). The same APK works on 32-bit and 64-bit ARM systems. You can verify it against `SHA256SUMS.txt` from the same release.
3. Open the APK on your TV and follow the Android prompts. If you have a previous JMS build signed with the same key, choose **Update** to keep your accounts and settings. The first upgrade from the older ARMv7 test build is manual.
4. Open JMS and sign in to Jellyfin. To receive prereleases, enable them under **Settings → About**. Android will ask you to confirm each installation.

## Use the remote

| Task | Controls |
| --- | --- |
| Browse | Move left or right across the top tabs and down to a title. Press OK to open it. Pressing Back on Home asks before exiting. |
| Preview a seek | Press OK during playback, move down to the timeline and press left or right to preview. Press OK to seek or Back to cancel and keep the previous playing or paused state. |
| Change audio or subtitles | Choose Audio or Subtitles in the controls. If subtitles appear early, increase the offset. If late, decrease it. Set it to 0 to reset. Options depend on the player and subtitle track. |
| Check playback | Open playback information to see whether the video is playing directly or the server is transcoding it. |
| Find help | Open **How to use JMS** from More or Settings. Scan the QR codes under About to view the source or report an issue. |

## Rewatch a series

Choose **Rewatch** on a series or season page. When you replay a completed season, the prompt also lets you choose the entire series, the current season or just that episode.

During a rewatch, finishing episode 1 puts episode 2 in **Next Up** even if you have already seen it. JMS keeps rewatch progress separately for each device, server and account. Choose **End rewatch** on the details page at any time. Your original watched status is preserved.

## Request titles and watch together

- **Seerr** — When you sign in to JMS, it tries to connect to your linked Seerr account in the background. You may need to verify your account manually if JMS cannot confirm the server identity or restore your session.
- **Watch together** — Each viewer signs in to the same Jellyfin server with their own account. Once a friend with permission creates a room, open **More → Watch together** on Home and enter the six-digit code. Both the server and player need SyncPlay support.

## Other platforms

[Android mobile and Web source](https://github.com/jim608/JMS-Android) · [Windows](https://github.com/jim608/JMS-Desktop) · [Linux](https://github.com/jim608/JMS-Linux) · [Steam Deck](https://github.com/jim608/JMS-SteamDeck)

## Source and license

JMS maintains its own `jms` branch, release schedule and update channels. We review upstream changes individually. JMS is based on [Fladder](https://github.com/DonutWare/Fladder) and is licensed under the [GNU GPLv3](LICENSE). Use the Flutter SDK pinned in [.fvmrc](.fvmrc) and the dependencies in [pubspec.lock](pubspec.lock) when building from source. Each release provides the corresponding application source and third-party native component and license materials.

[English changelog](CHANGELOG.en.md) · [Build guide](DEVELOPEMENT.md) · [Third-party sources and licenses](docs/JMS_SOURCES.md) · [Report an issue](https://github.com/jim608/JMS-Android-TV/issues)
