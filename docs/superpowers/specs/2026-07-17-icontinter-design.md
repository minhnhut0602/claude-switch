# IconTinter — Design Spec

Date: 2026-07-17
Status: Approved (design), pre-implementation
Follows: 2026-07-17-claude-multi-design.md

## Goal

Give each profile's stub `.app` a distinct dock/Spotlight icon: the Claude base
icon with a solid colored circle badge (profile color) in the bottom-right
corner, containing the profile's white uppercase initial. Fills the deferred
icon-tinting item from the claude-multi v1 spec.

## Badge design (chosen)

- Base = Claude icon.
- Overlay: filled circle, profile color, ~40% of icon diameter, bottom-right.
- White uppercase first letter of profile name centered in circle.
- Letter omitted at sizes below 32px (unreadable) — color-only badge there.

Rejected: color ring border (weak at small sizes), full hue tint (muddy /
off-brand).

## Architecture

New `IconTinter` in `ProfileKit`. `StubAppBuilder.build()` invokes it after
writing the plist and launcher. Pure AppKit rendering (no external deps);
`iconutil` (Apple-supplied) shelled via `Process` to assemble the `.icns`.

```
StubAppBuilder ──uses──> IconTinter
                              ├─ NSColor(hex:)   (color parse)
                              ├─ render(size:)   (one badged bitmap)
                              └─ writeICNS(...)  (iconset -> iconutil -> .icns)
```

## Mechanism

1. Load Claude base icon from `<claudeAppRoot>/Contents/Resources/electron.icns`.
2. For each standard size — 16, 32, 128, 256, 512, plus @2x variants
   (32, 64, 256, 512, 1024) — render:
   - base icon scaled to size,
   - filled circle (profile color), diameter ≈ 0.4 × size, anchored
     bottom-right with a small inset,
   - white uppercase first letter centered in the circle (skip if size < 32).
3. Write PNGs into a temp `icon.iconset/` using Apple names:
   `icon_16x16.png`, `icon_16x16@2x.png`, `icon_32x32.png`, `icon_32x32@2x.png`,
   `icon_128x128.png`, `icon_128x128@2x.png`, `icon_256x256.png`,
   `icon_256x256@2x.png`, `icon_512x512.png`, `icon_512x512@2x.png`.
4. `iconutil -c icns <iconset> -o <bundle>/Contents/Resources/icon.icns`.
5. Delete the temp iconset.

## Plist wiring

`StubAppBuilder` sets `CFBundleIconFile` = `icon` (references
`Contents/Resources/icon.icns`).

## Color parsing

`NSColor(hex:)` helper: accepts `#RRGGBB` or `RRGGBB`. Invalid → throw
`IconTinterError.invalidColor(String)`.

## Wiring & regeneration

- `StubAppBuilder.init` gains `baseIconPath: String` (path to `electron.icns`).
  The CLI/ProfileManager derive it from the located Claude app root.
- `create` regenerates the icon every call, so a color change is reflected.
- Fallback: base icon or `iconutil` failure → log to stderr, skip icon, do NOT
  fail `create` (profile still works with generic icon).

## Error handling

- Invalid hex color → `IconTinterError.invalidColor`, surfaced before bundle
  build so no partial profile is created.
- Missing base icon / iconutil error → non-fatal, warn + continue.

## Testing

- `NSColor(hex:)`: valid `#3B82F6` and `3B82F6` parse to expected components;
  invalid (`xyz`, wrong length) throws.
- `IconTinter.render(size:)`: returns a bitmap of exact pixel dimensions for a
  given size and scale.
- Integration via `StubAppBuilder.build`: `Contents/Resources/icon.icns` exists
  and is non-empty; plist contains `CFBundleIconFile`.
- Manual: create two profiles with different colors, eyeball the dock icons.

## Scope boundaries (YAGNI)

Deferred: custom fonts, gradient/shadow/stroke on badge, multi-char labels,
menu-bar app + live active-profile badge (separate spec), animated icons.
