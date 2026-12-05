//
//  ExchangeRateAPIcomProvider.swift
//  money
//

import Foundation

// MARK: - API Response Models
private struct ExchangeRateAPIcomResponse: Codable {
    let result: String
    let documentation: String?
    let termsOfUse: String?
    let timeLastUpdateUnix: Int?
    let timeLastUpdateUtc: String?
    let timeNextUpdateUnix: Int?
    let timeNextUpdateUtc: String?
    let baseCode: String
    let conversionRates: [String: Double]
    
    enum CodingKeys: String, CodingKey {
        case result, documentation
        case termsOfUse = "terms_of_use"
        case timeLastUpdateUnix = "time_last_update_unix"
        case timeLastUpdateUtc = "time_last_update_utc"
        case timeNextUpdateUnix = "time_next_update_unix"
        case timeNextUpdateUtc = "time_next_update_utc"
        case baseCode = "base_code"
        case conversionRates = "conversion_rates"
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        result = try container.decode(String.self, forKey: .result)
        documentation = try container.decodeIfPresent(String.self, forKey: .documentation)
        termsOfUse = try container.decodeIfPresent(String.self, forKey: .termsOfUse)
        timeLastUpdateUnix = try container.decodeIfPresent(Int.self, forKey: .timeLastUpdateUnix)
        timeLastUpdateUtc = try container.decodeIfPresent(String.self, forKey: .timeLastUpdateUtc)
        timeNextUpdateUnix = try container.decodeIfPresent(Int.self, forKey: .timeNextUpdateUnix)
        timeNextUpdateUtc = try container.decodeIfPresent(String.self, forKey: .timeNextUpdateUtc)
        baseCode = try container.decode(String.self, forKey: .baseCode)
        
        // Free tier uses "rates", paid tier uses "conversion_rates"
        if let rates = try? container.decode([String: Double].self, forKey: .conversionRates) {
            conversionRates = rates
        } else {
            // Try alternate key for free tier
            let alternateContainer = try decoder.container(keyedBy: AlternateCodingKeys.self)
            conversionRates = try alternateContainer.decode([String: Double].self, forKey: .rates)
        }
    }
    
    private enum AlternateCodingKeys: String, CodingKey {
        case rates
    }
}

// MARK: - Provider Implementation
final class ExchangeRateAPIcomProvider: BaseProvider {
    
    var apiKey: String?
    
    init(apiKey: String? = nil) {
        self.apiKey = apiKey
        super.init(
            id: "exchangerate-api.com",
            name: "ExchangeRate-API.com",
            description: "Free daily latest rates; linked attribution required on the no-key endpoint. No free historical data.",
            requiresAPIKey: false,
            baseURL: "https://v6.exchangerate-api.com/v6",
            supportsHistorical: false // Free tier doesn't support historical
        )
    }
    
    private var effectiveBaseURL: String {
        if let apiKey = apiKey, !apiKey.isEmpty {
            return "\(baseURL)/\(apiKey)"
        }
        // Public endpoint for testing (limited currencies)
        return "https://open.er-api.com/v6"
    }
    
    override func fetchLatest(base: String, symbols: [String]) async throws -> LatestRatesResponse {
        let urlString = "\(effectiveBaseURL)/latest/\(base)"
        
        guard let url = URL(string: urlString) else {
            throw CurrencyAPIError.invalidURL
        }
        
        let (data, response) = try await makeRequest(url: url)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw CurrencyAPIError.networkError(NSError(domain: "HTTP", code: -1))
        }
        
        switch httpResponse.statusCode {
        case 200...299:
            break
        case 403:
            throw CurrencyAPIError.apiError("Invalid API key or plan limitation")
        case 429:
            throw CurrencyAPIError.rateLimitExceeded
        case 503:
            throw CurrencyAPIError.serviceUnavailable
        default:
            throw CurrencyAPIError.apiError("HTTP \(httpResponse.statusCode)")
        }
        
        let apiResponse = try decode(ExchangeRateAPIcomResponse.self, from: data)
        
        guard apiResponse.result == "success" else {
            throw CurrencyAPIError.apiError("API error: \(apiResponse.result)")
        }
        
        // Filter rates if symbols specified
        var rates = apiResponse.conversionRates
        if !symbols.isEmpty {
            rates = rates.filter { symbols.contains($0.key) }
        }
        
        return LatestRatesResponse(
            base: apiResponse.baseCode,
            date: Date(timeIntervalSince1970: TimeInterval(apiResponse.timeLastUpdateUnix ?? 0)),
            rates: rates,
            source: id
        )
    }
    
    override func fetchHistorical(base: String, symbol: String, from: Date, to: Date) async throws -> HistoricalRatesResponse {
        throw CurrencyAPIError.noData
    }
}
