import Foundation

/// Daily blended reference rates. V2 covers many more currencies than the ECB-only v1.
/// Coverage and first available date vary by pair; an empty series is never a flat line.
public struct FrankfurterV2Provider: RateProvider {
    public let id = "frankfurter.v2"
    public let displayName = "Frankfurter · blended reference"
    public let supportedCurrencies: Set<String> = []
    public let capabilities = ProviderCapabilities(
        supportsHistorical: true, supportsArbitraryBase: true,
        historicalDepth: nil, authority: .aggregate, requiresAPIKey: false
    )
    private let session: URLSession
    private let host: String

    public init(session: URLSession = .shared, host: String = "https://api.frankfurter.dev/v2") {
        self.session = session
        self.host = host
    }

    public func fetchLatest(base: String) async throws -> [Rate] {
        try await fetch(base: base, parameters: [])
    }

    public func fetchHistorical(base: String, quote: String, from: Date, to: Date) async throws -> RateSeries {
        let rates = try await fetch(base: base, parameters: [
            URLQueryItem(name: "quotes", value: quote.uppercased()),
            URLQueryItem(name: "from", value: RateDate.string(from: from)),
            URLQueryItem(name: "to", value: RateDate.string(from: to))
        ])
        let points = rates.filter { $0.quote == quote.uppercased() }
            .map { RatePoint(date: $0.date, value: $0.value) }
        guard !points.isEmpty else { throw RateProviderError.historicalUnavailable }
        return RateSeries(base: base, quote: quote, points: points,
                          providerID: id, authority: .aggregate)
    }

    private struct Row: Decodable {
        let date: String
        let base: String
        let quote: String
        let rate: Double
    }

    private func fetch(base: String, parameters: [URLQueryItem]) async throws -> [Rate] {
        guard var components = URLComponents(string: "\(host)/rates") else {
            throw RateProviderError.invalidURL
        }
        components.queryItems = [URLQueryItem(name: "base", value: base.uppercased())] + parameters
        guard let url = components.url else { throw RateProviderError.invalidURL }
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse else {
            throw RateProviderError.network("Invalid HTTP response")
        }
        guard (200...299).contains(http.statusCode) else {
            if http.statusCode == 429 { throw RateProviderError.rateLimited }
            throw RateProviderError.network("HTTP \(http.statusCode)")
        }
        let rows = try JSONDecoder().decode([Row].self, from: data)
        let rates = rows.compactMap { row -> Rate? in
            guard row.base.uppercased() == base.uppercased(),
                  row.rate.isFinite, row.rate > 0,
                  let date = RateDate.date(from: row.date) else { return nil }
            return Rate(base: row.base, quote: row.quote, value: row.rate, date: date,
                        providerID: id, authority: .aggregate)
        }
        guard !rates.isEmpty else { throw RateProviderError.historicalUnavailable }
        return rates
    }
}
