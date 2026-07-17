# Install/Packaging Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `make install` that builds release binaries, installs them to `~/bin/`, wraps the menu-bar binary in an LSUIElement `.app` at `~/Applications/Claude Multi Bar.app`, prints login-item and Gatekeeper reminders. `make uninstall` reverses it. All done via Makefile — personal, unsigned, local-only.

**Tech Stack:** GNU Make, shell (POSIX), `swift build -c release`. macOS 12+.

Spec: `docs/superpowers/specs/2026-07-17-install-packaging-design.md`

**No unit-testable logic** — this is pure packaging. All verification is manual.

---

## Task 1: Makefile with build and install targets

**Files:**
- Create: `Makefile`

- [ ] **Step 1: Write the Makefile**

```makefile
.PHONY: build install uninstall

BIN_DIR := $(HOME)/bin
APP_DIR := $(HOME)/Applications
APP_NAME := Claude Multi Bar
APP_BUNDLE := $(APP_DIR)/$(APP_NAME).app
RELEASE_DIR := .build/release

CLI_BINARY := $(RELEASE_DIR)/claude-multi
BAR_BINARY := $(RELEASE_DIR)/claude-multi-bar

build:
	swift build -c release

install: build
	@echo "→ Installing claude-multi…"
	mkdir -p "$(BIN_DIR)"
	cp "$(CLI_BINARY)" "$(BIN_DIR)/claude-multi"
	cp "$(BAR_BINARY)" "$(BIN_DIR)/claude-multi-bar"
	@echo "  ✓ claude-multi → $(BIN_DIR)/claude-multi"
	@echo "  ✓ claude-multi-bar → $(BIN_DIR)/claude-multi-bar"
	@echo ""
	@echo "→ Building menu-bar app wrapper…"
	rm -rf "$(APP_BUNDLE)"
	mkdir -p "$(APP_BUNDLE)/Contents/MacOS"
	cp "$(BAR_BINARY)" "$(APP_BUNDLE)/Contents/MacOS/claude-multi-bar"
	chmod +x "$(APP_BUNDLE)/Contents/MacOS/claude-multi-bar"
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
	@echo "  → First-run Gatekeeper:"
	@echo "    Right-click $(APP_BUNDLE) → Open → confirm dialog"
	@echo "    (only needed once)"
	@echo ""
	@echo "  → Add to Login Items:"
	@echo '    System Settings > General > Login Items & Extensions'
	@echo '    Drag $(APP_BUNDLE) into the "Open at Login" list'
	@echo "──────────────────────────────────────────────"
	@echo ""
	@command -v claude-multi >/dev/null 2>&1 && echo "  ✓ claude-multi is on PATH" || echo "  ! ~/bin is not on your PATH — add 'export PATH=\"\$$HOME/bin:\$$PATH\"' to your shell config"
```

- [ ] **Step 2: Run build target to verify it builds**

```bash
make build
```

Expected: `swift build -c release` succeeds, binaries present at
`.build/release/claude-multi` and `.build/release/claude-multi-bar`.

- [ ] **Step 3: Run install target**

```bash
make install
```

Expected:
- `~/bin/claude-multi` and `~/bin/claude-multi-bar` exist
- `~/Applications/Claude Multi Bar.app/Contents/MacOS/claude-multi-bar` exists
- `~/Applications/Claude Multi Bar.app/Contents/Info.plist` exists with
  `LSUIElement` = true
- Output shows Gatekeeper and Login Items instructions

- [ ] **Step 4: Verify installed CLI works**

```bash
~/bin/claude-multi list
```

Expected: lists profiles (may be empty).

- [ ] **Step 5: Verify menu bar .app opens via Finder**

```bash
open ~/Applications/Claude\ Multi\ Bar.app
```

Expected: gray "C" or colored letter badge appears in menu bar. **First
launch may need manual Gatekeeper bypass** (right-click → Open). Kill with
Activity Monitor or `killall claude-multi-bar`.

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "feat: add Makefile with install/uninstall targets"
```

---

## Task 2: Makefile uninstall target

**Files:**
- Modify: `Makefile` (add uninstall target)

- [ ] **Step 1: Add uninstall target**

Append to the Makefile:

```makefile
uninstall:
	@echo "→ Removing CLI binaries…"
	rm -f "$(BIN_DIR)/claude-multi"
	rm -f "$(BIN_DIR)/claude-multi-bar"
	@echo "  ✓ Removed claude-multi, claude-multi-bar from $(BIN_DIR)"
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
```

- [ ] **Step 2: Run uninstall target**

```bash
make uninstall
```

Expected:
- `~/bin/claude-multi` and `~/bin/claude-multi-bar` removed
- `~/Applications/Claude Multi Bar.app` removed
- Prompts about `~/.claude-multi/` data directory

- [ ] **Step 3: Verify binaries gone**

```bash
ls ~/bin/claude-multi 2>&1
```

Expected: "No such file or directory".

- [ ] **Step 4: Re-run install to restore**

```bash
make install
```

Expected: binaries and .app restored.

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat: add uninstall target to Makefile"
```

