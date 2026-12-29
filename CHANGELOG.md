# Changelog

## Unreleased

- **A bar until you type.** On a Mac the search opens as a slim glass bar, and unfolds into the results as you type. Down shows your favorites and suggestions, and Esc folds it up again
- **Three round buttons.** Move the pointer, and Apps, Files and Clipboard History appear beside the bar. Settings lets you choose what they open
- **Search one app.** Tab on an app looks through its windows, what you copied in it, and its bookmarks or projects
- **Inside System Settings.** Find a single setting, such as Keyboard layouts or Night Shift, and go right to it. Tab on System Settings searches only there
- **All your apps.** The Apps button beside the bar shows every app as a large icon, and typing there searches everything. Or pinch with four fingers on a trackpad to get there from anywhere, and spread them to close. Pull at the edges of the window to make it wider or taller: the bar, the results and every view have the same size. Settings, General has the switch for the pinch
- **Faster to come and go.** On a Mac Bloodcast opens without a fade, and closes the moment you click elsewhere
- **Always dark.** Bloodcast has one look now, whatever the system is set to. The choice of light and dark in Settings is gone
- **Tidy up your apps.** Drag them into the order you like, onto the Trash in the Dock, or into a folder. Apps and files can be dragged out of the search as well
- **In the Dock.** Cmd+K on an app adds it to the Dock, or takes it out
- **As clear as you like.** A slider in Settings says how much shows through the glass, on a Mac too
- **The rest of the name in the field.** The search shows how the selected title goes on and what Return does with it
- **Chips.** Narrow a search to apps, files, commands and more with one click, and click again for everything. Cmd+P goes through them, and those you use most come first
- **Icons in your style.** Choose light, dark, clear or tinted icons in System Settings, and those in Bloodcast follow the next time it opens, its own too
- **Larger rows.** Bigger icons, a second line that says where something is, and a soft light on the chosen row

## 0.1.4

A new look in glass, and a lot more to find: emoji, windows, bookmarks, timers, notes, and answers while you type. It runs on Linux too.

### A new look

