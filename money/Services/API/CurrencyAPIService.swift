//
//  CurrencyAPIService.swift
//  money
//

import Foundation
import SwiftData

// MARK: - Service Protocol
protocol CurrencyAPIServiceProtocol {
    func fetchLatestRates(base: String, symbols: [String]) async throws -> LatestRatesResponse
    func fetchHistoricalRates(base: String, symbol: String, days: Int) async throws -> HistoricalRatesResponse
    func getCurrentProvider() -> any CurrencyAPIProvider
    func setProvider(_ providerId: String)
    func testProvider(_ providerId: String) async -> Bool
    func updateApiKey(_ apiKey: String?)
}

// MARK: - Service Implementation
@Observable
final class CurrencyAPIService: CurrencyAPIServiceProtocol {
    
    // MARK: - Properties
    private var primaryProvider: any CurrencyAPIProvider
    private var fallbackProvider: (any CurrencyAPIProvider)?
    private var enableAutoFallback: Bool
    private let cacheManager: CacheManager?
    private var cachingEnabled = true
    private var requestRevision = 0

    func invalidateRequests() { requestRevision += 1 }
    private var exchangeRateHostApiKey: String?
    private var exchangeRatesApiIOKey: String?
    private var exchangeRateAPIcomKey: String?
    
    var currentProvider: any CurrencyAPIProvider { primaryProvider }
    
    // MARK: - Initialization
    init(
        primaryProvider: any CurrencyAPIProvider = CurrencyProviders.default(),
        fallbackProvider: (any CurrencyAPIProvider)? = nil,
        enableAutoFallback: Bool = true,
        cacheManager: CacheManager? = nil,
        exchangeRateHostApiKey: String? = nil,
        exchangeRatesApiIOKey: String? = nil,
        exchangeRateAPIcomKey: String? = nil
    ) {
        self.primaryProvider = primaryProvider
        self.fallbackProvider = fallbackProvider
        self.enableAutoFallback = enableAutoFallback
        self.cacheManager = cacheManager
        self.exchangeRateHostApiKey = exchangeRateHostApiKey
        self.exchangeRatesApiIOKey = exchangeRatesApiIOKey
        self.exchangeRateAPIcomKey = exchangeRateAPIcomKey
    }
    
    // MARK: - Provider Management
    func getCurrentProvider() -> any CurrencyAPIProvider {
        return currentProvider
    }
    
    func setProvider(_ providerId: String) {
        invalidateRequests()
        if let provider = CurrencyProviders.get(
            byId: providerId,
            exchangeRateHostApiKey: exchangeRateHostApiKey,
            exchangeRatesApiIOKey: exchangeRatesApiIOKey,
            exchangeRateAPIcomKey: exchangeRateAPIcomKey
        ) {
            self.primaryProvider = provider
            // Set up fallback (next available provider)
            self.fallbackProvider = CurrencyProviders.all(
                exchangeRateHostApiKey: exchangeRateHostApiKey,
                exchangeRatesApiIOKey: exchangeRatesApiIOKey,
                exchangeRateAPIcomKey: exchangeRateAPIcomKey
            ).first { $0.id != providerId }
        }
    }
    
    func testProvider(_ providerId: String) async -> Bool {
        guard let provider = providerId == primaryProvider.id ? primaryProvider : CurrencyProviders.get(
            byId: providerId,
            exchangeRateHostApiKey: exchangeRateHostApiKey,
            exchangeRatesApiIOKey: exchangeRatesApiIOKey,
            exchangeRateAPIcomKey: exchangeRateAPIcomKey
        ) else {
            Logger.error("TestProvider: Could not find provider with ID: \(providerId)")
            return false
        }
        
        Logger.info("Testing provider: \(provider.name) (\(providerId))")
        let startTime = Date()
        let isAvailable = await provider.isAvailable()
        let duration = Date().timeIntervalSince(startTime)
        
        if isAvailable {
            Logger.success("Provider '\(provider.name)' is available (\(String(format: "%.2f", duration))s)")
        } else {
            Logger.error("Provider '\(provider.name)' is unavailable (\(String(format: "%.2f", duration))s)")
        }
        
        return isAvailable
    }
    
    func updateApiKey(_ apiKey: String?) {
        // Default implementation - updates the primary provider's key if applicable
        // This is for backward compatibility with the protocol
        let currentProviderId = primaryProvider.id
        updateApiKey(providerId: currentProviderId, apiKey)
    }
    
