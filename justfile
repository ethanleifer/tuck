app := "build/Tuck.app"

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

# Drive the real menu bar for about 40 seconds; needs Accessibility and Screen Recording
e2e: build
    mkdir -p build/shots
    swiftc scripts/e2e.swift -o build/e2e
    build/e2e "$PWD/{{app}}" build/shots

# Build and zip for release
zip: build
    ditto -c -k --keepParent {{app}} build/Tuck.zip

# Redraw the app icon
icon:
    swift scripts/icon.swift build/Tuck.iconset
    iconutil -c icns build/Tuck.iconset -o Resources/Tuck.icns

# Delete build output
clean:
    rm -rf build .build
