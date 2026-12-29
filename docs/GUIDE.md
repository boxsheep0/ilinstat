# ilinstat guide

[← ilinstat](../README.md) · **English** · [繁體中文](GUIDE.zh-Hant.md) · [简体中文](GUIDE.zh-Hans.md)

[Install](#install) · [Updates](#updates) · [Settings](#make-it-yours) · [Readings](#understand-the-readings) · [Playground](#playground) · [Build from source](#build-from-source) · [Development](#development)

## Install

One download works on Apple silicon and Intel Macs running macOS 13 or later. Liquid Glass is available on macOS 26 and later.

1. Open the [latest release](https://github.com/boxsheep0/ilinstat/releases/latest). Under **Assets**, download the file ending in `macOS-universal.zip`.
2. Double-click the ZIP. If you’re updating, quit ilinstat from the menu bar first.
3. Move `ilinstat.app` to your Applications folder (`~/Applications`) and open it. Look for the readings in the menu bar.

The download is ad hoc signed and hasn’t been notarized by Apple. If macOS blocks it, read [Apple’s guidance on opening apps safely](https://support.apple.com/en-us/102445). You can also [build it on your Mac](#build-from-source).

## Updates

**Still on 1.10.0 or earlier?** Follow the [installation steps](#install) once to replace your copy. Starting with 1.11.0, the GitHub edition can update itself. Apple handles updates for the Mac App Store edition.

Right-click the readings or go to **Settings → Updates…**. Choose **Check for Updates…** at any time. A download icon replaces **⋯** when an update is available.

- **Check daily** is on by default. Turn it off for manual checks only.
- **Auto-download and install on quit** is off by default. Turn it on to install the next update when you quit ilinstat.

Sparkle checks GitHub for releases and verifies the signatures on the update list and download. Your Mac’s readings stay local. [Privacy details](PRIVACY.md)

## Make it yours

Click the ilinstat readings to open the [dashboard](../Assets/dashboard-en.jpg). New users can pick **Classic** (percentages), **Minimal** (ring, bar and thermal icon), **Hong Kong** (Office Worker, Overtime and Cantonese) or **Skip**. Upgrading keeps your existing display settings.

Open the gear → **Appearance** to change presets or customize one. Drag the 0–100% preview to try a load without affecting real readings. Show CPU, RAM and thermal state independently. At least one item stays visible.

**Only When Needed** replaces your readings with a cat. CPU at 80% or more for 10 seconds reveals the enabled readings, with CPU and RAM as numbers. At 60% or less for 15 seconds, the cat returns. Each change needs at least two real samples. Keep CPU or RAM visible to use this mode. Changes are saved locally. Esc closes the panel.

| To change | Choose |
| --- | --- |
| What your Mac says when it heats up | **Personality**. Pick a preset or enter up to 10 characters or emoji per state in **Custom**. Blank entries use the standard wording. |
| CPU and RAM | Pick one of 11 styles for each. Keep the system’s monochrome look or turn on **Color accents**. **Compact menu bar** hides extra labels. |
| Thermal state | **Text** shows your words. **Icon** shows wind, heat waves or flames. |
| Language and type | Follow macOS or pick English, Traditional Chinese or Simplified Chinese. Choose separate [Latin and CJK fonts](../Assets/fonts.png) for the menu bar and dashboard. |
| How often readings change | **Monitoring → Update intervals** sets CPU, RAM and rankings independently from 1 to 60 seconds. Defaults are 2, 5 and 2 seconds. Rankings are specific to the GitHub edition. |

Right-click the readings or click **⋯** to toggle **Open at Login** or quit.

### From nap to desk flip

<img src="../Assets/meters-en.png" width="684" alt="Cat Eyes, Overtime, Ink, Moon Phase, Petri Dish, Apple Bite and Office Worker at six usage levels, in monochrome and color">

Try **Office Worker** for CPU and **Overtime** for RAM. The worker naps through 20%, gets coffee at 21%, types at 41%, speeds up at 61%, blurs at 81% and flips the desk at 96%. Each lit window represents about 1/16 of RAM.

**Ink** thickens the letters in your chosen font. **Cat Eyes** blink and break a sweat at critical heat. macOS **Reduce Motion** turns off blinks and brief reactions. Process groups then expand and collapse instantly. Hover or use VoiceOver for the percentages and actual thermal state.

## Understand the readings

Each CPU and RAM ring on the dashboard has a small clock beside it. Click the ring or the clock to see the last 15 minutes of usage, peak times and thermal changes. The chart starts with your first readings. Gaps show missing observations, including display sleep. Use the back arrow to return. Pin the dashboard to keep it visible while you work.

- **CPU** splits time into user, system and idle. All cores together count as 100%. The first ranking needs two samples.
- **RAM** estimates app, wired and compressed memory, excluding the file cache. Individual processes are ranked by memory footprint, so the figures won’t add up to the total.
- **Thermal state** comes from macOS and describes the whole Mac. Hover over the menu bar or dashboard’s thermal label for the actual state. VoiceOver reads it too. macOS reports four levels here, without a temperature in degrees.

The **Pressure** indicator beside RAM comes from macOS. It can read **Unknown** until macOS provides a signal. Even high RAM usage alone doesn’t tell you how hard the system is working to free memory.

### GitHub rankings

**Settings → Monitoring** lets you choose 5–10 entries per list (default 5). **Group by App** combines accessible helpers before ranking. Click an expandable app to see its processes or turn grouping off to rank individual processes. Hover over a process for its full name and PID. Pause freezes both lists while monitoring continues. Resume jumps to the latest sample.

**Remember top processes for 15 min** is off by default. Turn it on to see the leading individual CPU and RAM processes at each recorded time, even with grouping on. The process scan follows the rankings interval with the dashboard open and runs every 15 seconds when closed. Each entry shows its own sample time. An unavailable value appears as a dash. A nearby sample can’t prove what caused a spike. Turning this off or quitting clears the log.

Monitoring works offline. macOS hides some processes, but they still count toward system totals. The **Mac App Store edition** uses whole-Mac readings for trends and games. It has no process rankings. Its 1.10.0 build predates the 15-minute chart and daily receipt.

## Playground

Click the controller, then **Today** for a receipt from 蘋記冰室. It tracks time with ilinstat running and the display awake, peak CPU and RAM, and overtime at 80% CPU or more. Reaching 96% CPU counts one desk flip. Entering critical heat counts one sweaty cat. Staying there earns no extra drama. Counts follow the readings regardless of your menu style and reset at local midnight. **Copy Image** or **Share…** exports just the receipt.

The games below use individual processes in the GitHub edition and whole-Mac readings in the Mac App Store edition. The back arrow returns to the dashboard.

- **蘋記冰室** serves iced lemon tea, milk tea, a buttered pineapple bun or claypot rice according to the actual thermal state. The CPU leader cooks and the RAM leader hogs a seat. Preview any dish, then choose **Live**.
- **Happy Valley CPU Cup** lets you pick one of five runners. The next CPU reading decides the winner, even if a newcomer beats them all. Leaving cancels the race. Your current and best streaks stay on your Mac.
- **Memory Music Box** plays the RAM list in order and back again, with bass and broken chords. Names set pitch and memory use sets note length. The paper roll follows the sound. Press **Play** to listen. Switching tabs or closing the panel stops playback.

## Build from source

You’ll need Xcode or Command Line Tools with the macOS 26 SDK or later. In Terminal, run the following commands.

```sh
git clone https://github.com/boxsheep0/ilinstat.git
cd ilinstat
./script/build_and_run.sh --install
```

The first build downloads Sparkle via Swift Package Manager. The script builds, signs and launches `~/Applications/ilinstat.app`. Use `--install-login` to also enable Open at Login. If you maintain a custom build, turn off daily checks to avoid replacing it with an official release.

## Development

Run these commands from the repository root.

```sh
swift test --disable-xctest
./script/build_and_run.sh --build
```

- `--build` creates `dist/ilinstat.app` without launching it.
- `--verify` stops the running copy, launches the local build and checks the menu bar layout.
- `--package` builds and verifies the universal ZIP and writes a SHA-256 checksum in `dist/`.

To publish, increase both `CFBundleShortVersionString` (major.minor.patch) and `CFBundleVersion` in [Info.plist](../Info.plist). On `main`, [GitHub Actions](../.github/workflows/release.yml) runs the tests, builds and verifies the universal app, signs the ZIP and `appcast.xml` with the Sparkle release key, then publishes and verifies the release. Building locally needs no private key.
