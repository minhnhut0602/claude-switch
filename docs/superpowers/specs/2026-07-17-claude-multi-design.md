# claude-multi — Design Spec

Date: 2026-07-17
Status: Implemented, verified

## Goal

Independent macOS utility that launches separate local profiles for the Claude
Desktop app. Each profile has its own login state, dock icon, Spotlight/Launchpad
identity, and data directory. Concept modeled on multiclaude.app.

Scope for v1: personal tool proving the core isolation mechanism. Expandable to
open-source / commercial later.

## Reference findings

- Claude Desktop = Electron app. Bundle id `com.anthropic.claudefordesktop`,
  executable `/Applications/Claude.app/Contents/MacOS/Claude`.
- Default user data: `~/Library/Application Support/Claude`.
- Electron honors `--user-data-dir` → isolation lever.
- multiclaude.app ($20, macOS 12+): per-profile process, data dir, dock icon,
  Spotlight/Launchpad tile, menu-bar color badge, non-destructive auto-migration,
  local-only, no cross-device sync.

## Isolation mechanism (chosen: A — stub launcher apps)

Per profile, generate a tiny `.app` bundle with its own `CFBundleIdentifier`,
name, and icon. Its executable is a launcher script that execs the real Claude
binary with `--user-data-dir=<profile data dir>`.

- Native dock / Spotlight / Launchpad identity.
- Tiny footprint (~KB), no ~600MB clone.
- References the real binary ⇒ survives Claude updates.

Rejected: B (full app clones — huge, fragile on update); C (bare scripts — no
native app identity).

## Architecture

Single Swift SwiftPM package.

```
claude-multi (CLI executable) ──uses──> ProfileKit (library)
                                             ├─ ProfileStore    (metadata read/write)
                                             ├─ StubAppBuilder  (generate .app bundles)
                                             ├─ IconTinter      (color-badged icons; later)
                                             └─ ClaudeLocator   (find real Claude.app + binary)
```

Core logic in `ProfileKit` so the future menu-bar app reuses it.

## Profile model & storage

Metadata JSON at `~/.claude-multi/profiles.json`:

```json
{ "profiles": [
  { "id": "work", "name": "Work", "color": "#3B82F6",
    "dataDir": "~/.claude-multi/data/work",
    "appPath": "~/Applications/Claude - Work.app" }
]}
```

Per-profile data dir is the `--user-data-dir` target — fully isolated login/state.

## Stub app bundle

For profile "Work" → `~/Applications/Claude - Work.app`:

- `Info.plist`: unique `CFBundleIdentifier` (`com.claudemulti.work`),
  `CFBundleName` = "Claude - Work", custom icon file reference.
- Executable = launcher script:
  ```sh
  #!/bin/sh
  exec "/Applications/Claude.app/Contents/MacOS/Claude" \
    --user-data-dir="$HOME/.claude-multi/data/work" "$@"
  ```
- Icon: base Claude icon tinted with profile color (IconTinter — later; v1 may
  use plain icon).

## Commands (v1)

- `claude-multi create <name> [--color hex]` — create profile + stub app
- `claude-multi list`
- `claude-multi launch <name>` — open the stub app
- `claude-multi remove <name>` — delete stub; data-dir delete requires confirm
- `claude-multi migrate` — seed a profile from existing
  `~/Library/Application Support/Claude` (copy, non-destructive)

## De-risk spike (FIRST step — gates all further build)

Prove that exec'ing the Claude binary directly with `--user-data-dir`:
1. launches,
2. actually uses the given dir,
3. a second concurrent instance with a different dir runs alongside the first.

If Electron single-instance lock blocks concurrency, investigate per-bundle-id
tricks or launch flags before proceeding. No further build until this passes.

## Error handling

- Claude.app missing → clear error.
- Duplicate profile name → reject.
- `remove` never touches real Claude data; data-dir delete requires explicit confirm.

## Testing

- Unit: ProfileStore round-trip; StubAppBuilder plist/script output; ClaudeLocator.
- Integration/manual: the spike + full create→launch→verify-isolation loop.

## Scope boundaries (YAGNI for v1)

Deferred: menu-bar app, menu-bar color badge, Spotlight polish, icon tinting,
notarization, licensing, cross-device sync.

## Verification (2026-07-17)

**Concurrency proof: PASS**

Two profiles (Alpha, Beta) created and launched concurrently via stub .app bundles.

- Alpha: PID 33272, `--user-data-dir=/Users/nhut.phan/.claude-multi/data/alpha`
- Beta: PID 33305, `--user-data-dir=/Users/nhut.phan/.claude-multi/data/beta`
- Both instances ran simultaneously with independent helper/GPU/network processes.
- Both data directories populated independently (`ls` showed distinct contents).
- Two dock icons present.
- The distinct `CFBundleIdentifier` per profile (`com.claudemulti.alpha`, `com.claudemulti.beta`) prevents Electron's single-instance lock from blocking the second instance.

**Test suite:** 16 tests, 0 failures (`swift build && swift test`).

**Implementation commits:** 11 commits on `master` covering scaffold, Profile,
ProfileStore, ClaudeLocator, StubAppBuilder, ProfileManager, CLI wiring,
migrate command, README, data-dir quoting fix, empty-slug guard.
