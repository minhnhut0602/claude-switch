# claude-switch

Run multiple isolated Claude Desktop profiles on macOS. Each profile is a real
Mac app (own dock icon + data directory) that launches Claude with its own
`--user-data-dir`.

> Unofficial. Not affiliated with, endorsed by, or sponsored by Anthropic.
> "Claude" is a trademark of Anthropic.

## Requirements
- macOS 12+
- Claude Desktop installed at `/Applications/Claude.app`
- Swift toolchain (Xcode or Command Line Tools), only to build from source

## Install

Download the DMG from [Releases](https://github.com/minhnhut0602/claude-switch/releases/latest)
and drag the app to Applications. It needs an Apple Silicon Mac.

To use the `claude-switch` command in Terminal as well, link the copy inside the
app (version 1.1.3 or later). It is then updated together with the app:

    mkdir -p ~/bin
    ln -sf "/Applications/Claude Switch Bar.app/Contents/Helpers/claude-switch" ~/bin/

### From source

    make install

This builds a release binary, installs `claude-switch` to `~/bin/`, and creates
a menu-bar app at `~/Applications/Claude Switch Bar.app`.

If `~/bin` is not on your `PATH`, add it so the CLI runs from any terminal:

    echo 'export PATH="$HOME/bin:$PATH"' >> ~/.zshrc && source ~/.zshrc

To start the menu-bar app automatically, click its icon and choose **Open at
Login**. On macOS 12, add it by hand in System Preferences, under Users & Groups.

SwiftPM ad-hoc-signs on Apple Silicon, so `open` normally works without
Gatekeeper prompts — if macOS blocks it, right-click the app → Open (once).

## Quick start

1. Install the app (see above).
2. Open **Claude Switch Bar**. It lives in the menu bar and has no dock icon.
3. Click the menu-bar icon → **+ New Profile…** → enter a name (e.g. `Work`),
   pick a color, **Create**. A new `Claude - Work.app` appears in `~/Applications`.
4. Click the profile in the menu (or open its app from Launchpad) to launch
   Claude with that profile's isolated data.
5. Repeat for each identity (Personal, Work, …). Each gets its own dock icon,
   badge color, and `--user-data-dir` — fully separate logins and history.

## Signing in to a profile

    claude-switch signin Work

This lists the other running Claude apps and asks before quitting them, opens
the profile, waits for you to sign in, then reopens the apps it closed. It also
reopens them if you press Ctrl-C or do not finish within 15 minutes.

The other apps have to close because the browser finishes sign-in by opening a
`claude://` link, and macOS sees all profiles as the same app, so the link can go
to the wrong one and leave the profile stuck on the sign-in screen.

The menu-bar app does the same from **Manage Profiles → Work → Sign In…**.

To do it by hand, quit the other Claude apps (Cmd+Q), sign in from the profile's
window, then reopen the regular app with `open -n -a Claude`. Without `-n`, macOS
may just bring the running profile to the front.

This is only needed when signing in, or when connecting a service that returns
to the app through the browser. Signed-in profiles can run side by side.

## Uninstall

    make uninstall

Removes the installed binary and the menu-bar app. Profile data at
`~/.claude-switch/` is kept — delete manually if desired.

## Usage
    claude-switch create Work --color '#3B82F6'
    claude-switch list
    claude-switch launch Work
    claude-switch signin Work                    # sign in with other Claude apps closed
    claude-switch edit Work --color '#EF4444'   # recolor + regen icon
    claude-switch rename Work Job                # rename (moves data + rebuilds app)
    claude-switch migrate Main            # seed from existing Claude data (copy)
    claude-switch remove Work [--delete-data]

Quit a profile before renaming it or removing it with `--delete-data`. Quote
names that contain spaces. `rename` and `migrate` never overwrite data kept by an
earlier `remove`; move or delete it first.

Quit the Claude app you copy from before running `migrate`, and run it from
Terminal rather than from inside Claude. If the copy fails, no profile is created
and you can run it again.

Profiles live in `~/.claude-switch/`; stub apps in `~/Applications/`.

## How it works
Each profile is a tiny `.app` bundle whose launcher execs the real Claude binary
with a per-profile `--user-data-dir`. No copy of Claude — survives Claude updates.

The launcher also sets `CLAUDE_CONFIG_DIR` to `claude-config` inside the
profile's data dir, so Claude Code settings, plugins, history, and telemetry
config are per profile too. New profiles start with an empty config; nothing is
copied from `~/.claude`, which stays in use by the regular Claude app and by
`claude` in a terminal. To use a profile's config in a terminal:

    CLAUDE_CONFIG_DIR=~/.claude-switch/data/work/claude-config claude

Profiles created before this change switch to their own config the next time
they are rebuilt with `edit` or `rename`.

This separates profiles from each other only. Device-wide policies and
monitoring on a managed Mac still apply to every profile.

Each profile's app gets a distinct dock icon: the Claude icon with a colored
corner badge (the profile color) and the profile's initial.

## Menu bar app

The companion menu-bar app (`~/Applications/Claude Switch Bar.app`) shows the
last-launched profile as a colored letter badge in the menu bar.

Click the badge to open the menu:
- **Profiles** — alphabetical list with colored dots. Click one to launch it;
  the badge updates to that profile's color/letter. A checkmark means the
  profile is running.
- **+ New Profile…** — opens a small window (anchored under the icon) to enter
  a name and color, then **Create**. Builds the stub app on the spot.
- **Manage Profiles** — for each profile: **Sign In…**, **Rename…**,
  **Change Color…** and **Remove…**. These do the same as the CLI commands.
  Removing keeps the profile's data unless you tick the box to delete it.
  While a sign-in is running, the menu shows **Cancel Sign-In** instead.
- **Open at Login** — starts the app when you log in to your Mac; a checkmark means
  it is on (macOS 13 or later).
- **Quit** — quits the menu-bar app (does not close running Claude profiles).

The CLI and menu-bar app share the same `~/.claude-switch/profiles.json`, so
profiles created either way show up in both.

## Migrating from an older install

Older builds stored data in `~/.claude-multi/` and baked that path into each
profile stub app. If you're upgrading, repoint everything at `~/.claude-switch/`:

    make migrate-datadir

Moves the data dir (if the new one doesn't exist yet), then rewrites the
`--user-data-dir` path in every profile stub app and in `profiles.json`.
Idempotent. Quit and relaunch any open profile apps afterward.

## Build from source

    swift build -c release

    swift run claude-switch-bar &

## Making a release

    make release VERSION=1.1.0

Signs the menu-bar app with your "Developer ID Application" certificate, sends
the DMG to Apple for notarization, and staples the result. The DMG lands in
`.build/dist/`. The CLI is inside the app, in `Contents/Helpers`. Release builds
run on Apple Silicon only. `make release-dmg` stops before the upload.

Save your notarization login once; it is kept in the Keychain:

    xcrun notarytool store-credentials claude-switch --team-id <TEAM_ID>

All logic lives in `ProfileKit` — a library target shared by both executables.

