import Foundation
import MoneyKit

/// Bridges the shared, tested transport to the existing SwiftData response types.
final class SharedRateProvider: BaseProvider {
    let provider: any RateProvider

    init(_ provider: any RateProvider) {
        self.provider = provider
        super.init(id: provider.id, name: provider.displayName,
                   description: "Daily blended reference rates from central banks and official sources. Free, no key. History varies by currency.",
                   requiresAPIKey: false, baseURL: "", supportsHistorical: provider.capabilities.supportsHistorical)
    }

    override func fetchLatest(base: String, symbols: [String]) async throws -> LatestRatesResponse {
        let rows = try await provider.fetchLatest(base: base)
            .filter { symbols.isEmpty || symbols.contains($0.quote) }
        guard !rows.isEmpty else { throw CurrencyAPIError.noData }
        return LatestRatesResponse(base: base, date: rows.map(\.date).min() ?? Date(),
            rates: Dictionary(rows.map { ($0.quote, $0.value) }, uniquingKeysWith: { _, new in new }),
            source: id, rateDates: Dictionary(rows.map { ($0.quote, $0.date) }, uniquingKeysWith: { _, new in new }))
    }

    override func fetchHistorical(base: String, symbol: String, from: Date, to: Date) async throws -> HistoricalRatesResponse {
        let series = try await provider.fetchHistorical(base: base, quote: symbol, from: from, to: to)
        return HistoricalRatesResponse(base: base, target: symbol,
            rates: Dictionary(series.points.map { ($0.date, $0.value) }, uniquingKeysWith: { _, new in new }), source: id)
    }
}
