# Money

Daily reference exchange rates for the currencies you follow, on your Mac. Money keeps a
watchlist against a base currency, converts an amount at a glance, charts up to a year of
history, and stays close by in the menu bar and in a desktop widget.

Free and open source under the [MIT License](LICENSE). No account, no ads, no analytics.

![Money's dashboard: a watchlist of five currencies against the US dollar and a one-month chart of USD to EUR](docs/screenshots/dashboard.png)

## Features

- **Watchlist and converter.** Follow any of about 160 currencies against a base currency.
  Type an amount and every row converts it.
- **History.** One week to one year of daily observations, with the period low, high and
  change. Hover the chart to read any day.
- **App and menu bar.** The dashboard is a normal Mac app with a Dock icon, menus and ⌘-Tab.
  The menu bar panel has the same watchlist and chart, and can show one rate in the menu
  bar itself. Money can start in the menu bar only; when you quit the app, it asks whether
  the menu bar item should stay.
- **Desktop widget.** Small and medium widgets show your saved rates and recent history.
  Click one to open that pair in Money.
- **Works offline.** Money keeps the last rates it saw and says clearly when they are old.
- **Your region first.** New users start with the main world currencies plus their
  neighbours (for example CZK, PLN and HUF in Slovakia), and Welcome suggests their local
  currency as the base.
- **Accessible.** A Text Size setting scales every screen, VoiceOver reads each rate as a
  sentence, the chart supports Audio Graphs, and warning text meets WCAG AA contrast.

| Menu bar panel | Desktop widget | Base currency |
|---|---|---|
| ![The menu bar panel with three currencies and a chart](docs/screenshots/menu-bar.png) | ![The medium widget showing 100 USD in euros and a history line](docs/screenshots/widget.png) | ![The searchable base currency list](docs/screenshots/base-currency.png) |

Dark Mode is supported throughout ([screenshot](docs/screenshots/dashboard-dark.png)).

Money shows **reference rates, not quotes**. Banks and exchange offices use their own rates,
and the sources publish once a day, so a rate can be a day or more old. Money shows the
observation date next to every rate.

## Download

Get the signed and notarized **Money-1.0.dmg** from
[Releases](https://github.com/mirozahorak/Money/releases/latest), open it and drag Money to
Applications. See [CHANGELOG.md](CHANGELOG.md) for what's new.

## Requirements

- macOS 15.7 or later (Apple silicon or Intel)
- To build: Xcode 26 or later

## Build and run

```bash
git clone https://github.com/mirozahorak/Money.git
cd Money
open money.xcodeproj
```

Choose the **money** scheme and press ⌘R. Or from the command line:

```bash
xcodebuild -project money.xcodeproj -scheme money -configuration Debug build
```

A fresh clone needs no Apple Developer account: [`Config/Signing.xcconfig`](Config/Signing.xcconfig)
signs both targets ad hoc ("Sign to Run Locally"). Two features need a real team signature:

- **API keys** for the optional keyed providers are stored in the data-protection Keychain,
  which refuses ad hoc apps. Keyless sources, the default, work without it.
- **The widget** reads the app's saved rates through an App Group. That entitlement needs a
  provisioning profile, so ad hoc builds leave it out (see `Config/AdHoc/`) and the widget
  shows "Open Money to load this pair".

To sign with your own team:

```bash
cp Config/Signing.local.xcconfig.example Config/Signing.local.xcconfig
```

Then set `DEVELOPMENT_TEAM` in the new file. It is listed in `.gitignore`. If you distribute
your own build, also change the bundle IDs and the App Group (see the comments in that file).

## Tests

```bash
swift test --package-path MoneyKit   # shared core: providers, catalogue, formatting, widget data
./scripts/verify_app.sh              # app services and view model against in-memory data
bash scripts/verify_ui.sh            # native renders of the main screens, with fixture data
```

None of these touch your saved data, your Keychain or the network (the MoneyKit provider
tests use recorded fixtures). `scripts/probe_providers.sh` is the exception: it calls the
live keyless feeds to check that they still behave as the code expects.

## Project layout

```
money/          The macOS app (SwiftUI, SwiftData)
MoneyWidget/    The WidgetKit extension
MoneyKit/       Swift package shared by both: providers, currency catalogue, formatting
Config/         Signing configuration (ad hoc by default)
scripts/        Verification, screenshot and provider-probe scripts
```

## Data sources

Money fetches rates directly from public services. Nothing goes through a server of ours.

| Source | Key needed | Used for |
|---|---|---|
| [Frankfurter](https://frankfurter.dev) v2, blended reference rates | No | Default: latest rates and history |
| [Frankfurter](https://frankfurter.dev) v1, European Central Bank rates | No | Optional ECB-only source |
| [Community Currency API](https://github.com/fawazahmed0/exchange-api) (jsDelivr) | No | Optional, off by default: loaded by hand, once a day, only for currencies the other sources lack |
| [ExchangeRate-API](https://www.exchangerate-api.com) open access | No | Latest-rate fallback |
| exchangerate.host, APILayer Exchange Rates | Yes, your own | Optional, for existing subscribers |

The community feed is run by volunteers, so Money keeps its use small: it is never used
automatically, you turn it on in **Settings ▸ Data ▸ Community Rates**, and then the dashboard
offers a **Load Community Rates** button for watchlist currencies the other sources do not
publish. One load is at most ten small requests (today's rates plus nine sampled days of
history, so charts for those currencies are coarse) and is allowed once a day.

Each source has its own terms; Money shows the required credit next to the rates it uses.
The rates are not covered by this project's licence.

You can also point Money at your own Frankfurter-compatible server in
**Settings ▸ Data ▸ Private currency archive**.

## Privacy

- No account, no analytics, no advertising, no tracking SDKs.
- Requests go straight from your Mac to the rate sources listed above (the community feed only
  when you load it). They contain currency
  codes and dates (and your own API key, if you use a keyed provider). Like any web request,
  the service sees your IP address.
- Your watchlist, settings and saved rates stay on your Mac, in Money's sandbox container.
  The widget gets a copy of the watchlist rates through the App Group.
- API keys are stored in the macOS Keychain. On macOS, Keychain items stay after an app is
  deleted, so remove your keys in Settings before you delete Money.

## Contributing

Bug reports, fixes and translations are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).
To report a security problem, see [SECURITY.md](SECURITY.md).

## More apps by the same developer

See [mirozahorak.github.io/misia-apps](https://mirozahorak.github.io/misia-apps/), also linked
from Money's **About** window and **Help ▸ More Apps by This Developer…**.

## License

[MIT](LICENSE). Exchange-rate data belongs to its providers and is used under their terms.
