# claude-multi

Run multiple isolated Claude Desktop profiles on macOS. Each profile is a real
Mac app (own dock icon + data directory) that launches Claude with its own
`--user-data-dir`.

## Requirements
- macOS 12+
- Claude Desktop installed at `/Applications/Claude.app`
- Swift toolchain

## Build
    swift build -c release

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

Menu-bar integration is planned for a future release.

## Menu bar app

A companion menu-bar app is included:

    swift run claude-multi-bar &

It shows the last-launched profile as a colored letter badge in the menu bar.
Open the menu to launch profiles, create new ones, or quit. Alphabetical
profile list with colored dots.
