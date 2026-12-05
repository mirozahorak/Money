//
//  HistoricalRate.swift
//  money
//

import Foundation
import SwiftData

@Model
class HistoricalRate {
    @Attribute(.unique) var id: String
    var baseCurrency: String
    var targetCurrency: String
    var date: Date
    var rate: Double
    var source: String
    
    init(
        baseCurrency: String,
        targetCurrency: String,
        date: Date,
        rate: Double,
        source: String
    ) {
        let dateString = ISO8601DateFormatter.string(from: date, timeZone: TimeZone(secondsFromGMT: 0)!, formatOptions: [.withFullDate])
        self.id = "\(baseCurrency)_\(targetCurrency)_\(dateString)"
        self.baseCurrency = baseCurrency
        self.targetCurrency = targetCurrency
        self.date = date
        self.rate = rate
        self.source = source
    }
}

// Aggregated historical data for charts
struct HistoricalDataPoint: Identifiable {
    let id = UUID()
    let date: Date
    let rate: Double
    
    var changeFromPrevious: Double? = nil
}
