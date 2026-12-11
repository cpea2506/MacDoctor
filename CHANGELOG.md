# Changelog

All notable changes are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.6.0] - 2026-12-12

### Added

- A setting hides the Dock icon.

### Fixed

- System Leftovers and Leftovers scan nothing, and say so, when Spotlight cannot list the apps.
- A scan that runs out of time says so instead of showing zero sizes or a short list.
- Removing a login item, relaunching Finder or Dock, and installing an update report a failure
  instead of success.
- Force Quit asks first, and leaving a page stops its running commands.
- Uninstalling a running app is caught before the review sheet.
- The Disk page drops only the items that really moved to the Trash.

### Changed

- Scans measure several folders at once, and Health sampling no longer blocks the interface.
- The bottom bars and banners use glass.

## [0.5.1] - 2026-12-07

### Changed

- The Tools page shows Homebrew, Docker and Xcode at once, and each card fills in when its tool
  answers instead of waiting behind one full-page spinner.
- The Maintenance buttons sit at the end of each card, like the rows on Tools.

## [0.5.0] - 2026-12-07

### Changed

- Updates install themselves. Install downloads the release, checks it against its checksum and
  replaces the app where it runs, then reopens it. The release page opens instead when the app's
  folder is not writable. The update banner now shows on Overview only.

## [0.4.1] - 2026-12-06

### Fixed

- The downloaded app quit at launch with "Library not loaded: MacDoctorCore.framework". The release
  build now leaves hardened runtime off, which an app signed ad hoc cannot use with its own
  framework.

## [0.4.0] - 2026-12-06

### Added

- **Tools** page under Space for what Homebrew, Docker and Xcode can remove. Homebrew lists the
  dependencies nothing needs and what an old-version cleanup would free (`brew autoremove` and
  `brew cleanup --prune=all`). Docker lists its build cache and dangling images, and Xcode its
  unavailable simulators and unused runtimes. Each row says what is removed, asks first, cannot
  be undone, and reports the space that came back as measured afterwards. A section says why it
  is empty, for example that Docker is not running.
- Cargo's unpacked crate sources and git checkouts on the Developer Data page. Cargo creates them
  again from its download cache and git clones when a build needs them.
- **Maintenance** page under Speed with three rebuilds. Each says when it helps and what to expect.
  Rebuild the Spotlight index, reset Quick Look thumbnails and remove the font cache. Only the
  Spotlight rebuild asks for your password.
- Buttons for fixes that were only commands to copy. Spotlight Index turns indexing on, and
  Download History forgets the history. A new Startup Volume check reads the file system
  structure without changing anything.
- Relaunch Finder, Relaunch Dock, Flush DNS and Free memory in a Fixes menu on the Health page.
- Mail attachments, iPhone and iPad update files and the Xcode documentation cache on the Clean
  page.
- A search that matches nothing says so instead of claiming the Mac is clean.

### Changed

- The Full Disk Access banner shows only on Disk, Clean, Leftovers and Developer Data, the pages
  that list places macOS protects, and no longer has a Recheck button since the app checks
  again whenever it becomes active.

- Hotspots on the Disk page include dot-folders directly under your home folder, such as
  `~/.cache`, which were left out because only their subfolders were counted.
- The Appearance tiles in Settings draw a window on a wallpaper in the order Auto, Light and
  Dark.
- Background items stay on the Startup page after you read them, so the list shows on every
  visit and the button changes to Refresh Background Items.
- An empty page shows its message instead of the table, not over empty table rows.
- The Page menu names its first item Refresh on every page.

### Removed

- The History page and its Put Back button. The Trash already holds what can be put back.
- Slow Moments on the Health page and its Settings switch. The log of slowdowns added little.
- The Homebrew Updates check.
- Never Suggest in the context menus and its list in Settings.
- The Disk Space check. The storage card on the Disk page already shows the same levels, and now
  says what to do when the disk is filling.

