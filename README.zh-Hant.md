# <img src="Assets/ilinstat.png" width="48" height="48" align="absmiddle" alt=""> ilinstat

[English](README.md) · **繁體中文** · [简体中文](README.zh-Hans.md)

在 macOS 選單列查看 CPU、RAM 用量和熱況。點一下就能同時查看 CPU 和記憶體用量排名前五的程序。

<img src="Assets/menu-bar.png" width="360" alt="標準與精簡選單列的百分比、圓環、直條、橫條和四級熱況圖示">

ilinstat 在本機運作，不連網，也不保存歷史記錄。介面支援英文、繁體中文和簡體中文。

## 安裝

[下載最新版本](https://github.com/boxsheep0/ilinstat/releases/latest)，需要 macOS 13 或以上。解壓縮檔名以 `macOS-universal.zip` 結尾的檔案，將 `ilinstat.app` 移到 `~/Applications` 後開啟。同一個版本支援 Apple 晶片與 Intel，macOS 26 起使用 Liquid Glass。

下載版採用 ad hoc 簽署，未經 Apple 公證。[Gatekeeper](https://support.apple.com/zh-hk/102445) 可能會阻止 App 開啟。你也可以在本機編譯。

### 從原始碼編譯

需要包含 macOS 26 或更新 SDK 的 Xcode 或 Command Line Tools。

```sh
git clone https://github.com/boxsheep0/ilinstat.git
cd ilinstat
./script/build_and_run.sh --install
```

腳本會編譯、簽署並啟動 `~/Applications/ilinstat.app`。如要同時啟用登入自啟，請改用 `--install-login`。

## 使用方式

面板頂端會以圖示和文字即時顯示熱況。圓環中央是總使用率，各段顏色對應右邊的用量分類。CPU 和 RAM 各自列出用量最高的五個程序。

<img src="Assets/dashboard-zh-Hant.jpg" width="392" alt="Liquid Glass 面板的熱況、CPU 和 RAM 範例讀數">

點選讀數即可開關面板。將游標停在程序上可查看完整名稱和 PID。按 Esc 關閉面板。右鍵點選讀數或按 **⋯**，可切換「登入時開啟」或結束 ilinstat。

點選面板右上角的齒輪，或右鍵點選讀數並選擇「設定」。變更即時生效，重新啟動後仍會保留。

- **語言**預設跟隨 macOS，也可手動選擇 English、繁體中文或简体中文。
- **選單列**可為 CPU 和 RAM 分別選擇百分比（預設）、圓環、直條或橫條。將游標停在圖形上即可查看確切讀數。
- **熱況**在選單列預設顯示文字。選擇「圖示」後，微風代表正常，熱浪代表微熱，單火焰代表高熱，雙火焰代表過熱。
- **性格**可更換面板和選單列的熱況用詞。預設為「標準」，另有貓語、嘴硬、牛扒、少兒不宜、打工仔、香港人及網絡迷因。將游標停在選單列讀數或面板熱況上，即可查看 macOS 回報的真實熱況。VoiceOver 也會讀出真實熱況。
- **自訂**可為每級填入最多 10 個字或 Emoji，留空會沿用該級標準名稱。自訂內容只存於本機，切換語言或性格仍會保留。
- **精簡選單列**會隱藏 CPU 和 RAM 標籤，順序不變，例如 `12% 68% 微熱`。
- **更新間隔**可分別設定 CPU、RAM 和程序排行，預設依次為 2、5 和 2 秒。可選 1、2、3、5、10、15、30 或 60 秒。

| 讀數 | 計算方式 |
| --- | --- |
| CPU | 分為使用者、系統和閒置。整機與個別程序都以全機運算能力為 100%。首次排名需約 0.65 秒取得兩次樣本。 |
| RAM | 估算 App、鎖定和壓縮記憶體的用量，排除檔案快取。程序按記憶體佔用量（physical footprint）排名，數值加總與整機用量會有差異。 |
| 熱況 | macOS 回報的整機熱狀態，分為正常、微熱、高熱和過熱。沒有量度攝氏溫度。 |

熱況隨系統通知更新。只有在用量面板開啟時才會取樣程序。macOS 限制讀取部分程序，這些程序仍計入整機讀數。螢幕休眠時暫停取樣。

## 開發

```sh
swift test --disable-xctest
./script/build_and_run.sh --build
```

`--build` 產生 `dist/ilinstat.app`。用 `--verify` 啟動並檢查選單列讀數，或用 `--package` 產生通用版 ZIP 和 SHA-256 校驗檔。

發佈時，在 [Info.plist](Info.plist) 提高 `CFBundleShortVersionString`（主版號.次版號.修訂號）和建置編號。變更進入 `main` 後，[GitHub Actions](.github/workflows/release.yml) 會執行測試、驗證打包結果並發佈新版本。
