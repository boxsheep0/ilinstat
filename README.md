# ilinstat

**English** · [繁體中文](README.zh-Hant.md) · [简体中文](README.zh-Hans.md)

See CPU usage, memory usage and thermal state in the macOS menu bar. Click once to see which five processes use the most CPU and which five use the most memory.

`CPU 12%  RAM 68%  熱況 正常`

ilinstat runs locally, makes no network requests and keeps no history. The app interface is in Traditional Chinese.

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

Click the readings to toggle the dashboard. Hover over a process to see its full name and PID. Press Esc to close. Right-click the readings or click **⋯** to toggle launch at login (登入時開啟) or quit (結束 ilinstat).

| Reading | What it measures |
| --- | --- |
| CPU | User, system and idle time. Both system and process percentages use the combined capacity of all cores as 100%. The first ranking needs about 0.65 seconds to collect two samples. |
| RAM | Estimated app, wired and compressed memory, excluding file cache. Processes are ranked by physical footprint, so their values won't add up to the system total. |
| Thermal state | macOS reports nominal (正常), fair (微熱), serious (高熱) or critical (過熱). The reading describes the whole system and doesn't give a temperature in degrees. |

CPU updates every 2 seconds and RAM every 5 seconds. Thermal changes come from system notifications. Both rankings refresh every 2 seconds while the dashboard is open. macOS restricts access to some processes, which still count toward system totals. Sampling pauses when the display sleeps.

## Development

```sh
swift test --disable-xctest
./script/build_and_run.sh --build
```

`--build` creates `dist/ilinstat.app`. Use `--verify` to launch it and check the menu bar, or `--package` to create a universal ZIP and SHA-256 checksum.

To publish, increase `CFBundleShortVersionString` (major.minor.patch) and the build number in [Info.plist](Info.plist). On `main`, [GitHub Actions](.github/workflows/release.yml) runs the tests, checks the packaged app and publishes a release for the new version.
