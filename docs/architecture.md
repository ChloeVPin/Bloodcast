# Architecture

## Files

| File | Holds |
|---|---|
| `palette.blood` | `State`, `Msg`, the list layout and the pure `update` function |
| `view.blood` | Drawing |
| `main.blood` | Window, event loop, hotkey, carrying out actions |
| `sources.blood` | Apps, commands, snippets, settings panes, system actions |
| `clips.blood` | Clipboard history |
| `habits.blood` | Learned ranking and favorites |
| `prefs.blood` | `settings.txt` and hotkey parsing |
| `search.blood` | Fuzzy matching |
| `calc.blood`, `units.blood` | Arithmetic; percentages and units |
| `native.blood`, `native/bloodcast_mac.m` | Glass, pasting, running apps, clipboard marks, screen lock |
| `art.blood` | Which icons a frame needs, and keeping them ready |
| `selfcheck.blood` | The live self-check |

`update` has no side effects. It records what should happen in `State`, and the loop in `main.blood`
does it. That is what makes nearly everything testable without a window.

The window is layered, bottom to top: panel `NSGlassEffectView`, dark scrim, the Metal view with the
rows, one `NSGlassEffectView` for each control and the open menu, then Blood's overlay Metal view with
their labels. That order lets rows slide under real glass.

Colour alphas in `view.blood` look tiny because Blood blends in linear light. Judge them on screen, not
by their numbers.

## Icons

Interface icons come from [iconmcp.com](https://iconmcp.com) and are bundled in `native/icons.inc`. To
use another one, add its name to `scripts/fetch-icons.py` and run it.

`native/bloodcast_mac.m` draws every icon at its exact pixel size, and `art.blood` uploads it as an
image. Keep icons on whole points: on a 1x display anything else blurs. Don't use Blood's `v.icon`; it
scales app icons from 64 pixels in one rough step.

The app icon is `assets/Bloodcast.icon`, an Icon Composer document. After changing it, run
`scripts/make-icon.sh`, which needs [Macbuild](https://github.com/ChloeVPin/Macbuild) but not an installed
Xcode. The results are kept in `assets`, so building the app needs neither.