    func updateApiKey(providerId: String, _ apiKey: String?) {
        switch providerId {
        case "exchangerate.host":
            self.exchangeRateHostApiKey = apiKey
        case "exchangeratesapi.io":
            self.exchangeRatesApiIOKey = apiKey
        case "exchangerate-api.com":
            self.exchangeRateAPIcomKey = apiKey
        default:
            break
        }
        
        // Recreate providers with new API key
        let currentProviderId = primaryProvider.id
        if let provider = CurrencyProviders.get(
            byId: currentProviderId,
            exchangeRateHostApiKey: exchangeRateHostApiKey,
            exchangeRatesApiIOKey: exchangeRatesApiIOKey,
            exchangeRateAPIcomKey: exchangeRateAPIcomKey
        ) {
            self.primaryProvider = provider
            self.fallbackProvider = CurrencyProviders.all(
                exchangeRateHostApiKey: exchangeRateHostApiKey,
                exchangeRatesApiIOKey: exchangeRatesApiIOKey,
                exchangeRateAPIcomKey: exchangeRateAPIcomKey
            ).first { $0.id != currentProviderId }
        }
    }
    
    func configure(settings: SettingsManager) {
        exchangeRateHostApiKey = settings.exchangeRateHostApiKey
        exchangeRatesApiIOKey = settings.exchangeRatesApiIOKey
        exchangeRateAPIcomKey = settings.exchangeRateAPIcomKey
        enableAutoFallback = settings.enableAutoFallback
        cachingEnabled = settings.enableCaching
        setProvider(settings.selectedProviderId)
    }

    private var candidates: [any CurrencyAPIProvider] {
        guard enableAutoFallback else { return [primaryProvider] }
        let fallback = fallbackProvider.map { [$0] } ?? []
        let ids = Set([primaryProvider.id] + fallback.map(\.id))
        let free = CurrencyProviders.all().filter { !$0.requiresAPIKey && !ids.contains($0.id) }
        return [primaryProvider] + fallback + free
    }

    func fetchLatestRates(base: String, symbols: [String]) async throws -> LatestRatesResponse {
        let revision = requestRevision
        var values: [String: Double] = [:]
        var dates: [String: Date] = [:]
        var sources: [String: String] = [:]
        var lastError: Error = CurrencyAPIError.noData
        if symbols.contains(base) {
            values[base] = 1
            dates[base] = Date()
            sources[base] = "identity"
        }
        for provider in candidates {
            try Task.checkCancellation()
            guard revision == requestRevision else { throw CancellationError() }
            let missing = symbols.filter { values[$0] == nil }
            guard !missing.isEmpty else { break }
            do {
                let response = try await provider.fetchLatest(base: base, symbols: missing)
                guard response.base.uppercased() == base.uppercased() else { throw CurrencyAPIError.unsupportedBaseCurrency }
                for (code, value) in response.rates where missing.contains(code) && value.isFinite && value > 0 {
                    let observed = response.rateDates[code] ?? response.date
                    guard observed.timeIntervalSince1970 > 0, observed <= Date().addingTimeInterval(60) else { continue }
                    values[code] = value
                    dates[code] = observed
                    sources[code] = response.rateSources[code] ?? response.source
                }
            } catch {
                lastError = error
                if Task.isCancelled { throw CancellationError() }
            }
        }
        try Task.checkCancellation()
        guard revision == requestRevision else { throw CancellationError() }
        guard !values.isEmpty else { throw lastError }
        let response = LatestRatesResponse(base: base, date: dates.values.min() ?? Date(),
            rates: values, source: primaryProvider.id, rateDates: dates, rateSources: sources)
        if cachingEnabled { await cacheManager?.cacheLatestRates(response: response) }
        return response
    }

    func fetchHistoricalRates(base: String, symbol: String, days: Int) async throws -> HistoricalRatesResponse {
        let revision = requestRevision
        let to = Date()
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let from = calendar.startOfDay(for: to.addingTimeInterval(-Double(days) * 86400))
        var lastError: Error = CurrencyAPIError.noData
        for provider in candidates where provider.supportsHistorical {
            try Task.checkCancellation()
            guard revision == requestRevision else { throw CancellationError() }
            do {
                let response = try await provider.fetchHistorical(base: base, symbol: symbol, from: from, to: to)
                guard response.base.uppercased() == base.uppercased(), response.target.uppercased() == symbol.uppercased() else {
                    throw CurrencyAPIError.unsupportedBaseCurrency
                }
                let validRates = response.rates.filter { $0.key >= from && $0.key <= to && $0.value.isFinite && $0.value > 0 }
                guard validRates.count >= 2 else { throw CurrencyAPIError.noData }
                let validated = HistoricalRatesResponse(base: base, target: symbol, rates: validRates, source: response.source)
                try Task.checkCancellation()
                guard revision == requestRevision else { throw CancellationError() }
                // Keep each series from one source. A switch in provider must never be
                // rendered as a currency move by joining differently sourced observations.
                if cachingEnabled { await cacheManager?.cacheHistoricalRates(response: validated) }
                return validated
            } catch {
                lastError = error
                if Task.isCancelled { throw CancellationError() }
            }
        }
        throw lastError
    }
}
