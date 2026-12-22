#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

mode=${1:-run}
case "$mode" in
    run|--install|--install-login|--verify|--build|--debug|--logs|--telemetry) ;;
    *) echo "Usage: $0 [--install|--install-login|--verify|--build|--debug|--logs|--telemetry]" >&2; exit 2 ;;
esac

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
app="$stage/ilinstat.app"
destination="$PWD/dist/ilinstat.app"
id=io.github.boxsheep0.ilinstat
options=(-c release -Xswiftc -Osize)
swift build "${options[@]}"
bin="$(swift build "${options[@]}" --show-bin-path)/ilinstat"

if [[ "$mode" == --install* ]]; then
    destination="$HOME/Applications/ilinstat.app"
fi
if [[ -e "$destination" ]]; then
    existing=$(plutil -extract CFBundleIdentifier raw "$destination/Contents/Info.plist" 2>/dev/null || true)
    [[ "$existing" == "$id" ]] || { echo "Another app exists at $destination" >&2; exit 1; }
fi
mkdir -p "$app/Contents/MacOS"
target="$app/Contents/MacOS/ilinstat"
install -m 755 "$bin" "$target"
strip -x "$target"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
    <key>CFBundleExecutable</key><string>ilinstat</string>
    <key>CFBundleIdentifier</key><string>$id</string>
    <key>CFBundleName</key><string>ilinstat</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0.1</string>
    <key>CFBundleVersion</key><string>2</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
codesign --force --sign - "$app"
codesign --verify --strict "$app"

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
        grep -Eq 'CPU[^%]*[0-9]%.*RAM[^%]*[0-9]%.*fits=true' "$stage/status"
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
