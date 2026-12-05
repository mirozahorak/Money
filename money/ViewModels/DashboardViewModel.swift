import Foundation
import SwiftUI
import SwiftData
import MoneyKit
import WidgetKit

@MainActor @Observable
final class DashboardViewModel {
    private let apiService: CurrencyAPIService
    private let cacheManager: CacheManager
    let settingsManager: SettingsManager
    var amount: Double
    var baseCurrency: String
    var selectedCurrencies: [Currency] = []
    var exchangeRates: [String: ExchangeRate] = [:]
    var historicalData: [String: [HistoricalDataPoint]] = [:]
    var historySources: [String: String] = [:]
    var historyMessages: [String: String] = [:]
    var focusedCode: String?
    var period: ChartPeriod
    var isLoading = false
    var isLoadingHistory = false
    var errorMessage: String?
    var lastUpdated: Date?
    var isOffline = false
    /// First-run welcome sheet. Shown once; reopened from Help or Settings.
    var isShowingWelcome = false
    private(set) var isFirstRun = false
    static let welcomeDefaultsKey = "didShowWelcome.v1"
    let storageWarning: String?
    private let publishesWidgets: Bool
    let formatter = MoneyKit.CurrencyFormatter()
    private var autoRefreshTask: Task<Void, Never>?
    private var historyTask: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    private var generation = 0
    private var historyGeneration = 0
    private var loadedHistory: [String: Date] = [:]
    private var seriesCache: [String: ([HistoricalDataPoint], String)] = [:]
    private var settingsSignature = ""
    private var observer: NSObjectProtocol?

    // MARK: Community rates (opt-in, manual, once a day)

    typealias CommunityLoader = (_ base: String, _ quotes: [String]) async throws -> CommunityRates.Result
    /// Watchlist codes the main sources returned no rate for in the last successful check.
    private(set) var unavailableCodes: [String] = []
    private(set) var isLoadingCommunity = false
    private(set) var communityMessage: String?
    /// Mirrors `UserDefaults` so views update when it changes.
    private(set) var communityEnabled: Bool
    private(set) var communityLastLoad: Date?
    private let communityLoader: CommunityLoader

