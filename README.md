# <img src="Assets/ilinstat.png" width="48" height="48" align="absmiddle" alt=""> ilinstat

**English** · [繁體中文](README.zh-Hant.md) · [简体中文](README.zh-Hans.md)

See CPU usage, memory usage and thermal state in the macOS menu bar. Click once to see which five processes use the most CPU and which five use the most memory.

<img src="Assets/menu-bar.png" width="360" alt="Labeled and compact menu bars with percentages, rings, vertical and horizontal bars, four thermal icons and Cat Mode">

ilinstat runs locally, makes no network requests and saves no process history. The interface supports English, Traditional Chinese and Simplified Chinese.

## Install

[Download the latest release](https://github.com/boxsheep0/ilinstat/releases/latest) for macOS 13 or later. Unzip the file ending in `macOS-universal.zip`, move `ilinstat.app` to `~/Applications` and open it. The same app runs on Apple silicon and Intel. macOS 26 and later use Liquid Glass.

The app is ad hoc signed and hasn't been notarized by Apple. [Gatekeeper](https://support.apple.com/en-us/102445) may prevent the app from opening. You can also build it locally.

### Build from source

You'll need Xcode or Command Line Tools with the macOS 26 SDK or later.

```sh
git clone https://github.com/boxsheep0/ilinstat.git
cd ilinstat
./script/build_and_run.sh --install
```

This builds, signs and launches `~/Applications/ilinstat.app`. Use `--install-login` to also start it at login.

## Using ilinstat

The dashboard always shows the current thermal state with both an icon and a name. Each ring shows the total used in the center, with colored segments for the breakdown. The two lists rank CPU and memory independently.

<img src="Assets/dashboard-en.jpg" width="392" alt="Dashboard in 1.5 with sample thermal, CPU and memory readings">

Click the readings to toggle the dashboard. Hover over a process to see its full name and PID. Press Esc to close. Right-click the readings or click **⋯** to toggle **Open at Login** or quit.

Click the gear in the dashboard or right-click the readings and choose **Settings**. Changes apply immediately and persist across launches.

- **Language** follows macOS by default. You can select English, 繁體中文 or 简体中文.
- **Latin font** controls letters, numbers and percentages. **CJK font** controls Chinese, Japanese and Korean text. Preview each independently in Settings. Both default to the system font and apply to the menu bar and dashboard. Choose from installed fonts, with [eight favorites at the top](Assets/fonts.png). macOS supplies missing glyphs and emoji.
- **Menu bar** lets you choose a percentage (default), ring, vertical bar or horizontal bar separately for CPU and RAM. Hover over any graphical display for exact readings.
- **Thermal state** defaults to text in the menu bar. Choose **Icon** for a breeze (Normal), heat waves (Warm), a flame (Hot) or two flames (Critical).
- **Personality** changes the thermal wording in the dashboard and in menu bar text. Try Cat Mode, Everything Is Fine, Steakhouse, After Dark, Corporate Life, Hong Kong Edition or This Is Fine. Standard is the default. Hover over the menu bar item or the dashboard's thermal reading for the actual macOS state. VoiceOver also reports it.
- **Custom** accepts up to 10 characters or emoji per state. Leave a field blank to keep its standard label. Custom words stay on your Mac across language and personality changes.
- **Compact menu bar** hides the CPU and RAM labels. The order stays the same, e.g. `12% 68% Warm`.
- **Update intervals** are independent for CPU, RAM and top processes. Choose 1, 2, 3, 5, 10, 15, 30 or 60 seconds. The defaults are 2, 5 and 2 seconds respectively.

| Reading | What it measures |
| --- | --- |
| CPU | User, system and idle time. Both system and process percentages use the combined capacity of all cores as 100%. The first ranking needs about 0.65 seconds to collect two samples. |
| RAM | Estimated app, wired and compressed memory, excluding file cache. Processes are ranked by physical footprint, so their values won't add up to the system total. |
| Thermal state | ilinstat displays the macOS thermal state as Normal, Warm, Hot or Critical. The reading describes the whole system and doesn't give a temperature in degrees. |

Thermal changes come from system notifications. Process sampling runs only while the dashboard is open. macOS restricts access to some processes, which still count toward system totals. Sampling pauses when the display sleeps.

## Playground

Click the **game controller** at the top of the dashboard. Switch tabs to play or press the back arrow to return to the rankings. The games use the dashboard’s existing samples.

<img src="Assets/playground-en.jpg" width="870" alt="Café receipt, CPU race and music-box roll with example readings">

- **蘋記冰室** serves iced lemon tea, milk tea, a buttered pineapple bun or claypot rice based on your Mac's actual thermal state. The CPU leader cooks and the RAM leader hogs a seat. Try all four dishes, then select **Live** to follow the Mac again.
- **Happy Valley CPU Cup** lets you pick one of the five processes. The next new process sample decides the winner, even if a newcomer beats all five. Only your current and best streaks are saved locally. Leaving before the finish cancels the race.
- **Memory Quintet** plays the five biggest RAM users as a short music-box tune. Process names set the pitches and memory usage sets sustain. Sound starts only when you press **Play**. Switching tabs or closing the panel stops it.

## Development

```sh
swift test --disable-xctest
./script/build_and_run.sh --build
```

`--build` creates `dist/ilinstat.app`. Use `--verify` to launch it and check the menu bar, or `--package` to create a universal ZIP and SHA-256 checksum.

To publish, increase `CFBundleShortVersionString` (major.minor.patch) and the build number in [Info.plist](Info.plist). On `main`, [GitHub Actions](.github/workflows/release.yml) runs the tests, checks the packaged app and publishes a release for the new version.
