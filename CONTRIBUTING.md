# Contributing

Bug reports and pull requests are welcome. For a new feature, please open an issue first.

## While working

Run `make verify` for Blood checks, tests and an offscreen palette check.
Run `make test-ui` for the palette alone. It uses Metal with animations disabled and a temporary build
with a disposable home. The verifier checks 17 Retina frames under `dist/`
and samples the foreground app and visible windows every 50 ms.

Settings, menu bar events, Quick Look and window glass require AppKit windows.
Run `make test-native` on an available desktop for the full live check below.
The offscreen check injects context actions after the native event boundary.

## Before you send a change

```sh
blood pkg fetch
blood check
blood lint
blood test
./scripts/make-app.sh
mkdir -p /tmp/bc && BLOODCAST_VERIFY_DIR=/tmp/bc dist/Bloodcast.app/Contents/MacOS/bloodcast
```

The last line is the live self-check. It opens the real windows, posts its own key, click, wheel, hotkey
and focus events, prints PASS or FAIL for each, and exits 1 when one fails or it is cut short. It works on
made-up data: it opens and runs nothing, never goes online, and leaves your files, clipboard and shortcut
alone. Don't type during the half minute it takes.
The files ending in `-window.png` show the windows with their glass.

New behaviour needs a test. Anything that ends a session or destroys data must ask first, with Cancel
selected.

## Clean-room rule

Tinycast is AGPL-3.0. Do not copy its code, text or assets into Bloodcast.

How the code fits together, and how to add an icon, is in [the architecture notes](docs/architecture.md).