    init(apiService: CurrencyAPIService, cacheManager: CacheManager, settingsManager: SettingsManager,
         automaticallyRefresh: Bool = true, publishesWidgets: Bool = true, storageWarning: String? = nil,
         communityLoader: CommunityLoader? = nil) {
        self.communityLoader = communityLoader ?? { base, quotes in
            try await CommunityRates(session: CurrencyProviders.publicFeedSession).load(base: base, quotes: quotes)
        }
        communityEnabled = UserDefaults.standard.bool(forKey: CurrencyProviders.communityEnabledKey)
        communityLastLoad = UserDefaults.standard.object(forKey: CurrencyProviders.communityLastLoadKey) as? Date
        self.apiService = apiService
        self.cacheManager = cacheManager
        self.settingsManager = settingsManager
        self.publishesWidgets = publishesWidgets
        self.storageWarning = storageWarning
        amount = settingsManager.defaultAmount
        baseCurrency = settingsManager.baseCurrency
        period = ChartPeriod(rawValue: settingsManager.graphRange) ?? .month
        observer = NotificationCenter.default.addObserver(forName: .preferencesChanged, object: settingsManager, queue: .main) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in self.applySettings() }
        }
        // Existing users (a previous successful check) never see the first-run sheet.
        isFirstRun = settingsManager.lastUpdateTimestamp == nil
        if !isFirstRun { UserDefaults.standard.set(true, forKey: Self.welcomeDefaultsKey) }
        isShowingWelcome = automaticallyRefresh && isFirstRun
            && !UserDefaults.standard.bool(forKey: Self.welcomeDefaultsKey)
        settingsManager.initializeCurrenciesIfNeeded()
        selectedCurrencies = settingsManager.getSelectedCurrencies()
        focusedCode = selectedCurrencies.first(where: { $0.code != baseCurrency })?.code
        loadCachedRates()
        cacheManager.pruneHistory(olderThan: 400)
        publishSnapshot()
        settingsSignature = signature
        apiService.configure(settings: settingsManager)
        if automaticallyRefresh {
            scheduleAutoRefresh()
            requestRefresh()
        }
    }

    private var signature: String {
        "\(settingsManager.baseCurrency)|\(settingsManager.selectedProviderId)|\(settingsManager.enableAutoFallback)|\(settingsManager.enableCaching)|\(settingsManager.credentialRevision)|\(UserDefaults.standard.string(forKey: CurrencyProviders.archiveURLDefaultsKey) ?? "")"
    }

    func applySettings() {
        amount = settingsManager.defaultAmount
        scheduleAutoRefresh()
        let newPeriod = ChartPeriod(rawValue: settingsManager.graphRange) ?? .month
        let changed = settingsSignature != signature
        settingsSignature = signature
        if changed {
            generation += 1
            historyGeneration += 1
            refreshTask?.cancel()
            historyTask?.cancel()
            baseCurrency = settingsManager.baseCurrency
            apiService.configure(settings: settingsManager)
            exchangeRates = [:]
            historicalData = [:]
            historySources = [:]
            historyMessages = [:]
            loadedHistory = [:]
            seriesCache = [:]
            unavailableCodes = []
            communityMessage = nil
            period = newPeriod
            lastUpdated = nil
            isOffline = false
            loadCachedRates()
            publishSnapshot()
            loadFocusedHistory()
            requestRefresh()
        } else if period != newPeriod {
            setPeriod(newPeriod)
        }
        publishSnapshot()
    }

    func scheduleAutoRefresh() {
        autoRefreshTask?.cancel()
        guard let interval = settingsManager.refreshInterval.timeInterval else { return }
        autoRefreshTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(interval))
                guard !Task.isCancelled else { return }
                self?.requestRefresh()
            }
        }
    }

    func requestRefresh() {
        guard refreshTask == nil || refreshTask?.isCancelled == true else { return }
        let token = generation
        refreshTask = Task { [weak self] in
            await self?.refreshRates()
            if self?.generation == token { self?.refreshTask = nil }
        }
    }

    /// Refreshes when the last successful check is older than `maxAge`, e.g. when the
    /// menu bar panel or dashboard is opened after the Mac has been running for days
    /// with the default manual refresh interval.
    func refreshIfOutdated(maxAge: TimeInterval = 3600) {
        if let lastUpdated, Date().timeIntervalSince(lastUpdated) < maxAge, !isOffline { return }
        requestRefresh()
    }

    func completeWelcome() {
        UserDefaults.standard.set(true, forKey: Self.welcomeDefaultsKey)
        isShowingWelcome = false
        isFirstRun = false
    }

    /// Saved latest-rate rows and daily history points, for Settings ▸ Data.
    func cacheSummary() -> (rateCount: Int, historicalCount: Int) { cacheManager.getCacheSize() }

    func refreshRates() async {
        let token = generation
        let base = baseCurrency
        let symbols = selectedCurrencies.map(\.code)
        guard !symbols.isEmpty else { isLoading = false; errorMessage = nil; return }
        isLoading = true
        errorMessage = nil
        do {
            let response = try await apiService.fetchLatestRates(base: base, symbols: symbols)
            guard token == generation, !Task.isCancelled else { return }
            for (code, rate) in response.rates {
                exchangeRates[code] = ExchangeRate(baseCurrency: base, targetCurrency: code, rate: rate,
                    source: response.rateSources[code] ?? response.source,
                    timestamp: response.rateDates[code] ?? response.date)
            }
            let missing = symbols.filter { response.rates[$0] == nil }
            unavailableCodes = missing
            errorMessage = missingRatesMessage(missing)
            isOffline = false
            lastUpdated = Date()
            settingsManager.updateLastUpdateTimestamp()
        } catch {
            guard token == generation, !Task.isCancelled else { return }
            isOffline = true
            errorMessage = exchangeRates.isEmpty ? "Rates unavailable. Check your connection and retry." : "Showing saved rates. Could not refresh."
        }
        guard token == generation else { return }
        isLoading = false
        publishSnapshot()
        loadFocusedHistory(force: true)
    }

    /// Main sources lacked these codes. With community rates on, the banner offers the
    /// manual load instead of an error.
    private func missingRatesMessage(_ missing: [String]) -> String? {
        guard !missing.isEmpty else { return nil }
        let list = missing.joined(separator: ", ")
        if communityEnabled { return nil }
        return "The main sources have no rate for \(list). You can turn on community rates in Settings ▸ Data."
    }

    private func loadCachedRates() {
        guard settingsManager.enableCaching else { return }
        exchangeRates = cacheManager.getCachedRates(base: baseCurrency, targets: selectedCurrencies.map(\.code))
        if !communityEnabled { exchangeRates = exchangeRates.filter { $0.value.source != CurrencyProviders.communityID } }
        lastUpdated = settingsManager.lastUpdateTimestamp
        isOffline = !exchangeRates.isEmpty
    }

    func focus(_ code: String) {
        focusedCode = code
        loadFocusedHistory()
    }

    /// Opens a pair from a widget link: switches the base if the widget showed an older
    /// one, then focuses the quote when it is on the watchlist. Unknown codes are ignored.
    func openPair(base: String, quote: String) {
        guard Currency.validCodes.contains(base) else { return }
        if base != baseCurrency { updateBaseCurrency(base) }
        if selectedCurrencies.contains(where: { $0.code == quote }) { focus(quote) }
    }

    func setPeriod(_ value: ChartPeriod) {
        guard period != value else { return }
        period = value
        settingsManager.setGraphRange(value.rawValue)
        loadFocusedHistory()
    }

    func loadFocusedHistory(force: Bool = false) {
        historyTask?.cancel()
        historyGeneration += 1
        let token = historyGeneration
        guard let code = focusedCode else { isLoadingHistory = false; return }
        let base = baseCurrency
        let days = period.rawValue
        let key = "\(base)/\(code)/\(days)/\(settingsManager.selectedProviderId)"
        if !force, let date = loadedHistory[key], Date().timeIntervalSince(date) < 3600 {
            if let cached = seriesCache[key] {
                historicalData[code] = cached.0
                historySources[code] = cached.1
            }
            historyMessages[code] = nil
            isLoadingHistory = false
            return
        }
        // Clear the previous range immediately, including while a new request is pending.
        historicalData[code] = []
        historyMessages[code] = nil
        if settingsManager.enableCaching {
            let cached = cacheManager.getCachedHistoricalRates(base: base, target: code,
                from: Self.historyStart(days: days), to: Date())
            // Existing cache rows can have several providers. Display only one source.
            // The source filter is applied by CacheManager.
            historicalData[code] = cached
            historySources[code] = cacheManager.historicalSource(base: base, target: code,
                from: Self.historyStart(days: days), to: Date())
        }
        if historySources[code] == CurrencyProviders.communityID && !communityEnabled {
            historicalData[code] = []
            historySources[code] = nil
        }
        if base == code {
            historicalData[code] = []
            historyMessages[code] = "This is your base currency. Its exchange rate is always 1."
            isLoadingHistory = false
            return
        }
        // The main sources just said they have nothing for this code: asking them for
        // its history would only add failing requests.
        if unavailableCodes.contains(code) {
            historyMessages[code] = (historicalData[code]?.count ?? 0) >= 2
                ? (historySources[code] == CurrencyProviders.communityID
                   ? "Community history: sampled days, loaded by hand." : "Saved history · the main sources have no current data.")
                : (communityEnabled ? "The main sources have no history for \(code). Load community rates to see sampled history."
                   : "The main sources have no history for \(code).")
            isLoadingHistory = false
            return
        }
        isLoadingHistory = true
        historyTask = Task { [weak self] in
            guard let self else { return }
            do {
                let response = try await apiService.fetchHistoricalRates(base: base, symbol: code, days: days)
                guard token == historyGeneration, !Task.isCancelled else { return }
                historicalData[code] = response.rates.sorted { $0.key < $1.key }.map {
                    HistoricalDataPoint(date: $0.key, rate: $0.value)
                }
                historySources[code] = response.source
                loadedHistory[key] = Date()
                seriesCache[key] = (historicalData[code] ?? [], response.source)
            } catch {
                guard token == historyGeneration, !Task.isCancelled else { return }
                historyMessages[code] = (historicalData[code]?.count ?? 0) >= 2
                    ? "Saved history · could not refresh" : "History unavailable for this pair. Try again later or choose another source in Settings."
            }
            isLoadingHistory = false
            publishSnapshot()
        }
    }

    /// Same window as `CurrencyAPIService.fetchHistoricalRates`: from the start of the
    /// UTC day `days` ago, so daily and sampled points on that day are included.
    static func historyStart(days: Int, now: Date = Date()) -> Date {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar.startOfDay(for: now.addingTimeInterval(-Double(days) * 86400))
    }

    // MARK: - Community rates

    /// Watchlist codes the community load would fill.
    var communityCandidates: [String] { communityEnabled ? unavailableCodes.filter { $0 != baseCurrency } : [] }
    var canLoadCommunityToday: Bool { CommunityRates.canLoad(lastLoad: communityLastLoad) }
    var communityNextLoadText: String? {
        guard let communityLastLoad, !canLoadCommunityToday else { return nil }
        return "loaded at \(communityLastLoad.formatted(date: .omitted, time: .shortened)). You can load them again tomorrow."
    }

    /// Reads the Settings toggle. Turning it off hides community values at once.
    func communitySettingChanged() {
        communityEnabled = UserDefaults.standard.bool(forKey: CurrencyProviders.communityEnabledKey)
        communityMessage = nil
        if !communityEnabled {
            exchangeRates = exchangeRates.filter { $0.value.source != CurrencyProviders.communityID }
            for (code, source) in historySources where source == CurrencyProviders.communityID {
                historicalData[code] = []
                historySources[code] = nil
            }
            loadedHistory = [:]
            seriesCache = [:]
            publishSnapshot()
        }
        errorMessage = missingRatesMessage(unavailableCodes)
        loadFocusedHistory()
    }

    /// The only way Money talks to the community feed: one user action, at most once a
    /// calendar day, for watchlist currencies the main sources lack. A failed load does
    /// not use up the day.
    func loadCommunityRates() async {
        let codes = communityCandidates
        guard communityEnabled, !codes.isEmpty, !isLoadingCommunity, canLoadCommunityToday else { return }
        let base = baseCurrency
        let token = generation
        isLoadingCommunity = true
        communityMessage = nil
        defer { isLoadingCommunity = false }
        do {
            let result = try await communityLoader(base, codes)
            guard token == generation, base == baseCurrency else { return }
            let now = Date()
            communityLastLoad = now
            UserDefaults.standard.set(now, forKey: CurrencyProviders.communityLastLoadKey)
            let source = CurrencyProviders.communityID
            for (code, rate) in result.latest {
                exchangeRates[code] = ExchangeRate(baseCurrency: base, targetCurrency: code, rate: rate.value,
                                                   source: source, timestamp: rate.date)
            }
            if settingsManager.enableCaching, !result.latest.isEmpty {
                await cacheManager.cacheLatestRates(response: LatestRatesResponse(base: base,
                    date: result.latest.values.map(\.date).min() ?? now,
                    rates: result.latest.mapValues(\.value), source: source,
                    rateDates: result.latest.mapValues(\.date)))
            }
            let periodStart = Self.historyStart(days: period.rawValue)
            for (code, points) in result.history where points.count >= 2 {
                historicalData[code] = points.filter { $0.date >= periodStart }
                    .map { HistoricalDataPoint(date: $0.date, rate: $0.value) }
                historySources[code] = source
                if settingsManager.enableCaching {
                    await cacheManager.cacheHistoricalRates(response: HistoricalRatesResponse(base: base, target: code,
                        rates: Dictionary(points.map { ($0.date, $0.value) }, uniquingKeysWith: { _, new in new }), source: source))
                }
            }
            let missing = codes.filter { result.latest[$0] == nil }
            communityMessage = missing.isEmpty ? nil
                : "The community feed has no rate for \(missing.joined(separator: ", ")) either."
            publishSnapshot()
            if let focusedCode, codes.contains(focusedCode) {
                historyMessages[focusedCode] = (historicalData[focusedCode]?.count ?? 0) >= 2
                    ? "Community history: sampled days, loaded by hand." : nil
            }
        } catch {
            guard token == generation else { return }
            communityMessage = "Could not load community rates. Check your connection and try again."
        }
    }

    func clearCache() async {
        generation += 1
        historyGeneration += 1
        refreshTask?.cancel()
        historyTask?.cancel()
        apiService.invalidateRequests()
        guard await cacheManager.clearCache() else {
            errorMessage = "Cached data could not be removed. Try again."
            return
        }
        loadedHistory = [:]
        seriesCache = [:]
        historicalData = [:]
        historySources = [:]
        historyMessages = [:]
        exchangeRates = [:]
        lastUpdated = nil
        isOffline = false
        isLoading = false
        isLoadingHistory = false
        errorMessage = nil
        publishSnapshot()
    }

    func publishSnapshot() {
        guard publishesWidgets else { return }
        let rates = selectedCurrencies.map { currency in
            let rate = exchangeRates[currency.code]
            return WidgetRateSnapshot(base: baseCurrency, quote: currency.code, value: rate?.rate,
                rateDate: rate?.timestamp, source: rate?.source,
                points: historicalData(for: currency.code).filter { $0.date >= Date().addingTimeInterval(-30 * 86400) }
                    .map { RatePoint(date: $0.date, value: $0.rate) }, historySource: historySources[currency.code])
        }
        do {
            try WidgetSnapshotStore.write(WidgetSnapshot(checkedAt: lastUpdated, amount: amount, rates: rates))
            WidgetCenter.shared.reloadTimelines(ofKind: "MoneyWidget")
        } catch { Logger.error("Could not save widget snapshot: \(error)") }
    }

    func updateAmount(_ value: Double) {
        guard value.isFinite, value >= 0 else { return }
        amount = value
        settingsManager.setDefaultAmount(value)
    }

    func updateBaseCurrency(_ code: String) { settingsManager.setBaseCurrency(code) }

    func reloadSelectedCurrencies() {
        selectedCurrencies = settingsManager.getSelectedCurrencies()
        let selectedCodes = Set(selectedCurrencies.map(\.code))
        exchangeRates = exchangeRates.filter { selectedCodes.contains($0.key) }
        if !selectedCurrencies.contains(where: { $0.code == focusedCode }) {
            focusedCode = selectedCurrencies.first?.code
        }
        publishSnapshot()
        generation += 1
        refreshTask?.cancel()
        requestRefresh()
        loadFocusedHistory()
    }

    var focusedCurrency: Currency? { selectedCurrencies.first { $0.code == focusedCode } }
    func convertedAmount(for code: String) -> Double? {
        guard let rate = exchangeRates[code]?.rate else { return nil }
        let converted = amount * rate
        return converted.isFinite ? converted : nil
    }
    func historicalData(for code: String) -> [HistoricalDataPoint] { historicalData[code] ?? [] }
    func periodChange(for code: String) -> Double? {
        let points = historicalData(for: code)
        guard points.count >= 2, let first = points.first, let last = points.last, first.rate > 0 else { return nil }
        let change = (last.rate / first.rate - 1) * 100
        return change.isFinite ? change : nil
    }
    func sourceName(_ id: String?) -> String {
        guard let id else { return "No source" }
        if id == "identity" { return "Same currency" }
        if id == CurrencyProviders.communityID { return CurrencyProviders.communityName }
        return CurrencyProviders.get(byId: id)?.name ?? id
    }
    var displayedSources: Set<String> {
        Set(exchangeRates.values.map(\.source)).union(historySources.values)
    }
    var staleRateCount: Int { exchangeRates.values.filter { $0.source != "identity" && $0.isStale }.count }
    var formattedLastUpdated: String {
        guard let lastUpdated else { return "Not checked yet" }
        return "Checked \(lastUpdated.formatted(.relative(presentation: .named)))"
    }
}
