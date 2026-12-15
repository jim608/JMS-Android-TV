# JMS 電視版

**繁體中文** · [English](README.en.md)

JMS 是為 Android TV 和 Google TV 設計的 Jellyfin 用戶端。用遙控器瀏覽電影、動漫與影集，接續未看完的影片，或從第一集重新觀看。

[下載 .75 預發行版 APK](https://github.com/jim608/JMS-Android-TV/releases/download/v0.12.1-jms.75/JMS-Android-TV-0.12.1-jms.75-universal.apk) · [版本說明及 SHA256SUMS.txt](https://github.com/jim608/JMS-Android-TV/releases/tag/v0.12.1-jms.75) · [下載電視版](https://github.com/jim608/JMS-Android-TV/releases) · [安裝與升級指南](docs/JMS_ANDROID_TV.md) · [版本紀錄](CHANGELOG.md) · [問題回報](https://github.com/jim608/JMS-Android-TV/issues)

## 在電視上安裝

1. 確認電視或電視盒使用 Android 7.0 以上版本，支援 ARMv7 或 ARM64。準備好 Jellyfin 伺服器網址與帳號。
2. 在[電視版發行頁](https://github.com/jim608/JMS-Android-TV/releases)下載檔名以 `-universal.apk` 結尾的套件。32 位元與 64 位元 ARM 電視共用同一個檔案。可用同版 `SHA256SUMS.txt` 核對下載內容。
3. 在電視開啟 APK，依 Android 提示安裝。若已有相同簽章的 JMS，選「更新」即可保留登入資料和設定。舊 ARMv7 測試版需要先手動更新一次。
4. 開啟 JMS 並登入 Jellyfin。要接收預發行版，可在「設定 → 關於」開啟「接收測試版」。下載更新後仍需在電視確認安裝。

## 用遙控器操作

| 想做的事 | 操作方式 |
| --- | --- |
| 找片 | 在頂部按左右鍵切換分頁，往下選影片，按確定開啟。首頁按返回會先詢問是否離開。 |
| 預覽播放位置 | 播放時按確定顯示控制列，往下移到時間軸，按左右鍵預覽。按確定跳轉，按返回取消並保留原本的播放或暫停狀態。 |
| 換音軌或字幕 | 從控制列選「音軌」或「字幕」。字幕太早出現時增加偏移，太晚時減少偏移，設回 0 秒即可還原。可用功能依播放器與字幕軌而定。 |
| 確認播放方式 | 開啟播放資訊，查看影片是直接播放或由伺服器轉碼。 |
| 查看教學 | 從「更多」或「設定」開啟「使用教學」。在「關於」掃描 QR Code 可查看原始碼或回報問題。 |

## 重新觀看

在影集或季的詳情頁選「重新觀看」。重播已看完的一季時，也可依提示選整部、本季或只播放這一集。

開始重看後，看完第 1 集就會在「接著看」看到第 2 集，即使之前已經看完。重看進度依裝置、伺服器與帳號分開保存。隨時可在詳情頁選「結束重看」，原有已看紀錄會保留。

## 點片與一起看

- **Seerr 點片**　登入 JMS 時，程式會在背景嘗試連線到已綁定的 Seerr 帳號。若無法確認伺服器身分或恢復登入，可能仍需手動驗證。
- **一起看**　每位觀眾使用自己的帳號登入同一台 Jellyfin。由具備權限的朋友建立房間後，在首頁「更多 → 一起看」輸入六位數房間碼。此功能需要伺服器與播放器支援 SyncPlay。

## 其他平台

[Android 手機與 Web 原始碼](https://github.com/jim608/JMS-Android) · [Windows](https://github.com/jim608/JMS-Desktop) · [Linux](https://github.com/jim608/JMS-Linux) · [Steam Deck](https://github.com/jim608/JMS-SteamDeck)

## 原始碼與授權

JMS 獨立維護 `jms` 分支、版本與更新頻道，按需審查並採用上游修正。JMS 源自 [Fladder](https://github.com/DonutWare/Fladder)，採用 [GNU GPLv3](LICENSE)。建置請依 [.fvmrc](.fvmrc) 選用 Flutter SDK，保留 [pubspec.lock](pubspec.lock) 鎖定的依賴。各版本的對應原始碼、第三方原生元件及授權材料可在該版發行頁取得。

[繁體中文版本紀錄](CHANGELOG.md) · [建置指南](DEVELOPEMENT.md) · [第三方來源與授權](docs/JMS_SOURCES.md) · [問題回報](https://github.com/jim608/JMS-Android-TV/issues)
