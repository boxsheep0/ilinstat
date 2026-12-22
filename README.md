# ilinstat

ilinstat 在 macOS 選單列顯示 CPU、RAM 和熱況。點一下即可在同一頁查看用量分佈和兩份程序排行榜。

`CPU 12%  RAM 68%  熱況 正常`

- **CPU** 取兩次 Mach 計數器之間的忙碌時間比例，全機合計最高 100%。首次取樣或喚醒後會短暫顯示「–」。兩次計數相同時保留上一次的有效讀數。
- **RAM** 以匿名頁扣除可清除頁，加上鎖定頁和壓縮器實佔頁，估算已用實體記憶體比例。快取不計入，數值與「活動監視器」可能略有差異。
- **熱況** 顯示 macOS 的整機熱狀態，依序為正常、微熱、高熱、過熱。沒有讀取 CPU 攝氏溫度。

CPU 每 2 秒取樣，RAM 每 5 秒取樣，熱況隨系統通知更新。螢幕休眠時暫停取樣。使用 Swift 和 AppKit，無第三方依賴、網路請求或歷史記錄。

## 用量面板

| 項目 | 整機分佈 | 前五名程序 |
| --- | --- | --- |
| CPU | 使用者、系統、閒置 | 佔全機處理能力的百分比。首次開啟約需 0.65 秒取得兩次樣本 |
| RAM | App、鎖定、壓縮 | 各程序的記憶體佔用量（physical footprint） |

面板開啟時，每 2 秒在背景更新兩份排行榜。macOS 限制讀取部分系統程序，這些程序仍計入整機讀數。每個程序獨立排名，同名時顯示 PID。將游標停在程序上可查看完整名稱和 PID。程序記憶體與整機用量採用不同的統計方式，不能直接相加比對。

再點一次選單列、按 Esc 或點選其他視窗即可關閉面板並停止程序取樣。右鍵點選選單列或按面板右下角的「⋯」，可切換「登入時開啟」或結束 ilinstat。

## 安裝

執行需要 macOS 13 或更新版本。macOS 26 起使用原生 Liquid Glass，較早版本使用系統彈出面板材質。編譯需要含 macOS 26 或更新 SDK 的 Xcode 或 Command Line Tools。

```sh
git clone https://github.com/boxsheep0/ilinstat.git
cd ilinstat
./script/build_and_run.sh --install
```

程式在本機編譯及簽署，安裝到 `~/Applications/ilinstat.app` 後啟動。要同時啟用登入自啟，將 `--install` 換成 `--install-login`。若 macOS 要求核准，請在「系統設定」的「登入項目與延伸功能」確認。

## 開發

```sh
swift test --disable-xctest
./script/build_and_run.sh --verify
```

`--verify` 啟動 `dist/ilinstat.app` 並檢查選單列讀數。只建置可用 `--build`。
