# Swift Testing ships with the Command Line Tools but is not on the default search path.
CLT := /Library/Developer/CommandLineTools/Library/Developer
TEST_FLAGS := -Xswiftc -F -Xswiftc $(CLT)/Frameworks \
	-Xlinker -F -Xlinker $(CLT)/Frameworks \
	-Xlinker -rpath -Xlinker $(CLT)/Frameworks \
	-Xlinker -rpath -Xlinker $(CLT)/usr/lib
APP := build/Tide.app

.PHONY: build test lint format app run

build:
	swift build

test:
	swift test --scratch-path .build/tests $(TEST_FLAGS)

lint:
	xcrun swift-format lint --strict --recursive Sources Tests Package.swift

format:
	xcrun swift-format format --in-place --recursive Sources Tests Package.swift

app:
	swift build -c release --product TideApp
	swift build -c release --product TideWatchdog
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS
	cp Resources/Info.plist $(APP)/Contents/Info.plist
	cp .build/release/TideApp $(APP)/Contents/MacOS/Tide
	cp .build/release/TideWatchdog $(APP)/Contents/MacOS/TideWatchdog
	codesign --force --sign - $(APP)/Contents/MacOS/TideWatchdog
	codesign --force --sign - $(APP)

run: app
	open $(APP)
