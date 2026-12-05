import Testing
import Foundation
@testable import MoneyKit

@Suite("Watch pairs")
struct WatchPairTests {

    /// The requirement that drove replacing v1's single global base: the same quote
    /// currency watched against two different bases must be two distinct things.
    @Test("UGX against EUR and USD are distinct pairs")
    func multipleBases() {
        let eurUgx = WatchPair(base: "EUR", quote: "UGX")
        let usdUgx = WatchPair(base: "USD", quote: "UGX")
        #expect(eurUgx != usdUgx)
        #expect(eurUgx.id != usdUgx.id)
        #expect(Set([eurUgx, usdUgx]).count == 2)
    }

    @Test("normalises codes to uppercase")
    func normalises() {
        let pair = WatchPair(base: "eur", quote: "ugx")
        #expect(pair.base == "EUR")
        #expect(pair.quote == "UGX")
        #expect(pair.id == "EUR->UGX")
    }

    @Test("detects degenerate pairs")
    func degenerate() {
        #expect(WatchPair(base: "USD", quote: "USD").isDegenerate)
        #expect(!WatchPair(base: "USD", quote: "UGX").isDegenerate)
    }

    @Test("inverts")
    func inverts() {
        let inverted = WatchPair(base: "USD", quote: "UGX").inverted
        #expect(inverted.base == "UGX")
        #expect(inverted.quote == "USD")
    }

    /// Fetch cost scales with distinct bases, not pairs, because one request returns
    /// every quote for a base. This is what keeps a 40-currency watchlist cheap.
    @Test("collapses many pairs into few required requests")
    func groupingDrivesFetchCost() {
        let pairs = [
            WatchPair(base: "USD", quote: "UGX"),
            WatchPair(base: "USD", quote: "KES"),
            WatchPair(base: "USD", quote: "NPR"),
            WatchPair(base: "EUR", quote: "UGX"),
            WatchPair(base: "EUR", quote: "CDF"),
        ]
        #expect(pairs.requiredBases == ["USD", "EUR"])
        #expect(pairs.groupedByBase["USD"]?.count == 3)
        #expect(pairs.groupedByBase["EUR"]?.count == 2)
    }

    @Test("orders pinned first, then by sort order")
    func ordering() {
        let pairs = [
            WatchPair(base: "USD", quote: "KES", sortOrder: 2),
            WatchPair(base: "USD", quote: "UGX", sortOrder: 1),
            WatchPair(base: "EUR", quote: "NPR", sortOrder: 3, isPinned: true),
        ]
        let ordered = pairs.displayOrdered
        #expect(ordered.first?.quote == "NPR")      // pinned wins over sort order
        #expect(ordered[1].quote == "UGX")
        #expect(ordered[2].quote == "KES")
    }
}

@Suite("Rates and series")
struct RateTests {

    private func series(_ values: [Double], startingDaysAgo: Int = 10) -> RateSeries {
        let now = Date()
        let points = values.enumerated().map { index, value in
            RatePoint(date: now.addingTimeInterval(TimeInterval(-(startingDaysAgo - index) * 86400)),
                      value: value)
        }
        return RateSeries(base: "USD", quote: "UGX", points: points,
                          providerID: "test", authority: .aggregate)
    }

    @Test("converts an amount")
    func converts() {
        let rate = Rate(base: "USD", quote: "UGX", value: 3664.44, date: Date(),
                        providerID: "test", authority: .aggregate)
        #expect(rate.convert(100) == 366444.0)
    }

    /// Reference rates only publish on business days, so a Monday rate dated Friday is
    /// normal — flagging it as stale would cry wolf every week.
    @Test("tolerates weekend-aged rates but flags genuinely old ones")
    func staleness() {
        let now = Date()
        let friday = Rate(base: "USD", quote: "EUR", value: 0.9,
                          date: now.addingTimeInterval(-2 * 86400),
                          providerID: "test", authority: .institutional)
        let ancient = Rate(base: "USD", quote: "EUR", value: 0.9,
                           date: now.addingTimeInterval(-10 * 86400),
                           providerID: "test", authority: .institutional)
        #expect(!friday.isStale(asOf: now))
        #expect(ancient.isStale(asOf: now))
    }

    @Test("sorts points ascending regardless of input order")
    func sortsPoints() {
        let now = Date()
        let unsorted = RateSeries(
            base: "USD", quote: "UGX",
            points: [RatePoint(date: now, value: 3),
                     RatePoint(date: now.addingTimeInterval(-86400), value: 1),
                     RatePoint(date: now.addingTimeInterval(-43200), value: 2)],
            providerID: "test", authority: .aggregate)
        #expect(unsorted.values == [1, 2, 3])
    }

    @Test("computes total change")
    func totalChange() {
        let change = series([100, 105, 110]).totalChangePercent
        #expect(change != nil)
        #expect(abs(change! - 10.0) < 0.0001)
    }

    @Test("computes daily changes, one fewer than points")
    func dailyChanges() {
        let changes = series([100, 110, 121]).dailyChangesPercent
        #expect(changes.count == 2)
        #expect(abs(changes[0] - 10.0) < 0.0001)
        #expect(abs(changes[1] - 10.0) < 0.0001)
    }

    @Test("handles empty and single-point series without dividing by zero")
    func degenerateSeries() {
        let empty = RateSeries(base: "USD", quote: "UGX", points: [],
                               providerID: "t", authority: .aggregate)
        #expect(empty.isEmpty)
        #expect(empty.totalChangePercent == nil)
        #expect(empty.dailyChangesPercent.isEmpty)
        #expect(empty.density == nil)
        #expect(series([100]).totalChangePercent == nil)
    }

    /// Guards against a zero rate producing infinity rather than nil.
    @Test("does not produce infinity when a rate is zero")
    func zeroRate() {
        let change = series([0, 100]).totalChangePercent
        #expect(change == nil)
    }

    @Test("reports density so charts can warn about thin history")
    func density() {
        let daily = series(Array(repeating: 100.0, count: 11), startingDaysAgo: 10)
        #expect(daily.density != nil)
        #expect(daily.density! > 0.9)      // one point per day
    }
}
