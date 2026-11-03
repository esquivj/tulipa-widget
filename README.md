# Tulipa

![Tulipa app and widgets](docs/media/tulipa-hero.png)

Tulipa is an iPhone app whose Home Screen and Lock Screen widgets show my day with AI coding agents, hour by hour. I work with these agents every day, and I built Tulipa to see my own rhythm at a glance.

| Home Screen | Lock Screen |
| --- | --- |
| ![Home Screen bloom widget](docs/media/widget-home-bloom.png) | ![Lock Screen Usage Left widget](docs/media/widget-lock-usage-left.png) |

![Week widget](docs/media/widget-week.png)

## How it works

A collector on each of my Macs reads the local Claude and Codex logs into token counts. One Mac merges them into a daily snapshot on my private network, and the widgets fetch it. Grok shows as its weekly limit because its tools keep no token counts.

## How I built it

I built Tulipa by directing AI coding agents, with one pull request per change. I drew each widget in Figma first.

## Privacy

Only counts leave my Macs. Message text stays local.

## Stack

Swift 6 with SwiftUI and WidgetKit for iOS 18 and macOS 15, plus a TLA+ model of what the widget shows.

## License

The code is [MIT licensed](LICENSE). The bundled Geist Serif font keeps its [SIL Open Font License](Apps/Fonts/OFL.txt). The brand logos in [docs/marks](docs/marks/README.md) keep their makers' terms. Tulipa has no affiliation with those makers.
