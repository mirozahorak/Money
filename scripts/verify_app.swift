import Foundation
import SwiftData
import MoneyKit

@main
struct AppVerification {
    @MainActor static func main() async throws {
        let container = try ModelContainer(for: Currency.self, ExchangeRate.self, HistoricalRate.self, UserPreferences.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        let preferences = UserPreferences(baseCurrency: "EUR", defaultAmount: 250)
        context.insert(preferences)
        let watched = Currency(code: "UGX", name: "Ugandan Shilling", country: "Uganda", continent: .africa,
                               flag: "🇺🇬", isSelected: true, sortOrder: 42)
        context.insert(watched)
        try context.save()
        let settings = SettingsManager(modelContainer: container, credentialStore: FixtureCredentialStore())
        settings.initializeCurrenciesIfNeeded()
        settings.initializeCurrenciesIfNeeded()
        precondition(settings.baseCurrency == "EUR" && settings.defaultAmount == 250)
        precondition(settings.getSelectedCurrencies().map(\.code) == ["UGX"])
        precondition(settings.getSelectedCurrencies().first?.sortOrder == 42)
        let all = settings.getAllCurrencies()
        precondition(Set(all.map(\.code)).count == all.count)
        precondition(all.count >= 150 && all.contains { $0.code == "SSP" })
        print("PASS catalog upgrade preserves saved preferences and watchlist")

        let cache = CacheManager(modelContainer: container)
        let old = RateDate.date(from: "2026-10-20")!
        let recent = RateDate.date(from: "2026-10-24")!
        let primary = FixtureProvider(id: "fixture.primary", rates: ["UGX": 4251.33], dates: ["UGX": recent])
        let fallback = FixtureProvider(id: "fixture.fallback", rates: ["CDF": 2292.61], dates: ["CDF": old])
        let service = CurrencyAPIService(primaryProvider: primary, fallbackProvider: fallback, cacheManager: cache)
        let response = try await service.fetchLatestRates(base: "USD", symbols: ["UGX", "CDF"])
        precondition(response.rates.count == 2)
        precondition(fallback.latestRequests == [["CDF"]])
        precondition(response.rateSources["UGX"] == primary.id && response.rateSources["CDF"] == fallback.id)
        precondition(response.rateDates["UGX"] == recent && response.rateDates["CDF"] == old)
        precondition(cache.getCachedRate(base: "USD", target: "CDF")?.timestamp == old)
        print("PASS partial fallback retains each pair's provider and actual rate date")

        await cache.cacheLatestRates(response: response)
        await cache.cacheLatestRates(response: response)
        precondition(cache.getCacheSize().rateCount == 2)
        precondition(cache.getCachedRate(base: "USD", target: "UGX")?.change24h == nil)
        let series = HistoricalRatesResponse(base: "USD", target: "UGX",
            rates: [old: 4200, recent: 4251.33], source: "history")
        await cache.cacheHistoricalRates(response: series)
        await cache.cacheHistoricalRates(response: series)
        let points = cache.getCachedHistoricalRates(base: "USD", target: "UGX", from: old, to: recent)
        precondition(points.count == 2 && points.first?.rate == 4200)
        precondition(cache.historicalSource(base: "USD", target: "UGX", from: old, to: recent) == "history")
        print("PASS repeated refreshes upsert and charts use one historical source")

        // Cache can be disabled without disabling live rates.
        settings.setEnableCaching(false)
        settings.setEnableAutoFallback(false)
        settings.setSelectedProvider(primary.id)
        let noCacheService = CurrencyAPIService(primaryProvider: primary, enableAutoFallback: false, cacheManager: cache)
        noCacheService.configure(settings: settings)
        await cache.clearCache()
        _ = try await noCacheService.fetchLatestRates(base: "USD", symbols: ["UGX"])
        precondition(cache.getCacheSize().rateCount == 0 && cache.getCacheSize().historicalCount == 0)
        do {
            _ = try await noCacheService.fetchHistoricalRates(base: "USD", symbol: "UGX", days: 7)
            preconditionFailure("A latest-only provider must not produce a chart")
        } catch { precondition(primary.historyCalls == 0) }
        precondition(settings.getSelectedCurrencies().map(\.code) == ["UGX"])
        print("PASS clearing cached data retains the watchlist")

        // Wrong-base provider responses must never be relabeled as the requested pair.
        let wrongBase = FixtureProvider(id: "fixture.wrongbase", rates: ["UGX": 4000], dates: ["UGX": recent])
        let wrongBaseService = CurrencyAPIService(primaryProvider: wrongBase, enableAutoFallback: false, cacheManager: cache)
        do {
            _ = try await wrongBaseService.fetchLatestRates(base: "EUR", symbols: ["UGX"])
            preconditionFailure("Wrong-base rates must fail")
        } catch { precondition(cache.getCacheSize().rateCount == 0) }
        let invalid = FixtureProvider(id: "fixture.invalid", rates: ["UGX": .infinity, "CDF": -2], dates: ["UGX": recent, "CDF": recent])
        do {
            _ = try await CurrencyAPIService(primaryProvider: invalid, enableAutoFallback: false).fetchLatestRates(base: "USD", symbols: ["UGX", "CDF"])
            preconditionFailure("Invalid numeric rates must fail")
        } catch { }
        let identity = try await wrongBaseService.fetchLatestRates(base: "USD", symbols: ["USD"])
        precondition(identity.rates["USD"] == 1 && wrongBase.latestRequests.count == 1)
        print("PASS response base, finite positive rates, and same-currency conversion")

        let historyProvider = FixtureProvider(id: "fixture.history", rates: ["UGX": 4000], dates: ["UGX": recent], supportsHistory: true)
        let day1 = Date().addingTimeInterval(-3 * 86400)
        let day2 = Date().addingTimeInterval(-2 * 86400)
        historyProvider.history = HistoricalRatesResponse(base: "USD", target: "UGX",
            rates: [day1: 4000, day2: 4100, Date().addingTimeInterval(86400): 99999, Date().addingTimeInterval(-86400): -1], source: historyProvider.id)
        let validHistory = try await CurrencyAPIService(primaryProvider: historyProvider, enableAutoFallback: false)
            .fetchHistoricalRates(base: "USD", symbol: "UGX", days: 7)
        precondition(validHistory.rates.count == 2)
        print("PASS history rejects future dates and nonpositive values")
        await cache.clearCache()

        let delayed = FixtureProvider(id: "fixture.delayed", rates: ["UGX": 4100], dates: ["UGX": recent])
        delayed.delayLatest = true
        let delayedService = CurrencyAPIService(primaryProvider: delayed, enableAutoFallback: false, cacheManager: cache)
        let pending = Task { try await delayedService.fetchLatestRates(base: "USD", symbols: ["UGX"]) }
        try await Task.sleep(for: .milliseconds(5))
        delayedService.invalidateRequests()
        do { _ = try await pending.value; preconditionFailure("Invalidated request must fail") }
        catch { precondition(cache.getCacheSize().rateCount == 0) }
        print("PASS invalidated in-flight requests cannot repopulate the cache")

        settings.setBaseCurrency("USD")
        settings.setSelectedProvider(primary.id)
        settings.setEnableCaching(true)
        settings.setEnableAutoFallback(false)
        let vm = DashboardViewModel(apiService: CurrencyAPIService(primaryProvider: primary, cacheManager: cache),
            cacheManager: cache, settingsManager: settings, automaticallyRefresh: false, publishesWidgets: false)
        await vm.refreshRates()
        precondition(vm.exchangeRates["UGX"]?.rate == 4251.33 && vm.staleRateCount == 1)
        precondition(vm.lastUpdated != nil && vm.exchangeRates["UGX"]?.isStale == true)
        primary.failsLatest = true
        await vm.refreshRates()
        precondition(vm.isOffline && vm.exchangeRates["UGX"]?.rate == 4251.33)
        precondition(vm.errorMessage?.contains("saved rates") == true)
        let amountBefore = settings.defaultAmount
        settings.setDefaultAmount(-1)
        settings.setDefaultAmount(.nan)
        precondition(settings.defaultAmount == amountBefore)
        vm.updateAmount(.greatestFiniteMagnitude)
        precondition(vm.convertedAmount(for: "UGX") == nil)
        await vm.clearCache()
        precondition(vm.exchangeRates.isEmpty && vm.historicalData.isEmpty && vm.lastUpdated == nil)
        precondition(cache.getCacheSize().rateCount == 0 && cache.getCacheSize().historicalCount == 0)
        precondition(settings.getSelectedCurrencies().map(\.code) == ["UGX"])
        settings.setBaseCurrency("EUR")
        try await Task.sleep(for: .milliseconds(10))
        precondition(vm.baseCurrency == "EUR", "Settings notifications must update the dashboard")
        print("PASS real dashboard model preserves offline data, labels old rates, rejects invalid input and fully clears cache")

        precondition(CurrencyProviders.normalizedArchiveURL("https://example.test/v2/") == "https://example.test/v2")
        precondition(CurrencyProviders.normalizedArchiveURL("http://127.0.0.1:8765/v2") != nil)
        for url in ["http://example.test/v2", "https://user:secret@example.test/v2", "https://example.test/v2?q=1", "https://example.test/v2#hidden"] {
            precondition(CurrencyProviders.normalizedArchiveURL(url) == nil)
        }
        print("PASS runtime archive validation rejects insecure hosts, embedded credentials and URL fragments")

        // Migration uses fixture credentials exclusively, never the user's real Keychain.
        let migrationContainer = try ModelContainer(for: UserPreferences.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let migrationContext = ModelContext(migrationContainer)
        let legacy = UserPreferences(exchangeRateHostApiKey: "fixture-old-key")
        migrationContext.insert(legacy)
        try migrationContext.save()
        let credentials = FixtureCredentialStore()
        let migrated = SettingsManager(modelContainer: migrationContainer, credentialStore: credentials)
        precondition(migrated.exchangeRateHostApiKey == "fixture-old-key")
        precondition(migrated.preferences?.exchangeRateHostApiKey == nil)
        migrated.setExchangeRateHostApiKey("fixture-new-key")
        precondition(credentials.values["exchangerate.host"] == "fixture-new-key" && migrated.preferences?.exchangeRateHostApiKey == nil)
        credentials.failsWrites = true
        migrated.setExchangeRateHostApiKey("must-not-replace-key")
        precondition(migrated.exchangeRateHostApiKey == "fixture-new-key" && migrated.credentialError != nil)
        credentials.failsWrites = false
        migrated.setExchangeRateHostApiKey(nil)
        precondition(credentials.values["exchangerate.host"] == nil)
        let failedContainer = try ModelContainer(for: UserPreferences.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let failedContext = ModelContext(failedContainer)
        failedContext.insert(UserPreferences(exchangeRateHostApiKey: "fixture-retained-key"))
        try failedContext.save()
        let failingStore = FixtureCredentialStore()
        failingStore.failsWrites = true
        let unmigrated = SettingsManager(modelContainer: failedContainer, credentialStore: failingStore)
        precondition(unmigrated.preferences?.exchangeRateHostApiKey == "fixture-retained-key")
        precondition(unmigrated.exchangeRateHostApiKey == "fixture-retained-key" && unmigrated.credentialError != nil)
        print("PASS API key migration, replacement, failure preservation and explicit removal")

        // 2 Dec 2026 audit: bounded history growth.
        let pruneContainer = try ModelContainer(for: Currency.self, ExchangeRate.self, HistoricalRate.self, UserPreferences.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let pruneCache = CacheManager(modelContainer: pruneContainer)
        await pruneCache.cacheHistoricalRates(response: HistoricalRatesResponse(base: "USD", target: "UGX", rates: [
            Date().addingTimeInterval(-500 * 86400): 3700, Date().addingTimeInterval(-402 * 86400): 3710,
            Date().addingTimeInterval(-30 * 86400): 3720], source: "fixture.prune"))
        precondition(pruneCache.getCacheSize().historicalCount == 3)
        precondition(pruneCache.pruneHistory(olderThan: 400) == 2)
        precondition(pruneCache.getCacheSize().historicalCount == 1 && pruneCache.pruneHistory(olderThan: 400) == 0)
        print("PASS daily history older than the longest chart range is pruned")

        // 2 Dec 2026 audit: first-run welcome and refresh when reopened after a long idle period.
        let welcomeContainer = try ModelContainer(for: Currency.self, ExchangeRate.self, HistoricalRate.self, UserPreferences.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let welcomeContext = ModelContext(welcomeContainer)
        welcomeContext.insert(UserPreferences(selectedProviderId: "fixture.welcome", enableAutoFallback: false))
        try welcomeContext.save()
        UserDefaults.standard.removeObject(forKey: DashboardViewModel.welcomeDefaultsKey)
        defer { UserDefaults.standard.removeObject(forKey: DashboardViewModel.welcomeDefaultsKey) }
        let welcomeSettings = SettingsManager(modelContainer: welcomeContainer, credentialStore: FixtureCredentialStore())
        let welcomeProvider = FixtureProvider(id: "fixture.welcome", rates: ["EUR": 0.9], dates: ["EUR": Date()])
        let welcomeCache = CacheManager(modelContainer: welcomeContainer)
        let firstRun = DashboardViewModel(apiService: CurrencyAPIService(primaryProvider: welcomeProvider,
            enableAutoFallback: false, cacheManager: welcomeCache), cacheManager: welcomeCache,
            settingsManager: welcomeSettings, publishesWidgets: false)
        precondition(firstRun.isShowingWelcome && firstRun.isFirstRun)
        firstRun.completeWelcome()
        precondition(!firstRun.isShowingWelcome && UserDefaults.standard.bool(forKey: DashboardViewModel.welcomeDefaultsKey))
        try await Task.sleep(for: .milliseconds(150))
        let requestsAfterLaunch = welcomeProvider.latestRequests.count
        precondition(requestsAfterLaunch == 1 && firstRun.lastUpdated != nil)
        firstRun.refreshIfOutdated()
        try await Task.sleep(for: .milliseconds(100))
        precondition(welcomeProvider.latestRequests.count == requestsAfterLaunch)
        firstRun.lastUpdated = Date().addingTimeInterval(-7200)
        firstRun.refreshIfOutdated()
        try await Task.sleep(for: .milliseconds(150))
        precondition(welcomeProvider.latestRequests.count == requestsAfterLaunch + 1)
        let returning = DashboardViewModel(apiService: CurrencyAPIService(primaryProvider: welcomeProvider,
            enableAutoFallback: false, cacheManager: welcomeCache), cacheManager: welcomeCache,
            settingsManager: welcomeSettings, automaticallyRefresh: false, publishesWidgets: false)
        precondition(!returning.isShowingWelcome && !returning.isFirstRun)
        print("PASS first-run welcome shows once; reopening after an hour refreshes, sooner does not")

        // 5 Dec 2026 open-source polish: regional starter watchlist and widget links.
        let regionalContainer = try ModelContainer(for: Currency.self, ExchangeRate.self, HistoricalRate.self, UserPreferences.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let regionalContext = ModelContext(regionalContainer)
        regionalContext.insert(UserPreferences(selectedProviderId: "fixture.regional", enableAutoFallback: false))
        try regionalContext.save()
        let regionalSettings = SettingsManager(modelContainer: regionalContainer, credentialStore: FixtureCredentialStore())
        regionalSettings.initializeCurrenciesIfNeeded(locale: Locale(identifier: "sk_SK"))
        // Base is USD and the local currency is EUR: neither is suggested.
        precondition(regionalSettings.getSelectedCurrencies().map(\.code) == ["GBP", "CZK", "PLN", "HUF", "JPY"],
                     "\(regionalSettings.getSelectedCurrencies().map(\.code))")
        regionalSettings.initializeCurrenciesIfNeeded(locale: Locale(identifier: "en_US"))
        precondition(regionalSettings.getSelectedCurrencies().map(\.code) == ["GBP", "CZK", "PLN", "HUF", "JPY"])
        print("PASS a new user's watchlist follows their region; existing watchlists are never replaced")

        let linkProvider = FixtureProvider(id: "fixture.regional", rates: ["GBP": 0.78, "CZK": 22.6], dates: ["GBP": Date(), "CZK": Date()])
        let linkCache = CacheManager(modelContainer: regionalContainer)
        let linked = DashboardViewModel(apiService: CurrencyAPIService(primaryProvider: linkProvider,
            enableAutoFallback: false, cacheManager: linkCache), cacheManager: linkCache,
            settingsManager: regionalSettings, automaticallyRefresh: false, publishesWidgets: false)
        guard let url = MoneyDeepLink.pairURL(base: "EUR", quote: "CZK"), let pair = MoneyDeepLink.pair(from: url) else {
            preconditionFailure("widget link did not round-trip")
        }
        linked.openPair(base: pair.base, quote: pair.quote)
        precondition(linked.focusedCode == "CZK" && regionalSettings.baseCurrency == "EUR")
        linked.openPair(base: "ZZZ", quote: "GBP")
        precondition(linked.focusedCode == "CZK" && regionalSettings.baseCurrency == "EUR")
        linked.openPair(base: "EUR", quote: "NOK") // not watched: base kept, focus unchanged
        precondition(linked.focusedCode == "CZK")
        print("PASS widget links switch the base and focus a watched pair; unknown links are ignored")

        // 5 Dec 2026: the community feed is opt-in, manual, once a day, for missing codes only.
        precondition(!CurrencyProviders.all().contains { $0.id == CurrencyProviders.communityID })
        let communityContainer = try ModelContainer(for: Currency.self, ExchangeRate.self, HistoricalRate.self, UserPreferences.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let communityContext = ModelContext(communityContainer)
        communityContext.insert(UserPreferences(baseCurrency: "USD", selectedProviderId: CurrencyProviders.communityID, enableAutoFallback: false))
        for (index, code) in ["EUR", "UGX", "CDF"].enumerated() {
            communityContext.insert(Currency(code: code, name: code, country: "", continent: .africa, flag: "",
                                             isSelected: true, sortOrder: index))
        }
        try communityContext.save()
        let communitySettings = SettingsManager(modelContainer: communityContainer, credentialStore: FixtureCredentialStore())
        precondition(communitySettings.selectedProviderId == CurrencyProviders.default().id,
                     "a saved community provider choice falls back to the default")
        communitySettings.setSelectedProvider("fixture.main") // no live requests from here on
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: CurrencyProviders.communityEnabledKey)
        defaults.removeObject(forKey: CurrencyProviders.communityLastLoadKey)
        defer {
            defaults.removeObject(forKey: CurrencyProviders.communityEnabledKey)
            defaults.removeObject(forKey: CurrencyProviders.communityLastLoadKey)
        }
        let mainSource = FixtureProvider(id: "fixture.main", rates: ["EUR": 0.9], dates: ["EUR": Date()])
        let communityCache = CacheManager(modelContainer: communityContainer)
        var communityCalls: [[String]] = []
        var communityFails = false
        let day = Date()
        let communityModel = DashboardViewModel(apiService: CurrencyAPIService(primaryProvider: mainSource,
            enableAutoFallback: false, cacheManager: communityCache), cacheManager: communityCache,
            settingsManager: communitySettings, automaticallyRefresh: false, publishesWidgets: false,
            communityLoader: { base, quotes in
                communityCalls.append(quotes)
                if communityFails { throw CurrencyAPIError.serviceUnavailable }
                let rate = { (code: String, value: Double) in
                    Rate(base: base, quote: code, value: value, date: day,
                         providerID: CommunityRates.providerID, authority: .aggregate) }
                return CommunityRates.Result(base: base, latest: ["UGX": rate("UGX", 3700)],
                    history: ["UGX": [RatePoint(date: day.addingTimeInterval(-7 * 86400), value: 3650),
                                      RatePoint(date: day, value: 3700)]])
            })
        await communityModel.refreshRates()
        precondition(communityModel.unavailableCodes == ["UGX", "CDF"])
        precondition(communityModel.communityCandidates.isEmpty, "off by default")
        precondition(communityModel.errorMessage?.contains("Settings") == true)
        await communityModel.loadCommunityRates()
        precondition(communityCalls.isEmpty, "never loads while off")

        defaults.set(true, forKey: CurrencyProviders.communityEnabledKey)
        communityModel.communitySettingChanged()
        precondition(communityModel.errorMessage == nil && communityModel.communityCandidates == ["UGX", "CDF"])
        communityFails = true
        await communityModel.loadCommunityRates()
        precondition(communityCalls == [["UGX", "CDF"]] && communityModel.canLoadCommunityToday,
                     "a failed load does not use up the day")
        communityFails = false
        await communityModel.loadCommunityRates()
        precondition(communityCalls.count == 2 && communityCalls.last == ["UGX", "CDF"], "only codes the main sources lack")
        precondition(communityModel.exchangeRates["UGX"]?.source == CurrencyProviders.communityID)
        precondition(communityModel.exchangeRates["EUR"]?.source == mainSource.id, "main-source rates are untouched")
        precondition(communityModel.communityMessage?.contains("CDF") == true)
        precondition(!communityModel.canLoadCommunityToday)
        await communityModel.loadCommunityRates()
        precondition(communityCalls.count == 2, "once a day")
        precondition(communityModel.sourceName(CurrencyProviders.communityID) == CurrencyProviders.communityName)

        // The main refresh keeps the community value and does not touch the feed.
        await communityModel.refreshRates()
        precondition(communityModel.exchangeRates["UGX"]?.rate == 3700 && communityCalls.count == 2)
        defaults.set(false, forKey: CurrencyProviders.communityEnabledKey)
        communityModel.communitySettingChanged()
        precondition(communityModel.exchangeRates["UGX"] == nil, "turning it off hides community values")
        defaults.set(day.addingTimeInterval(-86400 * 2), forKey: CurrencyProviders.communityLastLoadKey)
        precondition(CommunityRates.canLoad(lastLoad: defaults.object(forKey: CurrencyProviders.communityLastLoadKey) as? Date))
        print("PASS community rates: off by default, manual, once a day, only for codes the main sources lack")
    }
}
