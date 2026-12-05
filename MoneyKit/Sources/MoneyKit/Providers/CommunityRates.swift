import Foundation

/// The community feed (`@fawazahmed0/currency-api`) as an opt-in, manual, low-traffic
/// source for currencies the main sources do not publish.
///
/// It is never part of the automatic fallback chain. The app calls it only when the user
/// asks, at most once per calendar day, and it keeps a fixed request budget:
///
/// - **Latest:** one request for the base currency. That one file already holds every
///   quote, so the number of rare currencies does not change the cost.
/// - **History:** one request per sampled day in `historyOffsets`, sent one at a time.
///   Each file serves every rare currency on the watchlist, so a year of coarse history
///   costs `historyOffsets.count` requests in total, not one request per day per currency.
///
/// The mirror host is tried only when jsDelivr fails, so a normal load is
/// `1 + historyOffsets.count` small CDN reads a day.
public struct CommunityRates: Sendable {
    /// Days before today that make up the coarse history: weekly for a month, then
    /// roughly every one to three months back to a year.
    public static let historyOffsets = [7, 14, 21, 30, 60, 90, 180, 270, 365]

    /// The most requests one successful load can make without mirror retries.
    public static var requestBudget: Int { 1 + historyOffsets.count }

    public static let providerID = "jsdelivr.currency-api"

    public struct Result: Sendable, Equatable {
        public let base: String
        /// Latest rate per requested quote that the feed carries.
        public let latest: [String: Rate]
        /// Sampled history per requested quote, oldest first. Includes today's point.
        public let history: [String: [RatePoint]]

        public init(base: String, latest: [String: Rate], history: [String: [RatePoint]]) {
            self.base = base
            self.latest = latest
            self.history = history
        }
    }

    private let provider: JSDelivrProvider

    public init(session: URLSession = .shared, host: String = "https://cdn.jsdelivr.net") {
        provider = JSDelivrProvider(session: session, host: host)
    }

    /// Loads the latest rates and the sampled history for `quotes` against `base`.
    ///
    /// Throws when the latest file cannot be loaded; a missing history day is skipped.
    /// Quotes the feed does not carry are left out of the result.
    public func load(base: String, quotes: [String], now: Date = Date()) async throws -> Result {
        let wanted = Set(quotes.map { $0.uppercased() }).subtracting([base.uppercased()])
        guard !wanted.isEmpty else { return Result(base: base, latest: [:], history: [:]) }

        let latestRows = try await provider.fetchLatest(base: base)
        var latest: [String: Rate] = [:]
        for row in latestRows where wanted.contains(row.quote) { latest[row.quote] = row }
        guard !latest.isEmpty else { return Result(base: base, latest: [:], history: [:]) }

        var history: [String: [RatePoint]] = [:]
        for (code, rate) in latest { history[code] = [RatePoint(date: rate.date, value: rate.value)] }

        // One request at a time: this is a volunteer-run feed and nothing here is urgent.
        for day in Self.sampleDates(now: now) {
            try Task.checkCancellation()
            guard let snapshot = try? await provider.fetchSnapshot(base: base, on: day) else { continue }
            for row in snapshot where latest[row.quote] != nil {
                history[row.quote, default: []].append(RatePoint(date: row.date, value: row.value))
            }
        }

        for code in history.keys {
            // Mirror dates can repeat when a requested day falls back to an earlier file.
            var seen = Set<String>()
            history[code] = history[code]!
                .sorted { $0.date < $1.date }
                .filter { seen.insert(RateDate.string(from: $0.date)).inserted }
        }
        return Result(base: base, latest: latest, history: history)
    }

    /// The UTC days requested for history, newest first.
    public static func sampleDates(now: Date) -> [Date] {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let today = calendar.startOfDay(for: now)
        return historyOffsets.compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
    }

    // MARK: - Once a day

    /// Whether a manual load is allowed: never loaded, or last loaded on an earlier
    /// calendar day in the user's time zone.
    public static func canLoad(lastLoad: Date?, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard let lastLoad else { return true }
        if lastLoad > now.addingTimeInterval(60) { return true } // clock moved back
        return !calendar.isDate(lastLoad, inSameDayAs: now)
    }

    /// The start of the next calendar day after `lastLoad`, when a new load is allowed.
    public static func nextLoad(after lastLoad: Date, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: lastLoad)) ?? lastLoad
    }
}
