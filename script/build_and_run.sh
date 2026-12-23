#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

mode=${1:-run}
case "$mode" in
    run|--install|--install-login|--verify|--build|--package|--debug|--logs|--telemetry) ;;
    *) echo "Usage: $0 [--install|--install-login|--verify|--build|--package|--debug|--logs|--telemetry]" >&2; exit 2 ;;
esac

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
app="$stage/ilinstat.app"
destination="$PWD/dist/ilinstat.app"
id=$(plutil -extract CFBundleIdentifier raw Info.plist)
options=(-c release -Xswiftc -Osize)
# With Xcode 27, Clang can mistake the macOS 13 deployment target for the SDK
# version and select legacy controls. Pass the active SDK to the link step.
sdk_version=$(xcrun --sdk macosx --show-sdk-version)
if [[ "$sdk_version" == 27.* ]]; then
    sdk=$(xcrun --sdk macosx --show-sdk-path)
    options+=(-Xswiftc -Xclang-linker -Xswiftc "-isysroot$sdk")
fi
if [[ "$mode" == --package ]]; then
    options+=(--arch arm64 --arch x86_64)
fi
swift build "${options[@]}"
bin="$(swift build "${options[@]}" --show-bin-path)/ilinstat"

if [[ "$mode" == --install* ]]; then
    destination="$HOME/Applications/ilinstat.app"
fi
if [[ "$mode" != --package && -e "$destination" ]]; then
    existing=$(plutil -extract CFBundleIdentifier raw "$destination/Contents/Info.plist" 2>/dev/null || true)
    [[ "$existing" == "$id" ]] || { echo "Another app exists at $destination" >&2; exit 1; }
fi
mkdir -p "$app/Contents/MacOS"
target="$app/Contents/MacOS/ilinstat"
install -m 755 "$bin" "$target"
strip -x "$target"
install -m 644 Info.plist "$app/Contents/Info.plist"
icons="$stage/ilinstat.iconset"
mkdir -p "$icons" "$app/Contents/Resources"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" Assets/ilinstat.png --out "$icons/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "$double" "$double" Assets/ilinstat.png --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/ilinstat.icns"
for dish in 0 1 2 3; do
    install -m 644 "Assets/Cafe/dish-$dish.png" "$app/Contents/Resources/"
done
codesign --force --sign - "$app"
codesign --verify --strict "$app"

if [[ "$mode" == --package ]]; then
    version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
    [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Invalid version: $version" >&2; exit 1; }
    zip="ilinstat-$version-macOS-universal.zip"
    ditto -c -k --keepParent --norsrc "$app" "$stage/$zip"
    ditto -x -k "$stage/$zip" "$stage/check"
    unpacked="$stage/check/ilinstat.app"
    codesign --verify --strict --all-architectures "$unpacked"
    for arch in arm64 x86_64; do
        lipo "$unpacked/Contents/MacOS/ilinstat" -verify_arch "$arch"
    done
    mkdir -p dist
    mv "$stage/$zip" dist/
    (cd dist && shasum -a 256 "$zip" > "$zip.sha256")
    echo "$PWD/dist/$zip"
    exit 0
fi

if [[ "$mode" != --build ]]; then
    # Stop only our own builds, never a process selected solely by name.
    while read -r pid; do
        case "$(ps -ww -p "$pid" -o comm=)" in
            "$PWD/dist/ilinstat.app/Contents/MacOS/ilinstat"|"$HOME/Applications/ilinstat.app/Contents/MacOS/ilinstat")
                kill "$pid" ;;
        esac
    done < <(pgrep -x ilinstat || true)
fi

mkdir -p "$(dirname "$destination")"
ditto "$app" "$destination"
codesign --verify --strict "$destination"
target="$destination/Contents/MacOS/ilinstat"
echo "$destination"
case "$mode" in
    --build) exit 0 ;;
    --debug) lldb -- "$target" ;;
    --verify|--install|--install-login)
        args=(--verify)
        if [[ "$mode" == --install-login ]]; then args+=(--enable-login); fi
        /usr/bin/open -g -n --stdout "$stage/status" "$destination" --args "${args[@]}"
        for _ in {1..32}; do
            [[ -s "$stage/status" ]] && break
            sleep 0.25
        done
        [[ -s "$stage/status" ]] || { echo "No status item report" >&2; exit 1; }
        cat "$stage/status"
        grep -Eq '[0-9]+%[^%]*[0-9]+%[^|]+[|] fits=true' "$stage/status"
        ps -ww -p "$(pgrep -x ilinstat)" -o comm= | grep -Fx "$target"
        if [[ "$mode" == --install-login ]]; then
            grep -q 'login=true' "$stage/status" || { echo "Check Login Items in System Settings" >&2; exit 1; }
        fi
        ;;
    --logs|--telemetry)
        /usr/bin/open -g -n "$destination"
        /usr/bin/log stream --info --predicate 'process == "ilinstat"' ;;
    run) /usr/bin/open -g -n "$destination" ;;
esac
