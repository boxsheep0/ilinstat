# Mac App Store build

This target takes its version from the repository’s `Info.plist` and runs in its own sandbox as `app.ilin.stat`. A GitHub release does not upload a new build to Apple. Only this target compiles the Apple tip menu. A tip is an optional consumable and grants no extra features.

On our test Mac the sandbox couldn't read other processes. This target omits the process sampler, rankings and process history. The café, CPU guessing game and music box use a rolling buffer of up to 60 whole-Mac readings per metric. Apple handles updates. Sparkle is excluded.

Builds starting with 1.12.0 also include a 15-minute in-memory timeline, pressure when macOS reports it and a shareable daily receipt. Only daily counters, durations, peaks and transition flags persist for the receipt. These changes do not affect the 1.10.0 build submitted to Apple.

## Local development

Install Xcode 26 or later and XcodeGen. From the repository root, run

```sh
./script/store_project.sh
```

Open `.build/store/ilinstatStore.xcodeproj` and select your development team. The ilinstatStore scheme uses Coffee.storekit in Debug. Run StoreTests serially on macOS 14 or later. The app itself targets macOS 13. Re-run the script after adding source files or changing Info.plist.

Release archives exclude the local products and tests. Before distribution, configure the three product IDs in App Store Connect and verify them in Apple's sandbox. A local StoreKit test cannot confirm pricing, contracts or availability in App Store Connect. The GitHub release workflow builds only the direct download.
