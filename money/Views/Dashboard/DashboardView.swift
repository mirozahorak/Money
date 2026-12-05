import SwiftUI
import MoneyKit
import SwiftData

struct DashboardView: View {
    @Environment(\.openSettings) private var openSettings
    @Bindable var viewModel: DashboardViewModel
    @State private var showingCurrencySelector = false
    @State private var choosesCurrenciesAfterWelcome = false
    @Environment(\.textScale) private var textScale

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            HSplitView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("WATCHLIST").appFont(.headline, weight: .semibold).tracking(1.5)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        Text("\(viewModel.selectedCurrencies.count)").appFont(.caption).monospacedDigit()
                            .accessibilityLabel("\(viewModel.selectedCurrencies.count) currencies")
                    }
                    .foregroundStyle(.primary).padding(20)
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(viewModel.selectedCurrencies) { currency in
                                CurrencyWatchRow(viewModel: viewModel, currency: currency)
                                    .contextMenu {
                                        Button("Remove from Watchlist", role: .destructive) {
                                            viewModel.settingsManager.toggleCurrencySelection(currency)
                                            viewModel.reloadSelectedCurrencies()
                                        }
                                    }
                            }
                        }.padding(.horizontal, 10)
                    }
                    Button { showingCurrencySelector = true } label: {
                        Label("Manage currencies", systemImage: "plus.circle")
                            .appFont(.body)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain).foregroundStyle(.secondary).padding(20)
                }
                .frame(minWidth: 245, idealWidth: 290, maxWidth: 360)
                .background(.primary.opacity(0.025))
                ScrollView {
                    if let currency = viewModel.focusedCurrency {
                        CurrencyDetailView(viewModel: viewModel, currency: currency)
                    } else {
                        ContentUnavailableView {
                            Label("Your currencies, in perspective", systemImage: "chart.xyaxis.line")
                        } description: {
                            Text("Build a watchlist to compare rates and explore their history.")
                        } actions: {
                            Button("Add currencies") { showingCurrencySelector = true }.buttonStyle(.borderedProminent)
                        }
                        .frame(maxWidth: .infinity, minHeight: 450)
                    }
                }
                .frame(minWidth: 440, maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            if let warning = viewModel.storageWarning ?? viewModel.settingsManager.storageError {
                Label(warning, systemImage: "externaldrive.badge.exclamationmark")
                    .appFont(.caption).foregroundStyle(MoneyColors.warningText)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.vertical, 8)
            }
            if viewModel.staleRateCount > 0 {
                Label(viewModel.staleRateCount == 1
                      ? "1 rate is more than two days old. Check its observation date before using it."
                      : "\(viewModel.staleRateCount) rates are more than two days old. Check the observation dates before using them.",
                      systemImage: "clock.badge.exclamationmark")
                    .appFont(.caption).foregroundStyle(MoneyColors.warningText)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.vertical, 8)
            }
            RateAttributionView(sources: viewModel.displayedSources).appFont(.caption)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20)
            HStack(spacing: 8) {
                Image(systemName: viewModel.isOffline ? "wifi.slash" : "clock")
                Text(viewModel.isOffline ? "\(viewModel.exchangeRates.isEmpty ? "Offline" : "Saved rates") · \(viewModel.formattedLastUpdated)" : viewModel.formattedLastUpdated)
                if viewModel.isLoading { ProgressView().controlSize(.mini) }
                Spacer()
                Text("Daily reference rates")
            }
            .appFont(.caption).foregroundStyle(.secondary).padding(.horizontal, 20).padding(.vertical, 10)
            .accessibilityElement(children: .combine)
            CommunityRatesBanner(viewModel: viewModel)
            if let error = viewModel.errorMessage {
                HStack {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(MoneyColors.warningText)
                    Spacer()
                    Button("Retry") { viewModel.requestRefresh() }.disabled(viewModel.isLoading)
                }
                .appFont(.caption).padding(12).background(.orange.opacity(0.09))
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(MoneyColors.tint)
        .sheet(isPresented: $showingCurrencySelector, onDismiss: { viewModel.reloadSelectedCurrencies() }) {
            CurrencySelectorView { _ in }
                .environment(viewModel)
        }
        .sheet(isPresented: $viewModel.isShowingWelcome, onDismiss: {
            // A sheet cannot be presented while another is closing.
            if choosesCurrenciesAfterWelcome { choosesCurrenciesAfterWelcome = false; showingCurrencySelector = true }
        }) {
            WelcomeView(onChooseCurrencies: { choosesCurrenciesAfterWelcome = true })
                .environment(viewModel)
        }
        .frame(minWidth: 740, minHeight: 620)
        .onReceive(NotificationCenter.default.publisher(for: .showCurrencySelector)) { _ in showingCurrencySelector = true }
        .onReceive(NotificationCenter.default.publisher(for: .refreshRates)) { _ in viewModel.requestRefresh() }
        .onReceive(NotificationCenter.default.publisher(for: .showSettings)) { _ in openSettings() }
    }

    private var header: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Money").appFont(.title2, weight: .semibold)
                    .accessibilityAddTraits(.isHeader)
                Text("A world of currencies.").appFont(.body).foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 8) {
                Text("Convert").appFont(.body, weight: .medium).foregroundStyle(.primary)
                    .accessibilityHidden(true)
                TextField("Amount", value: Binding(get: { viewModel.amount }, set: { viewModel.updateAmount($0) }), format: .number)
                    .textFieldStyle(.plain).appFont(.title2, weight: .medium).foregroundStyle(.primary).monospacedDigit()
                    .frame(width: 90 * textScale).multilineTextAlignment(.trailing)
                    .accessibilityLabel("Amount to convert")
                BaseCurrencyButton(viewModel: viewModel)
            }
            .padding(.vertical, 6).padding(.leading, 12).padding(.trailing, 6)
            .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 9))
            .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(.primary.opacity(0.22)) }
            Group {
                Button { viewModel.requestRefresh() } label: { Image(systemName: "arrow.clockwise") }
                    .disabled(viewModel.isLoading).help("Refresh rates").keyboardShortcut("r")
                    .accessibilityLabel("Refresh rates")
                Button { showingCurrencySelector = true } label: { Image(systemName: "plus") }
                    .help("Manage currencies").keyboardShortcut("n")
                    .accessibilityLabel("Manage currencies")
                Button { openSettings() } label: { Image(systemName: "gearshape") }
                    .help("Settings").keyboardShortcut(",")
                    .accessibilityLabel("Settings")
            }
            .buttonStyle(.plain)
            .appFont(size: 17, weight: .semibold)
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 22).padding(.vertical, 16)
        .background(Color(nsColor: .controlBackgroundColor))
    }
}

