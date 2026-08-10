# claude-switch

Run multiple isolated Claude Desktop profiles on macOS. Each profile is a real
Mac app (own dock icon + data directory) that launches Claude with its own
`--user-data-dir`.

> Unofficial. Not affiliated with, endorsed by, or sponsored by Anthropic.
> "Claude" is a trademark of Anthropic. The CLI binary is named `claude-multi`.

## Requirements
- macOS 12+
- Claude Desktop installed at `/Applications/Claude.app`
- Swift toolchain

## Install

    make install

This builds a release binary, installs `claude-multi` to `~/bin/`, and creates
a menu-bar app at `~/Applications/Claude Multi Bar.app`.

Add to Login Items (System Settings > General > Login Items & Extensions) so
the menu bar app starts automatically. SwiftPM ad-hoc-signs on Apple Silicon,
so `open` normally works without Gatekeeper prompts — if macOS blocks it,
right-click the app → Open (once).

## Uninstall

    make uninstall

Removes the installed binary and the menu-bar app. Profile data at
`~/.claude-multi/` is kept — delete manually if desired.

## Usage
    claude-multi create Work --color '#3B82F6'
    claude-multi list
    claude-multi launch Work
    claude-multi migrate Main            # seed from existing Claude data (copy)
    claude-multi remove Work [--delete-data]

Profiles live in `~/.claude-multi/`; stub apps in `~/Applications/`.

## How it works
Each profile is a tiny `.app` bundle whose launcher execs the real Claude binary
with a per-profile `--user-data-dir`. No copy of Claude — survives Claude updates.

Each profile's app gets a distinct dock icon: the Claude icon with a colored
corner badge (the profile color) and the profile's initial.

## Menu bar app

The companion menu-bar app (`~/Applications/Claude Multi Bar.app`) shows the
last-launched profile as a colored letter badge in the menu bar. Open the menu
to launch profiles, create new ones, or quit. Alphabetical profile list with
colored dots.

## Build from source

    swift build -c release

    swift run claude-multi-bar &

All logic lives in `ProfileKit` — a library target shared by both executables.
