import SwiftUI

/// One-screen first-run introduction. Shown once, skippable, and reopened from
/// Help ▸ Welcome to Money or Settings. It never fetches anything itself.
struct WelcomeView: View {
    @Environment(DashboardViewModel.self) private var viewModel
    @Environment(\.dismiss) private var dismiss
    @State private var base = ""
    @Environment(\.textScale) private var textScale
    /// Opens the watchlist editor after the sheet closes.
    var onChooseCurrencies: () -> Void = {}

    private var currencies: [(code: String, label: String)] {
        Currency.choices.map { ($0.code, "\($0.code) – \($0.name)") }.sorted { $0.code < $1.code }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 14) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .appFont(.largeTitle).foregroundStyle(.tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Welcome to Money").appFont(.title, weight: .semibold).accessibilityAddTraits(.isHeader)
                    Text("Daily reference exchange rates for the currencies you follow.")
                        .appFont(.body).foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 14) {
                point("list.star", "Build a watchlist",
                      "Compare any currency against your base currency and convert an amount at a glance.")
                point("chart.xyaxis.line", "Explore history",
                      "Charts show daily observations for one week up to one year, where the source has them.")
                point("menubar.rectangle", "Keep it nearby",
                      "Money also lives in the menu bar, and the desktop widget shows your saved watchlist.")
                point("info.circle", "Reference rates, not quotes",
                      "Rates come from public daily sources and can be a day or more old. Banks and exchange offices use their own rates.")
            }
            Divider()
            Picker("Base currency", selection: $base) {
                ForEach(currencies, id: \.code) { Text($0.label).tag($0.code) }
            }
            .appFont(.body)
            .accessibilityHint("Other currencies are shown as units per one of this currency")
            Text("You can change this, the watchlist and the data source later in Settings. No account is needed.")
                .appFont(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Skip") { finish(applyBase: false) }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Choose Currencies…") {
                    finish(applyBase: true)
                    onChooseCurrencies()
                }
                Button("Get Started") { finish(applyBase: true) }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
        .appFont(.body)
        .padding(28)
        .frame(width: 520 * min(textScale, 1.4))
        .tint(MoneyColors.tint)
        .onAppear { if base.isEmpty { base = Self.suggestedBase(current: viewModel.baseCurrency, isFirstRun: viewModel.isFirstRun) } }
    }

    private func point(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).appFont(.title3).foregroundStyle(.tint)
                .frame(minWidth: 26).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).appFont(.headline)
                Text(detail).appFont(.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func finish(applyBase: Bool) {
        if applyBase, base != viewModel.baseCurrency { viewModel.updateBaseCurrency(base) }
        viewModel.completeWelcome()
        dismiss()
    }

    /// New users start from their region's currency when Money supports it.
    static func suggestedBase(current: String, isFirstRun: Bool, locale: Locale = .current) -> String {
        guard isFirstRun, let code = locale.currency?.identifier.uppercased(),
              Currency.validCodes.contains(code) else { return current }
        return code
    }
}
