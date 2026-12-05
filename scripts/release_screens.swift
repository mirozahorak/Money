// Open-source release screenshots (5 Dec 2026). Native macOS only, in-memory SwiftData,
// fixture rates, fake credentials, no widget publishing and no network. Same harness as
// scripts/audit_screens.swift.
// Usage: bash scripts/release_screens.sh  → docs/product/2026-12-05-screenshots/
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

@main struct ReleaseScreens {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            do { try await render(); app.terminate(nil) }
            catch { print("Release screens failed: \(error)"); exit(1) }
        }
        app.run()
    }

    @MainActor static func makeModel(selected: [String], rates: [String: Double]) async throws -> (DashboardViewModel, ModelContainer) {
        let container = try ModelContainer(for: Currency.self, ExchangeRate.self, HistoricalRate.self, UserPreferences.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        context.insert(UserPreferences(selectedProviderId: "fixture.release", enableAutoFallback: false))
        try context.save()
        let settings = SettingsManager(modelContainer: container, credentialStore: FixtureCredentialStore())
        settings.initializeCurrenciesIfNeeded()
        for (index, currency) in settings.getAllCurrencies().enumerated() {
            currency.isSelected = selected.contains(currency.code)
            currency.sortOrder = selected.firstIndex(of: currency.code) ?? index
        }
        settings.savePreferences()
        let date = Date().addingTimeInterval(-86400)
        let provider = FixtureProvider(id: "fixture.release", rates: rates, dates: rates.mapValues { _ in date })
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
        window.title = "Money — release screenshots"
        window.isReleasedWhenClosed = false
        defer { window.close() }
        var index = 0

        func capture<V: View>(_ name: String, _ content: V, vm: DashboardViewModel, container: ModelContainer,
                              width: CGFloat = 1020, height: CGFloat = 760, dark: Bool = false,
                              scale: CGFloat = 1) async throws {
            index += 1
            let root = content.environment(vm).modelContainer(container)
                .environment(\.textScale, scale)
                .frame(width: width, height: height)
                .background(Color(nsColor: .windowBackgroundColor))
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

        let watch = ["EUR", "GBP", "CZK", "JPY", "UGX"]
        let rates: [String: Double] = ["EUR": 0.9213, "GBP": 0.7841, "CZK": 23.12, "JPY": 151.54, "UGX": 3680.4]
        let (vm, container) = try await makeModel(selected: watch, rates: rates)
        vm.focus("EUR")
        try await Task.sleep(for: .milliseconds(50))
        vm.historicalData["EUR"] = history(0.905, step: 0.0006)
        vm.historicalData["GBP"] = history(0.79, step: -0.0002)
        vm.historicalData["CZK"] = history(22.9, step: 0.008)
        vm.historicalData["UGX"] = history(3650, step: 1.4)
        vm.historySources["EUR"] = "frankfurter.v2"
        vm.historyMessages["EUR"] = nil
        vm.isLoadingHistory = false

        try await capture("dashboard-light", DashboardView(viewModel: vm), vm: vm, container: container)
        try await capture("dashboard-dark", DashboardView(viewModel: vm), vm: vm, container: container, dark: true)
        try await capture("dashboard-text-size-extra-large", DashboardView(viewModel: vm), vm: vm, container: container,
                          width: 1240, height: 900, scale: TextSize.extraLarge.scale)
        try await capture("base-currency-list", CurrencyChoiceList(selected: "USD") { _ in }, vm: vm, container: container,
                          width: 320, height: 380)

        for (tab, name, height) in [(SettingsTab.general, "general", 330.0), (.menuBar, "menu-bar-and-widget", 360),
                                    (.data, "data", 900), (.about, "about", 460)] {
            UserDefaults.standard.set(tab.rawValue, forKey: "settingsTab")
            try await capture("settings-\(name)", SettingsView(), vm: vm, container: container, width: 540, height: height)
        }
        UserDefaults.standard.removeObject(forKey: "settingsTab")

        try await capture("about-light", AboutView(), vm: vm, container: container, width: 440, height: 500)
        try await capture("about-dark", AboutView(), vm: vm, container: container, width: 440, height: 500, dark: true)
        try await capture("menu-bar-panel", MenuBarView(viewModel: vm), vm: vm, container: container, width: 390, height: 760)
        try await capture("currency-picker", CurrencySelectorView { _ in }, vm: vm, container: container, width: 620, height: 760)
        try await capture("welcome", WelcomeView(), vm: vm, container: container, width: 520, height: 600)

        let points = history(0.905, step: 0.0006).map { RatePoint(date: $0.date, value: $0.rate) }
        let entry = CurrencyWidgetEntry(date: Date(), sourceCurrency: "USD", targetCurrency: "EUR", amount: 100,
            exchangeRate: 0.9213, lastUpdate: Date().addingTimeInterval(-86400), error: nil, source: "frankfurter.v2", points: points)
        let widget = MoneyWidgetEntryView(entry: entry).padding(16)
            .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 22))
            .frame(width: 344, height: 160)
            .padding(20)
        try await capture("widget-medium", widget, vm: vm, container: container, width: 384, height: 200)

        // Community rates on, with two watchlist currencies the main sources lack.
        UserDefaults.standard.set(true, forKey: CurrencyProviders.communityEnabledKey)
        UserDefaults.standard.removeObject(forKey: CurrencyProviders.communityLastLoadKey)
        defer {
            UserDefaults.standard.removeObject(forKey: CurrencyProviders.communityEnabledKey)
            UserDefaults.standard.removeObject(forKey: CurrencyProviders.communityLastLoadKey)
        }
        var mainRates = rates
        mainRates["UGX"] = nil
        let (rare, rareContainer) = try await makeModel(selected: ["EUR", "GBP", "UGX", "MGA"], rates: mainRates)
        rare.focus("UGX")
        try await Task.sleep(for: .milliseconds(50))
        try await capture("community-rates-offer", DashboardView(viewModel: rare), vm: rare, container: rareContainer)
        try await capture("community-rates-menu-bar", MenuBarView(viewModel: rare), vm: rare, container: rareContainer,
                          width: 390, height: 640)
    }
}
