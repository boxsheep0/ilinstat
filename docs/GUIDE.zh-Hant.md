# ilinstat 指南

[← ilinstat](../README.zh-Hant.md) · [English](GUIDE.md) · **繁體中文** · [简体中文](GUIDE.zh-Hans.md)

[安裝](#安裝) · [更新](#更新) · [設定](#自訂選單列) · [讀數](#看懂讀數) · [遊樂場](#遊樂場) · [從原始碼編譯](#從原始碼編譯) · [開發](#開發)

## 安裝

同一個版本支援 Apple 晶片及 Intel Mac，需要 macOS 13 或以上。macOS 26 起使用 Liquid Glass。

1. 前往[最新版本](https://github.com/boxsheep0/ilinstat/releases/latest)，在 **Assets** 下載檔名以 `macOS-universal.zip` 結尾的檔案。
2. 連按兩下 ZIP 解壓縮。如要更新，先從選單列結束舊版 ilinstat。
3. 將 `ilinstat.app` 移到自己的「應用程式」資料夾（`~/Applications`）並開啟。讀數會出現在選單列。

下載版採用 ad hoc 簽署，未經 Apple 公證。如 macOS 阻止 App 開啟，請參閱 [Apple 的安全開啟指引](https://support.apple.com/zh-hk/102445)。你也可以[在自己的 Mac 上編譯](#從原始碼編譯)。

## 更新

**還在用 1.10.0 或更早版本？** 請按[安裝步驟](#安裝)手動替換一次。GitHub 版從 1.11.0 起支援 App 內更新。Mac App Store 版由 Apple 處理更新。

右鍵點選讀數，或到「設定」選「更新…」，隨時可按「立即檢查更新…」。有新版時，面板的 **⋯** 會變成下載圖示。

- 「每天檢查更新」預設開啟。關掉後只會手動檢查。
- 「自動下載並在結束時安裝」預設關閉。開啟後，下載好的新版會在結束 ilinstat 時安裝。

Sparkle 會連到 GitHub，驗證更新清單和下載檔案的簽章。監測讀數留在 Mac 上。[私隱詳情](PRIVACY.md#繁體中文)

## 自訂選單列

點一下讀數打開[主面板](../Assets/dashboard-zh-Hant.jpg)，再按齒輪進入「設定」。變更即時生效，並儲存在本機。按 Esc 關閉面板。

| 想改甚麼 | 到哪裡改 |
| --- | --- |
| Mac 熱起來時說甚麼 | 在「性格」選一款，或選「自訂」為每級填入最多 10 個字或 Emoji。留空會沿用該級標準名稱。 |
| CPU 和 RAM | 各有 11 款顯示方式，可自由配搭。預設跟隨系統黑白顯示，也可開啟「點綴色」。「精簡選單列」會隱藏多餘標籤。 |
| 熱況 | 「文字」顯示性格用詞，「圖示」顯示微風、熱浪或火焰。 |
| 語言與字體 | 預設跟隨 macOS，也可選英文、繁體中文或簡體中文。選單列和主面板的[西文及中日韓字體](../Assets/fonts.png)可以分開設定。 |
| 更新頻率 | 「更新間隔」可為 CPU、RAM 和程序排行分別選擇 1 至 60 秒的間隔，預設依次為 2、5 和 2 秒。 |

右鍵點選讀數或按 **⋯**，可切換「登入時開啟」或結束 ilinstat。

### 由趴枱到掀枱

<img src="../Assets/meters-zh-Hant.png" width="684" alt="貓瞳孔、加班大廈、活字印刷、月相、細菌培養皿、咬蘋果、打工仔在六種用量下的黑白與點綴色對照">

試試 CPU 選「打工仔」，RAM 選「加班大廈」。打工仔在 20% 以下趴枱瞓覺，21% 飲咖啡，41% 開始打字，61% 加速，81% 快到有殘影，96% 直接掀枱。隔籬大廈每亮一扇窗，約等於用了 1/16 RAM。

「活字印刷」用你選的字體，用量愈高，筆畫愈粗。「貓瞳孔」偶爾會眨眼，熱況危急時會冒汗。開啟 macOS「減少動態效果」可停用眨眼和短動畫。滑鼠懸停或使用 VoiceOver 可取得百分比和實際熱況。

## 看懂讀數

圓環中央顯示總使用率。在「設定」可為 CPU 和 RAM 分別選擇顯示前 5 至 10 名，兩者預設均為 5 名。將游標停在程序名稱上可查看全名和程序編號（PID）。

- **CPU** 分為使用者、系統和閒置時間。所有核心加起來算作 100%。首次排行需取樣兩次。
- **RAM** 估算 App、鎖定和壓縮記憶體用量，扣除檔案快取。程序按記憶體佔用量排名，數值加起來會與整機總量有別。
- **熱況** 由 macOS 回報，代表整部 Mac 的狀態。將游標停在選單列或主面板的熱況上，即可查看實際熱況，VoiceOver 也會讀出來。這裡顯示四個級別，沒有攝氏度數。

監測可離線使用。ilinstat 只在面板開啟時取樣程序，不保存程序歷史。macOS 會隱藏部分程序，但整機總量仍包括它們。螢幕休眠時暫停取樣。

## 遊樂場

按主面板頂端的遊戲手掣，三款遊戲都用主面板的即時讀數。按左上角的箭嘴返回排行。

- **蘋記冰室**按實際熱況送上凍檸茶、絲襪奶茶、菠蘿油或臘腸煲仔飯。CPU 榜首做主廚，RAM 榜首霸位。選擇熱況試餐，按「即時」回到實況。
- **跑碼地 CPU 盃**讓你從五匹馬揀一匹。下一次 CPU 取樣決勝，榜外程序也可能爆冷。離開即取消賽事，目前及最佳連勝次數只存於本機。
- **記憶體八音盒**順著 RAM 排行彈一遍，再倒著彈回來。低音和分解和弦伴奏，紙卷跟著音樂走。程序名稱決定音高，佔用越多，延音越長。按「播放」才會發聲，切頁或關閉面板即停。

## 從原始碼編譯

需要包含 macOS 26 或更新 SDK 的 Xcode 或 Command Line Tools。在「終端機」執行以下指令。

```sh
git clone https://github.com/boxsheep0/ilinstat.git
cd ilinstat
./script/build_and_run.sh --install
```

首次編譯會透過 Swift Package Manager 下載 Sparkle。腳本會編譯、簽署並啟動 `~/Applications/ilinstat.app`。如要同時啟用「登入時開啟」，請改用 `--install-login`。如需保留自行修改的版本，可關閉每天檢查更新，避免被正式版取代。

## 開發

在專案根目錄執行以下指令。

```sh
swift test --disable-xctest
./script/build_and_run.sh --build
```

- `--build` 產生 `dist/ilinstat.app`，不會啟動 App。
- `--verify` 會結束執行中的版本，啟動本機建置並檢查選單列排版。
- `--package` 會建立及驗證通用版 ZIP，並在 `dist/` 產生 SHA-256 校驗檔。

發佈時，在 [Info.plist](../Info.plist) 同時提高 `CFBundleShortVersionString`（主版號.次版號.修訂號）和 `CFBundleVersion`。升版變更進入 `main` 後，[GitHub Actions](../.github/workflows/release.yml) 會執行測試、建立及驗證通用版 App、以 Sparkle 發佈金鑰簽署 ZIP 和 `appcast.xml`，再發佈及驗證下載。本機編譯無需私鑰。
