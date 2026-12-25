# Prefer Xcode's matching SwiftUI and Testing plugins when installed.
ifneq ($(wildcard /Applications/Xcode.app/Contents/Developer),)
export DEVELOPER_DIR ?= /Applications/Xcode.app/Contents/Developer
endif
ifeq ($(DEVELOPER_DIR),)
CLT := /Library/Developer/CommandLineTools/Library/Developer
TEST_FLAGS := -Xswiftc -F -Xswiftc $(CLT)/Frameworks \
	-Xlinker -F -Xlinker $(CLT)/Frameworks \
	-Xlinker -rpath -Xlinker $(CLT)/Frameworks \
	-Xlinker -rpath -Xlinker $(CLT)/usr/lib
endif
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
	swift build $(SWIFT_FLAGS) -c release
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS
	cp Resources/Info.plist $(APP)/Contents/Info.plist
	cp .build/release/TideApp $(APP)/Contents/MacOS/Tide
	cp .build/release/TideWatchdog $(APP)/Contents/MacOS/TideWatchdog
	codesign --force --sign - $(APP)/Contents/MacOS/TideWatchdog
	codesign --force --sign - $(APP)

run: app
	open $(APP)
