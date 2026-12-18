# The island

What the macOS app calls the *island*: a black panel at the top of the screen
that wraps the notch, shows the active account's usage beside it, and opens the
usage panel when the pointer rests on it. Shipped in `macos-v1.2.0`. This page
says what it is independent of the system, so a port can build the same thing
without reading Swift.

## What it is, and what it is not

The island is a **surface**, not a feature of the engine. Everything it shows
already exists: the usage per account, the active account per group, the
threshold, and the live sessions all come from the same on-disk contract
(`config.json`, `usage/<email>.json`, each profile's `sessions/`). The island
adds no file and changes no format. A port that does not build it loses nothing
of the product.

The notch is not required. On a Mac without one, the island is a pill of the
same height at the top-center of the screen. What matters is the position: the
top of the screen, where the eye already goes, and where nothing else competes
for the space.

## The pieces

| Piece | macOS | Shared? |
|---|---|---|
| Closed: ring and % beside the notch (no account name: the wings sit above the menu bar and stay narrow) | `IslandUsageLabel`, with `MenuBarLabel.headline` | the data is |
| Open: tabs floating outside, on the left | `Notch/IslandTabs.swift` | no |
| Usage tab | the menu bar panel, reused | the data is |
| Sessions tab and "needs you" | `SessionRegistry` — the same registry as the sessions badge | yes, the registry |
| Music | MediaRemote through `/usr/bin/perl` | no |
| Calendar, Mail, iPhone | EventKit, the Mail index, Reminders | no |
| System (CPU, memory, disk, network, battery) | Mach, `getifaddrs`, IOKit; the math is in the core (`SystemStats`) | the math is |
| Falcon chick | vector drawing, `Notch/FalconChick.swift` | the design is |

The mood of the chick is decided in the core (`IslandMood.resolve`), from the
most urgent signal down: a session waiting for the user, a meeting starting
soon, an account over its threshold, a session working, and otherwise awake or
asleep. A port should keep that order: it is the one thing the user learns to
read at a glance.

## On Windows

Windows has no notch and no menu bar at the top. Its way in is the tray icon and
the flyout next to it, and that stays the way in: **the island is an addition
there, never a replacement.**

The same island on Windows is a frameless, transparent, always-on-top Tauri
window at the top-center of the primary monitor, the size of the closed pill.
It grows on hover and renders the same Svelte panel the flyout already renders
(`windows/app/src/panel/`). Nothing in `router-core` changes.

What each module would use there:

| Module | Windows equivalent |
|---|---|
| Usage, sessions | the same files, already read by `router-core` |
| Music | `GlobalSystemMediaTransportControlsSessionManager` (WinRT), which also takes play/pause/skip |
| Calendar | none built in that every user has; Outlook is the common case. Leave out at first |
| Mail | none built in; leave out |
| Phone alerts | no iCloud reminder equivalent; leave out |
| System | `sysinfo` crate, or the same counters through `windows-rs` |

It ships as its own pull request and its own tag (`windows-v*`), built and tried
on a Windows machine: it cannot be tested from a Mac.
