APP := build/Tuck.app
DEST := /Applications

# Swift Testing isn't on the default search path without a full Xcode.
CLT := /Library/Developer/CommandLineTools/Library/Developer
ifeq ($(shell xcode-select -p),/Library/Developer/CommandLineTools)
TESTFLAGS := -Xswiftc -F$(CLT)/Frameworks -Xlinker -F$(CLT)/Frameworks \
	-Xlinker -rpath -Xlinker $(CLT)/Frameworks -Xlinker -rpath -Xlinker $(CLT)/usr/lib
endif

.PHONY: app run install zip test e2e clean

app: Resources/Tuck.icns
	swift build -c release
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	cp .build/release/Tuck $(APP)/Contents/MacOS/
	cp Resources/Info.plist $(APP)/Contents/
	cp Resources/Tuck.icns $(APP)/Contents/Resources/
	codesign --force --sign - $(APP)

run: app
	-pkill -x Tuck
	open $(APP)

install: app
	-pkill -x Tuck
	rm -rf $(DEST)/Tuck.app
	ditto $(APP) $(DEST)/Tuck.app
	open $(DEST)/Tuck.app

zip: app
	ditto -c -k --keepParent $(APP) build/Tuck.zip

test:
	swift test --scratch-path .build/tests $(TESTFLAGS)

e2e: app
	mkdir -p build/shots
	swiftc scripts/e2e.swift -o build/e2e
	build/e2e $(CURDIR)/$(APP) build/shots

clean:
	rm -rf build .build

Resources/Tuck.icns: scripts/icon.swift
	swift scripts/icon.swift build/Tuck.iconset
	iconutil -c icns build/Tuck.iconset -o $@