[The search in black and glass, with a menu that grows out of its button](https://github.com/ChloeVPin/Bloodcast/releases/download/v0.1.4/a-new-look.mp4)

- **Clearer glass.** On macOS 26 the search is solid behind the results and thins into clear glass at the bottom, and results fade out along one soft edge
- **Light, dark or system.** Bloodcast looks the way your system does and changes along with it, or stays the way you choose in Settings, General
- **One quiet button.** The chosen result has one round glass button in place of the red key. Its menu grows out of it and shrinks back. Copying from that menu leaves Bloodcast open and says what was copied
- **Settings, made anew.** Laid out as in System Settings, on the same glass, with your shortcut large on top. Menus grow out of the button you click. Record a new shortcut and its keys run together into one, then part into the new ones
- **Edit your files in Settings.** Search opens your commands and links right there. The editor keeps what you have not saved, asks before it writes over what another app changed, and marks a line with a mistake
- **The search turns into Settings.** One window becomes the other, and Esc brings you back
- **Aliases while you record.** On the Shortcuts page, Record also offers an alias, which slides out beside it
- **A new opening.** The first time you open this version, Bloodcast comes in with a short film, then sets itself up with you in three steps. Settings, About plays both again
- **What’s New, inside Bloodcast.** You are reading it. It comes from GitHub when you open it, and from the app itself when you are offline
- **Move it.** Drag the search by any empty place. It opens there from then on, on every display, and a double click puts it back
- **The icon in four styles.** On a Mac, click it in Settings, About to see it light, dark, clear or tinted

### New views

[Type what you mean, such as party, and see the emoji for it](https://github.com/ChloeVPin/Bloodcast/releases/download/v0.1.4/emoji-by-meaning.mp4)

- **Emoji & Symbols.** Find any of them by name or meaning, with the ones you used last first and in your skin tone
- **Open Windows.** Lists every window, and Return goes there
- **Menu Items.** Finds what is in the menus of the app you came from, and Return chooses it
- **Bookmarks.** Those of Chrome, Edge, Brave, Vivaldi, Opera and Firefox, by name, site or folder
- **Recent Projects.** The folders you last had open in VS Code, Cursor, Windsurf, VSCodium, IntelliJ, Android Studio and others, also those on servers. Cmd+K opens a terminal there
- **Quick Notes.** Type `note buy milk` to keep something, and `add bread to shopping` to go on with a note. Each one is a text file in `~/.bloodcast/notes/`, and lists have boxes to tick off
- **Running Processes.** What each app and program takes, with its helpers in one row, and a way to stop it. `port 3000` tells what listens there, and `kill port 3000` ends it
- **What You Can Type.** About 30 examples of what the search understands. Type `?` to see them, and Return to try one

### Your language

- **50 languages, besides English.** Bloodcast speaks the one of your computer, or the one you choose in Settings, General. A computer translated it, and a second pass compared every text with its meaning. Where something reads wrong, Help Improve It is right below
- **Search in your words.** Commands are found by their translated name and by the English one, and Chinese names by pinyin too
- **Ask in Chinese.** `倒计时10分钟`, `100美元等于多少人民币` and `东京现在几点` are answered, and emoji are found by their Chinese names
- **From right to left.** Arabic, Hebrew and Urdu turn the whole window around

### Commands and apps

- **Run a command.** Type `>` and then the command, such as `> git status`, and see what it prints while it runs. Cmd+. stops it, Cmd+Return runs it in the terminal, and Return on `>` finds the ones you ran before
- **Servers.** Type `ssh` to see those from your `~/.ssh/config`, or `ssh root@10.0.0.7` for any other
- **Your own scripts.** Put them into `~/.bloodcast/scripts/`, or begin one with New Script. Comments at the top say what a script is called and how it runs, and one with the mode `inline` shows its last line in its row
- **More for your commands.** In `commands.tsv`, `shell show` shows what a command prints, `shell copy` copies it, `shell tell` tells its last line, and `confirm` asks first. One that fails says so at once
- **Apple’s Shortcuts.** On a Mac, those you made are in the search. Return runs one, and Cmd+K shows or copies what it hands back
- **Arrange windows.** Halves, thirds, quarters, center, maximize, next display and more, from the search, an alias or a shortcut. Repeat Left, Right or Center Half for a third, then two thirds
- **More system actions.** Volume, media keys, Wi-Fi, hidden files, eject, hide or quit all other apps, and Bluetooth on Linux. Whatever could cost work asks first
- **Keep Awake.** For as long as you like, or as you say: `keep awake for 45 min` or `keep awake until 6pm`
- **Hide and restart apps.** From Cmd+K, or with `hide slack` and `restart slack`
- **Links to Bloodcast.** `bloodcast://clipboard` or `bloodcast://search?text=10+km+to+mi` open it from other apps, notes and scripts. On Linux, `bloodcast open clipboard` does the same in a terminal
- **Easier to reach.** Clear Clipboard History, the import of snippets and links, Shortcuts & Aliases, Quit Bloodcast and the guide are in the search

### Clipboard and snippets

- **Pin copies.** Cmd+F keeps one on top. It doesn’t expire until Bloodcast quits
- **Files.** Those you copy are in the history too, with their icon and a preview. Return pastes them again, also several at once
- **Copy Text in Image.** In Cmd+K, for a copied image, a screenshot or any image file. It is read on your computer
- **Paste As.** Turns a copy or a snippet into something else first: other letter case, sorted lines, indented JSON, URL-encoded, Base64, or a color as RGB or HSL
- **Answers are kept.** What Bloodcast copies for you is in the history as well, except passwords and PINs it made
- **Snippets and links, made here.** New Snippet and New Link in the search, and Save as Snippet and Save as Link for a copy. Cmd+K edits a snippet or moves it to the Trash
- **Placeholders.** `{date}`, `{clipboard}`, `{selection}`, `{argument}`, `{cursor}` and more, in snippets, links and commands. Snippets that have them as plain text need a backslash now: `\{date}`
- **Several questions.** Links and commands can ask for more than one thing, with defaults and lists to choose from. The import takes those too

### Timers

[The time left stands on top of the search, and its menu adds five minutes](https://github.com/ChloeVPin/Bloodcast/releases/download/v0.1.4/timers.mp4)

- **Timers.** Type `timer 10m`, `timer 25 min tea` or `remind me in 20 minutes to call`. The time left stands on top of the search, and a sound and a message tell when it is up
- **Alarms and reminders.** For any day of the year ahead: `alarm 7am`, `remind me to call mom at 5pm` or `remind me friday to pay rent`
- **A stopwatch.** Type `stopwatch`. Return pauses it and lets it go on, and Cmd+Return copies its time
- **They stay.** Also when Bloodcast quits or the computer restarts

### Answers while you type

[Ask for a time, a date or a pace, and the answer is there as you type](https://github.com/ChloeVPin/Bloodcast/releases/download/v0.1.4/answers-while-you-type.mp4)

- **Dates and times.** `days until march 3`, `3pm london in new york`, or just `tokyo` and `christmas`
- **Units.** About 150 of them. `10 km` alone is shown in miles, `72 f` in Celsius, and `90 min` in hours, with a timer to start for it
- **Money.** Tips, discounts and split bills, and about 150 currencies: `100 usd to eur`. Turn those on in Settings, Search, and Bloodcast gets one table of rates from [Frankfurter](https://frankfurter.dev) once a day. Nothing you type leaves your computer
- **Sums in words.** `max 3 5 9`, `double 50`, number bases, a parenthesis that is still open, and numbers written `1 234,5` or `1.234,5`
- **How long and how fast.** `5 gb at 100 mbps` tells how long a download takes, and `10 km in 50 min` how fast a run was
- **What a word means.** `define serendipity` asks the dictionaries of your Mac, or on Linux WordNet when it is installed
- **Made for you.** Passwords, PINs, UUIDs, random numbers, dice and coins: `new password`, `uuid`, `random 1-100` or `2d6`
- **Colors.** Type one, such as `#c8152f`, to see it and get it as RGB, HSL or hex. Pick Color copies one from the screen
- **Change a text.** `uppercase hello`, `base64 hello`, `url encode a&b` or `hello world in snake case`. `lorem ipsum 3` copies three paragraphs
- **Your computer.** `my ip`, `battery`, `disk space`, `memory usage`, `uptime`, `os version` or `hostname`

### Search

[The search window turns into Settings, and back again](https://github.com/ChloeVPin/Bloodcast/releases/download/v0.1.4/search-into-settings.mp4)

- **Say what you want.** `quit safari`, `turn off wifi`, `volume 30`, `heart emoji`, `clipboard invoice` or `find report`
- **Other words for things.** `reboot` finds Restart, `do not disturb` finds Focus, and `imessage` finds Messages. Fewer names show up that only have your letters scattered in them
- **Search one website.** `youtube cats`, `wiki ada lovelace` or `maps berlin`. `translate good morning to german` opens Google Translate
- **Go there.** Type a web address to open it, or an email address to write to it
- **Folders.** Downloads, Documents and others are in the search. `~/` lists your home folder, Tab goes into a folder and Shift+Tab back out
- **Rename, move or copy.** From Cmd+K on a file or a folder. Bloodcast never writes over anything
- **Latest downloads.** `latest downloads` lists what came in last, to open, copy or look into
- **Your order.** Cmd+Option+Up and Down move favorites, pinned copies and favorite emoji
- **Hide from Search.** Cmd+K leaves out what you never look for, and Settings, Search shows it again
- **Searched before.** Up in an empty search brings it back. Results show their alias and shortcut
- **Shortcuts for every keyboard.** They can use the arrow keys, such as `ctrl+option+left` for Left Half. Inside Bloodcast they work with a Russian, Greek, Arabic, Korean or any other keyboard, and Cmd+1 to Cmd+9 with a French one
- **A keyboard layout for the search.** If you have several on a Mac, it can open with a Latin one, or one you choose, and give yours back when it closes

### Speed and feel

- **Faster.** Bloodcast opens sooner, in steady use and after a rest, and slow app icons no longer hold it up
- **Two downloads for the Mac.** One for Apple silicon and one for Intel, so that each has only what your Mac needs. Homebrew picks the right one
- **Better typing.** The cursor stands between the right letters, also in Hebrew and Arabic. Click twice to mark a word, three times for everything, or drag
- **Long lists.** Page Up and Page Down go through them, and Cmd+Up and Cmd+Down to their ends
- **Newer versions.** Bloodcast looks every four hours instead of once a day, and at once with Check Now in Settings, About
- **It stays open.** The search no longer goes away when it is opened right after Settings, when macOS takes the keyboard for a moment, or when Quick Look closes

### Linux

- **Bloodcast for Linux.** On X11, and on Wayland with GNOME, KDE Plasma, Sway, Hyprland and others, in the same liquid glass, light and dark
- **For everyone.** Screen readers such as Orca read all of it, and IBus and Fcitx write Chinese, Japanese and Korean into it
- **Easy to get.** A `.deb` for Ubuntu and Debian, an `.rpm` for Fedora and a `.tar.gz` for others, for Intel, AMD and ARM

Thanks to [Seigiard](https://github.com/Seigiard) for the keyboard layout choice, arrow keys in shortcuts, shortcuts on Cyrillic keyboards and speed checks, and for proposing more currencies, window thirds, aliases in the results and scripts that show their last line, and to [mdddj](https://github.com/mdddj) for asking for Chinese.

## 0.1.3

- Runs on Intel Macs too, from macOS 15
- Stays over a full-screen app while the Settings window is open
- Never waits for macOS to make the icon on the About page
- The shortcut works right after Settings was opened from the menu bar. It did nothing until Bloodcast had been opened another way

## 0.1.2

- Aliases: give an app, command, view, snippet, settings pane or system action a short name, such as `dc` for Discord
- Global shortcuts for the same things
- A Shortcuts page in Settings for both
- Runs on macOS 15 and later, on Apple silicon. Liquid Glass still needs macOS 26, and before that Bloodcast draws its own controls
- Uses less memory while hidden: about 9 MB instead of 39 on the Mac it was measured on
- Opens over full-screen apps instead of moving to the desktop. While the Settings window is open it still moves there
- The highlight glides from row to row and carries the Return key with it. Menus drop from their row, views fade in, and the palette rises as it opens. Closing and typing stay instant
- Nothing moves when Reduce motion is on in System Settings
- The search puts initials first, such as `vsc` for Visual Studio Code, and an exact name before anything you use more
- The calculator shows the sum above a larger answer. It takes `100 + 20% of 50` and decimal commas, and leaves dates and phone numbers alone. `log` is now base 10, and `ln` is the natural one
- Shortcuts in menus look like keys
- A new Settings window with real macOS controls, a sidebar you can search and all shortcuts in one table. It always opens in front, and follows light and dark
- Files: find files by name, narrow them to a kind and see the details. Open Quick Look with Cmd+Y, choose another app to open one, or move it to the Trash. The search shows a few as well
- Screenshots: shown as pictures, and found by their day or the text in them. The text is read on your Mac, and you can turn that off. Return pastes or copies the image
- Clipboard history keeps images, and can show only text, links, colors or images
- Choose apps whose copies are never kept. Passwords and Keychain Access are on that list from the start
- Choose the search engine: Google, DuckDuckGo, Bing, Ecosia or Kagi
- A button for each view, and the keys that work on the selected item at the bottom
- Import snippets and quicklinks from a `.json` file in Settings, Search. You see every change first, choose what happens to names you already use, and can undo every import
- Links with `{query}` are found by their name or alias, take a shortcut, and ask what to look for. The search offers the first five for any text
- Look up a word in Dictionary
- Recording a shortcut says why nothing changed when another app comes forward, or keeps that shortcut for itself
- VoiceOver says what is selected as you move through the list and the menus
- Text stands out more when Increase contrast is on in System Settings
- Searching the clipboard history finds only copies that have the words you typed
- Dividing by zero has an answer
- Pasting is only offered when there is an app to paste into

Thanks to [Seigiard](https://github.com/Seigiard) for macOS 15 support, smaller builds and better checks, and for proposing aliases and shortcuts, and to [lucrbvi](https://github.com/lucrbvi) for reporting the full-screen problem.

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
