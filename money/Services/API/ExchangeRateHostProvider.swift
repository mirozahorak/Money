//
//  ExchangeRateHostProvider.swift
//  money
//

import Foundation
import MoneyKit

// MARK: - API Response Models
private struct ExchangeRateHostLatestResponse: Codable {
    let success: Bool
    let base: String
    let date: String
    let rates: [String: Double]
}

private struct ExchangeRateHostTimeSeriesResponse: Codable {
    let success: Bool
    let base: String
    let startDate: String
    let endDate: String
    let rates: [String: [String: Double]]
    
    enum CodingKeys: String, CodingKey {
        case success, base, rates
        case startDate = "start_date"
        case endDate = "end_date"
    }
}

// MARK: - Provider Implementation
final class ExchangeRateHostProvider: BaseProvider {
    
    var apiKey: String?
    
    init(apiKey: String? = nil) {
        self.apiKey = apiKey
        super.init(
            id: "exchangerate.host",
            name: "ExchangeRate.host",
            description: "Requires free API key from exchangerate.host. Supports historical data.",
            requiresAPIKey: true,
            baseURL: "https://api.exchangerate.host",
            supportsHistorical: true
        )
    }
    
    private func addApiKey(to queryItems: inout [URLQueryItem]) {
        if let apiKey = apiKey, !apiKey.isEmpty {
            queryItems.append(URLQueryItem(name: "access_key", value: apiKey))
        }
    }
    
    override func fetchLatest(base: String, symbols: [String]) async throws -> LatestRatesResponse {
        var components = URLComponents(string: "\(baseURL)/latest")!
        
        var queryItems = [
            URLQueryItem(name: "base", value: base)
        ]
        
        if !symbols.isEmpty {
            queryItems.append(URLQueryItem(name: "symbols", value: symbols.joined(separator: ",")))
        }
        
        addApiKey(to: &queryItems)
        components.queryItems = queryItems
        
        guard let url = components.url else {
            throw CurrencyAPIError.invalidURL
        }
        
        let (data, response) = try await makeRequest(url: url)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw CurrencyAPIError.networkError(NSError(domain: "HTTP", code: -1))
        }
        
        switch httpResponse.statusCode {
        case 200...299:
            break
        case 429:
            throw CurrencyAPIError.rateLimitExceeded
        case 503:
            throw CurrencyAPIError.serviceUnavailable
        default:
            throw CurrencyAPIError.apiError("HTTP \(httpResponse.statusCode)")
        }
        
        let apiResponse = try decode(ExchangeRateHostLatestResponse.self, from: data)
        
        guard apiResponse.success else {
            throw CurrencyAPIError.apiError("API returned success: false - check your API key")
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
        var components = URLComponents(string: "\(baseURL)/timeseries")!
        
        var queryItems = [
            URLQueryItem(name: "start_date", value: dateString(from)),
            URLQueryItem(name: "end_date", value: dateString(to)),
            URLQueryItem(name: "base", value: base),
            URLQueryItem(name: "symbols", value: symbol)
        ]
        
        addApiKey(to: &queryItems)
        components.queryItems = queryItems
        
        guard let url = components.url else {
            throw CurrencyAPIError.invalidURL
        }
        
        let (data, response) = try await makeRequest(url: url)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw CurrencyAPIError.networkError(NSError(domain: "HTTP", code: -1))
        }
        
        switch httpResponse.statusCode {
        case 200...299:
            break
        case 429:
            throw CurrencyAPIError.rateLimitExceeded
        case 503:
            throw CurrencyAPIError.serviceUnavailable
        default:
            throw CurrencyAPIError.apiError("HTTP \(httpResponse.statusCode)")
        }
        
        let apiResponse = try decode(ExchangeRateHostTimeSeriesResponse.self, from: data)
        
        guard apiResponse.success else {
            throw CurrencyAPIError.apiError("API returned success: false - check your API key")
        }
        
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"
        
        var rates: [Date: Double] = [:]
        for (dateString, rateMap) in apiResponse.rates {
            if let date = RateDate.date(from: dateString),
               let rate = rateMap[symbol] {
                rates[date] = rate
            }
        }
        
        return HistoricalRatesResponse(
            base: apiResponse.base,
            target: symbol,
            rates: rates,
            source: id
        )
    }
}
