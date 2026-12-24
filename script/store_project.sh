#!/bin/bash
# Generate an isolated Xcode app. No account changes, uploads or submissions.
set -euo pipefail
cd "$(dirname "$0")/.."
dir=.build/store
mkdir -p "$dir"
# App Store builds use only Apple's update mechanism.
python3 - "$dir/Info.plist" <<'PY'
import plistlib, sys
with open("Info.plist", "rb") as source:
    info = plistlib.load(source)
with open(sys.argv[1], "wb") as target:
    plistlib.dump({k: v for k, v in info.items() if not k.startswith("SU")}, target, sort_keys=False)
PY
plutil -replace CFBundleIdentifier -string '$(PRODUCT_BUNDLE_IDENTIFIER)' "$dir/Info.plist"
plutil -insert LSApplicationCategoryType -string public.app-category.utilities "$dir/Info.plist"
# StoreKit uses the OS implementation. The app ships no encryption of its own.
plutil -insert ITSAppUsesNonExemptEncryption -bool NO "$dir/Info.plist"
plutil -insert CFBundleDisplayName -string ilinstat "$dir/Info.plist"
plutil -insert CFBundleInfoDictionaryVersion -string 6.0 "$dir/Info.plist"
icons=$dir/ilinstat.iconset
mkdir -p "$icons"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" Assets/ilinstat.png --out "$icons/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "$double" "$double" Assets/ilinstat.png --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$dir/ilinstat.icns"
xcodegen generate --spec Store/project.yml --project-root "$dir" --project "$dir"
