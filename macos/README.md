# Falcão Token Router — macOS

The macOS app: an island around the notch (or the menu bar, if you prefer)
that keeps several Claude Code accounts in groups and swaps the active one when
it hits the threshold, without ending your session. What the product *is* and why it works is in the
[root README](../README.md); this file is how to install it, run it and build it
on a Mac.

**Requires macOS 26 (Tahoe) or newer.**

## Install

Grab `FalcaoTokenRouter-<version>.dmg` from the
[current macOS release, `macos-v1.1.1`](../../../releases/tag/macos-v1.1.1), open it, and drag
the app onto *Applications*. The binary is universal — Apple Silicon and Intel.

> This repository tags each platform separately, so GitHub's *latest release*
> link is ambiguous: it may point at a Windows release. macOS releases are tagged
> `macos-v*` — except the first, `v1.0.0`, which predates the split — and the
> [releases page](../../../releases) names the system in every title.

The app is **ad-hoc signed, not notarized** (that needs a paid Apple Developer
account, which is on the roadmap). macOS will refuse to open it the first time.
Clear the quarantine flag once, after copying it to *Applications*:

```bash
xattr -dr com.apple.quarantine /Applications/FalcaoTokenRouter.app
```

Or open it, let macOS block it, then **System Settings → Privacy & Security →
Open Anyway**. If macOS says the app is *damaged*, that is the quarantine flag,
not a bad download — the command above fixes it.

Then open the window (rest the pointer on the notch and pick **Groups**;
**Settings → System → Show in Dock** makes it a regular app), create a group,
add accounts, and click **Activate** under *Terminal integration*.

### The notch island

The app lives in a black island around the notch: the active account's usage
beside it, and the full panel when the pointer rests on the notch. Its tabs float on
the left: Usage, Sessions, and, when turned on in **Settings → Notch island**,
Music, Calendar, Mail and System (CPU, memory, disk, network, battery). A falcon chick shows what is going on: asleep, at a
laptop while Claude works, waving when a session needs you.

- **Menu bar instead:** turn on *Also keep the menu bar icon*, or turn the
  island off — the icon comes back on its own.
- Every module that needs a permission starts **off**, and asks only when you
  turn it on.
- **Mail** needs Full Disk Access (the Mail app keeps its index in a protected
  folder). **Calendar** and **iPhone alerts** ask for Calendar and Reminders
  access when turned on. iPhone alerts are iCloud reminders, so they reach the
  iPhone signed in to the same Apple Account.
- The app is signed ad hoc until notarization lands, so macOS forgets these
  permissions on every update: grant them again after installing a new version.

How it is built, and what it would take on Windows: [docs/ISLAND.md](../docs/ISLAND.md).

> **Open a new terminal afterwards.** The integration is a shell function that
> shadows the binary. In a terminal opened before the install, `claude trabalho`
> is just an argument to `claude` and your session silently opens in `~/.claude`,
> on the wrong account. `source ~/.zshrc` fixes an already-open terminal, and
> `'/Applications/FalcaoTokenRouter.app/Contents/MacOS/router' doctor` tells you
> what's wrong. (`router` is the CLI inside the app — it isn't on your `PATH`, and
> it prints in Portuguese.)

### From source

No Xcode needed — Command Line Tools with Swift 6.3+ is enough.

```bash
git clone https://github.com/Falkzera/falcao-token-router.git
cd falcao-token-router/macos
./Scripts/bundle.sh --native --install   # builds and copies to /Applications
```

An app you assembled yourself never carries the quarantine flag.

## Usage history

The **History** tab draws two lines per account: the 5-hour window over the
last 7 days and the weekly window over the last 4 weeks, with the group's
threshold dashed on both. Each point is one measurement by the probe
(`claude /usage`): while the app is open it measures each account every 5 hours
(**Meter → History → Measure accounts every 5 hours**, on by default), and
**Measure accounts** and `router measure` add their points too. More than 7½
hours without a point breaks the line instead of guessing — the app was closed,
or the Mac was asleep. Select a point on a chart to read its value, when it was
measured and when that window reset.

The chart button next to each account on the Groups tab, and **View history**
on an account's card in the menu bar panel, open the tab right on that account.
**Delete history…**, in the same section of the Meter tab, empties it for every
account; measuring goes on.

