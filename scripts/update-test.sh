#!/usr/bin/env bash
# Runs a copy of Tuck, under its own bundle ID, against a local feed: it must refuse a
# tampered update and install a real one by itself. Takes about 40 seconds.
set -euo pipefail
cd "$(dirname "$0")/.."
id=com.ethanleifer.tuck.updatetest
work="$PWD/build/update-test"; feed="$work/feed"; app="$work/Tuck.app"
process="update-test/Tuck.app/Contents/MacOS/Tuck"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
running() { pgrep -f "$process" || true; }
version() { plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist"; }
finish() {
    pkill -f "$process" || true
    [ -z "${server:-}" ] || kill "$server" || true
    "$lsregister" -u "$app" >/dev/null 2>&1 || true
    defaults delete "$id" >/dev/null 2>&1 || true
    rm -rf "$work" "$HOME/Library/Caches/$id"
}
trap finish EXIT
rm -rf "$work"; mkdir -p "$feed"

variant() { # version, destination
    ditto build/Tuck.app "$2"
    plutil -replace CFBundleIdentifier -string "$id" "$2/Contents/Info.plist"
    plutil -replace CFBundleShortVersionString -string "$1" "$2/Contents/Info.plist"
    plutil -replace CFBundleVersion -string "$1" "$2/Contents/Info.plist"
    plutil -replace SUFeedURL -string "http://127.0.0.1:8437/appcast.xml" "$2/Contents/Info.plist"
    plutil -replace NSAppTransportSecurity -json '{"NSAllowsArbitraryLoads":true}' "$2/Contents/Info.plist"
    codesign --force --sign - "$2" 2>/dev/null
}
launch() {
    defaults delete "$id" SULastCheckTime >/dev/null 2>&1 || true
    defaults write "$id" welcomed -bool true
    open -g "$app"
}
variant 0.0.1 "$app"
variant 0.0.2 "$work/new/Tuck.app"
ditto -c -k --keepParent "$work/new/Tuck.app" "$feed/Tuck.zip"
security find-generic-password -s "Tuck update key" -a tuck -w | tr -d '\n' |
    .build/artifacts/sparkle/Sparkle/bin/generate_appcast --ed-key-file - --download-url-prefix "http://127.0.0.1:8437/" "$feed" >/dev/null
python3 -m http.server 8437 --bind 127.0.0.1 --directory "$feed" >"$work/server.log" 2>&1 & server=$!

# Same length, one byte changed.
cp "$feed/Tuck.zip" "$work/good.zip"
python3 -c 'import sys; f=open(sys.argv[1],"r+b"); f.seek(5000); b=f.read(1); f.seek(5000); f.write(bytes([b[0]^1]))' "$feed/Tuck.zip"
launch; sleep 14
grep -q "GET /Tuck.zip" "$work/server.log" || { echo "FAIL never downloaded"; cat "$work/server.log"; exit 1; }
[ "$(version)" = 0.0.1 ] && [ -n "$(running)" ] && echo "PASS refuses a tampered update" || { echo "FAIL tampered: $(version)"; exit 1; }
pkill -f "$process"; sleep 1

cp "$work/good.zip" "$feed/Tuck.zip"
launch
seen="" # every process ID, in order: the relaunch can come within a second
for _ in $(seq 150); do
    now=$(running)
    [ -z "$now" ] || [[ " $seen " == *" $now "* ]] || seen="$seen $now"
    [ "$(wc -w <<<"$seen")" -lt 2 ] || break
    sleep 0.2
done
sleep 1
[ "$(version)" = 0.0.2 ] && echo "PASS installs a real update" || { echo "FAIL still $(version)"; cat "$work/server.log"; exit 1; }
[ "$(wc -w <<<"$seen")" -ge 2 ] && [ -n "$(running)" ] && echo "PASS relaunches itself" || { echo "FAIL not relaunched, saw$seen"; exit 1; }
codesign --verify --deep --strict "$app" && echo "PASS signature intact"
