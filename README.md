# MacDoctor

Find out why your Mac is slow, and review the stale data it has piled up
before you remove anything. A free, open source SwiftUI app for macOS 26.

<img width="1326" height="1107" alt="Screenshot 2026-12-06 at 21 55 57" src="https://github.com/user-attachments/assets/73053acb-3183-4aee-889f-8d5f963f3940" />

MacDoctor shows what it will touch and asks before anything that cannot be
undone. Things that can be undone go to the Trash.

## Features

- **Health:** live CPU, memory pressure, swap and the processes behind them,
  with a plain-words verdict. A menu bar item gives the same answer and
  one-click fixes (quit a process, relaunch Finder or Dock, flush DNS).
- **Disk:** free space, the biggest files and folders, and a folder browser
  with Back and Forward. Move what you no longer need to the Trash.
- **Clean:** logs, Discord and Slack caches, Xcode build caches and the aerial
  wallpaper cache.
- **Inventory:** every installed app with size, source, chip and last use;
  leftovers of apps that are gone; launch agents, daemons and login items.
- **Stale data:** old downloads and macOS installers, developer and device
  data, network services and kernel extensions left by removed apps.
- **Privacy:** permissions granted to apps that no longer exist, per service,
  with a way to reset them.
- **Doctors:** read-only checks (System Integrity Protection, Homebrew,
  Command Line Tools, local snapshots, pending removals and more).

## Install

1. Download `MacDoctor-<version>.zip` from the
   [latest release](../../releases/latest) and unzip it.
2. Move `MacDoctor.app` to `/Applications`.
3. Open it. The build is not notarized, so macOS blocks the first launch. Either
   - open **System Settings → Privacy & Security** and choose **Open Anyway**, or
   - run `xattr -dr com.apple.quarantine /Applications/MacDoctor.app`.

Releases are built from source by [GitHub Actions](.github/workflows/release.yml)
and signed ad hoc. Each release lists a SHA-256 checksum so you can verify the
download, or you can build it yourself.

### Full Disk Access

Some pages read protected data, such as the privacy database. Without Full
Disk Access they show a banner explaining what is missing. Grant it in
**System Settings → Privacy & Security → Full Disk Access**. Because the app
is signed ad hoc, macOS may ask again after you update it.

## Build from source

You need macOS 26 and Xcode 26 or later. The Xcode project is committed, so
nothing else is required to build:

```sh
git clone https://github.com/cpea2506/MacDoctor
cd MacDoctor
open MacDoctor.xcodeproj
```

Or from the command line:

```sh
xcodebuild -project MacDoctor.xcodeproj -scheme MacDoctor -destination 'platform=macOS' test
```

The project signs ad hoc, so it builds as is. See
[CONTRIBUTING.md](CONTRIBUTING.md) for the layout and conventions.

## What it runs

MacDoctor is not sandboxed: it runs system tools (`df`, `du`, `vm_stat`,
`sqlite3`, `networksetup`, `tccutil` and similar) and scans your disk. Actions
that need administrator rights go through the standard macOS password prompt.

It sends nothing about your Mac anywhere. Its only network request is the
update check: one request to GitHub for the latest release, once a day, which
you can turn off in Settings. Installing an update downloads that release from GitHub. The two Homebrew checks run `brew`, which may use
the network on its own.

## Contributing

Bug reports, ideas and pull requests are welcome. Read
[CONTRIBUTING.md](CONTRIBUTING.md) first, and report security problems as
described in [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE).
