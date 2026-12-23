# Mac App Store build

The Mac target uses the same version as the GitHub build and its own sandbox, `app.ilin.stat`. Only this target compiles the Apple tip menu. A tip is an optional consumable and grants no extra features.

The sandbox cannot enumerate the processes used in the GitHub rankings on our test Mac. This target omits the process sampler and keeps up to 60 recent CPU and memory readings in memory. The café, CPU guessing game and music box use those readings.

## Local development

Install Xcode 26 or later and XcodeGen. From the repository root, run

```sh
./script/store_project.sh
```

Open `.build/store/ilinstatStore.xcodeproj` and select your development team. The ilinstatStore scheme uses Coffee.storekit in Debug. Run StoreTests serially on macOS 14 or later. The app itself targets macOS 13. Re-run the script after adding source files or changing Info.plist.

Release archives exclude the local products and tests. Before distribution, configure the three product IDs in App Store Connect and verify them in Apple's sandbox. A local StoreKit test cannot confirm pricing, contracts or availability in App Store Connect. The GitHub release workflow builds only the direct download.
