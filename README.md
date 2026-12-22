# ilinstat

macOS 選單列上的三個讀數。

`CPU 12%  RAM 68%  熱況 正常`

- **CPU** 取兩次 Mach 計數器之間的忙碌時間比例，全機合計最高 100%。首次取樣或喚醒後會短暫顯示「–」。兩次計數相同時保留上一次的有效讀數。
- **RAM** 以匿名頁扣除可清除頁，加上鎖定頁和壓縮器實佔頁，估算已用實體記憶體比例。快取不計入，數值與「活動監視器」可能略有差異。
- **熱況** 顯示 macOS 的整機熱狀態，依序為正常、微熱、高熱、過熱。沒有讀取 CPU 攝氏溫度。

CPU 每 2 秒取樣，RAM 每 5 秒取樣，熱況隨系統通知更新。螢幕休眠時暫停取樣。點選讀數可切換登入時開啟或結束。使用 Swift 和 AppKit，無第三方依賴、網路請求或歷史記錄。

## 安裝

需要 macOS 13 或更新版本，以及支援 Swift 6 的 Xcode 或 Command Line Tools。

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
