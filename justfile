app := "build/Tuck.app"

framework := app / "Contents/Frameworks/Sparkle.framework"

# Source builds stay at 0.0.0 and never update themselves.
version := "0.0.0"

# Swift Testing isn't on the default search path without a full Xcode.
clt := "/Library/Developer/CommandLineTools"
frameworks := clt / "Library/Developer/Frameworks"
libraries := clt / "Library/Developer/usr/lib"
test_flags := if `xcode-select -p` == clt {
    "-Xswiftc -F" + frameworks + " -Xlinker -F" + frameworks + " -Xlinker -rpath -Xlinker " + frameworks + " -Xlinker -rpath -Xlinker " + libraries
} else { "" }

[private]
default:
    @just --list --unsorted

# Build Tuck.app
build:
    swift build -c release
    rm -rf {{app}}
    mkdir -p {{app}}/Contents/MacOS {{app}}/Contents/Resources
    cp .build/release/Tuck {{app}}/Contents/MacOS/
    cp Resources/Info.plist {{app}}/Contents/
    plutil -replace CFBundleShortVersionString -string {{version}} {{app}}/Contents/Info.plist
    plutil -replace CFBundleVersion -string {{version}} {{app}}/Contents/Info.plist
    cp Resources/Tuck.icns {{app}}/Contents/Resources/
    mkdir {{app}}/Contents/Frameworks
    ditto .build/release/Sparkle.framework {{app}}/Contents/Frameworks/Sparkle.framework
    # Only sandboxed apps need Sparkle's XPC services, and only compilers its headers.
    rm -rf {{framework}}/XPCServices {{framework}}/Versions/B/XPCServices
    rm -rf {{framework}}/{Headers,PrivateHeaders,Modules} {{framework}}/Versions/B/{Headers,PrivateHeaders,Modules}
    # Tuck is built for one architecture; Sparkle comes with two.
    for binary in Sparkle Autoupdate Updater.app/Contents/MacOS/Updater; do \
        lipo {{framework}}/Versions/B/$binary -thin `uname -m` -output {{framework}}/Versions/B/$binary; done
    codesign --force --sign - {{framework}}/Versions/B/Autoupdate
    codesign --force --sign - {{framework}}/Versions/B/Updater.app
    codesign --force --sign - {{framework}}
    codesign --force --sign - {{app}}

# Build and run without installing
run: build
    -pkill -x Tuck
    open {{app}}

# Build and install to /Applications
install: build
    -pkill -x Tuck
    rm -rf /Applications/Tuck.app
    ditto {{app}} /Applications/Tuck.app
    open /Applications/Tuck.app

# Test the logic
test:
    swift test --scratch-path .build/tests {{test_flags}}

# Drive the real menu bar for about a minute; needs Accessibility and Screen Recording
e2e: build
    mkdir -p build/shots
    swiftc scripts/e2e.swift -o build/e2e
    build/e2e "$PWD/{{app}}" build/shots

# Check that Tuck refuses a tampered update and installs a real one, about 40 seconds
update-test: build
    scripts/update-test.sh

# Build and zip for release
zip: build
    ditto -c -k --keepParent {{app}} build/Tuck.zip

# Sign build/Tuck.zip and write the feed that installed copies check
[private]
appcast:
    #!/usr/bin/env bash
    set -euo pipefail
    rm -rf build/feed && mkdir -p build/feed && cp build/Tuck.zip build/feed/
    # GitHub Actions passes the key; on a Mac it comes from the keychain.
    key="${SPARKLE_KEY:-$(security find-generic-password -s "Tuck update key" -a tuck -w)}"
    printf %s "$key" | .build/artifacts/sparkle/Sparkle/bin/generate_appcast --ed-key-file - \
        --download-url-prefix "https://github.com/ethanleifer/tuck/releases/download/v{{version}}/" build/feed
    grep -q 'sparkle:edSignature' build/feed/appcast.xml

# Publish a release from this Mac, for when GitHub has no Macs free: just release 0.1.0
release number:
    #!/usr/bin/env bash
    set -euo pipefail
    fail() { echo "error: $1" >&2; exit 1; }
    tag="v{{number}}"
    [[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "use a version like 0.1.0"
    git fetch -q --tags origin main
    [ -z "$(git status --porcelain)" ] || fail "commit or discard your changes first"
    [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || fail "releases come from an up-to-date main"
    ! git rev-parse -q --verify "refs/tags/$tag" >/dev/null || fail "$tag already exists"
    just test
    just version={{number}} zip
    just version={{number}} appcast
    codesign --verify --deep --strict {{app}}
    git tag "$tag"
    git push -q origin "$tag"
    gh release create "$tag" build/Tuck.zip build/feed/appcast.xml --verify-tag --title "Tuck {{number}}" --generate-notes

# Redraw the app icon
icon:
    swift scripts/icon.swift build/Tuck.iconset
    iconutil -c icns build/Tuck.iconset -o Resources/Tuck.icns

# Delete build output
clean:
    rm -rf build .build
