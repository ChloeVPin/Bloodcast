#!/bin/sh
# Whether the tools of this macOS still know what Bloodcast asks of them. Nothing here changes anything.
set -u
bad=0
knows() { # WHAT WANTED COMMAND...
    what=$1 wanted=$2
    shift 2
    said=$("$@" 2>&1)
    case $said in *"$wanted"*) echo "ok   $what" ;; *) echo "FAIL $what: $said"; bad=1 ;; esac
}
knows "shortcuts tells identifiers" --show-identifiers /usr/bin/shortcuts help list
knows "plutil prints one value" com.apple.finder /usr/bin/plutil -extract CFBundleIdentifier raw /System/Library/CoreServices/Finder.app/Contents/Info.plist
knows "stat tells the disk and the flags of a file" " restricted" /usr/bin/stat -f "%d %Sf" /System
knows "networksetup lists the ports in English" "Hardware Port: " /usr/sbin/networksetup -listallhardwareports
knows "a switch of Wi-Fi is told how to be used" "-setairportpower <device name> <on off>" /usr/sbin/networksetup -help
for app in ScreenSaverEngine "Mission Control" Finder; do
    found=$(find /System/Applications /System/Library/CoreServices -maxdepth 1 -name "$app.app")
    knows "$app is there" "$app.app" echo "$found"
done
exit $bad
