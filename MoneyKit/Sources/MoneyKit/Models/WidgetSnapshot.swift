import Foundation

/// One app-owned snapshot, read by WidgetKit without a second independent rate fetch.
public struct WidgetRateSnapshot: Codable, Sendable, Equatable {
    public let base: String
    public let quote: String
    public let value: Double?
    public let rateDate: Date?
    public let source: String?
    public let points: [RatePoint]
    public let historySource: String?

    public init(base: String, quote: String, value: Double?, rateDate: Date?, source: String?, points: [RatePoint], historySource: String? = nil) {
        self.base = base; self.quote = quote; self.value = value
        self.rateDate = rateDate; self.source = source; self.points = points
        self.historySource = historySource
    }
}

public struct WidgetSnapshot: Codable, Sendable, Equatable {
    public let version: Int
    public let checkedAt: Date?
    public let amount: Double
    public let rates: [WidgetRateSnapshot]

    public init(checkedAt: Date?, amount: Double, rates: [WidgetRateSnapshot]) {
        version = 1; self.checkedAt = checkedAt; self.amount = amount; self.rates = rates
    }
}

public enum WidgetSnapshotStore {
    public static let groupID = "group.com.money.app"
    private static let key = "money.widget.snapshot.v1"

    public static func read(defaults: UserDefaults? = UserDefaults(suiteName: groupID)) -> WidgetSnapshot? {
        guard let data = defaults?.data(forKey: key),
              let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data),
              snapshot.version == 1, snapshot.amount.isFinite, snapshot.amount >= 0,
              snapshot.rates.allSatisfy({ rate in
                  (rate.value == nil || (rate.value!.isFinite && rate.value! > 0)) &&
                  rate.points.allSatisfy { $0.value.isFinite && $0.value > 0 }
              }) else { return nil }
        return snapshot
    }

    public static func write(_ snapshot: WidgetSnapshot, defaults: UserDefaults? = UserDefaults(suiteName: groupID)) throws {
        defaults?.set(try JSONEncoder().encode(snapshot), forKey: key)
    }
}
