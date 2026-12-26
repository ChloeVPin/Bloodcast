# Changelog

## Unreleased

- Aliases: give anything the search finds a short name, such as `dc` for Discord
- Global shortcuts for apps, commands, views, snippets and system actions
- A Shortcuts page in Settings for both. They are kept in `bindings.tsv`
- Runs on macOS 15 and later. Liquid Glass still needs macOS 26, and before that Bloodcast draws its own controls
- Uses less memory while hidden: about 35.5 MB instead of 39 on the Mac it was measured on

Thanks to [Seigiard](https://github.com/Seigiard) for macOS 15 support, and for proposing aliases and shortcuts.

## 0.1.1

- A new look: quieter, with one crimson key on the row that Return acts on
- The highlight follows the pointer. The button on a row, or a right click, shows what else you can do with it
- A settings window, on Cmd+, : shortcut recorder, open at login, how long to keep copies, what to search
- An icon in the menu bar opens the palette, a view or Settings, and pauses the clipboard history
- Tells you when a newer version is out. It asks GitHub once a day, which you can turn off in Settings, About
- Pasting into other apps is a switch, and opens the right page of System Settings on macOS 27.3 and later
- Clips say which app they came from and when. They can be forgotten after an hour, a day or a week
- Cmd+Return does the second thing on the menu, such as Show in Finder
- Search ignores accents, takes words in any order and offers the closest names after a typo
- System Settings panes have their real icons, and apps with the same name can be told apart
- Calculator: `1,000+2`, `3x4`, `10÷4`, `100+10%`, `2(3)` and `0xff` work, and very long input no longer crashes it
- Your own commands no longer run with Bloodcast's macOS permissions. One that needs any asks for itself
- The row shows what a command will run, and Bloodcast tells you when one fails
- A text that its app marks as secret a moment late is removed from the clipboard history
- Files that can't be read are named and left alone, never written over
- Lock Screen only counts as done when macOS says so
- The app is signed with the hardened runtime, and asks properly before it controls Finder or System Events
- Fixes a crash at every launch after `habits.tsv` was damaged
- Now needs macOS 26

Thanks to [prezus](https://github.com/prezus), whose pull requests pointed out many of the problems fixed here.

## 0.1.0

First release.

- App search with favorites and learned ranking
- Calculator, percentages and unit conversion
- Clipboard history with a preview, and pasting into the previous app
- Snippets, links and shell commands from plain text files
- System actions and 32 System Settings panes
- Native Liquid Glass on macOS 26 and later
