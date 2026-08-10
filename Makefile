.PHONY: build install uninstall dmg

BIN_DIR := $(HOME)/bin
APP_DIR := $(HOME)/Applications
APP_NAME := Claude Multi Bar
APP_BUNDLE := $(APP_DIR)/$(APP_NAME).app
RELEASE_DIR := .build/release

CLI_BINARY := $(RELEASE_DIR)/claude-multi
BAR_BINARY := $(RELEASE_DIR)/claude-multi-bar

CLAUDE_ICNS := /Applications/Claude.app/Contents/Resources/electron.icns

build:
	swift build -c release

install: build
	@echo "→ Installing claude-multi…"
	mkdir -p "$(BIN_DIR)"
	cp "$(CLI_BINARY)" "$(BIN_DIR)/claude-multi"
	@echo "  ✓ claude-multi → $(BIN_DIR)/claude-multi"
	@echo ""
	@echo "→ Building menu-bar app wrapper…"
	rm -rf "$(APP_BUNDLE)"
	mkdir -p "$(APP_BUNDLE)/Contents/MacOS"
	cp "$(BAR_BINARY)" "$(APP_BUNDLE)/Contents/MacOS/claude-multi-bar"
	chmod +x "$(APP_BUNDLE)/Contents/MacOS/claude-multi-bar"
	mkdir -p "$(APP_BUNDLE)/Contents/Resources"
	@if [ -f "$(CLAUDE_ICNS)" ]; then \
		cp "$(CLAUDE_ICNS)" "$(APP_BUNDLE)/Contents/Resources/AppIcon.icns"; \
		echo "  ✓ App icon → Resources/AppIcon.icns"; \
	else \
		echo "  ! Claude.app icon not found at $(CLAUDE_ICNS) — app will have no icon"; \
	fi
	@echo '<?xml version="1.0" encoding="UTF-8"?>' > "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '<plist version="1.0">' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '<dict>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '    <key>CFBundleName</key>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '    <string>$(APP_NAME)</string>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '    <key>CFBundleDisplayName</key>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '    <string>$(APP_NAME)</string>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '    <key>CFBundleIdentifier</key>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '    <string>com.claudemulti.bar</string>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '    <key>CFBundleExecutable</key>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '    <string>claude-multi-bar</string>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '    <key>CFBundleIconFile</key>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '    <string>AppIcon</string>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '    <key>CFBundlePackageType</key>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '    <string>APPL</string>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '    <key>CFBundleShortVersionString</key>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '    <string>1.0</string>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '    <key>LSMinimumSystemVersion</key>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '    <string>12.0</string>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '    <key>LSUIElement</key>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '    <true/>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '</dict>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '</plist>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo "  ✓ Menu bar app → $(APP_BUNDLE)"
	@echo ""
	@echo "──────────────────────────────────────────────"
	@echo "  Install complete!"
	@echo ""
	@echo "  SwiftPM ad-hoc-signs binaries on Apple Silicon —"
	@echo "  the menu-bar app should launch without issues."
	@echo '  If macOS blocks it: right-click $(APP_BUNDLE) → Open.'
	@echo ""
	@echo "  → Add to Login Items:"
	@echo '    System Settings > General > Login Items & Extensions'
	@echo '    Drag $(APP_BUNDLE) into the "Open at Login" list'
	@echo "──────────────────────────────────────────────"
	@echo ""
	@command -v claude-multi >/dev/null 2>&1 && echo "  ✓ claude-multi is on PATH" || echo "  ! ~/bin is not on your PATH — add 'export PATH=\"\$$HOME/bin:\$$PATH\"' to your shell config"

DMG_NAME := Claude-Multi-Bar
DMG_STAGE := .build/dmg
DMG_OUT := .build/$(DMG_NAME).dmg

dmg: install
	@echo "→ Building DMG…"
	rm -rf "$(DMG_STAGE)" "$(DMG_OUT)"
	mkdir -p "$(DMG_STAGE)"
	cp -R "$(APP_BUNDLE)" "$(DMG_STAGE)/"
	ln -s /Applications "$(DMG_STAGE)/Applications"
	hdiutil create \
		-volname "$(APP_NAME)" \
		-srcfolder "$(DMG_STAGE)" \
		-ov -format UDZO \
		"$(DMG_OUT)"
	rm -rf "$(DMG_STAGE)"
	@echo "  ✓ DMG → $(DMG_OUT)"

uninstall:
	@echo "→ Removing CLI binary…"
	rm -f "$(BIN_DIR)/claude-multi"
	@echo "  ✓ Removed claude-multi from $(BIN_DIR)"
	@echo "→ Removing menu-bar app…"
	rm -rf "$(APP_BUNDLE)"
	@echo "  ✓ Removed $(APP_BUNDLE)"
	@echo ""
	@if [ -d "$(HOME)/.claude-multi" ]; then \
		echo "! Profile data still exists at ~/.claude-multi/"; \
		echo "  Run 'rm -rf ~/.claude-multi/' to delete all profiles and data."; \
	else \
		echo "  ✓ No profile data found."; \
	fi
	@echo ""
	@echo "Uninstall complete."
