# Guide

## Keys

| Key | Does |
|---|---|
| Option+Space | Show or hide, from any app |
| Enter | Run, open or paste the selected item |
| Cmd+Enter | Copy a clip or snippet without pasting it |
| Cmd+1 to Cmd+9 | Run that result |
| Cmd+K | Everything else you can do with the item |
| Cmd+F | Add to or remove from favorites |
| Tab, Shift+Tab | Next or previous mode |
| Esc | Close the menu, then hide |
| Cmd+R, Cmd+Q | Reload your files, or quit |

## What you can type

- **An app name.** Favorites and what you use most come first. A dot marks what is running.
- **A sum or a conversion.** `sqrt(81)`, `20% of 150`, `500 km to mi`, `100 c to f`.
- **A system action or a settings pane.** Lock, sleep, dark mode, mute, Empty Trash, restart and more. The ones you can't undo ask first.
- **Anything else.** Search the web for it, in your browser.

## Clipboard history

The last 60 texts, with a preview. Text only. Each is forgotten after 24 hours; `clipboard_hours` in `settings.txt` changes that.

<img src="clipboard.png" alt="Clipboard history with a preview" width="480">

## Pasting into other apps

macOS needs your permission. Click the red bolt, choose Turn On Pasting, and allow Bloodcast under Accessibility. Without it, Enter copies instead.

Builds are signed ad hoc by default, so macOS forgets this after each rebuild. Remove Bloodcast from that list and add it again, or set `BLOODCAST_SIGN_ID` to a signing identity before building.

## Your files

Everything is in `~/.bloodcast/`, created on first run. Press Cmd+R in the palette after an edit.

| File | Holds |
|---|---|
| `settings.txt` | The hotkey, such as `hotkey = cmd+shift+space`, and `clipboard_hours`, how long to keep copied text. 0 keeps it until you quit |
| `commands.tsv` | One `name<TAB>kind<TAB>value` per line. `kind` is `url`, `shell` or `app` |
| `snippets/` | One `.md` or `.txt` file per snippet |
| `favorites.txt`, `habits.tsv` | Written by Bloodcast. Delete them to start fresh |

A `url` that contains `{query}` becomes a search link for whatever you type:

```
Wikipedia	url	https://en.wikipedia.org/w/index.php?search={query}
```

## Privacy

Bloodcast makes no network requests. What you copy stays in memory and is never written to disk. Anything a password manager marks as secret is never read, but a password copied from an app that doesn't mark it stays in the history until you delete it or quit.

Copied text, such a password included, is also forgotten after `clipboard_hours`: 24 unless you change it.

## If something doesn't work

- **Option+Space does nothing.** Another app may have it. Click the red bolt, choose Edit Settings and pick another shortcut.
- **There is no Dock icon.** That is intended. To start Bloodcast at login, add it in System Settings, General, Login Items.
- **macOS asks for permission.** It does so the first time you use dark mode, Empty Trash, log out, restart or shut down.

## Limits

- No file search and no currency conversion.
- Lock Screen uses a private macOS call, because there is no public one.
- Versions before macOS 26 have an untested fallback without native glass.
