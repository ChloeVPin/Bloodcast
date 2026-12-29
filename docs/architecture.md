# Architecture

## Files

| File | Holds |
|---|---|
| `palette.blood` | `State`, `Msg`, the list layout and the pure `update` function |
| `results.blood` | What matches a query, in which order |
| `view.blood` | Drawing the palette |
| `inside.blood` | What one app has: its windows, copies, bookmarks and projects |
| `panes.blood`, `native/mac/panes.m` | What can be set in the panes of System Settings, from the lists that macOS keeps for its own search |
| `shape.blood` | The bar and the sheet it unfolds into, the round buttons, the chips, the rest of a title in the field, the end of a row |
| `menus.blood` | The rows of the menus macOS draws |
| `settings.blood` | The settings window's state, update function and what each page holds |
| `main.blood`, `settings_window.blood` | The two windows and the event loop |
| `actions.blood` | Carrying out actions, the clipboard, the shortcut |
| `sources.blood` | Commands and snippets, and what the system has to open |
| `sources_mac.blood`, `sources_linux.blood` | Apps, settings panes and system actions of each |
| `windows.blood` | Where each window command puts a window, and the list of open windows |
| `system.blood`, `system_linux.blood` | Volume, media keys and all apps at once; what does the rest on each Linux desktop |
| `platform.blood` | Which system this is, and the words that differ |
| `clips.blood` | Clipboard history |
| `placeholders.blood` | What `{date}` and the like stand for, and filling them in |
| `asking.blood` | The questions that a snippet, link or command asks before it is used |
| `bookmarks.blood` | Reading the bookmark files of web browsers, Firefox's packed ones too |
| `projects.blood` | What the code editors on this computer had open last, from their own files |
| `examples.blood` | What You Can Type: the examples, and which ones this computer can do |
| `filing.blood` | Renaming, moving and copying files |
| `notes.blood` | Quick Notes: what asks for one, its file, and the boxes in it |
| `meaning.blood` | What a word means, from the entries of macOS or WordNet |
| `ssh.blood` | The servers named in `~/.ssh/config` |
| `order.blood` | The order of favorites and pinned copies, and what is hidden from the search |
| `processes.blood` | What runs, grouped by app, with what each takes, and stopping it |
| `recast.blood` | Paste As: other letters, lines, JSON, encodings and colours |
| `made.blood` | What is made up on request: passwords, identifiers, random numbers, dice and coins |
| `shell.blood`, `printed.blood` | Commands typed after a `>`; what a command prints, line by line, while it runs |
| `apple.blood` | Shortcuts of the Shortcuts app on a Mac: listing and running them |
| `look.blood` | Files and screenshots: what is asked for, what came back, the grid |
| `walk.blood` | Going through folders by typing a path |
| `emoji.blood`, `emoji_data.blood` | Emoji and symbols: the grid, the search, skin tones, and the list that `scripts/fetch-emoji.py` writes |
| `menusearch.blood`, `native/mac/menusearch.m` | The menus of the app in front: reading them, finding an item, choosing it |
| `updates.blood` | Asking GitHub for the latest version, and telling of a newer one |
| `bindings.blood` | Aliases, and global shortcuts for what the search finds |
| `past.blood` | The searches before, which Up brings back |
| `links.blood` | `bloodcast://` links, and the same words after `bloodcast` in a terminal on Linux |
| `scripts.blood` | The user's scripts: the comments at their top, asking, running them |
| `imports.blood` | Importing snippets and quicklinks: reading, what becomes of each, the preview |
| `undo.blood` | Writing an import, and undoing it |
| `rest.blood` | Starting anew without a window once hidden for a minute, to give memory back |
| `habits.blood` | Learned ranking and favorites |
| `files.blood` | Reading and writing the user's own folder without ever losing a file |
| `prefs.blood` | `settings.txt` and hotkey parsing |
| `search.blood` | Fuzzy matching |
| `units.blood` | Units, and which part of the calculator answers a query |
| `calc.blood`, `tips.blood`, `bases.blood` | Arithmetic; percentages, tips and bills; hex, binary and the like |
| `dates.blood`, `zones.blood`, `zone_rules.blood` | Days and times; time zones; their rules, which `scripts/make-zones.py` writes |
| `currency.blood` | Currencies: reading a question, getting the rates once a day, keeping them |
| `words.blood` | Reading a question word by word, for these |
| `chinese.blood` | Questions typed in Chinese, turned into the English ones that these answer |
| `native.blood`, `native/mac/bloodcast_mac.m` | Glass, menus, right clicks, opening, running commands, pasting, clipboard marks, login item, screen lock, the request to GitHub |
| `native/mac/windows.m`, `native/mac/system.m` | Windows of other apps, through Accessibility; volume, media keys, hiding and quitting |
| `native/linux/windows.c` and its `_x11`, `_ipc`, `_kwin` | The same on X11, on Sway, i3 and Hyprland, and on KDE |
| `native/mac/files_mac.m` | Spotlight, the text in screenshots, copied images, thumbnails, Quick Look |
| `native/mac/emoji.m` | Drawing emoji, and which ones this macOS has |
| `native/mac/settings_mac.m` | The settings window, in AppKit |
| `native/mac/films.m` | The videos in What’s New |
| `apps.blood` | The view with all apps as large icons, and what the pinch does |
| `native/mac/pinch.m`, `native/mac/pinch.inc` | The pinch with four fingers: the touches come from MultitouchSupport, a private framework that is looked up at run time |
| `native/mac/dock.m`, `native/mac/dock.inc` | Which apps are kept in the Dock, and changing that |
| `native/mac/drag.m`, `native/mac/drop.inc` | Dragging an app out of the grid, or to another place in it |
| `native/mac/switches.m` | The switches of macOS in the setup |
| `changelog.blood`, `logpage.blood` | What’s New: the notes from GitHub or the app, taken apart into plain lines; the view that lays them out and shows them |
| `type.blood`, `native/type.inc`, `native/mac/type.m` | The letters: what there are words for, what each looks like, and handing the system’s font to Blood and AppKit |
| `art.blood` | Which icons a frame needs, and keeping them ready |
| `timers.blood`, `watch.blood` | Timers: reading a question, their rows, ringing, handing them over; the stopwatch |
| `selfcheck.blood` | The live self-check |
| `tests/unit`, `tests/native`, `tests/ui` | Tests of each file above; of the native code for a Mac; of the whole app |

