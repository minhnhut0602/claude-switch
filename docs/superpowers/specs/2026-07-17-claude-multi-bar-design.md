# claude-multi-bar — Design Spec

Date: 2026-07-17
Status: Approved (design)
Follows: 2026-07-17-claude-multi-design.md, 2026-07-17-icontinter-design.md

## Goal

A macOS menu-bar app (NSStatusItem + SwiftUI) that lets me launch Claude
profiles, create new profiles, and see the last-launched profile as a colored
letter badge in the menu bar. Reuses ALL existing ProfileKit logic — zero
new profile-management code in the UI layer.

## Architecture

New `claude-multi-bar` executable target in the same SwiftPM package.

```
claude-multi-bar (SwiftUI + AppKit NSStatusItem)
  └─ ProfileKit (all logic: ProfileManager, ProfileStore, ClaudeLocator,
                  StubAppBuilder, IconTinter, NSColor(hexString:))
```

No new profile-creation/removal/launch logic in the bar app — every operation
calls through ProfileManager.

## ProfileManager: centralized launch + last-launched tracking

### New type: LastLaunchedTracker

Reads/writes a plain-text profile id at `~/.claude-multi/last-launched`.

```swift
public final class LastLaunchedTracker {
    private let fileURL: URL
    public init(fileURL: URL)
    public func record(id: String) throws
    public func lastLaunchedId() -> String?  // nil if file missing
}
```

- `record` creates parent dirs, writes the id (atomic overwrite).
- `lastLaunchedId` returns nil for missing file; returns the file's trimmed
  content otherwise.

### ProfileManager constructor change

ProfileManager gains a `tracker: LastLaunchedTracker` constructor parameter
(injected, non-optional). All existing call sites updated.

### New method: ProfileManager.launch(id:)

```swift
public func launch(id: String) throws
```

1. Resolve profile by id from store — throws `ProfileStoreError.notFound` if
   missing.
2. Run `/usr/bin/open <profile.appPath>` via Process.
3. Call `tracker.record(id:)`.

This replaces the ad-hoc `openApp()` in CLI.swift. Both CLI `launch` and the
bar app call the same `ProfileManager.launch(id:)` — ensures last-launched
is recorded regardless of which interface launched it.

### IconTinter: new renderBadge method

```swift
public func renderBadge(color: NSColor, letter: String, pixels: Int) throws -> NSBitmapImageRep
```

Renders a colored circle (fills 85% of the canvas) with a centered white
uppercase letter. No base icon — this IS the badge. Letter always shown
(unlike corner-badge render where it's suppressed < 32px — here the circle
is the full canvas, so letters are legible at all sizes).

Used by the status item to render 22pt (@1x = 22px, @2x = 44px) badge images.

Fallback when no last-launched profile: gray circle (#9CA3AF) with white "C".

## Menu-bar app structure

### Status item

On launch and after every menu close:
1. Load profiles from store.
2. Read last-launched id from tracker.
3. Render status icon: colored letter badge for the last-launched profile, or
   gray "C" fallback.
4. Set `statusItem.button?.image` to the rendered NSImage.

### Menu (rebuilt on every menuWillOpen — NSMenuDelegate)

```
┌────────────────────────────┐
│ Claude Multi               │  ← static header (disabled)
├────────────────────────────┤
│ ● Work                     │  ← colored dot + name, action = launch
│ ● Personal                 │
│ ● Project X                │
├────────────────────────────┤
│ + New Profile…             │  ← opens popover
├────────────────────────────┤
│ Quit                       │  ← NSApp.terminate
└────────────────────────────┘
```

- Profile items sorted alphabetically by name.
- Each item: a 10pt colored circle glyph (NSTextAttachment or attributed string)
  + profile name.
- Clicking a profile item calls `ProfileManager.launch(id:)`.
- After launch, rebuild the menu (to update status icon + any state).
- "+ New Profile…" opens a SwiftUI popover anchored to the status item.

### Create popover

SwiftUI `NSHostingView` inside an `NSPopover` (behavior `.transient`):

- **Name** text field — validates slug must not be empty.
- **Color** text field — hex input (#RRGGBB or bare RRGGBB). Live swatch preview
  (colored circle) next to the field. Parse via `NSColor(hexString:)`.
- **Create** button — calls `ProfileManager.create(name:color:)`. On success,
  rebuild the menu, close popover, set the new profile as the status icon.
- Error message inline if name invalid or duplicate.

## Rollback on ProfileManager.create failure

`ProfileManager.create` is atomic: ProfileStore is only written after the stub
app is fully built. If any step fails, an error is thrown and nothing was
persisted. The popover keeps its inputs and shows the error inline. No tear-down
needed.

## Menu freshness

The menu is rebuilt from `ProfileStore.load()` every time `menuWillOpen` fires
(NSMenuDelegate). No in-memory cache. If the CLI adds/removes a profile while
the bar app is running, the menu reflects reality on the next open.

The only cached thing is `lastLaunchedId()` — read on app startup and after
each launch, never on menu open (it only changes on explicit launch, not on
profile add/remove).

## Testing split

### Unit-testable (TDD)

| What | How |
|------|-----|
| LastLaunchedTracker read/write/round-trip | Write id, read back; missing file returns nil |
| LastLaunchedTracker overwrite | Write A, write B, read B |
| ProfileManager.launch records last-launched | Temp tracker file, call launch, verify file content |
| ProfileManager.launch throws for missing profile | launch("nonexistent") throws notFound |
| IconTinter.renderBadge exact dims | 22px → 22×22 rep; 44px → 44×44 rep |
| IconTinter.renderBadge gray "C" fallback | Verify output rep at 22px |

### Manual-only (NSStatusItem + GUI)

- NSStatusItem appears in menu bar with correct badge
- Menu opens, profile list is alphabetical with colored dots
- Clicking a profile launches Claude
- Create popover opens, validation works, creates profile, menu updates
- Status icon updates on launch
- Quit works
- Menu picks up CLI-created profiles on next open

## Scope boundaries (YAGNI — defer)

- Remove/migrate from menu bar (CLI only)
- Live-launch polling (NSWorkspace running apps)
- Preferences window
- Login-item auto-launch
- Code-signing / notarization / packaged .app
- Multi-char labels on status icon
- Animated icon transitions
