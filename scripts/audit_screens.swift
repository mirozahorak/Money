// Pre-release audit renders (2 Dec 2026). Native macOS only, in-memory SwiftData,
// fixture rates, fake credentials, no widget publishing and no network.
// Usage: bash scripts/audit_screens.sh  → docs/audits/2026-12-02-screenshots/macos/
import Foundation
import AppKit
import SwiftUI
import SwiftData
import WidgetKit
import MoneyKit

@MainActor final class AppWindows {
    static var shared: AppWindows?
    func applyLaunchMode() {}
    var quitsWithoutAsking = false
    func showDashboard() {}
}

@main struct ScreenAudit {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            do { try await render(); app.terminate(nil) }
            catch { print("Screen audit failed: \(error)"); exit(1) }
        }
        app.run()
    }

    @MainActor static func makeModel(selected: [String], rates: [String: Double], providerID: String = "fixture.audit",
                                     failing: Bool = false) async throws -> (DashboardViewModel, ModelContainer) {
        let container = try ModelContainer(for: Currency.self, ExchangeRate.self, HistoricalRate.self, UserPreferences.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        context.insert(UserPreferences(selectedProviderId: providerID, enableAutoFallback: false))
        try context.save()
        let settings = SettingsManager(modelContainer: container, credentialStore: FixtureCredentialStore())
        settings.initializeCurrenciesIfNeeded()
        for (index, currency) in settings.getAllCurrencies().enumerated() {
            currency.isSelected = selected.contains(currency.code)
            currency.sortOrder = selected.firstIndex(of: currency.code) ?? index
        }
        settings.savePreferences()
        let date = Date().addingTimeInterval(-86400)
        let provider = FixtureProvider(id: providerID, rates: rates, dates: rates.mapValues { _ in date })
        provider.failsLatest = failing
        provider.latest = LatestRatesResponse(base: "USD", date: date, rates: rates, source: "frankfurter.v2",
            rateDates: rates.mapValues { _ in date })
        let cache = CacheManager(modelContainer: container)
        let vm = DashboardViewModel(apiService: CurrencyAPIService(primaryProvider: provider, enableAutoFallback: false, cacheManager: cache),
            cacheManager: cache, settingsManager: settings, automaticallyRefresh: false, publishesWidgets: false)
        vm.reloadSelectedCurrencies()
        await vm.refreshRates()
        return (vm, container)
    }

    static func history(_ start: Double, step: Double, days: Int = 30) -> [HistoricalDataPoint] {
        let end = Date().addingTimeInterval(-86400)
        return (0..<days).map { HistoricalDataPoint(date: end.addingTimeInterval(Double($0 - days + 1) * 86400),
                                                    rate: start + step * Double($0) + (Double($0 % 5) - 2) * step * 1.5) }
    }

    @MainActor static func render() async throws {
        let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let window = NSWindow(contentRect: NSRect(x: 80, y: 80, width: 1020, height: 760),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Money — audit fixture"
        window.isReleasedWhenClosed = false
        defer { window.close() }
        var index = 0

        func capture<V: View>(_ name: String, _ content: V, vm: DashboardViewModel, container: ModelContainer,
                              width: CGFloat = 1020, height: CGFloat = 760, dark: Bool = false,
                              typeSize: DynamicTypeSize? = nil) async throws {
            index += 1
            let base = content.environment(vm).modelContainer(container)
                .frame(width: width, height: height)
                .background(Color(nsColor: .windowBackgroundColor))
            let root: AnyView = typeSize.map { AnyView(base.dynamicTypeSize($0)) } ?? AnyView(base)
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let host = NSHostingView(rootView: root)
            window.setContentSize(NSSize(width: width, height: height))
            window.contentView = host
            window.orderFront(nil)
            try await Task.sleep(for: .milliseconds(650))
            host.layoutSubtreeIfNeeded()
            guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { throw CocoaError(.fileWriteUnknown) }
            host.cacheDisplay(in: host.bounds, to: bitmap)
            guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
            let file = String(format: "%02d-%@.png", index, name)
            try png.write(to: output.appendingPathComponent(file))
            print("PASS \(file) (\(bitmap.pixelsWide)×\(bitmap.pixelsHigh))")
        }

        let watch = ["EUR", "GBP", "UGX", "JPY", "KWD", "FOK"]
        let rates: [String: Double] = ["EUR": 0.9213, "GBP": 0.7841, "UGX": 3680.4, "JPY": 151.54, "KWD": 0.3071]
        let (vm, container) = try await makeModel(selected: watch, rates: rates)
        vm.focus("UGX")
        try await Task.sleep(for: .milliseconds(50))
        vm.historicalData["UGX"] = history(3650, step: 1.4)
        vm.historySources["UGX"] = "frankfurter.v2"
        vm.historyMessages["UGX"] = nil
        vm.isLoadingHistory = false
        vm.historicalData["EUR"] = history(0.93, step: -0.0004)
        vm.historicalData["GBP"] = history(0.78, step: 0.0002)

        // Onboarding
        try await capture("welcome-light", WelcomeView(), vm: vm, container: container, width: 520, height: 640)
        try await capture("welcome-dark", WelcomeView(), vm: vm, container: container, width: 520, height: 640, dark: true)
        // Dashboard
        try await capture("dashboard-light", DashboardView(viewModel: vm), vm: vm, container: container)
        try await capture("dashboard-dark", DashboardView(viewModel: vm), vm: vm, container: container, dark: true)
        try await capture("dashboard-minimum-size-760x660", DashboardView(viewModel: vm), vm: vm, container: container, width: 760, height: 660)
        try await capture("dashboard-large-text", DashboardView(viewModel: vm), vm: vm, container: container, typeSize: .accessibility2)
        vm.focus("FOK")
        try await Task.sleep(for: .milliseconds(50))
        vm.isLoadingHistory = false
        try await capture("dashboard-missing-rate-no-history", DashboardView(viewModel: vm), vm: vm, container: container)
        vm.focus("JPY")
        try await Task.sleep(for: .milliseconds(50))
        vm.historicalData["JPY"] = []
        vm.isLoadingHistory = true
        try await capture("dashboard-loading-history", DashboardView(viewModel: vm), vm: vm, container: container)
        vm.isLoadingHistory = false
        vm.focus("UGX")
        try await Task.sleep(for: .milliseconds(50))
        vm.historicalData["UGX"] = history(3650, step: 1.4)
        vm.historySources["UGX"] = "frankfurter.v2"
        vm.isLoadingHistory = false
        vm.isOffline = true
        vm.errorMessage = "Showing saved rates. Could not refresh."
        vm.exchangeRates["UGX"]?.timestamp = Date().addingTimeInterval(-5 * 86400)
        vm.exchangeRates["EUR"]?.timestamp = Date().addingTimeInterval(-5 * 86400)
        vm.lastUpdated = Date().addingTimeInterval(-6 * 86400)
        try await capture("dashboard-offline-stale-light", DashboardView(viewModel: vm), vm: vm, container: container)
        try await capture("dashboard-offline-stale-dark", DashboardView(viewModel: vm), vm: vm, container: container, dark: true)

        // First launch with no connection: nothing saved yet.
        let (offline, offlineContainer) = try await makeModel(selected: ["EUR", "GBP", "UGX", "CDF", "NPR"], rates: rates, failing: true)
        offline.isLoadingHistory = false
        try await capture("dashboard-first-launch-offline", DashboardView(viewModel: offline), vm: offline, container: offlineContainer)
        offline.isLoading = true
        offline.errorMessage = nil
        try await capture("dashboard-first-launch-loading", DashboardView(viewModel: offline), vm: offline, container: offlineContainer)
        offline.isLoading = false

        // Empty watchlist
        let (empty, emptyContainer) = try await makeModel(selected: [], rates: [:])
        try await capture("dashboard-empty-watchlist", DashboardView(viewModel: empty), vm: empty, container: emptyContainer)

        // Picker and Settings
        try await capture("currency-picker-light", CurrencySelectorView { _ in }, vm: vm, container: container, width: 620, height: 760)
        try await capture("currency-picker-dark", CurrencySelectorView { _ in }, vm: vm, container: container, width: 620, height: 760, dark: true)
        try await capture("settings-light", SettingsView(), vm: vm, container: container, width: 660, height: 1150)
        try await capture("settings-dark", SettingsView(), vm: vm, container: container, width: 660, height: 1150, dark: true)
        try await capture("settings-minimum-500x500", SettingsView(), vm: vm, container: container, width: 500, height: 500)

        // Menu bar
        try await capture("menu-bar-panel-light", MenuBarView(viewModel: vm), vm: vm, container: container, width: 390, height: 860)
        try await capture("menu-bar-panel-dark", MenuBarView(viewModel: vm), vm: vm, container: container, width: 390, height: 860, dark: true)
        try await capture("menu-bar-panel-empty", MenuBarView(viewModel: empty), vm: empty, container: emptyContainer, width: 390, height: 420)
        UserDefaults.standard.set("UGX", forKey: "menuBarCurrencyCode")
        try await capture("menu-bar-label-with-rate", MenuBarLabel(viewModel: vm).padding(6), vm: vm, container: container, width: 260, height: 30)
        UserDefaults.standard.removeObject(forKey: "menuBarCurrencyCode")

        // Widget content outside WidgetKit: no desktop tinting/vibrancy. Outside a widget host
        // widgetFamily reports .systemMedium, so only the medium layout is rendered here.
        let points = history(3650, step: 1.4).map { RatePoint(date: $0.date, value: $0.rate) }
        let entry = CurrencyWidgetEntry(date: Date(), sourceCurrency: "USD", targetCurrency: "UGX", amount: 100,
            exchangeRate: 3680.4, lastUpdate: Date().addingTimeInterval(-86400), error: nil, source: "frankfurter.v2", points: points)
        let missing = CurrencyWidgetEntry(date: Date(), sourceCurrency: "EUR", targetCurrency: "USD", amount: 1,
            exchangeRate: nil, lastUpdate: nil, error: "Open Money to load this pair")
        let widgetFrame = { (e: CurrencyWidgetEntry) in
            MoneyWidgetEntryView(entry: e).padding(16)
                .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 22))
                .frame(width: 344, height: 160)
                .padding(20)
        }
        try await capture("widget-medium-light", widgetFrame(entry), vm: vm, container: container, width: 384, height: 200)
        try await capture("widget-medium-dark", widgetFrame(entry), vm: vm, container: container, width: 384, height: 200, dark: true)
        try await capture("widget-medium-no-data", widgetFrame(missing), vm: vm, container: container, width: 384, height: 200)
    }
}
