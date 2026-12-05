import Foundation

/// How much to trust a number, and why.
///
/// Rate quality genuinely differs by source: ECB reference rates are official and
/// citable, community aggregates are neither. Rather than presenting every number with
/// equal authority, the app carries provenance through to the UI so the user can see
/// which is which. This is the honest response to a real limitation of covering the
/// long tail of currencies — the breadth is only obtainable from unofficial sources.
public enum RateAuthority: String, Codable, Sendable, Hashable {
    /// Published by a central bank or equivalent (ECB via Frankfurter).
    case institutional
    /// Aggregated from multiple markets by a community or commercial source.
    case aggregate

    public var displayName: String {
        switch self {
        case .institutional: "Official"
        case .aggregate: "Aggregate"
        }
    }
}

/// A single exchange rate observation.
public struct Rate: Codable, Sendable, Hashable {
    public let base: String
    public let quote: String
    /// Units of `quote` per one unit of `base`.
    public let value: Double
    /// The date the *rate* applies to, which is not when it was fetched.
    public let date: Date
    public let providerID: String
    public let authority: RateAuthority

    public init(
        base: String,
        quote: String,
        value: Double,
        date: Date,
        providerID: String,
        authority: RateAuthority
    ) {
        self.base = base.uppercased()
        self.quote = quote.uppercased()
        self.value = value
        self.date = date
        self.providerID = providerID
        self.authority = authority
    }

    public var pair: WatchPair { WatchPair(base: base, quote: quote) }

    /// Converts an amount of the base currency into the quote currency.
    public func convert(_ amount: Double) -> Double { amount * value }

    /// How stale this observation is relative to `now`.
    public func age(asOf now: Date = Date()) -> TimeInterval { now.timeIntervalSince(date) }

    /// Rates older than roughly two days are worth flagging. Reference rates only
    /// publish on business days, so a Monday-morning rate dated Friday is normal and
    /// should not be called stale — hence the tolerance rather than a 24h cutoff.
    public func isStale(asOf now: Date = Date(), tolerance: TimeInterval = 60 * 60 * 50) -> Bool {
        age(asOf: now) > tolerance
    }
}

/// One point in a historical series.
public struct RatePoint: Codable, Sendable, Hashable, Comparable {
    public let date: Date
    public let value: Double

    public init(date: Date, value: Double) {
        self.date = date
        self.value = value
    }

    public static func < (lhs: RatePoint, rhs: RatePoint) -> Bool { lhs.date < rhs.date }
}

/// An ordered historical series for one pair, and the input to every chart and
/// pattern detector.
public struct RateSeries: Codable, Sendable, Hashable {
    public let base: String
    public let quote: String
    /// Always sorted ascending by date, enforced at construction.
    public let points: [RatePoint]
    public let providerID: String
    public let authority: RateAuthority

    public init(
        base: String,
        quote: String,
        points: [RatePoint],
        providerID: String,
        authority: RateAuthority
    ) {
        self.base = base.uppercased()
        self.quote = quote.uppercased()
        self.points = points.sorted()
        self.providerID = providerID
        self.authority = authority
    }

    public var values: [Double] { points.map(\.value) }
    public var count: Int { points.count }
    public var isEmpty: Bool { points.isEmpty }
    public var first: RatePoint? { points.first }
    public var last: RatePoint? { points.last }

    /// Total change across the series, as a percentage.
    ///
    /// `nil` for fewer than two points: a single observation has no change to report,
    /// and returning 0% would claim the rate held steady when nothing was measured.
    public var totalChangePercent: Double? {
        guard points.count > 1,
              let f = points.first, let l = points.last,
              f.value != 0 else { return nil }
        return ((l.value - f.value) / f.value) * 100
    }

    /// Day-over-day percentage changes; one shorter than `points`.
    public var dailyChangesPercent: [Double] {
        guard points.count > 1 else { return [] }
        return zip(points, points.dropFirst()).compactMap { prev, next in
            guard prev.value != 0 else { return nil }
            return ((next.value - prev.value) / prev.value) * 100
        }
    }

    /// The most recent `n` points.
    public func suffix(_ n: Int) -> RateSeries {
        RateSeries(base: base, quote: quote, points: Array(points.suffix(n)),
                   providerID: providerID, authority: authority)
    }

    /// How complete the series is versus one point per day over its own span.
    ///
    /// Charts use this to decide whether to warn. Reference rates skip weekends and
    /// holidays, so healthy data sits well below 1.0 — around 5/7 for business-day
    /// sources. Only much lower values indicate genuinely thin history.
    public var density: Double? {
        guard let f = points.first, let l = points.last, points.count > 1 else { return nil }
        let spanDays = l.date.timeIntervalSince(f.date) / 86400
        guard spanDays > 0 else { return nil }
        return Double(points.count) / (spanDays + 1)
    }
}
