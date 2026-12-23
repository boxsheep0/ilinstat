# <img src="Assets/ilinstat.png" width="48" height="48" align="absmiddle" alt=""> ilinstat

[English](README.md) · [繁體中文](README.zh-Hant.md) · **简体中文**

在 macOS 菜单栏查看 CPU、内存使用率和系统发热状态。单击一次，即可同时查看 CPU 占用最高的五个进程和内存占用最高的五个进程。

<img src="Assets/menu-bar.png" width="360" alt="标准与精简菜单栏的百分比、圆环、竖条、横条、四级发热状态图标及猫语">

ilinstat 在本机运行，不联网，也不保存进程历史记录。界面支持英文、繁体中文和简体中文。

## 安装

[下载最新版本](https://github.com/boxsheep0/ilinstat/releases/latest)，需要 macOS 13 或更高版本。解压文件名以 `macOS-universal.zip` 结尾的压缩包，将 `ilinstat.app` 移到 `~/Applications` 后打开。同一版本支持 Apple 芯片和 Intel，macOS 26 起使用 Liquid Glass。

下载版采用 ad hoc 签名，未经 Apple 公证。[Gatekeeper](https://support.apple.com/zh-cn/102445) 可能会阻止应用打开。你也可以在本机编译。

### 从源代码编译

需要包含 macOS 26 或更新 SDK 的 Xcode 或 Command Line Tools。

```sh
git clone https://github.com/boxsheep0/ilinstat.git
cd ilinstat
./script/build_and_run.sh --install
```

脚本会编译、签名并启动 `~/Applications/ilinstat.app`。如需同时启用登录时自动启动，请改用 `--install-login`。

## 使用方法

面板顶部会用图标和文字实时显示发热状态。圆环中央是总使用率，各段颜色对应右侧的用量分类。CPU 和内存分别列出占用最高的五个进程。

<img src="Assets/dashboard-zh-Hans.jpg" width="392" alt="Liquid Glass 面板的发热状态、CPU 和内存示例读数">

单击读数即可打开或关闭面板。将鼠标悬停在进程上可查看完整名称和 PID。按 Esc 关闭面板。右键单击读数或点击 **⋯**，可切换“登录时打开”或退出 ilinstat。

点击面板右上角的齿轮，或右键单击读数并选择“设置”。更改立即生效，重启后仍会保留。

- **语言**默认跟随 macOS，也可以手动选择 English、繁體中文或简体中文。
- **西文字体**用于拉丁字母、数字和百分比，**中日韩字体**用于中文、日文和韩文。两者默认跟随系统，可在设置中分别预览和更换，应用于菜单栏和主面板。列表优先显示本机已安装的[八款精选字体](Assets/fonts.png)。缺字和 Emoji 由 macOS 补上。
- **菜单栏**可为 CPU 和 RAM 分别选择百分比（默认）、圆环、竖条或横条。将鼠标悬停在图形上即可查看准确读数。
- **发热状态**在菜单栏默认显示文字。选择“图标”后，微风代表正常，热浪代表微热，单火焰代表高热，双火焰代表过热。
- **性格**可以更换面板和菜单栏的发热状态用词。默认为“标准”，另有猫语、嘴硬、牛扒、少儿不宜、打工仔、香港人和网络迷因。将鼠标悬停在菜单栏读数或面板的发热状态上，即可查看 macOS 报告的真实状态。VoiceOver 也会读出真实状态。
- **自定义**允许为每种状态填写最多 10 个字或 Emoji，留空会沿用该状态的标准名称。自定义内容只保存在本机，切换语言或性格后仍会保留。
- **精简菜单栏**会隐藏 CPU 和 RAM 标签，顺序不变，例如 `12% 68% 微热`。
- **更新间隔**可分别设置 CPU、内存和进程排行，默认依次为 2、5 和 2 秒。可选 1、2、3、5、10、15、30 或 60 秒。

| 读数 | 计算方式 |
| --- | --- |
| CPU | 分为用户、系统和空闲。整机和单个进程都以全机处理能力为 100%。首次排名需要约 0.65 秒采集两次样本。 |
| RAM | 估算应用内存、联动内存和压缩内存的用量，排除文件缓存。进程按内存占用量（physical footprint）排名，各进程数值之和与整机用量会有差异。 |
| 发热状态 | macOS 报告的整机发热状态，分为正常、微热、高热和过热。应用不测量摄氏温度。 |

发热状态随系统通知更新。仅在用量面板打开时采集进程数据。macOS 限制读取部分进程，它们仍计入整机读数。显示器休眠时暂停采样。

## 游乐场

点击面板顶部的**游戏手柄**，即可在三个标签页之间切换。点击左上角的箭头返回排行。三种玩法都沿用面板原有的采样。

<img src="Assets/playground-zh-Hans.jpg" width="870" alt="苹记冰室、跑马地 CPU 杯和内存五重奏的示例读数">

- **苹记冰室**根据实际发热状态端上冻柠茶、丝袜奶茶、菠萝油或腊肠煲仔饭。CPU 榜首当主厨，内存榜首占座。选择四种状态预览餐点，点击“实时”返回实况。
- **跑马地 CPU 杯**从五匹马中选一匹。下一次新采样决定胜负，榜外进程也能爆冷夺冠。只在本机保存当前和最佳连胜次数，离开即取消未完成的比赛。
- **内存五重奏**将占用内存最多的五个进程变成一段八音盒旋律。进程名决定音高，占用越多，延音越长。仅在点击“播放”时发声，切换标签页或关闭面板就会停止。

## 开发

```sh
swift test --disable-xctest
./script/build_and_run.sh --build
```

`--build` 生成 `dist/ilinstat.app`。用 `--verify` 启动并检查菜单栏读数，或用 `--package` 生成通用版 ZIP 和 SHA-256 校验文件。

发布时，在 [Info.plist](Info.plist) 中提高 `CFBundleShortVersionString`（主版本号.次版本号.修订号）和构建编号。变更进入 `main` 后，[GitHub Actions](.github/workflows/release.yml) 会运行测试、验证打包结果并发布新版本。
