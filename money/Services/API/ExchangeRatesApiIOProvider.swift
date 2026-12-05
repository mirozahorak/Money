//
//  ExchangeRatesApiIOProvider.swift
//  money
//

import Foundation
import MoneyKit

// MARK: - API Response Models
private struct ExchangeRatesApiIOResponse: Codable {
    let success: Bool
    let timestamp: Int?
    let base: String
    let date: String
    let rates: [String: Double]
}

// MARK: - Provider Implementation
final class ExchangeRatesApiIOProvider: BaseProvider {
    
    var apiKey: String?
    
    init(apiKey: String? = nil) {
        self.apiKey = apiKey
        super.init(
            id: "exchangeratesapi.io",
            name: "ExchangeRatesAPI.io",
            description: "Requires API key from apilayer.com. Real-time and historical rates.",
            requiresAPIKey: true,
            baseURL: "https://api.apilayer.com/exchangerates_data",
            supportsHistorical: true
        )
    }
    
    override func fetchLatest(base: String, symbols: [String]) async throws -> LatestRatesResponse {
        guard let apiKey = apiKey, !apiKey.isEmpty else {
            throw CurrencyAPIError.apiError("API key required. Get one at apilayer.com")
        }
        
        var components = URLComponents(string: "\(baseURL)/latest")!
        
        var queryItems = [
            URLQueryItem(name: "base", value: base)
        ]
        
        if !symbols.isEmpty {
            queryItems.append(URLQueryItem(name: "symbols", value: symbols.joined(separator: ",")))
        }
        
        components.queryItems = queryItems
        
        guard let url = components.url else {
            throw CurrencyAPIError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.setValue(apiKey, forHTTPHeaderField: "apikey")
        
        let (data, response) = try await urlSession.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw CurrencyAPIError.networkError(NSError(domain: "HTTP", code: -1))
        }
        
        switch httpResponse.statusCode {
        case 200...299:
            break
        case 401:
            throw CurrencyAPIError.apiError("Invalid API key")
        case 429:
            throw CurrencyAPIError.rateLimitExceeded
        case 503:
            throw CurrencyAPIError.serviceUnavailable
        default:
            throw CurrencyAPIError.apiError("HTTP \(httpResponse.statusCode)")
        }
        
        let apiResponse = try decode(ExchangeRatesApiIOResponse.self, from: data)
        
        guard apiResponse.success else {
            throw CurrencyAPIError.apiError("API returned success: false")
        }
        
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"
        guard let date = RateDate.date(from: apiResponse.date) else { throw CurrencyAPIError.noData }
        
        return LatestRatesResponse(
            base: apiResponse.base,
            date: date,
            rates: apiResponse.rates,
            source: id
        )
    }
    
    override func fetchHistorical(base: String, symbol: String, from: Date, to: Date) async throws -> HistoricalRatesResponse {
        guard let apiKey = apiKey, !apiKey.isEmpty else {
            throw CurrencyAPIError.apiError("API key required. Get one at apilayer.com")
        }
        
        // This API supports timeseries endpoint
        var components = URLComponents(string: "\(baseURL)/timeseries")!
        
        components.queryItems = [
            URLQueryItem(name: "start_date", value: dateString(from)),
            URLQueryItem(name: "end_date", value: dateString(to)),
            URLQueryItem(name: "base", value: base),
            URLQueryItem(name: "symbols", value: symbol)
        ]
        
        guard let url = components.url else {
            throw CurrencyAPIError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.setValue(apiKey, forHTTPHeaderField: "apikey")
        
        let (data, response) = try await urlSession.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw CurrencyAPIError.serviceUnavailable }
        if http.statusCode == 429 { throw CurrencyAPIError.rateLimitExceeded }
        guard (200...299).contains(http.statusCode) else { throw CurrencyAPIError.apiError("HTTP \(http.statusCode)") }
        let result = try decode(TimeSeriesResponse.self, from: data)
        guard result.success, result.base.uppercased() == base.uppercased() else { throw CurrencyAPIError.noData }
        var rates: [Date: Double] = [:]
        for (day, values) in result.rates {
            if let date = RateDate.date(from: day), let value = values[symbol], value.isFinite, value > 0 {
                rates[date] = value
            }
        }
        guard !rates.isEmpty else { throw CurrencyAPIError.noData }
        return HistoricalRatesResponse(base: result.base, target: symbol, rates: rates, source: id)
    }

    private struct TimeSeriesResponse: Decodable {
        let success: Bool
        let base: String
        let rates: [String: [String: Double]]
    }
}
