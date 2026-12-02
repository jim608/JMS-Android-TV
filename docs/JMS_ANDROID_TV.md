# JMS for Android TV

## 安裝與升級

Android TV 或 Google TV 需要 Android 7.0 以上，且系統支援 `armeabi-v7a` 或 `arm64-v8a`。從[電視版發行頁](https://github.com/jim608/JMS-Android-TV/releases)取得 `JMS-Android-TV-<版本>-universal.apk`。同一個檔案內含兩套 ARM 原生元件，Android 會選擇可執行的那套。這也適用於配備 64 位元處理器、但僅開放 32 位元 App 的電視。Intel、Tizen、webOS 和一般 Roku 電視沒有這個 APK 的相容執行環境。

第一次安裝請在電視開啟下載的 APK，依系統提示確認安裝。如果已經安裝過同一 JMS 簽章的 ARMv7 測試版，直接在原 App 上安裝即可保留登入和設定。舊測試版需要手動覆蓋一次，電視版接手後才會查詢自己的更新渠道。Android 會拒絕不同簽章和版本碼較低的套件。

若想跟進公開測試版，在 JMS 更新設定開啟「接收測試版」。JMS 會核對更新來源、裝置支援的架構、版本、檔案雜湊和簽章，再交給 Android 確認安裝。

## Installation and updates

For an ARM-based Android TV or Google TV running Android 7 or later, download the `-universal.apk` from [TV releases](https://github.com/jim608/JMS-Android-TV/releases). The same APK works with 32-bit and 64-bit ARM Android systems. Install it over a previous JMS ARMv7 test build signed with the same key to keep your settings. This first upgrade is manual. Subsequent checks use the TV repository. Enable prereleases in the update settings to receive test releases.

## 維護電視支線

第一版源自[共用 JMS 分支提交](https://github.com/jim608/JMS-Android/commit/cf7f15166a191dd7c7fd593fffdd52668fc218e9)。電視庫保存自本版起的完整原始碼與修訂歷史。回移共用分支的修正時保留上游署名、授權及電視的更新設定。

從已審查、乾淨的提交建置。保留 `com.jim608.jms`、原簽章與電視渠道標記，每次更新提高基礎版本碼。電視 APK 的版本碼是 `100000 + 基礎版本碼`。更新資訊與 App、原生依賴的對應來源須和同版 APK 一併發行。

```powershell
rtk proxy pwsh -NoProfile -File scripts/build_jms_android.ps1 -Television -SourceCommit (git rev-parse HEAD)
rtk proxy python -X utf8 scripts/prepare_jms_android_tv.py --help
```

打包器會檢查兩套 ABI、Flutter 外掛註冊、簽章、版本與來源。提供對應的 `--publication-policy` 才會執行公開發行所需的原生來源與資產檢查。將同版組合發行為電視倉庫的 `v<版本>`，更新資訊檔名為 `update.json`。
