# Tulipa verification map

This directory is the maintained source for verifying what a person sees in Tulipa. Read it before driving the app, then
use the matching feature file as the recipe.

## Baseline preconditions

- `tulipa.sh launch` printed `ready`, and `tulipa.sh doctor` prints no `FAIL`.
- The hub published within 20 minutes. Doctor checks this.
- The app runs only on this run's simulator, named `Tulipa Verify <time>`. Never drive another simulator or the iPhone.

## Driving conventions

- Drive through `tulipa.sh journey <name>`. Each journey is one test in `Apps/iOSUITests/TulipaJourneys.swift`.
- Find elements by what a person reads: button labels (`Widgets`, `Close`), page names, the day's text, SpringBoard's
  menu items. Never by screen coordinates or the order of elements. A drag runs across the element it found.
- Each journey relaunches the app on the plate, so journeys don't depend on each other. `home-widget` changes the Home
  Screen, so run it once per launch.

## Proof and skip reporting

- A journey's proof is its folder in the evidence: the screenshots, the accessibility trees, `result.txt` and
  `checks.txt`.
- Look at every screenshot you cite.
- Name the feature ID and the entry point with every artifact you report.
- Report a path you couldn't drive with the command you ran and the precondition that failed.
- Don't report a path as verified through another. The Widgets sheet's previews are not the placed widgets.

## Feature entry contract

Each feature file starts with an H1 title and one paragraph describing what a person sees. Then come exactly four H2
sections, in this order:

1. `Sub-features` lists short IDs with one line for each behavior.
2. `How to get to it (user POV)` lists every way a person reaches it.
3. `Driving it with tulipa.sh` starts with `Preconditions:` and pairs each action with an exact command and the result
   a person would see.
4. `Gotchas` lists traps that waste or invalidate a run, and the sub-features no journey drives yet.

## Features

- [The plate](./plate.md) covers the fetch on opening, the bloom, the 24-hour line, the day, the tools' lines and when
  the numbers were last updated.
- [The Widgets sheet](./widgets-sheet.md) covers each widget's preview, where it goes and how to add it.
- [The Home Screen widget](./home-screen-widget.md) covers adding Tulipa from the widget gallery and the widget drawing
  numbers it fetched itself.
- [The Lock Screen widgets](./lock-screen-widgets.md) covers Tulipa and Usage Left, previewed in the sheet. No journey
  places them on the Lock Screen yet.
- [The Week widget](./week-widget.md) covers adding Week from the widget gallery, its medium drawing numbers it fetched
  itself, and its Lock Screen rectangle and circle, previewed in the sheet.
