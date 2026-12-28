# Doppio: build, test, install. Command Line Tools are enough (no Xcode).
SWIFT       ?= swift
# Swift 6.4 calls this flag deprecated, but with the Command Line Tools alone its default build system does not
# start, not even for an empty package (“Could not initialize build system”). So the flag stays.
BUILD_FLAGS := --build-system native
DEV_DIR     := $(shell xcode-select -p 2>/dev/null)
# Command Line Tools keep Swift Testing, and a library it loads, outside the default search paths.
ifneq (,$(findstring CommandLineTools,$(DEV_DIR)))
TESTING_FW  := $(DEV_DIR)/Library/Developer/Frameworks
TESTING_LIB := $(DEV_DIR)/Library/Developer/usr/lib
TEST_FLAGS  := -Xswiftc -F$(TESTING_FW) -Xlinker -rpath -Xlinker $(TESTING_FW) -Xlinker -rpath -Xlinker $(TESTING_LIB)
endif
APP         := build/Doppio.app
SNAPSHOTS   := build/snapshots
ICON_TOOL   := .build/doppio-icon
IMAGE_TOOL  := .build/doppio-readme-images

.PHONY: help build test app icon run-mock snapshots readme-images install claude-code uninstall clean

ifeq ($(shell id -u),0)
$(error Run make without sudo: make install and make uninstall ask for your password themselves)
endif

help: ## list the targets
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-14s %s\n", $$1, $$2}'

build: ## debug build
	$(SWIFT) build $(BUILD_FLAGS)

test: ## unit tests (nothing changes the Mac's power settings)
	$(SWIFT) test $(BUILD_FLAGS) $(TEST_FLAGS)

# The recovery guide goes in once per UI language (en.lproj from RECOVERY.md, pl.lproj from RECOVERY.pl.md); the
# app opens the one of the language macOS picks for it.
app: ## build/Doppio.app: release build, ad-hoc signed, no sudo
	$(SWIFT) build -c release $(BUILD_FLAGS)
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Helpers $(APP)/Contents/Resources/en.lproj $(APP)/Contents/Resources/pl.lproj
	cp Resources/Info.plist $(APP)/Contents/Info.plist
	cp Resources/AppIcon.icns $(APP)/Contents/Resources/AppIcon.icns
	cp RECOVERY.md $(APP)/Contents/Resources/en.lproj/RECOVERY.md
	cp RECOVERY.pl.md $(APP)/Contents/Resources/pl.lproj/RECOVERY.md
	cp .build/release/Doppio $(APP)/Contents/MacOS/Doppio
	cp .build/release/doppiod $(APP)/Contents/Helpers/doppiod
	codesign --force --sign - --identifier com.doppio.helper $(APP)/Contents/Helpers/doppiod
	codesign --force --sign - --identifier com.doppio.app $(APP)
	@echo "Built $(APP)"

icon: ## redraw Resources/AppIcon.icns from scripts/icon.swift
	mkdir -p .build
	swiftc -O scripts/icon.swift -o $(ICON_TOOL)
	rm -rf .build/AppIcon.iconset
	$(ICON_TOOL) .build/AppIcon.iconset
	iconutil -c icns .build/AppIcon.iconset -o Resources/AppIcon.icns

run-mock: app ## try the menu without the helper: installs nothing, leaves sleep alone
	open -n $(APP) --args --mock-helper

snapshots: app ## render the menu's header, icons, windows and structure in English and Polish to build/snapshots
	rm -rf $(SNAPSHOTS)
	$(APP)/Contents/MacOS/Doppio --snapshot $(SNAPSHOTS)/en -AppleLanguages '(en)'
	$(APP)/Contents/MacOS/Doppio --snapshot $(SNAPSHOTS)/pl -AppleLanguages '(pl)'

readme-images: snapshots ## redraw the README's pictures (docs/images) from the snapshots
	mkdir -p .build
	swiftc -O scripts/readme-images.swift -o $(IMAGE_TOOL)
	$(IMAGE_TOOL) $(SNAPSHOTS) docs/images

# The installer copies the built app. The original goes, or Spotlight would show two Doppios.
install: app ## install Doppio and its helper (asks for your password)
	sudo ./scripts/install.sh $(APP)
	rm -rf $(APP)

claude-code: ## let Claude Code put the Mac to sleep: adds the skill and its permissions to ~/.claude
	@./scripts/claude-code.sh

uninstall: ## remove Doppio, its helper and their files (asks for your password)
	sudo ./scripts/uninstall.sh

clean: ## remove the build products
	rm -rf .build build