## [0.3.0] - 2026-12-05

### Added

- **Overview answers two questions.** "Space you can get back" adds up caches, old downloads,
  leftovers, developer data and the Trash as an upper bound, and "Why it feels slow" ranks the
  likely causes with a link to the page that helps. Large & Old files are listed there too but
  not counted, since they are your own files.
- **Large & Old** lists files over 100 MB in your home folder that nothing has used, changed or
  added for a year. It asks Spotlight, so no disk walk is needed, and skips the Library,
  Downloads, hidden folders and the inside of packages. Nothing is selected for you, and
  removal goes to the Trash.
- **History** lists what MacDoctor moved to the Trash or deleted in the last 60 days. Put Back
  restores Trash items while they are still there and their old place is free.
- **Never Suggest** in the context menu of Clean, Downloads, Large & Old, Developer Data and
  Leftovers hides an item, or a folder and everything in it, from every scan. Settings lists
  what is hidden and brings it back.
- **Trash** in the Overview, with its size and an Empty button that confirms first and asks
  Finder to do it. Without Full Disk Access the row says so instead of showing zero.
- **Local Snapshots** warns when one is two days old or more, since macOS removes them within
  about a day. A button deletes them after your password and says how much space came back,
  as measured afterwards. Time Machine backups are not touched.
- The storage card on the Disk page says how much of the free space macOS frees by itself.
- **Slow Moments** on the Health page lists when the Mac struggled in the last two weeks and
  which processes were busiest.
- **Startup** shows the memory each item uses right now. Read Background Items asks for your
  password once and adds what macOS keeps for other developers' apps and helpers, read-only
  because System Settings owns their switches.
- **Developer Data** offers to delete unused simulator runtimes, and the Docker build cache and
  dangling images when Docker is installed and already running. Each asks first and reports the
  space that came back. Containers and volumes are never touched, and MacDoctor never starts
  Docker.
- **Update check.** MacDoctor asks GitHub once a day for the latest release and shows a banner
  when a newer one exists, with Download (opens the release page) and Later. Settings has a
  switch and a Check Now button, and the app menu has Check for Updates…. Turning the switch
  off stops the daily request.
- An app icon.
- Settings switches and Clear buttons for Slow Moments and History. Both stay on this Mac.

### Changed

- The sidebar groups pages under Space, Speed and Stale Data.
- MacDoctor opens on the Overview instead of Health.
- Appearance in Settings is chosen from small pictures of the Light, Dark and System looks.
- The Disk page opens on Hotspots by default and selects several files or folders at once.
- Opening a folder on the Disk page lists it at once and then measures the subfolders several at
  a time, filling in each size as it finishes. Nothing is cached, so sizes are never out of date.

### Fixed

- Switching Appearance back to System left parts of the window on the old look until it was
  changed again.
- The Disk page no longer offers to trash a Photos, Music, TV or iMovie library, or a dot-folder
  such as `~/.ssh` and `~/.local`, directly under your home folder.
- The top bar had a different height on pages without a filter or search, and jumped when a scan
  started or ended. Every page now has the same bar.

## [0.2.0] - 2026-12-05

### Added

- **Uninstall review.** Moving an app to the Trash opens a sheet that lists the app and the
  files it keeps in the Library, with sizes and checkboxes. The app's own data starts checked,
  launch agents are stopped first, another installed copy keeps its files, and an app installed
  with Homebrew shows the cask command to run afterwards.
- **Clean is a list you choose from.** Logs, app caches, Xcode caches and system-wide caches
  appear as a table with a kind filter and search. Caches of running apps and the ones macOS
  services keep are left out, and system caches ask for your password once.
- **Hotspots** on the Disk page: the places where space piles up, each listed once.
- **Search** on every page that lists items. Searching never leaves hidden rows selected.
- **Developer Data** also finds Next.js, Nuxt, SvelteKit, Angular, Turborepo, Parcel, Gradle
  and Dart build folders, and package manager downloads (npm, Homebrew, pip, CocoaPods,
  SwiftPM, Go, Cargo, Gradle and uv). A project that a running process works in is skipped.
