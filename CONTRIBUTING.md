# Contributing to MacDoctor

Thanks for helping. This is a small project; the rules below keep it easy to
review.

## Set up

You need macOS 26 and Xcode 26 or later.

```sh
open MacDoctor.xcodeproj
xcodebuild -project MacDoctor.xcodeproj -scheme MacDoctor -destination 'platform=macOS' test
```

The source folders are synced with the Xcode project, so a file you add under
`Sources` or `Tests` is built without touching the project. Change build
settings in Xcode and commit the resulting `project.pbxproj`.

The project signs ad hoc, so it builds as is. Because the
signature changes with every build, macOS may ask again for Full Disk Access
after you rebuild.

## Layout

| Path | What lives there |
| --- | --- |
| `Sources/MacDoctorCore` | Models, parsers and decisions. No UI, and no direct file or process access beyond the small helpers (`CommandRunner`, `AdminScript`). Unit tested. |
| `Sources/MacDoctor/Stores` | One `@Observable @MainActor` store per feature. Does the I/O and publishes state. |
| `Sources/MacDoctor/Views` | SwiftUI: `Pages`, `Components`, `MenuBar`, `Shell`. A page takes the store it needs. |
| `Tests/MacDoctorCoreTests` | Swift Testing suites for the core library. |

Put logic that can be tested without a Mac's live state in `MacDoctorCore`
and test it there.

## Rules for anything that removes data

MacDoctor deletes things from people's machines, so these are not optional.

- Prefer the Trash. It can be undone, so it needs no confirmation dialog.
- Anything that cannot be undone (permanent delete, resetting a permission)
  asks first, with the shared `RemovalWording` verbs so the button, dialog and
  result read the same.
- Never offer a path you have not guarded. See `DiskGuard` and `ProcessGuard`
  for the pattern, and add a test for each case you refuse.
- Judge a command by its exit status, never by searching its output for a word.
- Anything that needs root goes through the macOS password prompt
  (`AdminScript`). Never ask for or store a password.
- Keep the update check the only network request MacDoctor makes, and add no telemetry.

## Style

- Run `swift format -i -r Sources Tests` before committing. The configuration
  is in `.swift-format`; CI runs `swift format lint --strict`.
- Give code vertical room, which swift-format does not add. Leave a blank line before a
  `return` that follows other statements, between a `let` or `var` and the `if`, `for`,
  `while` or `switch` after it, after a multi-line block, and after a run of `guard`s. Keep
  consecutive `guard`s and consecutive declarations together.
- Follow Apple's Human Interface Guidelines: system text styles, adaptive
  colours, Liquid Glass only for controls floating over content, and meaning
  never carried by colour alone. Give controls accessibility labels.
- Use the shared spacing in `WindowLayout` and the shared bar and table
  modifiers instead of new numbers.
- Comments say why, never what or how, and are one or two lines. A comment on a method starts
  with a verb ("Skips the confirmation because..."). A comment on a type or a declaration
  describes it as an entity ("The rules that keep..."). Do not use colons or semicolons in
  comments, and do not leave commented-out code.

## Commits and pull requests

- One concern per commit. The subject is imperative, at most 50 characters,
  with no type prefix ("Add", not "feat:"). Wrap the body at 72 and say why.
- Keep a pull request to one topic. Describe what you ran: tests, and the
  pages you checked in the running app.
- Add or update tests for core logic. Update `CHANGELOG.md` under
  **Unreleased** for anything a user would notice.

## Releases (maintainers)

1. Move the **Unreleased** notes in `CHANGELOG.md` under a new version.
2. Tag and push: `git tag v1.0.0 && git push origin v1.0.0`.
3. The Release workflow builds the app and publishes the zip and its checksum
   on the GitHub Releases page, with that version's section of `CHANGELOG.md` as
   the release notes. It fails if the changelog has no section for the tag.

## Reporting problems

Use the issue templates. For a security problem, follow
[SECURITY.md](SECURITY.md) instead of opening a public issue.

By contributing you agree your work is released under the [MIT License](LICENSE).
