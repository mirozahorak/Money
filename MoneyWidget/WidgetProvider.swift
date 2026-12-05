import WidgetKit
import SwiftUI
import MoneyKit

struct CurrencyWidgetEntry: TimelineEntry {
    let date: Date
    let sourceCurrency: String
    let targetCurrency: String
    let amount: Double
    let exchangeRate: Double?
    let lastUpdate: Date?
    let error: String?
    var source: String? = nil
    var points: [RatePoint] = []
    var historySource: String? = nil
}

struct CurrencyWidgetProvider: AppIntentTimelineProvider {
    typealias Entry = CurrencyWidgetEntry
    typealias Intent = CurrencyWidgetConfiguration

    func placeholder(in context: Context) -> Entry {
        Entry(date: Date(), sourceCurrency: "EUR", targetCurrency: "USD", amount: 100,
              exchangeRate: 1.08, lastUpdate: Date(), error: nil)
    }
    func snapshot(for configuration: Intent, in context: Context) async -> Entry {
        if context.isPreview { return placeholder(in: context) }
        return savedEntry(configuration)
    }
    func timeline(for configuration: Intent, in context: Context) async -> Timeline<Entry> {
        Timeline(entries: [savedEntry(configuration)], policy: .after(Date().addingTimeInterval(3600)))
    }
    private func savedEntry(_ configuration: Intent) -> Entry {
        let snapshot = WidgetSnapshotStore.read()
        let follow = configuration.followWatchlist ?? true
        // Following the watchlist skips the base currency itself (always 1).
        let pair = follow ? (snapshot?.rates.first { $0.base != $0.quote } ?? snapshot?.rates.first) : snapshot?.rates.first {
            $0.base == configuration.sourceCurrency.uppercased() && $0.quote == configuration.targetCurrency.uppercased()
        }
        let message: String?
        if pair?.value == nil { message = "Open Money to load this pair" }
        else if let observed = pair?.rateDate, Date().timeIntervalSince(observed) > 2 * 86400 { message = "Old observation · open Money to check" }
        else if let checked = snapshot?.checkedAt, Date().timeIntervalSince(checked) > 2 * 86400 { message = "Saved rates · open Money to refresh" }
        else { message = nil }
        return Entry(date: Date(), sourceCurrency: pair?.base ?? configuration.sourceCurrency.uppercased(),
            targetCurrency: pair?.quote ?? configuration.targetCurrency.uppercased(),
            amount: follow ? snapshot?.amount ?? 1 : configuration.amount,
            exchangeRate: pair?.value, lastUpdate: pair?.rateDate, error: message,
            source: pair?.source, points: pair?.points ?? [], historySource: pair?.historySource)
    }
}
