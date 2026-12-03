# JMS 0.12.1-jms.71

## 繁體中文 / Traditional Chinese

### 新增

- 電視原生播放器增加「播放資訊」，分開顯示影片來源與目前解碼的編碼、解析度、影格率及動態範圍。可檢查播放方式、解碼器、緩衝和掉幀。
- 播放器字幕選單新增字幕偏移。可用遙控器調早、調晚或歸零，適用於由電視繪製的 ASS 和支援的外掛 SRT。伺服器燒錄的字幕隨影片畫面播放。
- 電視首頁按返回時會先詢問是否退出 JMS。取消會回到原本的卡片和捲動位置。

### 修正

- 電視回到前景時會重新檢查已設定的 Jellyfin 伺服器。短暫失敗會重試一次。
- 已可見的首頁卡片現在可直接切換焦點。切換精選項目時，標題與資訊會輕柔過渡。低資源電視向伺服器請求較小的精選背景圖，並減少重疊的淡入效果。
- 改善無 AV1 硬體解碼的電視播放高解析度 AV1 時的轉碼選擇，並限制低資源電視的預設視訊轉碼位元率。
- 電視的 ASS 繪製上限提高至 1080p。同步環境光沿影片邊緣分區取色，將色彩柔和地延伸至黑邊。暫停時保留目前的光暈。
- 頂部分頁依介面語言顯示「動漫／影集」或「Anime／Series」。

## English

### Added

- Playback Info in the native TV player separates the source from the video currently being decoded. It shows the playback method, video format, decoder, buffered time, and dropped frames where available.
- The TV subtitle menu lets you move client-rendered ASS and supported external SRT subtitles earlier or later, or reset the offset with the remote. Server-burned subtitles follow the video picture.
- Pressing Back on the TV home screen opens an exit confirmation. Cancel restores the focused card and scroll position.

### Fixed

- TV checks its configured Jellyfin server when it resumes and retries a transient failure once.
- Moving focus to an already visible home card keeps the row in place. Featured titles and details transition gently. Low-resource TVs request smaller featured artwork and use fewer overlapping fades.
- TVs without hardware AV1 decoding choose a compatible playback format for higher-resolution AV1. Low-resource TVs also use a lower default video-transcode bitrate limit.
- TV ASS rendering supports up to 1080p. Synchronized ambient light softly extends colors from different parts of the video edges into the black bars and holds the glow while paused.
- The TV navigation labels Anime and Series follow the app language.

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
