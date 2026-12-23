ROOT_DIR := $(shell pwd)
ARCH := $(shell uname -m)
SDK_PATH := $(shell xcrun --show-sdk-path)
TARGET := $(ARCH)-apple-macos14.0
TEST_BIN := $(ROOT_DIR)/build/MarkdownRendererTests
ISLAND_TEST_BIN := $(ROOT_DIR)/build/DynamicIslandTests
INSTALL_TEST_BIN := $(ROOT_DIR)/build/InstallationTests
LOCALIZATION_TEST_BIN := $(ROOT_DIR)/build/LocalizationTests
LAN_TEST_BIN := $(ROOT_DIR)/build/LANTransferTests
SHORTCUT_TEST_BIN := $(ROOT_DIR)/build/ShortcutCommandsTests
KNOWN_HOSTS_TEST_BIN := $(ROOT_DIR)/build/KnownHostsTests

.PHONY: build test run dmg package install preview-demo clean

build:
	@chmod +x scripts/build.sh scripts/install.sh
	@./scripts/build.sh

test:
	@mkdir -p build
	@swiftc -target $(TARGET) -sdk "$(SDK_PATH)" -parse-as-library \
		Sources/Core/Localization.swift \
		Sources/Tools/MarkdownPreview/ThemeCSS.swift \
		Sources/Tools/MarkdownPreview/MarkdownRenderer.swift \
		Sources/Tools/MarkdownPreview/MarkdownRenderer+BlockParser.swift \
		Sources/Tools/MarkdownPreview/MarkdownRenderer+BlockHelpers.swift \
		Sources/Tools/MarkdownPreview/MarkdownRenderer+InlineParser.swift \
		Sources/Tools/MarkdownPreview/MarkdownRenderer+HTMLAndText.swift \
		Tests/MarkdownRendererTests.swift \
		-o $(TEST_BIN)
	@$(TEST_BIN)
	@swiftc -target $(TARGET) -sdk "$(SDK_PATH)" -parse-as-library \
		-framework AppKit -framework Foundation -framework UniformTypeIdentifiers -framework IOKit -framework CoreAudio -framework AudioToolbox -framework EventKit \
		Sources/Core/Localization.swift \
		Sources/Core/UserDefaultsCodable.swift \
		Sources/Tools/DynamicIsland/DynamicIslandModels.swift \
		Sources/Tools/DynamicIsland/DynamicIslandGeometry.swift \
		Sources/Tools/DynamicIsland/DynamicIslandMetrics.swift \
		Sources/Tools/Calendar/CalendarCountdown.swift \
		Sources/Tools/Calendar/SystemCalendarStore.swift \
		Sources/Tools/Calendar/HolidayCalendar.swift \
		Sources/Tools/WebBookmarks/WebBookmarkStore.swift \
		Tests/DynamicIslandTests.swift \
		Tests/DynamicIslandTests+Geometry.swift \
		Tests/DynamicIslandTests+Calendar.swift \
		-o $(ISLAND_TEST_BIN)
	@$(ISLAND_TEST_BIN)
	@swiftc -target $(TARGET) -sdk "$(SDK_PATH)" -parse-as-library \
		-framework AppKit -framework Foundation -framework ServiceManagement \
		Sources/Core/Localization.swift \
		Sources/Tools/Installation/InstallationModels.swift \
		Sources/Tools/Installation/InstallationSupport.swift \
		Tests/InstallationTests.swift \
		-o $(INSTALL_TEST_BIN)
	@$(INSTALL_TEST_BIN)
	@swiftc -target $(TARGET) -sdk "$(SDK_PATH)" -parse-as-library \
		-framework Network -framework Security -framework SystemConfiguration \
		Sources/Core/Localization.swift \
		Sources/Tools/LANTransfer/LANTransferServer.swift \
		Sources/Tools/LANTransfer/LANTransferPage.swift \
		Tests/LANTransferTests.swift \
		-o $(LAN_TEST_BIN)
	@$(LAN_TEST_BIN)
	@swiftc -target $(TARGET) -sdk "$(SDK_PATH)" -parse-as-library \
		Sources/Core/Localization.swift \
		Tests/LocalizationTests.swift \
		-o $(LOCALIZATION_TEST_BIN)
	@$(LOCALIZATION_TEST_BIN) "$(ROOT_DIR)/Resources/Languages"
	@swiftc -target $(TARGET) -sdk "$(SDK_PATH)" -parse-as-library \
		Sources/Core/Localization.swift \
		Sources/Core/UserDefaultsCodable.swift \
		Sources/Tools/ShortcutCommands/ShortcutCommandStore.swift \
		Sources/Tools/ShortcutCommands/TerminalCommandRunner.swift \
		Tests/ShortcutCommandsTests.swift \
		-o $(SHORTCUT_TEST_BIN)
	@$(SHORTCUT_TEST_BIN)
	@swiftc -target $(TARGET) -sdk "$(SDK_PATH)" -parse-as-library \
		Sources/Tools/ServerConnections/KnownHostsStore.swift \
		Tests/KnownHostsTests.swift \
		-o $(KNOWN_HOSTS_TEST_BIN)
	@$(KNOWN_HOSTS_TEST_BIN)

run: build
	@open build/MakeTools.app

dmg: build
	@chmod +x scripts/package-dmg.sh scripts/render-dmg-bg.swift
	@./scripts/package-dmg.sh

package: dmg

install: build
	@./scripts/install.sh

preview-demo:
	@qlmanage -p Samples/demo.md

clean:
	@rm -rf build
