# JMS 0.12.1-jms.69

## 繁體中文 / Traditional Chinese

### 調整

- 電視首頁頂部新增「動漫（ANIME）」和「影集（SERIES）」兩個分頁，可用遙控器直接切換。各分頁只列出帳號可存取的對應媒體庫。

### 修正

- 播放轉碼影片時，切換字幕或選「關閉字幕」會從目前進度繼續播放。原本已暫停的影片會保持暫停。
- 伺服器已將所選字幕燒入轉碼畫面時，電視播放器會停用該軌的本機字幕，避免同一句字幕顯示兩次。
- 系統安裝器回報更新失敗時，JMS 會顯示失敗狀態，以及 Android 提供的原因，例如儲存空間不足。返回 JMS 後會核對已安裝的版本。

### 更新注意事項

- 若電視上的舊版 JMS 安裝更新後仍顯示舊版本，可從 USB 開啟本版的電視 APK，選「更新」以保留登入和設定。

## English

### Changed

- The TV home screen has separate Anime and Series tabs. Each tab shows titles from the corresponding libraries available to your account.

### Fixed

- Switching subtitles or selecting Off during transcoded playback resumes the video at its current position. A paused video stays paused.
- When the server burns the selected subtitle into the video, the TV player suppresses its local copy so the same line appears only once.
- If the system installer rejects an update, JMS shows the failure and reports reasons such as insufficient storage when Android supplies them. JMS checks the installed version when you return.

### Update notes

- If your TV still shows an older JMS version after an update attempt, open this release's TV APK from a USB drive and choose Update to keep your sign-in and settings.