struct CurrencyWatchRow: View {
    @Bindable var viewModel: DashboardViewModel
    let currency: Currency
    var compact = false
    private var isSelected: Bool { viewModel.focusedCode == currency.code }
    private var rate: ExchangeRate? { viewModel.exchangeRates[currency.code] }

    var body: some View {
        Button { viewModel.focus(currency.code) } label: {
            HStack(spacing: 10) {
                Text(currency.flag).appFont(.title3)
                VStack(alignment: .leading, spacing: 3) {
                    Text(currency.code).appFont(size: compact ? 18 : 21, weight: .bold).foregroundStyle(.primary)
                    Text(currency.name).appFont(compact ? .callout : .body).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 6)
                if !compact, viewModel.historicalData(for: currency.code).count >= 2 {
                    RateHistoryChart(data: viewModel.historicalData(for: currency.code), days: viewModel.period.rawValue,
                                     compact: true, tint: (viewModel.periodChange(for: currency.code) ?? 0) < 0 ? .red : .green)
                        .frame(width: 46, height: 24).allowsHitTesting(false).accessibilityHidden(true)
                }
                VStack(alignment: .trailing, spacing: 3) {
                    Text(rate.map { viewModel.formatter.rate($0.rate) } ?? "—")
                        .appFont(.body, weight: .medium, design: .rounded).monospacedDigit()
                    if let rate {
                        Text((rate.isStale ? "Old · " : "") + RateDate.display(rate.timestamp))
                            .appFont(.caption).foregroundStyle(rate.isStale ? MoneyColors.warningText : .secondary)
                    } else { Text("Unavailable").appFont(.caption).foregroundStyle(.secondary) }
                }
            }
            .padding(.horizontal, 12).padding(.vertical, compact ? 8 : 13)
            .background(isSelected ? MoneyColors.tint.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("\(currency.name) (\(currency.country))")
        .accessibilityLabel(accessibilityText)
        .accessibilityHint(isSelected ? "" : "Shows the chart and details")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// "Ugandan Shilling, UGX, 3,680.4 per 1 USD, observed Dec 2, 2026" (+ "old" warning).
    private var accessibilityText: String {
        guard let rate else { return "\(currency.name), \(currency.code), rate unavailable" }
        return "\(currency.name), \(currency.code), \(viewModel.formatter.rate(rate.rate)) per 1 \(viewModel.baseCurrency), observed \(RateDate.display(rate.timestamp))"
            + (rate.isStale ? ", more than two days old" : "")
    }
}

/// Keep required credits visible even when different rows used different fallbacks.
struct RateAttributionView: View {
    let sources: Set<String>
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if sources.contains("exchangerate-api.com") || sources.contains("open.er-api.com") {
                Link("Rates by ExchangeRate-API", destination: URL(string: "https://www.exchangerate-api.com")!)
            }
            if sources.contains("frankfurter.app") || sources.contains("frankfurter.dev") {
                Link("Derived from ECB reference rates", destination: URL(string: "https://www.ecb.europa.eu/stats/policy_and_exchange_rates/euro_reference_exchange_rates/html/index.en.html")!)
            }
            if sources.contains("frankfurter.v2") {
                Link("Frankfurter blended reference rates", destination: URL(string: "https://frankfurter.dev")!)
            }
            if sources.contains("jsdelivr.currency-api") {
                Link("Community Currency API · aggregated rates", destination: URL(string: "https://github.com/fawazahmed0/exchange-api")!)
            }
        }
    }
}
