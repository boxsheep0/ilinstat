# ilinstat 指南

[← ilinstat](../README.zh-Hans.md) · [English](GUIDE.md) · [繁體中文](GUIDE.zh-Hant.md) · **简体中文**

[安装](#安装) · [设置](#自定义菜单栏) · [读数](#看懂读数) · [游乐场](#游乐场) · [从源代码编译](#从源代码编译) · [开发](#开发)

## 安装

同一个版本支持 Apple 芯片和 Intel Mac，需要 macOS 13 或更高版本。macOS 26 起使用 Liquid Glass。

1. 打开[最新版本](https://github.com/boxsheep0/ilinstat/releases/latest)，在 **Assets** 中下载文件名以 `macOS-universal.zip` 结尾的文件。
2. 双击 ZIP 解压。如果要更新，请先从菜单栏退出旧版 ilinstat。
3. 将 `ilinstat.app` 移到自己的“应用程序”文件夹（`~/Applications`）并打开。读数会出现在菜单栏。

下载版采用 ad hoc 签名，未经 Apple 公证。如果 macOS 阻止应用打开，请参阅 [Apple 的安全打开指南](https://support.apple.com/zh-cn/102445)。你也可以[在自己的 Mac 上编译](#从源代码编译)。

## 自定义菜单栏

点击读数打开[主面板](../Assets/dashboard-zh-Hans.jpg)，再点击齿轮进入“设置”。更改立即生效，并保存在本机。按 Esc 关闭面板。

| 想改什么 | 在哪里改 |
| --- | --- |
| Mac 发热时说什么 | 在“性格”里选一款，或选“自定义”为每级输入最多 10 个字或 Emoji。留空会沿用该级的标准名称。 |
| 菜单栏显示方式 | CPU 和内存可分别选择百分比、圆环、竖条或横条。“精简菜单栏”会隐藏标签。“发热状态”选“文字”可显示性格用词，选“图标”则显示微风、热浪或火焰。 |
| 语言和字体 | 默认跟随 macOS，也可选择英文、繁体中文或简体中文。菜单栏和主面板的[西文和中日韩字体](../Assets/fonts.png)可以分开设置。 |
| 更新频率 | “更新间隔”可为 CPU、内存和进程排行分别选择 1 至 60 秒的间隔，默认依次为 2、5 和 2 秒。 |

右键点击读数或点击 **⋯**，可切换“登录时打开”或退出 ilinstat。

## 看懂读数

圆环中央显示总使用率。在“设置”里可分别选择 CPU 和内存排行显示前 5 至 10 名，默认各显示 5 名。将鼠标悬停在进程名上可查看全名和进程编号（PID）。

- **CPU** 分为用户、系统和空闲时间。所有核心加起来算作 100%。首次排行需要采样两次。
- **RAM** 估算应用、锁定和压缩内存的用量，排除文件缓存。进程按内存占用量排名，数值相加会与整机总量有差异。
- **发热状态** 由 macOS 报告，代表整台 Mac 的状态。将鼠标悬停在菜单栏或主面板的发热状态上，即可查看实际状态，VoiceOver 也会读出来。这里显示四个级别，没有具体温度。

ilinstat 离线运行，不保存进程历史。只有面板打开时才会对进程采样。macOS 会隐藏部分进程，但整机总量仍包括它们。显示器休眠时暂停采样。

## 游乐场

点击主面板顶部的游戏手柄，三种玩法都使用主面板的实时读数。点击左上角的箭头返回排行。

- **苹记冰室**根据实际发热状态端上冻柠茶、丝袜奶茶、菠萝油或腊肠煲仔饭。CPU 榜首当主厨，内存榜首占座。选择发热状态预览餐点，点击“实时”返回实况。
- **跑马地 CPU 杯**让你从五匹马中选一匹。下一次 CPU 采样决定胜负，榜外进程也可能爆冷。离开就会取消比赛，当前和最佳连胜次数只保存在本机。
- **内存八音盒**按内存排行弹一遍，再倒着弹回来。低音和分解和弦伴奏，纸卷跟着音乐走。进程名决定音高，占用越多，延音越长。点击“播放”才会发声，切换标签页或关闭面板就会停止。

## 从源代码编译

需要包含 macOS 26 或更新版本 SDK 的 Xcode 或 Command Line Tools。在“终端”中运行以下命令。

```sh
git clone https://github.com/boxsheep0/ilinstat.git
cd ilinstat
./script/build_and_run.sh --install
```

脚本会编译、签名并启动 `~/Applications/ilinstat.app`。如需同时启用“登录时打开”，请改用 `--install-login`。

## 开发

在项目根目录中运行以下命令。

```sh
swift test --disable-xctest
./script/build_and_run.sh --build
```

- `--build` 生成 `dist/ilinstat.app`，不会启动应用。
- `--verify` 退出正在运行的版本，启动本地构建并检查菜单栏布局。
- `--package` 创建并验证通用版 ZIP，在 `dist/` 中生成 SHA-256 校验文件。

发布时，在 [Info.plist](../Info.plist) 中提高 `CFBundleShortVersionString`（主版本号.次版本号.修订号）和 `CFBundleVersion`。版本更新合入 `main` 后，[GitHub Actions](../.github/workflows/release.yml) 会运行测试、验证两种架构并发布。如果无法分配 Intel 主机，可在 `main` 上重新运行 **Release**，并勾选 Apple silicon 选项。
