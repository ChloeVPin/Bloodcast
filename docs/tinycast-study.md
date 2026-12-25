# Tinycast study notes

[Tinycast](https://github.com/abue-ammar/tinycast) (commit `d86200b`, 2026-12-24) is a native macOS
launcher in SwiftUI and AppKit. It was the reference for Bloodcast's look and scope.

**Clean-room rule.** Tinycast is AGPL-3.0. Its docs and screenshots were read to learn behaviour and
proportions. No code, text or assets were copied, and Bloodcast shares no source with it.

## What was taken as direction

- One dark glass panel with large continuous corners; the desktop shows through.
- A big borderless search field, a small section label, then icon rows.
- No dividers between rows. Glass is for the panel and the controls floating on it, not for rows.
- The main action is always named in a pill at the bottom right, with its key beside it.

## Where Bloodcast differs

- Its own look: a warm near-black panel, one crimson accent, coloured icon tiles and a bolt for a mark.
- A mode switcher in the header, and a preview pane for clips and snippets.
- Tinycast uses SwiftUI's glass. Bloodcast places `NSGlassEffectView`s between two Metal views, so rows
  slide beneath the footer and menus.
- Learned ranking uses Bloodcast's own rule: one point per use, halving every two weeks.
- Settings are plain files, with no settings window.

## Features

| Tinycast | Bloodcast | Status |
|---|---|---|
| Global shortcut | Option+Space, or any other in `settings.txt` | Done |
| App search and launch | Fuzzy search, real icons | Done |
| Favorites, suggestions | Both, plus learned ranking and Cmd+F | Done |
| Aliases | None | Not planned yet |
| Calculator | Arithmetic, percentages, units | Partial: no currency or dates |
| Clipboard history | 60 texts in memory, preview, delete, secrets skipped | Partial: no images, pins or saving |
| Paste into the previous app | Enter, once macOS allows it | Done |
| Snippets | Files, with preview and pasting | Partial: no placeholders or keyword expansion |
| Quicklinks | `url` lines, with `{query}` | Done |
| Custom commands | `shell` lines in `commands.tsv` | Partial: no arguments, output or confirmation |
| System actions | Ten actions, confirmation where it matters | Done |
| System Settings panes | 32 panes | Done |
| Action menu (Cmd+K) | Glass popover | Done |
| Liquid Glass | Native panel, controls and menus, over live rows | Done |
| Settings window, backup, iCloud sync, Raycast import | Plain files | Out of scope |
| AI chat, quick actions, dictation, MCP | None | Out of scope |
| Notes, calendar, camera, emoji, dictionary, widgets | None | Out of scope |
| File search | None | Not yet |
| Menu search, Apple Shortcuts, deeplinks | None | Out of scope |
| Window management, layouts, rooms | None | Out of scope |
| Uninstaller, automatic updates | None | Out of scope |
