app := "build/Tuck.app"

# Source builds stay at 0.0.0.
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

# Build and zip for release
zip: build
    ditto -c -k --keepParent {{app}} build/Tuck.zip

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
    codesign --verify --strict {{app}}
    git tag "$tag"
    git push -q origin "$tag"
    gh release create "$tag" build/Tuck.zip --verify-tag --title "Tuck {{number}}" --generate-notes

# Redraw the app icon
icon:
    swift scripts/icon.swift build/Tuck.iconset
    iconutil -c icns build/Tuck.iconset -o Resources/Tuck.icns

# Delete build output
clean:
    rm -rf build .build
