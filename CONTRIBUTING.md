# Contributing to Money

Thank you for helping. Money is a small app, so small, focused changes are easiest to review.

## Reporting a bug

Open an issue with:

- what you did, what you expected, and what happened;
- your macOS version and Money's version (**Money ▸ About Money**);
- the base currency and the currency involved, if it is about a rate;
- a screenshot, if it is about the layout.

Please do not paste API keys into issues.

## Suggesting a feature

Open an issue first and describe the problem it solves. Money deliberately shows daily
reference rates only: features that imply live trading prices, alerts on intraday moves or
financial advice are out of scope.

## Making a change

1. Fork the repository and create a branch.
2. Build and run as described in the [README](README.md#build-and-run). No Apple Developer
   account is needed.
3. Keep the change focused, and match the surrounding style (SwiftUI, Swift Concurrency,
   `@Observable`, no third-party dependencies).
4. Run the checks:

   ```bash
   swift test --package-path MoneyKit
   ./scripts/verify_app.sh
   bash scripts/verify_ui.sh
   ```

   Add a test when you fix a bug or add logic: pure logic goes in `MoneyKit/Tests`, app
   behaviour in `scripts/verify_app.swift`.
5. For UI changes, check Light and Dark Mode and the largest Text Size
   (**Settings ▸ General ▸ Text Size**), and run VoiceOver over the new controls. Use
   `appFont(_:)` for text so it follows the Text Size setting, and `MoneyColors` for
   coloured text so it keeps enough contrast.
6. Open a pull request that says what changed and why, with screenshots for UI changes.

## Rate sources

Do not add a new rate source without checking its terms: free and commercial use, caching,
attribution and redistribution. Add the required credit to `RateAttributionView` and to the
widget, and describe the source in the README.

## Translations

User-facing text is plain SwiftUI string literals, ready for a String Catalog. If you would
like to translate Money, open an issue first so the catalogue can be set up once.

## Releases

Maintainers build signed, notarized releases as described in
[HOW_TO_RELEASE.md](HOW_TO_RELEASE.md).

## Licence

By contributing, you agree that your contribution is licensed under the
[MIT License](LICENSE).