- Two doctor checks: **Spotlight Index** and **Download History**.
- **Appearance** in Settings: System, Light or Dark.
- Coloured icon tiles in the sidebar.
- A shared safety check that every move to the Trash goes through. It refuses empty and
  relative paths, the folders the system and your home folder are built on, and paths that
  reach a protected place through a symlink.

### Changed

- Every page now scans when it opens and shows a scanning state, so there are no Scan buttons.
  Disk does the same and keeps scanning while you use other pages. Rescan is in the Page menu
  (⌘R).
- Removal buttons are red only when the removal cannot be undone. Moves to the Trash use the
  accent colour, and every bar button has the same size.
- The sidebar is always open and has one fixed width. The minimum window width is 960 points.
- Privacy removal for lists stored system-wide (Accessibility, Screen Recording, Input
  Monitoring, Full Disk Access and similar) asks for your administrator password. The page
  says how many entries only System Settings can remove.
- Slow doctor checks run again on open when their answer is five minutes old.
- Opening a folder on the Disk page remembers what it read, so going back is instant.

### Fixed

- Homebrew Doctor reported problems that the same command in a terminal did not. The app now
  runs `brew` with Homebrew's folders first on `PATH` and with the config folder your shell
  uses.
- Opening a folder that holds only files showed nothing, and a rescan closed the open folder.
- Removing permissions of apps whose identifier contains spaces did nothing.
- The sparkline and the Health metrics ignored Reduce Motion.

### Removed

- The Wi-Fi Networks page.
- The hand-off to Mole for uninstalling apps, replaced by the review sheet above.

## [0.1.0] - 2026-12-04

First release.

### Added

- **Health:** live CPU, memory pressure, swap and the processes behind them, with a verdict in
  plain words, and a menu bar item with one-click fixes (quit a process, relaunch Finder or
  Dock, flush DNS) and optional notifications when the Mac struggles.
- **Disk:** a storage card, the biggest files, the folders in your home folder and a deep
  analysis. Folders open with Back and Forward and a path bar, results sort by name or size,
  and items can be shown in Finder or moved to the Trash.
- **Clean:** logs, Discord and Slack caches, Xcode build caches and the wallpaper video cache.
- **Inventory:** every installed app with size, source, chip and last use; leftovers of apps
  that are gone; launch agents, daemons and login items, which can be removed.
- **Stale data:** old downloads and macOS installers, old Xcode and device data, stale build
  folders, network services and kernel extensions left by removed apps.
- **Privacy:** one page per permission listing the apps that hold it, with a way to reset the
  entries of apps that no longer exist.
- **Doctors:** read-only checks for System Integrity Protection, Homebrew, Command Line Tools,
  disk SMART, disk space, local snapshots, uptime and removals waiting for a restart.
- A Page menu with Show in Finder and one wording for every remove button, a Settings window
  (menu bar item, open at login, refresh interval, notifications), and VoiceOver labels.

[Unreleased]: https://github.com/cpea2506/MacDoctor/compare/v0.6.0...HEAD
[0.6.0]: https://github.com/cpea2506/MacDoctor/compare/v0.5.1...v0.6.0
[0.5.1]: https://github.com/cpea2506/MacDoctor/compare/v0.5.0...v0.5.1
[0.5.0]: https://github.com/cpea2506/MacDoctor/compare/v0.4.1...v0.5.0
[0.4.1]: https://github.com/cpea2506/MacDoctor/compare/v0.4.0...v0.4.1
[0.4.0]: https://github.com/cpea2506/MacDoctor/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/cpea2506/MacDoctor/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/cpea2506/MacDoctor/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/cpea2506/MacDoctor/releases/tag/v0.1.0