## Where things live

The router's data is under
`~/Library/Application Support/com.synqo.falcao-router/`: `config.json` (groups
and accounts), `accounts/<uuid>/` (each account's home profile),
`groups/<uuid>/` (the profile a group's sessions run in), `usage/<email>.json`
(the sensor's samples), `history/<email>.jsonl` (one line per probe
measurement, kept for 90 days — the same file the Windows app writes),
`statusline.json` (what the status line shows) and
`shell.sh` (the terminal function).

The meter keeps its parse cache in
`~/Library/Application Support/FalcaoTokenRouter/cache.json`, and the app's
preferences live in the usual `~/Library/Preferences`.

Outside its own folders the app writes only what the integration needs: one
`source` line in `~/.zshrc`; the `statusLine` entry in each group profile's
`settings.json`; and the active account's identity in the group's
`.claude.json`. For the default group those are **your** `~/.claude/settings.json`
and `~/.claude.json`.

The credential itself is **not** in any of those — it is a keychain item,
`Claude Code-credentials` for the default profile and
`Claude Code-credentials-<sha256(path)[:8]>` for any other. Claude Code writes it
at sign-in; the app copies it between items when it activates an account,
through `/usr/bin/security`.

> That hash is why the data folder is named `com.synqo.falcao-router` and not
> after the current product name. Renaming the base directory changes every
> profile path, changes every hash, and puts every credential out of reach at
> once — with no message that explains it.

## Development

```bash
./Scripts/test.sh          # core suite + string catalog check
./Scripts/check-strings.sh # keys vs. catalogs, and loose literals in views
./Scripts/icon.sh          # draws the .icns, installer art, banner, social card
./Scripts/bundle.sh        # assembles dist/FalcaoTokenRouter.app
./Scripts/dmg.sh           # builds dist/FalcaoTokenRouter-<version>.dmg
./Scripts/release.sh       # checks, tags macos-vX.Y.Z and pushes; CI builds the universal DMG
```

**Plain `swift test` does not work** in this toolchain: Command Line Tools ships
swift-testing but doesn't wire it up — the macro plugin sits outside the plugin
path, and `Testing.framework` / `lib_TestingInterop.dylib` sit outside the test
bundle's rpath. `Scripts/test.sh` injects all three and forwards arguments, so
`./Scripts/test.sh --filter PricingTable` works normally.

For a related reason the app does not write `@State` directly: from the macOS 26
SDK it is a SwiftUI macro, and the `SwiftUIMacros` plugin ships only with Xcode —
under Command Line Tools every use of it is a compile error. `ViewState` (see
`Sources/FalcaoTokenRouter/ViewState.swift`) is a typealias to
`SwiftUICore.State`, the property wrapper the macro wraps, which *is* in the SDK.

The universal build needs `xcbuild`, which comes only with the full Xcode, so it
does not run on a Command Line Tools machine — `bundle.sh --native` builds for
the host arch instead. The release workflow does the universal build in CI.

### Layout

| Target | What it is | Imports SwiftUI? |
|---|---|---|
| `CCUsageCore` | The engine: groups, rotation, credential mirroring, the sensor's store, the meter. | **No** — which is what makes every rule testable without a window. |
| `FalcaoTokenRouter` | The app: menu bar, panel, groups, settings — and every user-facing string. | Yes |
| `router` | The CLI the app bundles: `statusline` (the sensor), `launch`, `is-group`, `rotate`, `measure`, `doctor`. | No |

`Resources/{en,pt-BR}.lproj/` hold the string catalogs, checked by
`check-strings.sh`. Every folder with code has an `agent.md` — read it before
touching the folder.

## Cutting a release

1. Bump `VERSION`, write the section in [`CHANGELOG.md`](CHANGELOG.md), merge through a PR.
2. On a clean `main`: `./Scripts/release.sh` — it checks everything, tags `macos-vX.Y.Z` and pushes.
3. CI (`macos-26`, with Xcode) runs the suite from scratch, builds the universal app, the DMG and the zip, and opens the release as a **draft**.
4. Review the notes and publish: `gh release edit macos-vX.Y.Z --draft=false`.

The tag prefix matters: a bare `v*` tag triggers nothing any more.
