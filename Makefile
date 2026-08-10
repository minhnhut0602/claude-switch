.PHONY: build install uninstall dmg migrate-datadir

BIN_DIR := $(HOME)/bin
APP_DIR := $(HOME)/Applications
APP_NAME := Claude Switch Bar
APP_BUNDLE := $(APP_DIR)/$(APP_NAME).app
RELEASE_DIR := .build/release

OLD_DATA := $(HOME)/.claude-multi
DATA_DIR := $(HOME)/.claude-switch

CLI_BINARY := $(RELEASE_DIR)/claude-switch
BAR_BINARY := $(RELEASE_DIR)/claude-switch-bar

CLAUDE_ICNS := /Applications/Claude.app/Contents/Resources/electron.icns

build:
	swift build -c release

install: build
	@echo "→ Installing claude-switch…"
	mkdir -p "$(BIN_DIR)"
	cp "$(CLI_BINARY)" "$(BIN_DIR)/claude-switch"
	@echo "  ✓ claude-switch → $(BIN_DIR)/claude-switch"
	@echo ""
	@echo "→ Building menu-bar app wrapper…"
	rm -rf "$(APP_BUNDLE)"
	mkdir -p "$(APP_BUNDLE)/Contents/MacOS"
	cp "$(BAR_BINARY)" "$(APP_BUNDLE)/Contents/MacOS/claude-switch-bar"
	chmod +x "$(APP_BUNDLE)/Contents/MacOS/claude-switch-bar"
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
	@echo '    <string>com.claudeswitch.bar</string>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '    <key>CFBundleExecutable</key>' >> "$(APP_BUNDLE)/Contents/Info.plist"
	@echo '    <string>claude-switch-bar</string>' >> "$(APP_BUNDLE)/Contents/Info.plist"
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
	@command -v claude-switch >/dev/null 2>&1 && echo "  ✓ claude-switch is on PATH" || echo "  ! ~/bin is not on your PATH — add 'export PATH=\"\$$HOME/bin:\$$PATH\"' to your shell config"

DMG_NAME := Claude-Switch-Bar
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
	rm -f "$(BIN_DIR)/claude-switch"
	@echo "  ✓ Removed claude-switch from $(BIN_DIR)"
	@echo "→ Removing menu-bar app…"
	rm -rf "$(APP_BUNDLE)"
	@echo "  ✓ Removed $(APP_BUNDLE)"
	@echo ""
	@if [ -d "$(HOME)/.claude-switch" ]; then \
		echo "! Profile data still exists at ~/.claude-switch/"; \
		echo "  Run 'rm -rf ~/.claude-switch/' to delete all profiles and data."; \
	else \
		echo "  ✓ No profile data found."; \
	fi
	@echo ""
	@echo "Uninstall complete."

# Repoint an install that used the old ~/.claude-multi data dir (pre-rename) at
# ~/.claude-switch. Moves the data dir if needed, then rewrites the hardcoded
# --user-data-dir path in every profile stub app and in profiles.json.
# Idempotent: safe to run repeatedly.
migrate-datadir:
	@echo "→ Migrating data dir to $(DATA_DIR)…"
	@if [ -d "$(OLD_DATA)" ] && [ ! -d "$(DATA_DIR)" ]; then \
		mv "$(OLD_DATA)" "$(DATA_DIR)"; \
		echo "  ✓ Moved $(OLD_DATA) → $(DATA_DIR)"; \
	elif [ -d "$(OLD_DATA)" ] && [ -d "$(DATA_DIR)" ]; then \
		echo "  ! Both $(OLD_DATA) and $(DATA_DIR) exist — leaving both in place."; \
		echo "    Merge manually if needed; this target will only repoint paths."; \
	else \
		echo "  ✓ No $(OLD_DATA) to move."; \
	fi
	@echo "→ Repointing profile stub apps…"
	@found=0; for app in "$(APP_DIR)"/Claude\ -\ *.app; do \
		launcher="$$app/Contents/MacOS/launcher"; \
		if [ -f "$$launcher" ]; then \
			sed -i '' 's|/\.claude-multi/|/.claude-switch/|g' "$$launcher"; \
			echo "  ✓ $$app"; found=1; \
		fi; \
	done; [ "$$found" = 0 ] && echo "  ✓ No profile stub apps found." || true
	@echo "→ Repointing profiles.json…"
	@if [ -f "$(DATA_DIR)/profiles.json" ]; then \
		sed -i '' 's|\.claude-multi/|.claude-switch/|g' "$(DATA_DIR)/profiles.json"; \
		echo "  ✓ $(DATA_DIR)/profiles.json"; \
	else \
		echo "  ✓ No profiles.json found."; \
	fi
	@echo ""
	@echo "Migration complete. Quit and relaunch any open profile apps."
