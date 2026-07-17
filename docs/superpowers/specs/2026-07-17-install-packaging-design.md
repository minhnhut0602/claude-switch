# claude-multi Install/Packaging — Design Spec

Date: 2026-07-17
Status: Implemented, verified
Follows: 2026-07-17-claude-multi-design.md, 2026-07-17-icontinter-design.md,
         2026-07-17-claude-multi-bar-design.md

## Goal

Frictionless daily use: `claude-multi` on PATH, menu-bar app auto-starts at
login. Personal machine only — no code-signing, no notarization, no Apple
Developer account.

## Delivery

A `Makefile` at the project root with three targets:

```
make build     → swift build -c release
make install   → copy binaries + build .app wrapper + print login-item instructions
make uninstall → remove binaries + .app + prompt about data dir
```

Nothing else. No shell scripts, no Homebrew, no .dmg.

## Binary install

Only `claude-multi` copied to `~/bin/`:

- `~/.build/release/claude-multi` → `~/bin/claude-multi`

The menu-bar app runs exclusively from its `.app` wrapper — no separate
`~/bin/claude-multi-bar` copy needed.

Assumes `~/bin` is in PATH. The `make install` output prints a PATH setup
reminder if `~/bin` isn't currently on PATH.

`make uninstall` removes `~/bin/claude-multi`. Prompts before removing
`~/.claude-multi/` (the profiles + data directory) — defaults to KEEP.

## Menu-bar .app wrapper

The raw `claude-multi-bar` binary is a headless executable — it sets
`.accessory` activation policy to become menu-bar-only, but it's not a
bundle. To make it a proper Login Item (System Settings > General > Login
Items), we need a `.app` bundle.

### Structure

```
~/Applications/Claude Multi Bar.app/
  Contents/
    MacOS/
      claude-multi-bar    ← release binary copied here
    Info.plist
```

### Info.plist

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>Claude Multi Bar</string>
    <key>CFBundleDisplayName</key>
    <string>Claude Multi Bar</string>
    <key>CFBundleIdentifier</key>
    <string>com.claudemulti.bar</string>
    <key>CFBundleExecutable</key>
    <string>claude-multi-bar</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>LSMinimumSystemVersion</key>
    <string>12.0</string>
    <key>LSUIElement</key>
    <true/>
</dict>
</plist>
```

Key points:
- `CFBundleIdentifier` = `com.claudemulti.bar` — unique, doesn't conflict with
  profile bundle IDs (`com.claudemulti.<profile-id>`).
- `LSUIElement` = `true` — no dock icon, no app menu, pure menu-bar. The
  binary already sets `.accessory` activation policy; this guarantees it
  regardless.
- `CFBundleExecutable` = `claude-multi-bar` — the binary name inside
  `Contents/MacOS/`.

### Build process

The Makefile `install` target creates this structure by:
1. Creating the directory hierarchy.
2. Copying `~/.build/release/claude-multi-bar` into `Contents/MacOS/`.
3. Writing `Info.plist`.
4. `chmod +x` on the executable.

No `iconutil`, no Resources folder — the status icon is rendered at runtime
by `IconTinter`.

`make uninstall` removes the entire `.app` bundle.

## Login item

Manual, documented. After `make install`, the user adds
`~/Applications/Claude Multi Bar.app` to:

**System Settings > General > Login Items & Extensions > Open at Login**

This is one manual step. Zero code — no `SMAppService`, no LaunchAgent plist,
no entitlements.

The `make install` output includes a clear reminder:

```
→ Add to Login Items:
  System Settings > General > Login Items & Extensions > Open at Login
  Drag ~/Applications/Claude Multi Bar.app into the list, or click '+' and navigate there.
```

## First run

SwiftPM ad-hoc-signs binaries on Apple Silicon with no quarantine xattr, so
`open` normally works without Gatekeeper prompts. If macOS does block the app,
right-click → Open is a one-time fallback.

## Makefile structure

```makefile
.PHONY: build install uninstall

build:
    swift build -c release

install: build
    # create ~/bin + copy claude-multi only (bar runs from .app)
    # create .app wrapper with Contents/MacOS/claude-multi-bar + Info.plist
    # print PATH + login-item reminders (Gatekeeper noted as fallback only)

uninstall:
    # remove ~/bin/claude-multi
    # remove ~/Applications/Claude Multi Bar.app
    # prompt about ~/.claude-multi/ (default: keep)
```

## Verification (manual)

| What | How |
|------|-----|
| `claude-multi --help` works from new shell | Open fresh terminal, run `claude-multi` (shows usage) |
| `claude-multi create` still works | Create a test profile from installed binary |
| Menu bar .app launches | `open ~/Applications/Claude\ Multi\ Bar.app` → gray "C" in menu bar |
| `make uninstall` cleans up | Binaries gone, .app gone, data dir warned about |
| Login item survives reboot | After reboot, menu bar icon appears without user action |

## Scope boundaries (YAGNI)

- No code-signing, notarization, Apple Developer account
- No Homebrew formula, .pkg, .dmg
- No `SMAppService` or LaunchAgent auto-registration
- No auto-update mechanism
- No PATH management (user sets up `~/bin` in shell config themselves)
- No `make clean` (use `rm -rf .build`)

## Verification (2026-07-17)

### CLI
- [x] `make install` copies `claude-multi` to `~/bin/`: PASS
- [x] `~/bin/claude-multi create SmokeTest ...` creates profile via installed binary: PASS
- [x] `~/bin/claude-multi list` shows profiles: PASS
- [x] `make uninstall` removes `~/bin/claude-multi`: PASS

### Menu-bar .app
- [x] `make install` creates `~/Applications/Claude Multi Bar.app` with
  correct Info.plist (LSUIElement=true, CFBundleIdentifier=com.claudemulti.bar):
  PASS
- [x] `open ~/Applications/Claude\ Multi\ Bar.app` launches process (PID
  visible in `ps aux`): PASS
- [x] No Gatekeeper prompt (ad-hoc signed, no quarantine xattr): PASS
- [ ] Menu opens, profiles listed with colored dots: MANUAL (need GUI — see
  Task 4 steps below)
- [ ] Status icon appears in menu bar: MANUAL
- [ ] `killall claude-multi-bar` kills the process, re-launch works: PASS

### Uninstall
- [x] `make uninstall` removes binary and .app: PASS
- [x] `~/.claude-multi/` data directory preserved with warning: PASS

### Login item (MANUAL — needs reboot)
- [ ] Menu bar icon appears automatically after reboot/relogin
