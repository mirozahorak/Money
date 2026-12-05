// Compiled with the actual app model/service sources by verify_app.sh.
import Foundation
import SwiftData
import MoneyKit

extension Notification.Name {
    static let preferencesChanged = Notification.Name("money-test-preferences")
    static let refreshRates = Notification.Name("money-test-refresh")
    static let showCurrencySelector = Notification.Name("money-test-selector")
    static let showSettings = Notification.Name("money-test-settings")
    static let refreshIntervalChanged = Notification.Name("money-test-interval")
}

@MainActor
final class FixtureProvider: BaseProvider {
    var latest: LatestRatesResponse
    var history: HistoricalRatesResponse?
    var failsLatest = false
    var delayLatest = false
    var latestRequests: [[String]] = []
    var historyCalls = 0
    init(id: String, rates: [String: Double], dates: [String: Date], supportsHistory: Bool = false) {
        latest = LatestRatesResponse(base: "USD", date: dates.values.min() ?? Date(),
            rates: rates, source: id, rateDates: dates)
        super.init(id: id, name: id, description: "fixture", requiresAPIKey: false,
                   baseURL: "", supportsHistorical: supportsHistory)
    }
    override func fetchLatest(base: String, symbols: [String]) async throws -> LatestRatesResponse {
        latestRequests.append(symbols)
        if delayLatest { try await Task.sleep(for: .milliseconds(30)) }
        if failsLatest { throw CurrencyAPIError.serviceUnavailable }
        return latest
    }
    override func fetchHistorical(base: String, symbol: String, from: Date, to: Date) async throws -> HistoricalRatesResponse {
        historyCalls += 1
        if let history { return history }
        throw CurrencyAPIError.noData
    }
}

@MainActor final class FixtureCredentialStore: CredentialStore {
    var values: [String: String] = [:]
    var failsWrites = false
    func read(_ account: String) throws -> String? { values[account] }
    func write(_ value: String?, for account: String) throws {
        if failsWrites { throw CredentialError(status: -1) }
        values[account] = value
    }
}

