//
//  FrankfurterProvider.swift
//  money
//

import Foundation
import MoneyKit

// MARK: - API Response Models
private struct FrankfurterLatestResponse: Codable {
    let amount: Double
    let base: String
    let date: String
    let rates: [String: Double]
}

private struct FrankfurterTimeSeriesResponse: Codable {
    let amount: Double
    let base: String
    let startDate: String
    let endDate: String
    let rates: [String: [String: Double]]
    
    enum CodingKeys: String, CodingKey {
        case amount, base, rates
        case startDate = "start_date"
        case endDate = "end_date"
    }
}

// MARK: - Provider Implementation
final class FrankfurterProvider: BaseProvider {
    
    init() {
        super.init(
            id: "frankfurter.app",
            name: "Frankfurter · ECB only",
            description: "Free, no API key required. European Central Bank rates.",
            requiresAPIKey: false,
            baseURL: "https://api.frankfurter.dev/v1",
            supportsHistorical: true
        )
    }
    
    override func fetchLatest(base: String, symbols: [String]) async throws -> LatestRatesResponse {
        var components = URLComponents(string: "\(baseURL)/latest")!
        
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "from", value: base)
        ]
        
        if !symbols.isEmpty {
            queryItems.append(URLQueryItem(name: "to", value: symbols.joined(separator: ",")))
        }
        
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
        
        let apiResponse = try decode(FrankfurterLatestResponse.self, from: data)
        
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.timeZone = TimeZone(secondsFromGMT: 0)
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
        let fromStr = dateString(from)
        let toStr = dateString(to)
        
        var components = URLComponents(string: "\(baseURL)/\(fromStr)..\(toStr)")!
        
        components.queryItems = [
            URLQueryItem(name: "from", value: base),
            URLQueryItem(name: "to", value: symbol)
        ]
        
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
        
        let apiResponse = try decode(FrankfurterTimeSeriesResponse.self, from: data)
        
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.timeZone = TimeZone(secondsFromGMT: 0)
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
