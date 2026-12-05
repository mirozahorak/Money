//
//  ExchangeRate.swift
//  money
//

import Foundation
import SwiftData

@Model
class ExchangeRate {
    @Attribute(.unique) var id: String
    var baseCurrency: String
    var targetCurrency: String
    var rate: Double
    var timestamp: Date
    var source: String
    var change24h: Double?
    
    init(
        baseCurrency: String,
        targetCurrency: String,
        rate: Double,
        source: String,
        change24h: Double? = nil,
        timestamp: Date = Date()
    ) {
        self.id = "\(baseCurrency)_\(targetCurrency)"
        self.baseCurrency = baseCurrency
        self.targetCurrency = targetCurrency
        self.rate = rate
        self.source = source
        self.change24h = change24h
        self.timestamp = timestamp
    }
    
    var isStale: Bool {
        // These are daily observations; a successful fetch cannot make an old rate current.
        source != "identity" && Date().timeIntervalSince(timestamp) > 2 * 86400
    }
}
