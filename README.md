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

Color-tinted per-profile icons and menu-bar integration are planned for a future
release. For now each profile app uses the default application icon.
