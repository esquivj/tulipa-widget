# The Home Screen widget

Tulipa on the Home Screen, in small, medium or large: today's bloom over the six days before and, in medium and large,
the day, the share line and each tool's week left. The widget extension draws it from a snapshot it fetches itself,
apart from the app.

## Sub-features

- `home-gallery` the widget gallery lists Tulipa, "Your Claude, Codex and Grok use, hour by hour.", in three sizes.
- `home-place` Add Widget puts it on the Home Screen at the chosen size.
- `home-draw` the placed widget fetches the mini's snapshot and draws the bloom and its total and, in medium, the day,
  the share line and the tools' lines.

## How to get to it (user POV)

- Touch and hold an icon on the Home Screen, tap Edit Home Screen, then Edit, then Add Widget. Search for Tulipa, pick a
  size and tap Add Widget. The Widgets sheet's how-to says the same.

## Driving it with tulipa.sh

Preconditions:

- `tulipa.sh doctor` prints no `FAIL`.
- This launch hasn't placed a widget yet.

- **Place it.** Run `.claude/skills/verify-tulipa/scripts/tulipa.sh journey home-widget`. The test opens the app once,
  goes to the Home Screen, long-presses an icon and taps `Edit Home Screen`, `Edit` and `Add Widget`. It types "Tulipa"
  into the gallery's search field, opens Tulipa, swipes once to medium, taps the button whose label contains
  `Add Widget`, then `Done`. The Home Screen then holds an icon `Tulipa` with the value `Widget`, more than 1.5 times as
  wide as it is tall.
- **It drew.** The test waits 15 seconds and keeps `home-widget`. The script then checks, in `home-widget/checks.txt`,
  that the widget saved a snapshot of its own during the journey, and that the simulator's log has no
  `CHSErrorDomain Code=1101` (no views) from `RhythmWidget` since the journey began. `home-widget/result.txt` says
  `testHomeScreenWidget` passed.
- **Proof.** Look at `home-widget/home-widget.png`. The medium widget shows the bloom with its total over the six days'
  layers, and beside it the day, the share line and one line per tool.

## Gotchas

- The build must be signed to run locally, as the script builds it. Unsigned, the extension returns no views, the log
  fills with `CHSErrorDomain Code=1101`, and the placed widget stays a blank white card.
- SpringBoard shows the placed widget as one element labeled `Tulipa`. Its drawing isn't in the accessibility tree, so
  the screenshot is the proof that it drew.
- In the simulator the extension saves its snapshot in the device's `Library/Caches`, not its own container.
- Each run adds another widget. Run the journey once per launch.
- Only medium is driven. Small is zero swipes on the size page and large is two.
- The journey relies on iOS's own labels: `Edit Home Screen`, `Edit`, `Add Widget`, the gallery's search field and the
  size page's button, whose label is " Add Widget" with a leading space. When an iOS update renames one, the failed
  step shows in `result.txt`.
