#!/bin/bash
# Offline integration tests. Use only a disposable in-memory key and a fixture app.
set +x
set -euo pipefail
cd "$(dirname "$0")/../.."
root="$PWD"
sparkle=.build/artifacts/sparkle/Sparkle
[[ -x "$sparkle/bin/sign_update" ]] || { echo "Resolve Sparkle with swift package resolve first." >&2; exit 1; }

stage=$(mktemp -d "$root/.build/test-appcast.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
swiftc script/appcast.swift -o "$stage/appcast"
cd "$stage"
mkdir -p .build/artifacts/sparkle ilinstat.app/Contents
ln -s "$root/$sparkle" "$sparkle"
signer="$sparkle/bin/sign_update"

pair=$(swift -e '
    import CryptoKit
    import Foundation
    let key = Curve25519.Signing.PrivateKey()
    print(key.rawRepresentation.base64EncodedString(), key.publicKey.rawRepresentation.base64EncodedString())
')
key=${pair%% *}
public=${pair#* }
cat > Info.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
    <key>CFBundleIdentifier</key><string>io.github.boxsheep0.ilinstat</string>
    <key>CFBundleShortVersionString</key><string>1.2.3</string>
    <key>CFBundleVersion</key><string>42</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>SUFeedURL</key><string>https://github.com/boxsheep0/ilinstat/releases/latest/download/appcast.xml</string>
    <key>SUPublicEDKey</key><string>$public</string>
    <key>SURequireSignedFeed</key><true/>
    <key>SURequireFeedBundleIdentifier</key><true/>
    <key>SUVerifyUpdateBeforeExtraction</key><true/>
    <key>SUSignedFeedFailureExpirationInterval</key><integer>0</integer>
    <key>SUAllowsPackageUpdates</key><false/>
    <key>SUAllowsKeyRotationBeforeExtraction</key><false/>
</dict></plist>
PLIST
cp Info.plist ilinstat.app/Contents/
zip=ilinstat-1.2.3-macOS-universal.zip
ditto -c -k --keepParent --norsrc ilinstat.app "$zip"
shasum -a 256 "$zip" > "$zip.sha256"

reject() {
    local expected="$1"
    shift
    if "$@" >result 2>&1 || ! grep -Fq "$expected" result; then
        echo "Expected rejection with '$expected'." >&2
        exit 1
    fi
    if [[ "$(cat result)" == *"$key"* ]]; then
        echo "Private key leaked to command output." >&2
        exit 1
    fi
}

printf '%s\n' "$key" | ./appcast sign .
./appcast verify .
# Check both signatures with Sparkle's own independent verifier, not just our release script.
xpath() { xmllint --nonet --xpath "string($1)" appcast.xml; }
[[ "$(xpath '/rss/channel/*[local-name()="bundleIdentifier"]')" == io.github.boxsheep0.ilinstat ]]
[[ "$(xpath '/rss/channel/item/*[local-name()="version"]')" == 42 ]]
[[ "$(xpath '/rss/channel/item/enclosure/@url')" == "https://github.com/boxsheep0/ilinstat/releases/download/v1.2.3/$zip" ]]
sig=$(xpath '/rss/channel/item/enclosure/@*[local-name()="edSignature"]')
printf '%s\n' "$key" | "$signer" --ed-key-file - --verify appcast.xml
printf '%s\n' "$key" | "$signer" --ed-key-file - --verify "$zip" "$sig"

cp appcast.xml original.xml
sed -i '' 's/download\/v1.2.3/latest\/download/' appcast.xml
reject "Invalid appcast signature" ./appcast verify .
printf '%s\n' "$key" | "$signer" --ed-key-file - -p --disable-signing-warning appcast.xml
reject "Signed appcast does not match" ./appcast verify .
mv original.xml appcast.xml

reject "Missing or malformed Sparkle private key" ./appcast sign . </dev/null
printf '%s\n' "$public" | reject "Invalid appcast signature" ./appcast sign .
cp Info.plist original.plist
reject_policy() {
    plutil -replace "$@" Info.plist
    printf '%s\n' "$key" | reject "Invalid release metadata" ./appcast sign .
    reject "Invalid release metadata" ./appcast verify .
    cp original.plist Info.plist
}
reject_policy SURequireSignedFeed -bool false
reject_policy SUSignedFeedFailureExpirationInterval -integer 3600
reject_policy SUAllowsPackageUpdates -bool true
reject_policy SUAllowsKeyRotationBeforeExtraction -bool true
plutil -replace CFBundleVersion -string 43 Info.plist
reject "differs from Info.plist" ./appcast verify .
mv original.plist Info.plist

printf 'modified' >> "$zip"
reject "SHA256 mismatch" ./appcast verify .
shasum -a 256 "$zip" > "$zip.sha256"
reject "Invalid Sparkle ZIP signature" ./appcast verify .
echo "Sparkle release checks passed."
