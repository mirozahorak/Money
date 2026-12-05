import Foundation

/// What a provider can actually do.
///
/// Expressed as data rather than as branching in the selection code, because the
/// providers differ along several axes at once (breadth, history, history depth,
/// authority) and those combinations change without notice. Selection reads these
/// declarations; adding a provider means adding a value, not editing an `if`.
public struct ProviderCapabilities: Sendable, Hashable {
    public let supportsHistorical: Bool
    public let supportsArbitraryBase: Bool
    /// Roughly how far back history goes. `nil` when there is none.
    public let historicalDepth: TimeInterval?
    public let authority: RateAuthority
    public let requiresAPIKey: Bool

    public init(
        supportsHistorical: Bool,
        supportsArbitraryBase: Bool,
        historicalDepth: TimeInterval?,
        authority: RateAuthority,
        requiresAPIKey: Bool
    ) {
        self.supportsHistorical = supportsHistorical
        self.supportsArbitraryBase = supportsArbitraryBase
        self.historicalDepth = historicalDepth
        self.authority = authority
        self.requiresAPIKey = requiresAPIKey
    }
}

public enum RateProviderError: Error, Sendable, Equatable {
    case invalidURL
    case network(String)
    case decoding(String)
    case unsupportedCurrency(String)
    case historicalUnavailable
    case rateLimited
    case missingAPIKey
}

/// A source of exchange rates.
///
/// `fetchLatest` deliberately returns *every* quote the provider has for the base
/// rather than taking a symbol filter: the breadth-first provider returns the whole
/// set in one response anyway, so filtering at the network layer would throw away data
/// the app already paid for and turn one request into many.
public protocol RateProvider: Sendable {
    var id: String { get }
    var displayName: String { get }
    var capabilities: ProviderCapabilities { get }

    /// Currency codes this provider can price, uppercased. Empty means "unknown until
    /// first fetch" — callers should treat that as permissive rather than empty.
    var supportedCurrencies: Set<String> { get }

    func fetchLatest(base: String) async throws -> [Rate]

    func fetchHistorical(
        base: String,
        quote: String,
        from: Date,
        to: Date
    ) async throws -> RateSeries
}

public extension RateProvider {
    /// Whether this provider can price the pair. A provider that hasn't declared its
    /// currency set yet is assumed capable rather than assumed useless.
    func canPrice(base: String, quote: String) -> Bool {
        guard !supportedCurrencies.isEmpty else { return true }
        return supportedCurrencies.contains(base.uppercased())
            && supportedCurrencies.contains(quote.uppercased())
    }
}

/// Shared date handling. Rate dates are calendar days in UTC, not instants — a rate
/// "for 1 July" means the same thing regardless of the reader's time zone, so parsing
/// and formatting must not drift with local midnight.
public enum RateDate {
    public static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .iso8601)
        f.timeZone = TimeZone(identifier: "UTC")
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    public static func string(from date: Date) -> String { formatter.string(from: date) }
    public static func date(from string: String) -> Date? {
        guard string.count == 10, let date = formatter.date(from: string), formatter.string(from: date) == string else { return nil }
        return date
    }

    /// A provider's calendar date must not shift to yesterday in a western time zone.
    public static func display(_ date: Date, locale: Locale = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }

    /// Every calendar day in the interval, used to walk date-pinned history endpoints.
    public static func days(from: Date, to: Date) -> [Date] {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = TimeZone(identifier: "UTC")!
        var result: [Date] = []
        var cursor = cal.startOfDay(for: from)
        let end = cal.startOfDay(for: to)
        while cursor <= end {
            result.append(cursor)
            guard let next = cal.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return result
    }
}
