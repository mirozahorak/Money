import SwiftUI
import MoneyKit

struct MenuBarLabel: View {
    let viewModel: DashboardViewModel
    @AppStorage("menuBarCurrencyCode") private var menuBarCurrencyCode = ""
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "chart.line.uptrend.xyaxis")
            if let rate = viewModel.exchangeRates[menuBarCurrencyCode] {
                Text("\(viewModel.baseCurrency)/\(menuBarCurrencyCode) \(viewModel.formatter.rate(rate.rate))\(rate.isStale ? " ⚠︎" : "")").monospacedDigit()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        guard let rate = viewModel.exchangeRates[menuBarCurrencyCode] else { return "Money currency watchlist" }
        return "Money, \(viewModel.baseCurrency) to \(menuBarCurrencyCode) \(viewModel.formatter.rate(rate.rate))"
            + (rate.isStale ? ", observation more than two days old" : "")
    }
}

struct MenuBarView: View {
    @Environment(\.openSettings) private var openSettings
    @Bindable var viewModel: DashboardViewModel
    @State private var showingCurrencySelector = false
    @Environment(\.textScale) private var textScale

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Money").appFont(.title3, weight: .semibold).accessibilityAddTraits(.isHeader)
                Spacer()
                BaseCurrencyButton(viewModel: viewModel, size: .body)
                Group {
                    Button { viewModel.requestRefresh() } label: { Image(systemName: "arrow.clockwise") }
                        .disabled(viewModel.isLoading).help("Refresh rates").accessibilityLabel("Refresh rates")
                    Button { showingCurrencySelector = true } label: { Image(systemName: "plus") }
                        .help("Manage currencies").accessibilityLabel("Manage currencies")
                }
                .buttonStyle(.plain).appFont(size: 16, weight: .semibold)
            }
            .foregroundStyle(.primary).padding(14)
            .background(Color(nsColor: .controlBackgroundColor))
            Divider()
            if !viewModel.selectedCurrencies.isEmpty {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(viewModel.selectedCurrencies) { currency in
                            CurrencyWatchRow(viewModel: viewModel, currency: currency, compact: true)
                        }
                    }.padding(8)
                }
                .frame(height: min(CGFloat(viewModel.selectedCurrencies.count) * 55 * textScale + 16, 180 * textScale))
                Divider()
                ScrollView {
                    if let currency = viewModel.focusedCurrency {
                        CurrencyDetailView(viewModel: viewModel, currency: currency, compact: true)
                    }
                }
                .frame(height: (viewModel.focusedCurrency == nil ? 120 : 365) * min(textScale, 1.3))
            } else {
                ContentUnavailableView("Choose your currencies", systemImage: "globe",
                    description: Text("Use + to build your watchlist.")).appFont(.body).frame(height: 220)
            }
            CommunityRatesBanner(viewModel: viewModel, compact: true)
            if let error = viewModel.errorMessage {
                Text(error).appFont(.caption).foregroundStyle(MoneyColors.warningText)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 8)
            }
            if let warning = viewModel.storageWarning ?? viewModel.settingsManager.storageError {
                Text(warning).appFont(.caption).foregroundStyle(MoneyColors.warningText)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 8)
            }
            if viewModel.staleRateCount > 0 {
                Text("Some rates are more than two days old. Check observation dates.")
                    .appFont(.caption).foregroundStyle(MoneyColors.warningText)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12)
            }
            RateAttributionView(sources: viewModel.displayedSources).appFont(.caption)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 6)
            Divider()
            HStack {
                Text(viewModel.isOffline ? (viewModel.exchangeRates.isEmpty ? "Offline" : "Saved rates") : viewModel.formattedLastUpdated)
                    .appFont(.caption).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                if viewModel.isLoading { ProgressView().controlSize(.mini) }
                Group {
                    Button { AppWindows.shared?.showDashboard() } label: { Image(systemName: "macwindow") }
                        .help("Open dashboard").accessibilityLabel("Open dashboard")
                    Button { NSApp.activate(ignoringOtherApps: true); openSettings() } label: { Image(systemName: "gearshape") }
                        .help("Settings").accessibilityLabel("Settings")
                    Button { AppWindows.shared?.quitsWithoutAsking = true; NSApp.terminate(nil) } label: { Image(systemName: "power") }
                        .help("Quit Money").accessibilityLabel("Quit Money")
                }
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless).appFont(.body).padding(12)
        }
        .frame(width: 390 * min(textScale, 1.3))
        .onAppear { viewModel.refreshIfOutdated() }
        .tint(MoneyColors.tint)
        .sheet(isPresented: $showingCurrencySelector, onDismiss: { viewModel.reloadSelectedCurrencies() }) {
            CurrencySelectorView { _ in }
                .environment(viewModel)
        }
    }
}
