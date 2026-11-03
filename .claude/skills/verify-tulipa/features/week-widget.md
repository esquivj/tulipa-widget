# The Week widget

Week is the last seven days hour by hour: a row of 24 cells for each day, the six days before in the ink at half
their heat strength and today's row, a little apart, in its tools' colors up to the hour shown. On the Home Screen the
small is the week's total over the grid, the medium puts today's bloom beside the week, and the large stacks today over
it. On the Lock Screen the rectangle is the week's total over the grid and the circle is growth rings around today's
total. The widget extension draws it from the same snapshot and timeline as Tulipa.

## Sub-features

- `week-gallery` the widget gallery lists Week after Tulipa's three sizes, "Your last seven days, hour by hour.".
- `week-place` Add Widget puts it on the Home Screen at the chosen size.
- `week-draw` the placed medium fetches the mini's snapshot and draws today's bloom beside the week's days, its total
  and the grid, today's row ending at the hour shown.
- `week-lock` the rectangle and the circle, previewed in the Widgets sheet.

## How to get to it (user POV)

- Touch and hold an icon on the Home Screen, tap Edit Home Screen, then Edit, then Add Widget. Search for Tulipa, swipe
  past Tulipa's sizes to Week, pick a size and tap Add Widget. The Widgets sheet's Week page says the same.
- Touch and hold the Lock Screen, tap Customize, tap the space under the time and choose Week.
- The Widgets sheet's two Week pages preview the medium and the Lock Screen's rectangle and circle inside the app.

## Driving it with tulipa.sh

Preconditions:

- `tulipa.sh doctor` prints no `FAIL`.
- This launch hasn't run `week-widget` yet.

- **Place it.** Run `.claude/skills/verify-tulipa/scripts/tulipa.sh journey week-widget`. The test opens the app once,
  goes to the Home Screen and counts the medium widgets there. It long-presses an icon and taps `Edit Home Screen`,
  `Edit` and `Add Widget`, types "Tulipa" into the gallery's search field and opens Tulipa. It swipes until the page
  named `Week` is on screen, swipes once more to its medium and keeps `week-gallery`. Then it taps the button whose
  label contains `Add Widget`, then `Done`, and waits until the Home Screen holds one more medium widget.
- **It drew.** The test waits 15 seconds and keeps `week-widget`. The script then checks, in `week-widget/checks.txt`,
  that the extension saved a snapshot of its own during the journey and returned views every time WidgetKit asked (no
  `CHSErrorDomain Code=1101` from `RhythmWidget`). `week-widget/result.txt` says `testWeekWidget` passed.
- **Preview the rest.** Run `tulipa.sh journey widgets`. It keeps `widgets-week` and `widgets-week-lock-screen`.
- **Proof.** Look at `week-widget/week-widget.png`. The medium shows the bloom at left and, at right, the week's days and
  total over seven rows of cells, today's coral or blue row ending at the hour shown. `week-gallery.png` shows the Week
  page with its description.

## Gotchas

- The extension saves one snapshot for every kind, so `checks.txt` proves the extension fetched and drew, and the
  screenshot proves which widget it drew.
- Each run adds another widget. Run the journey once per launch. It counts only the medium widget it added, so running
  `home-widget` first is fine.
- Only medium is driven, as for Tulipa. Small is one swipe less and large one more.
- No journey places the rectangle or the circle on the Lock Screen. Report `week-lock` as previewed in the sheet only.
- The gallery's pages follow the widget bundle's order: Tulipa, then Week (Usage Left has no Home Screen size). When
  `Week` isn't on screen after six swipes, the failed step shows in `result.txt`.
