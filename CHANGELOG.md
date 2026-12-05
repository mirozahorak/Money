# Changelog

All notable changes to Money are listed here. Versions follow
[Semantic Versioning](https://semver.org).

## 1.0 (2026-12-05)

First open-source release.

- **Watchlist and converter.** Follow about 160 currencies against a base currency; type an
  amount and every row converts it. The base currency is one click away in the header.
- **History.** One week to one year of daily observations, with the period low, high and
  change. Hover the chart to read any day; VoiceOver users get an Audio Graph.
- **A normal app and a menu bar panel.** The dashboard has a Dock icon, menus and ⌘-Tab. The
  menu bar panel has the same watchlist and chart and can show one rate in the menu bar.
  Quitting asks whether the menu bar item should stay; Money can also start in the menu bar
  only.
- **Desktop widget.** Small and medium widgets show your saved rates and recent history; a
  click opens that pair in Money.
- **Sources.** Frankfurter blended reference rates by default, the ECB-only Frankfurter feed
  and ExchangeRate-API as options, and keyed providers for existing subscribers. Optional
  **community rates** fill currencies the other sources lack: off by default, loaded by hand
  at most once a day, at most ten small requests.
- **Works offline.** Money keeps the last rates it saw and shows the observation date of
  every rate.
- **Your region first.** New users start with the main world currencies plus their
  neighbours.
- **Accessible.** Text Size setting, VoiceOver labels, WCAG AA text contrast.
- **Private by design.** Sandboxed, no account, no analytics; a privacy manifest is included.
