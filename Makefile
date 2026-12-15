APP := .build/Waypoint.app
RES := $(APP)/Contents/Resources
EXE := $(APP)/Contents/MacOS/Waypoint
SWIFT := xcrun --sdk macosx swiftc -target $(shell uname -m)-apple-macos14.0 -swift-version 6 -parse-as-library
SOURCES := $(wildcard Sources/*.swift)

.PHONY: build run test
build: $(EXE)
	codesign --verify --strict $(APP)

$(EXE): $(SOURCES) Info.plist Resources/Atlantic.png Resources/Waypoint.png Makefile
	mkdir -p $(@D) $(RES) .build/Waypoint.iconset
	cp Info.plist $(APP)/Contents/
	cp Resources/Atlantic.png $(RES)/
	@set -e; for s in 16 32 128 256 512; do \
		sips -z $$s $$s Resources/Waypoint.png --out .build/Waypoint.iconset/icon_$${s}x$$s.png >/dev/null; \
		d=$$((s * 2)); sips -z $$d $$d Resources/Waypoint.png --out .build/Waypoint.iconset/icon_$${s}x$$s@2x.png >/dev/null; \
	done
	iconutil -c icns .build/Waypoint.iconset -o $(RES)/Waypoint.icns
	$(SWIFT) -O $(SOURCES) -o $@
	codesign --force --sign - --timestamp=none $(APP)

run: build
	open $(APP)

test: build
	$(SWIFT) $(filter-out Sources/App.swift,$(SOURCES)) Tests/Checks.swift -o .build/Checks
	cp Tests/client .build/client
	chmod +x .build/client
	.build/Checks
