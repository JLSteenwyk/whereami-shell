APP      := WhereAmI
BUILD    := build
BUNDLE   := $(BUILD)/$(APP).app
BINARY   := $(BUNDLE)/Contents/MacOS/$(APP)
APP_DEST := $(HOME)/Applications/$(APP).app

# Make parses target names before the recipe shell sees their quoting.
empty :=
space := $(empty) $(empty)
binary_target := $(subst $(space),\ ,$(BINARY))

.DELETE_ON_ERROR:
.PHONY: test test-tmux test-app install app install-app run-app clean

test:
	./tests/run.sh

test-tmux:
	./tests/tmux-integration.sh

test-app:
	./tests/macos-integration.sh

install:
	./install.sh

app: $(binary_target)

$(binary_target): macos/WhereAmI.swift macos/Info.plist Makefile
	mkdir -p "$(BUNDLE)/Contents/MacOS"
	cp macos/Info.plist "$(BUNDLE)/Contents/Info.plist"
	minimum=$$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' macos/Info.plist) && \
	  swiftc -target "$$(uname -m)-apple-macosx$$minimum" -O -framework Cocoa -framework ServiceManagement -o "$@" macos/WhereAmI.swift
	codesign --force --sign - "$(BUNDLE)"
	codesign --verify --strict "$(BUNDLE)"

install-app: app
	swift macos/install-app.swift "$(BUNDLE)" "$(APP_DEST)"
	open "$(APP_DEST)"

run-app: app
	open "$(BUNDLE)"

clean:
	rm -rf "$(BUILD)"
