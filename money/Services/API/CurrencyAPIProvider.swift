//
//  CurrencyAPIProvider.swift
//  money
//

import Foundation
import MoneyKit

// MARK: - API Errors
enum CurrencyAPIError: LocalizedError {
    case invalidURL
    case networkError(Error)
    case decodingError(Error)
    case apiError(String)
    case rateLimitExceeded
    case serviceUnavailable
    case noData
    case unsupportedBaseCurrency
    
    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid API URL"
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        case .decodingError:
            return "Failed to parse response"
        case .apiError(let message):
            return "API error: \(message)"
        case .rateLimitExceeded:
            return "Rate limit exceeded"
        case .serviceUnavailable:
            return "Service temporarily unavailable"
        case .noData:
            return "No data available"
        case .unsupportedBaseCurrency:
            return "Base currency not supported by this provider"
        }
    }
}

// MARK: - API Response Types
struct LatestRatesResponse {
    let base: String
    let date: Date
    let rates: [String: Double]
    let source: String
    var rateDates: [String: Date] = [:]
    var rateSources: [String: String] = [:]
}

struct HistoricalRatesResponse {
    let base: String
    let target: String
    let rates: [Date: Double]
    let source: String
}

// MARK: - Provider Protocol
protocol CurrencyAPIProvider: Identifiable {
    var id: String { get }
    var name: String { get }
    var description: String { get }
    var requiresAPIKey: Bool { get }
    var baseURL: String { get }
    var supportsHistorical: Bool { get }
    var supportedBaseCurrencies: [String] { get }
    
    /// Check if this provider is currently available
    func isAvailable() async -> Bool
    
    /// Fetch latest exchange rates
    func fetchLatest(base: String, symbols: [String]) async throws -> LatestRatesResponse
    
    /// Fetch historical rates for a date range
    func fetchHistorical(base: String, symbol: String, from: Date, to: Date) async throws -> HistoricalRatesResponse
}

// MARK: - Provider Base Class
class BaseProvider: CurrencyAPIProvider {
    let id: String
    let name: String
    let description: String
    let requiresAPIKey: Bool
    let baseURL: String
    let supportsHistorical: Bool
    let supportedBaseCurrencies: [String]
    
    let urlSession: URLSession
    let decoder: JSONDecoder
    
    init(
        id: String,
        name: String,
        description: String,
        requiresAPIKey: Bool,
        baseURL: String,
        supportsHistorical: Bool = true,
        supportedBaseCurrencies: [String] = []
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.requiresAPIKey = requiresAPIKey
        self.baseURL = baseURL
        self.supportsHistorical = supportsHistorical
        self.supportedBaseCurrencies = supportedBaseCurrencies.isEmpty ? [] : supportedBaseCurrencies
        
        // Paid-provider credentials can appear in request paths or query strings.
        // Avoid persisting their responses, cookies or URL cache on disk.
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        self.urlSession = URLSession(configuration: config)
        
        self.decoder = JSONDecoder()
        self.decoder.dateDecodingStrategy = .iso8601
    }
    
    func isAvailable() async -> Bool {
        do {
            _ = try await fetchLatest(base: "USD", symbols: ["EUR"])
            return true
        } catch {
            Logger.debug("Provider '\(name)' availability check failed")
            return false
        }
    }
    
    func fetchLatest(base: String, symbols: [String]) async throws -> LatestRatesResponse {
        fatalError("Must be overridden")
    }
    
    func fetchHistorical(base: String, symbol: String, from: Date, to: Date) async throws -> HistoricalRatesResponse {
        fatalError("Must be overridden")
    }
    
    // MARK: - Protected Methods
    
    func makeRequest(url: URL) async throws -> (Data, URLResponse) {
        do {
            return try await urlSession.data(from: url)
        } catch {
            throw CurrencyAPIError.networkError(error)
        }
    }
    
    func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw CurrencyAPIError.decodingError(error)
        }
    }
    
    func dateString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}

// MARK: - All Providers Registry
enum CurrencyProviders {
    static let archiveURLDefaultsKey = "moneyArchiveBaseURL"
    private static let publicFrankfurterBaseURL = "https://api.frankfurter.dev/v2"

    static func normalizedArchiveURL(_ input: String) -> String? {
        var configured = input.trimmingCharacters(in: .whitespacesAndNewlines)
        while configured.hasSuffix("/") { configured.removeLast() }
        guard let components = URLComponents(string: configured),
              let scheme = components.scheme?.lowercased(),
              let host = components.host?.lowercased(), !host.isEmpty,
              components.path.hasSuffix("/v2"),
              components.query == nil, components.fragment == nil,
              components.user == nil, components.password == nil else { return nil }
        guard scheme == "https" || (scheme == "http" && ["localhost", "127.0.0.1", "::1", "[::1]"].contains(host)) else { return nil }
        return configured
    }

    private static func frankfurterBaseURL() -> String {
        guard let configured = UserDefaults.standard.string(forKey: archiveURLDefaultsKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines), !configured.isEmpty else {
            return publicFrankfurterBaseURL
        }
        return normalizedArchiveURL(configured) ?? publicFrankfurterBaseURL
    }

    /// Public keyless feeds. `URLSession.shared` waits 60 s per request with no overall
    /// limit, and a refresh walks up to three fallbacks (history: one request per day),
    /// so a stalled network could leave the spinner up for minutes.
    static let publicFeedSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 45
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    /// The community feed is not in `all()`: it is never selected or used as an
    /// automatic fallback. `DashboardViewModel.loadCommunityRates()` loads it by hand,
    /// at most once a day, when the user has turned it on in Settings ▸ Data.
    static let communityID = MoneyKit.CommunityRates.providerID
    static let communityName = "Community Currency API"
    static let communityEnabledKey = "communityRatesEnabled"
    static let communityLastLoadKey = "communityRatesLastLoad"

    // Frankfurter is default as it doesn't require API key
    static func all(
        exchangeRateHostApiKey: String? = nil,
        exchangeRatesApiIOKey: String? = nil,
        exchangeRateAPIcomKey: String? = nil
    ) -> [any CurrencyAPIProvider] {
        [
            SharedRateProvider(MoneyKit.FrankfurterV2Provider(session: publicFeedSession, host: frankfurterBaseURL())),
            FrankfurterProvider(),
            ExchangeRateHostProvider(apiKey: exchangeRateHostApiKey),
            ExchangeRatesApiIOProvider(apiKey: exchangeRatesApiIOKey),
            ExchangeRateAPIcomProvider(apiKey: exchangeRateAPIcomKey)
        ]
    }
    
    static func get(
        byId id: String,
        exchangeRateHostApiKey: String? = nil,
        exchangeRatesApiIOKey: String? = nil,
        exchangeRateAPIcomKey: String? = nil
    ) -> (any CurrencyAPIProvider)? {
        all(
            exchangeRateHostApiKey: exchangeRateHostApiKey,
            exchangeRatesApiIOKey: exchangeRatesApiIOKey,
            exchangeRateAPIcomKey: exchangeRateAPIcomKey
        ).first { $0.id == id }
    }
    
    static func `default`(
        exchangeRateHostApiKey: String? = nil,
        exchangeRatesApiIOKey: String? = nil,
        exchangeRateAPIcomKey: String? = nil
    ) -> any CurrencyAPIProvider {
        // Return Frankfurter by default (doesn't require API key)
        all(
            exchangeRateHostApiKey: exchangeRateHostApiKey,
            exchangeRatesApiIOKey: exchangeRatesApiIOKey,
            exchangeRateAPIcomKey: exchangeRateAPIcomKey
        )[0]
    }
}
