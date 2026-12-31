.PHONY: build install uninstall dmg release-dmg release migrate-datadir

BIN_DIR := $(HOME)/bin
APP_DIR := $(HOME)/Applications
APP_NAME := Claude Switch Bar
APP_BUNDLE := $(APP_DIR)/$(APP_NAME).app
RELEASE_DIR := .build/release
VERSION ?= 1.0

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
	rm -f "$(BIN_DIR)/claude-switch"  # may link into the downloaded app
	cp "$(CLI_BINARY)" "$(BIN_DIR)/claude-switch"
	@echo "  ✓ claude-switch → $(BIN_DIR)/claude-switch"
	@echo ""
	@echo "→ Building menu-bar app wrapper…"
	@if [ -f "$(CLAUDE_ICNS)" ]; then \
		scripts/make-app.sh "$(BAR_BINARY)" "$(APP_BUNDLE)" "$(VERSION)" "$(CLAUDE_ICNS)"; \
	else \
		echo "  ! Claude.app icon not found at $(CLAUDE_ICNS) — app will have no icon"; \
		scripts/make-app.sh "$(BAR_BINARY)" "$(APP_BUNDLE)" "$(VERSION)"; \
	fi
	@echo "  ✓ Menu bar app → $(APP_BUNDLE)"
	@echo ""
	@echo "──────────────────────────────────────────────"
	@echo "  Install complete!"
	@echo ""
	@echo "  SwiftPM ad-hoc-signs binaries on Apple Silicon —"
	@echo "  the menu-bar app should launch without issues."
	@echo '  If macOS blocks it: right-click $(APP_BUNDLE) → Open.'
	@echo ""
	@echo "  → To start it automatically: click its menu-bar icon → Open at Login."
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

# Signed DMG for other Macs. Needs a "Developer ID Application" certificate.
SIGN_ID ?= Developer ID Application
NOTARY_PROFILE ?= claude-switch
DIST := .build/dist
DIST_APP := $(DIST)/stage/$(APP_NAME).app
DIST_DMG := $(DIST)/$(DMG_NAME)-$(VERSION).dmg

release-dmg: build
	rm -rf "$(DIST)/stage" "$(DIST_DMG)"
	mkdir -p "$(DIST)/stage"
	swift scripts/make-icon.swift "$(DIST)/AppIcon.icns"
	scripts/make-app.sh "$(BAR_BINARY)" "$(DIST_APP)" "$(VERSION)" "$(DIST)/AppIcon.icns"
	mkdir -p "$(DIST_APP)/Contents/Helpers"
	cp "$(CLI_BINARY)" "$(DIST_APP)/Contents/Helpers/claude-switch"
	codesign --force --options runtime --timestamp --identifier com.claudeswitch.cli --sign "$(SIGN_ID)" "$(DIST_APP)/Contents/Helpers/claude-switch"
	codesign --force --options runtime --timestamp --sign "$(SIGN_ID)" "$(DIST_APP)"
	codesign --verify --deep --strict "$(DIST_APP)"
	ln -s /Applications "$(DIST)/stage/Applications"
	hdiutil create -quiet -volname "$(APP_NAME)" -srcfolder "$(DIST)/stage" -ov -format UDZO "$(DIST_DMG)"
	codesign --timestamp --sign "$(SIGN_ID)" "$(DIST_DMG)"
	@echo "  ✓ Signed, not notarized yet → $(DIST_DMG)"

# Uploads the DMG to Apple and waits for the result.
release: release-dmg
	xcrun notarytool submit "$(DIST_DMG)" --keychain-profile "$(NOTARY_PROFILE)" --wait
	xcrun stapler staple "$(DIST_DMG)"
	spctl --assess --type open --context context:primary-signature "$(DIST_DMG)"
	@echo "  ✓ Notarized → $(DIST_DMG)"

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
