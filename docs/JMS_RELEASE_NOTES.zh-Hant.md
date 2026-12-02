# JMS 0.12.1-jms.70

## 繁體中文 / Traditional Chinese

### 新增

- 電視的「設定 → 播放器」新增環境光選項。開啟後，播放器會從影片取樣，替畫面外側的黑邊補光。可調整光暈強度和擴散範圍。

### 修正

- 電視原生播放器按播放進度繪製目前的 ASS 字幕，減少開啟影片時預先產生的字幕點陣圖。保留 ASS 樣式和動畫。
- 減少電視播放器重複初始化與傳送相同播放狀態的工作。

### 已知問題

- Chromecast with Google TV 4K 實機的 ASS 流暢度仍待複測。

## English

### Added

- TV settings now include Ambient Light. It samples the video to light the bars around the picture. You can adjust the intensity and spread.

### Fixed

- The native TV player renders ASS subtitles at the current playback position. It allocates fewer subtitle bitmaps when opening a video and retains ASS styling and animation.
- Reduced repeated player initialization and duplicate playback updates on TV.

### Known issues

- ASS playback performance on a physical Chromecast with Google TV 4K still needs verification.
