# The Lock Screen widgets

Two rectangular widgets for the space under the Lock Screen's clock. Tulipa draws the day's bloom in one ink. Usage Left
lists each tool's weekly window as the % left and the day it resets, and a tool at 0% says when it's back.

## Sub-features

- `lock-tulipa` Tulipa, Rhythm's rectangular family.
- `lock-usage-left` Usage Left: "Left this week", then one row per tool with its mark, a bar, the % left and the reset
  day, or "back <day> <time>" at 0%.
- `lock-old` the title says when the numbers are from once they're more than an hour old.

## How to get to it (user POV)

- Touch and hold the Lock Screen, tap Customize, tap the space under the time and choose Tulipa or Usage Left. The
  Widgets sheet's how-to says the same.
- The Widgets sheet's Tulipa and Usage Left pages preview both inside the app.

## Driving it with tulipa.sh

Preconditions:

- `tulipa.sh doctor` prints no `FAIL`.

- **Preview.** Run `.claude/skills/verify-tulipa/scripts/tulipa.sh journey widgets`. It keeps `widgets-lock-screen` and
  `widgets-usage-left`, each as `.png` and `-accessibility.txt`. Usage Left's accessibility label reads its title and
  each row, as in "Left this week. Claude …".
- **Proof.** Look at `widgets/widgets-usage-left.png`. The rows' % and days match the plate's tool lines in
  `plate/plate.png` from the same launch.

## Gotchas

- No journey places either widget on the Lock Screen yet, so the extension's Lock Screen timeline is unverified here.
  Report the Lock Screen path as not driven, and verify through the sheet only what the sheet shows.
- The sheet draws them on a stand-in wallpaper with the vibrant look (`vibrantPreview`), not the system's material.
- `lock-old` needs numbers more than an hour old. The simulator always fetches the hub's newest, so no journey stages
  it. `verify-rhythm-widget` covers the rule.