`native.blood` lists everything Bloodcast asks of the system. `native/mac` answers it on a Mac, and
`native/linux` on Linux, for X11 and Wayland. Shared code never says "Mac": where words differ it uses `s.os.pick`.

`update` has no side effects. It records what should happen in `State`, and the loop in `main.blood`
has it done. That is what makes nearly everything testable without a window.

The window is layered, bottom to top: panel `NSGlassEffectView`, its tint, the Metal view with the
rows, one `NSGlassEffectView` for each round button, control and the open menu, then Blood's overlay Metal view with
their labels. That order lets rows slide under real glass.

On a Mac the window keeps its size and is mostly empty. `panel` in `shape.blood` says which part of it is glass: the bar,
the sheet of the search, or all of it for the wide views. `draw` springs from one to the next and lays an unseen
rectangle there (`shape_id`), and `sync_glass` moves the glass, the tint and the mask that crops the rows to it. A click
beside the glass goes to what lies beneath (`aim`). Linux draws its glass over the whole window, so there is no bar.

The rows run down to the edge, or to the controls while there are any (`foot_h`). The sheet of the search cuts them off
there. In the wide views they fade along one rounded edge that follows the panel's (`sync_fade`).

The selection follows the pointer, so no row has a hover colour. What acts on a row sits on that row, and
everything around the controls swallows clicks, so that a near miss opens nothing.

Colour alphas in `view.blood` look tiny because Blood blends in linear light. Judge them on screen, not
by their numbers.

## Releasing

Raise `version` in `package.blood`, add that version to `CHANGELOG.md`, and start
`.github/workflows/release.yml` on `main`. It tests, builds and runs the app on macOS and Linux, records which
commit each download came from, and drafts a release. Nothing is public until you publish the draft.
Before that, add the videos that `CHANGELOG.md` links to, each also as `.webm` for Linux and with its first frame as `.jpg` from `assets/news/`.
Another run makes a new draft, which needs them again. The
[Homebrew tap](https://github.com/ChloeVPin/homebrew-tap) follows within about an hour.

Now and then, run `scripts/make-zones.py` on a system with current time zone data: countries change their rules.

Actions are pinned to commits, and Blood to a checksum in `scripts/get-blood.sh`.

## Icons

Interface icons come from [iconmcp.com](https://iconmcp.com) and are bundled in `native/icons.inc`. To
use another one, add its name to `scripts/fetch-icons.py` and run it. `folder`, `image`, `book` and `smile` are our own.

`native/mac/bloodcast_mac.m` draws every icon at its exact pixel size, and `art.blood` uploads it as an
image. Keep icons on whole points: on a 1x display anything else blurs. Don't use Blood's `v.icon`; it
scales app icons from 64 pixels in one rough step.

The app icon is `assets/Bloodcast.icon`, an Icon Composer document. After changing it, run
`scripts/make-icon.sh`, which needs [Macbuild](https://github.com/ChloeVPin/Macbuild) but not an installed
Xcode. The results are kept in `assets`, so building the app needs neither.
