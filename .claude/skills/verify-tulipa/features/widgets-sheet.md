# The Widgets sheet

"Widgets" at the foot of the plate opens a sheet of every widget as it looks now, one page at a time: Small, Medium and
Large, then Week's medium, for the Home Screen, then Tulipa, Usage Left and Week's rectangle and circle for the Lock
Screen. Each page names the widget, where it goes and how to add it. The previews draw the app's snapshot with the
widgets' own views.

## Sub-features

- `sheet-open` "Widgets" opens the sheet at half height on the Medium page.
- `sheet-pages` swiping turns the pages: Small, Medium, Large, Week, Tulipa, Usage Left, Week.
- `sheet-howto` each page shows the widget's name, its place ("Home Screen" or "Lock Screen") and how to add it.
- `sheet-close` Close dismisses the sheet and leaves the plate as it was.

## How to get to it (user POV)

- Tap "Widgets ›" at the foot of the plate.

## Driving it with tulipa.sh

Preconditions:

- `tulipa.sh doctor` prints no `FAIL`.

- **Open.** Run `.claude/skills/verify-tulipa/scripts/tulipa.sh journey widgets`. The test taps the `Widgets` button,
  and a `Close` button appears.
- **Every page.** It drags the page right once to Small, then left through Medium, Large, Week, Tulipa, Usage Left and
  Week again, each time waiting until the page's name is on screen. It keeps `widgets-small`, `widgets-medium`,
  `widgets-large`, `widgets-week`, `widgets-lock-screen`, `widgets-usage-left` and `widgets-week-lock-screen`, each as
  `.png` and `-accessibility.txt`.
- **Close.** It taps `Close`. The sheet goes, and the `Widgets` link can be tapped again. `widgets/result.txt` says
  `testWidgetsSheet` passed.
- **Proof.** Look at the seven screenshots. Each preview is drawn, with no "Waiting for the Mac mini", under its name,
  place and how-to. The Usage Left page's rows read as the plate's tool lines do. The first Week page says "Home
  Screen" and "swipe to Week"; the second says "Lock Screen" and shows the rectangle beside the circle.

## Gotchas

- Only the page on screen is in the accessibility tree. After a turn, wait for the next page's name to be hittable.
- Turn a page by dragging across 90% of the how-to line, then holding 0.8 s before letting go. iOS lets the
  page scroll only once it has ruled the touch out as a system gesture. On a busy simulator that can take longer than a
  quick swipe's 0.2 s, and then the swipe does nothing: the page doesn't even move. Held, the touch is still down when
  the page starts to follow it, and past half the page it turns. A drag across the "Small" label alone is too short.
- The previews are the app's drawing with the app's snapshot. They don't prove the widget extension works; the Home
  Screen widget's journey does.
- The journey doesn't pull the sheet up to its full height.
