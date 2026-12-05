// Bounded, isolated native macOS renders of the actual views. All rates are fixtures.
import Foundation
import AppKit
import SwiftUI
import SwiftData
import MoneyKit

@MainActor final class AppWindows {
    static var shared: AppWindows?
    func applyLaunchMode() {}
    var quitsWithoutAsking = false
    func showDashboard() {}
}

@main struct UIAudit {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            do {
                try await render()
                app.terminate(nil)
            } catch {
                print("UI verification failed: \(error)")
                exit(1)
            }
        }
        app.run()
    }

    @MainActor static func render() async throws {
        let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let container = try ModelContainer(for: Currency.self, ExchangeRate.self, HistoricalRate.self, UserPreferences.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        let preferences = UserPreferences(selectedProviderId: "fixture.ui", enableAutoFallback: false)
        context.insert(preferences)
        try context.save()
        let settings = SettingsManager(modelContainer: container, credentialStore: FixtureCredentialStore())
        settings.initializeCurrenciesIfNeeded()
        for currency in settings.getAllCurrencies() {
            currency.isSelected = ["EUR", "UGX", "JPY", "KWD", "FOK"].contains(currency.code)
        }
        settings.savePreferences()
        let date = Date().addingTimeInterval(-86400)
        let provider = FixtureProvider(id: "fixture.ui", rates: ["EUR": 0.92, "UGX": 3680, "JPY": 151.54, "KWD": 0.307],
            dates: ["EUR": date, "UGX": date, "JPY": date, "KWD": date])
        provider.latest = LatestRatesResponse(base: "USD", date: date, rates: provider.latest.rates, source: "frankfurter.v2",
            rateSources: ["EUR": "frankfurter.v2", "UGX": "exchangerate-api.com", "JPY": "frankfurter.app", "KWD": "frankfurter.v2"])
        let cache = CacheManager(modelContainer: container)
        let vm = DashboardViewModel(apiService: CurrencyAPIService(primaryProvider: provider, cacheManager: cache),
            cacheManager: cache, settingsManager: settings, automaticallyRefresh: false, publishesWidgets: false)
        await vm.refreshRates()
        vm.focusedCode = "UGX"
        vm.historicalData["UGX"] = (0..<25).map { day in
            HistoricalDataPoint(date: date.addingTimeInterval(Double(day - 24) * 86400), rate: 3650 + Double(day * 2))
        }
        vm.historySources["UGX"] = "frankfurter.v2"
        let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 1020, height: 820),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Money Release Audit — synthetic fixtures"
        window.isReleasedWhenClosed = false
        defer { window.close() }

        @MainActor func capture<V: View>(_ name: String, _ content: V, width: CGFloat = 1020, height: CGFloat = 820) async throws {
            let root = content.environment(vm).modelContainer(container)
                .safeAreaInset(edge: .top) {
                    Text("RELEASE AUDIT · SYNTHETIC FIXTURE DATA")
                        .font(.caption).foregroundStyle(.secondary).padding(6)
                }
                .frame(width: width, height: height)
                .background(Color(nsColor: .windowBackgroundColor))
            let host = NSHostingView(rootView: root)
            window.setContentSize(NSSize(width: width, height: height))
            window.contentView = host
            window.orderFront(nil)
            try await Task.sleep(for: .milliseconds(700))
            host.layoutSubtreeIfNeeded()
            guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { throw CocoaError(.fileWriteUnknown) }
            host.cacheDisplay(in: host.bounds, to: bitmap)
            guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
            try png.write(to: output.appendingPathComponent(name + ".png"))
            print("PASS rendered \(name) (\(bitmap.pixelsWide)×\(bitmap.pixelsHigh))")
        }

        try await capture("dashboard", DashboardView(viewModel: vm))
        vm.isOffline = true
        vm.errorMessage = "Showing saved rates. Could not refresh."
        vm.exchangeRates["UGX"]?.timestamp = Date().addingTimeInterval(-4 * 86400)
        try await capture("offline-old-rates", DashboardView(viewModel: vm), width: 760)
        vm.focusedCode = "FOK"
        try await capture("missing-rate", DashboardView(viewModel: vm))
        try await capture("currency-picker", CurrencySelectorView { _ in }, width: 620, height: 760)
        try await capture("settings", SettingsView(), width: 660, height: 900)
        vm.focusedCode = "UGX"
        try await capture("menu-bar", MenuBarView(viewModel: vm), width: 390, height: 900)
    }
}
