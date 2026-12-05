//
//  CacheManager.swift
//  money
//

import Foundation
import SwiftData

@Observable
final class CacheManager {
    private let modelContainer: ModelContainer
    private let modelContext: ModelContext
    
    init(modelContainer: ModelContainer) {
        self.modelContainer = modelContainer
        self.modelContext = ModelContext(modelContainer)
        self.modelContext.autosaveEnabled = true
    }
    
    // MARK: - Latest Rates
    
    func cacheLatestRates(response: LatestRatesResponse) async {
        for (targetCode, rate) in response.rates {
            let date = response.rateDates[targetCode] ?? response.date
            guard !Task.isCancelled, rate.isFinite, rate > 0, date.timeIntervalSince1970 > 0,
                  date <= Date().addingTimeInterval(60) else { continue }
            let source = response.rateSources[targetCode] ?? response.source
            let exchangeRate = getCachedRate(base: response.base, target: targetCode) ?? ExchangeRate(
                baseCurrency: response.base,
                targetCurrency: targetCode,
                rate: rate,
                source: source,
                timestamp: date
            )
            exchangeRate.rate = rate
            exchangeRate.timestamp = date
            exchangeRate.source = source
            exchangeRate.change24h = nil // Refresh-to-refresh is not a 24-hour change.
            modelContext.insert(exchangeRate)
            await cacheHistoricalRates(response: HistoricalRatesResponse(
                base: response.base, target: targetCode, rates: [date: rate], source: source))
        }
        
        try? modelContext.save()
    }
    
    func getCachedRate(base: String, target: String) -> ExchangeRate? {
        let descriptor = FetchDescriptor<ExchangeRate>(
            predicate: #Predicate { rate in
                rate.baseCurrency == base && rate.targetCurrency == target
            },
            sortBy: [SortDescriptor(\.timestamp, order: .reverse)]
        )
        
        return (try? modelContext.fetch(descriptor))?.first { $0.rate.isFinite && $0.rate > 0 && $0.timestamp <= Date().addingTimeInterval(60) }
    }
    
    func getCachedRates(base: String, targets: [String]) -> [String: ExchangeRate] {
        var results: [String: ExchangeRate] = [:]
        
        for target in targets {
            if let rate = getCachedRate(base: base, target: target) {
                results[target] = rate
            }
        }
        
        return results
    }
    
    // MARK: - Historical Rates
    
    func cacheHistoricalRates(response: HistoricalRatesResponse) async {
        for (date, rate) in response.rates {
            guard !Task.isCancelled, rate.isFinite, rate > 0, date <= Date().addingTimeInterval(60) else { continue }
            let day = Calendar(identifier: .iso8601).dateComponents(in: TimeZone(secondsFromGMT: 0)!, from: date)
            let normalized = Calendar(identifier: .iso8601).date(from: DateComponents(
                timeZone: TimeZone(secondsFromGMT: 0), year: day.year, month: day.month, day: day.day)) ?? date
            let id = "\(response.base)_\(response.target)_\(ISO8601DateFormatter.string(from: normalized, timeZone: TimeZone(secondsFromGMT: 0)!, formatOptions: [.withFullDate]))"
            let descriptor = FetchDescriptor<HistoricalRate>(predicate: #Predicate { $0.id == id })
            let historicalRate = (try? modelContext.fetch(descriptor).first) ?? HistoricalRate(
                baseCurrency: response.base,
                targetCurrency: response.target,
                date: normalized,
                rate: rate,
                source: response.source
            )
            historicalRate.date = normalized
            historicalRate.rate = rate
            historicalRate.source = response.source
            modelContext.insert(historicalRate)
        }
        
        try? modelContext.save()
    }
    
    func getCachedHistoricalRates(
        base: String,
        target: String,
        from: Date,
        to: Date
    ) -> [HistoricalDataPoint] {
        let descriptor = FetchDescriptor<HistoricalRate>(
            predicate: #Predicate { rate in
                rate.baseCurrency == base &&
                rate.targetCurrency == target &&
                rate.date >= from &&
                rate.date <= to
            },
            sortBy: [SortDescriptor(\.date)]
        )
        
        guard let fetched = try? modelContext.fetch(descriptor) else {
            return []
        }
        let rates = fetched.filter { $0.rate.isFinite && $0.rate > 0 }
        
        var dataPoints: [HistoricalDataPoint] = []
        var previousRate: Double? = nil
        
        let source = Dictionary(grouping: rates, by: \.source).max { lhs, rhs in
            if lhs.value.count != rhs.value.count { return lhs.value.count < rhs.value.count }
            return (lhs.value.last?.date ?? .distantPast) < (rhs.value.last?.date ?? .distantPast)
        }?.key
        for rate in rates where rate.source == source {
            let change = previousRate.map { ((rate.rate - $0) / $0) * 100 }
            dataPoints.append(HistoricalDataPoint(
                date: rate.date,
                rate: rate.rate,
                changeFromPrevious: change
            ))
            previousRate = rate.rate
        }
        
        return dataPoints
    }

    func historicalSource(base: String, target: String, from: Date, to: Date) -> String? {
        let descriptor = FetchDescriptor<HistoricalRate>(
            predicate: #Predicate { $0.baseCurrency == base && $0.targetCurrency == target && $0.date >= from && $0.date <= to },
            sortBy: [SortDescriptor(\.date)])
        let rates = ((try? modelContext.fetch(descriptor)) ?? []).filter { $0.rate.isFinite && $0.rate > 0 }
        return Dictionary(grouping: rates, by: \.source).max { lhs, rhs in
            if lhs.value.count != rhs.value.count { return lhs.value.count < rhs.value.count }
            return (lhs.value.last?.date ?? .distantPast) < (rhs.value.last?.date ?? .distantPast)
        }?.key
    }

    // MARK: - Cleanup
    
    @discardableResult func clearCache() async -> Bool {
        do {
            try modelContext.delete(model: ExchangeRate.self)
            try modelContext.delete(model: HistoricalRate.self)
            try modelContext.save()
            return true
        } catch {
            Logger.error("Could not clear rate cache")
            return false
        }
    }

    /// Charts reach back one year; older daily points are never displayed, so drop them
    /// instead of letting the store grow for as long as Money is installed.
    @discardableResult func pruneHistory(olderThan days: Int) -> Int {
        let cutoff = Date().addingTimeInterval(-Double(days) * 86400)
        let old = FetchDescriptor<HistoricalRate>(predicate: #Predicate { $0.date < cutoff })
        guard let count = try? modelContext.fetchCount(old), count > 0 else { return 0 }
        do {
            try modelContext.delete(model: HistoricalRate.self, where: #Predicate { $0.date < cutoff })
            try modelContext.save()
            return count
        } catch {
            Logger.error("Could not prune old history")
            return 0
        }
    }

    func getCacheSize() -> (rateCount: Int, historicalCount: Int) {
        let ratesDescriptor = FetchDescriptor<ExchangeRate>()
        let historicalDescriptor = FetchDescriptor<HistoricalRate>()
        
        let rateCount = (try? modelContext.fetchCount(ratesDescriptor)) ?? 0
        let historicalCount = (try? modelContext.fetchCount(historicalDescriptor)) ?? 0
        
        return (rateCount, historicalCount)
    }
}