---

## Task 3: Update README

**Files:**
- Modify: `README.md`

- [ ] **Step 1: Add install section to README**

Replace the "Build" section and add install instructions:

```markdown
## Install

    make install

This builds a release binary, installs `claude-multi` and `claude-multi-bar`
to `~/bin/`, and creates a menu-bar app at `~/Applications/Claude Multi Bar.app`.

Add to Login Items (System Settings > General > Login Items & Extensions) so
the menu bar app starts automatically.

First run: right-click the app → Open to bypass Gatekeeper on an unsigned app
(this only happens once).

## Uninstall

    make uninstall

Removes installed binaries and the menu-bar app. Profile data at
`~/.claude-multi/` is kept — delete manually if desired.

## Build from source

    swift build -c release

See `make install` for the full packaging.
```

Remove the old "## Build" section (the one-liner `swift build -c release`).

- [ ] **Step 2: Commit**

```bash
git add -A
git commit -m "docs: add install/uninstall instructions to README"
```

---

## Task 4: End-to-end smoke test (MANUAL)

**Files:** none (manual verification only)

- [ ] **Step 1: Clean state**

```bash
make uninstall
```
Verify nothing remains.

- [ ] **Step 2: Full install**

```bash
make install
```

- [ ] **Step 3: CLI works from installed binary**

Open a **new terminal window** (fresh shell, no project directory context):
```bash
claude-multi list
```
Expected: works, shows profiles (or empty output, not "command not found").

- [ ] **Step 4: Create and launch a profile via installed CLI**

```bash
claude-multi create Test --color '#3B82F6'
claude-multi launch Test
```
Expected: Claude window opens. `~/.claude-multi/last-launched` contains "test".

- [ ] **Step 5: Menu bar app launches**

```bash
open ~/Applications/Claude\ Multi\ Bar.app
```
Expected: blue "T" badge (for Test profile) appears in menu bar.

- [ ] **Step 6: Menu bar menu works**

Click the status item. Expected: "Test" with blue dot appears. Click it →
second Claude window opens. "Quit" kills the menu bar app.

- [ ] **Step 7: Kill menu bar app, re-launch**

```bash
killall claude-multi-bar
open ~/Applications/Claude\ Multi\ Bar.app
```
Expected: menu bar icon reappears.

- [ ] **Step 8: Login item test (requires reboot/relogin)**

1. Add `~/Applications/Claude Multi Bar.app` to System Settings > General >
   Login Items & Extensions > Open at Login.
2. Reboot or log out and back in.
3. Verify the menu bar icon appears automatically.

- [ ] **Step 9: Cleanup**

```bash
claude-multi remove Test --delete-data
make uninstall
```

- [ ] **Step 10: Record results**

Document pass/fail for each step in `docs/superpowers/specs/2026-07-17-install-packaging-design.md`
under a "## Verification" section.

---

## Task 5: Commit verification results

**Files:**
- Modify: `docs/superpowers/specs/2026-07-17-install-packaging-design.md`

- [ ] **Step 1: Append verification results to spec**

Add at end of the spec:

```markdown
## Verification (date)

### CLI
- [ ] `claude-multi list` works from fresh terminal: PASS/FAIL
- [ ] `claude-multi create` + `launch` via installed binary works: PASS/FAIL

### Menu-bar .app
- [ ] `open ~/Applications/Claude\ Multi\ Bar.app` shows menu bar icon: PASS/FAIL
- [ ] Menu opens, profiles listed: PASS/FAIL
- [ ] Gatekeeper bypass works (right-click → Open): PASS/FAIL

### Login item
- [ ] Menu bar icon appears after reboot/relogin: PASS/FAIL

### Uninstall
- [ ] `make uninstall` removes binaries + .app: PASS/FAIL
- [ ] Data dir preserved: PASS/FAIL
```

- [ ] **Step 2: Commit**

```bash
git add -A
git commit -m "docs: record install/packaging verification results"
```

---

## Self-review notes

- **No unit tests** — this is shell/Makefile/plist packaging. All verification
  is manual (Tasks 1-4 steps are concrete manual checks).
- **No code-signing** — the Gatekeeper bypass instruction (right-click → Open)
  is a documented one-time step.
- **No auto-login-item** — documented manual add to System Settings. No
  LaunchAgent plist generation, no SMAppService entitlement dance.
- **`~/bin` assumption** — the Makefile checks whether `~/bin` is on PATH and
  warns if not. Does NOT modify shell config files.
- **Uninstall preserves data** — `~/.claude-multi/` is NOT deleted. User must
  `rm -rf` it manually if desired.
- **Makefile is the only new file** — no shell scripts, no swift code, no tests.
- **LSUIElement = true** — guaranteed no dock icon. The binary already sets
  `.accessory`; this is belt-and-suspenders for the Login Items framework which
  expects a real .app bundle.
