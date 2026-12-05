import Testing
import Foundation
@testable import MoneyKit

@Suite("Community rates (opt-in, manual, once a day)")
struct CommunityRatesTests {
    /// Answers `…@<version>/v1/currencies/usd.json` with a file dated after the version.
    private static func feed(failLatest: Bool = false, missingDays: Set<String> = []) -> String {
        StubURLProtocol.register { url in
            let path = url.absoluteString
            guard let at = path.range(of: "currency-api@"),
                  let end = path.range(of: "/v1/", range: at.upperBound..<path.endIndex) else { return (404, Data()) }
            let version = String(path[at.upperBound..<end.lowerBound])
            if version == "latest" && failLatest { return (500, Data()) }
            if missingDays.contains(version) { return (404, Data()) }
            let date = version == "latest" ? "2026-12-05" : version
            let ugx = version == "latest" ? 3700.0 : 3600.0
            let body = #"{"date":"\#(date)","usd":{"eur":0.9,"ugx":\#(ugx),"cdf":2800.5,"gbp":0.78}}"#
            return (200, Data(body.utf8))
        }
    }

    private static let now = RateDate.date(from: "2026-12-05")!.addingTimeInterval(12 * 3600)

    @Test func keepsOnlyRequestedQuotesAndStaysInBudget() async throws {
        let host = Self.feed()
        let rates = CommunityRates(session: StubURLProtocol.session(), host: host)
        let result = try await rates.load(base: "USD", quotes: ["UGX", "CDF", "USD"], now: Self.now)

        #expect(Set(result.latest.keys) == ["UGX", "CDF"])
        #expect(result.latest["UGX"]?.value == 3700)
        #expect(result.latest["UGX"]?.providerID == CommunityRates.providerID)
        // Today plus one point per sampled day, oldest first.
        #expect(result.history["UGX"]?.count == CommunityRates.historyOffsets.count + 1)
        #expect(result.history["UGX"]?.first.map { RateDate.string(from: $0.date) } == "2025-12-05")
        #expect(result.history["UGX"]?.last?.value == 3700)
        // Two rare currencies cost the same as one: one file per day serves both.
        #expect(StubURLProtocol.requestCount(for: host) == CommunityRates.requestBudget)
        #expect(CommunityRates.requestBudget <= 10)
    }

    @Test func latestFailureThrowsAndSkipsHistory() async {
        let host = Self.feed(failLatest: true)
        let rates = CommunityRates(session: StubURLProtocol.session(), host: host)
        await #expect(throws: (any Error).self) {
            _ = try await rates.load(base: "USD", quotes: ["UGX"], now: Self.now)
        }
        #expect(StubURLProtocol.requestCount(for: host) == 1)
    }

    @Test func missingHistoryDaysAreSkipped() async throws {
        let host = Self.feed(missingDays: ["2026-11-28", "2026-06-08"])
        let rates = CommunityRates(session: StubURLProtocol.session(), host: host)
        let result = try await rates.load(base: "USD", quotes: ["UGX"], now: Self.now)
        #expect(result.history["UGX"]?.count == CommunityRates.historyOffsets.count - 1)
    }

    @Test func nothingRequestedMeansNoRequest() async throws {
        let host = Self.feed()
        let rates = CommunityRates(session: StubURLProtocol.session(), host: host)
        let result = try await rates.load(base: "USD", quotes: ["USD"], now: Self.now)
        #expect(result.latest.isEmpty)
        #expect(StubURLProtocol.requestCount(for: host) == 0)
    }

    @Test func quotesTheFeedLacksMakeNoHistoryRequests() async throws {
        let host = Self.feed()
        let rates = CommunityRates(session: StubURLProtocol.session(), host: host)
        let result = try await rates.load(base: "USD", quotes: ["XYZ"], now: Self.now)
        #expect(result.latest.isEmpty)
        #expect(StubURLProtocol.requestCount(for: host) == 1)
    }

    @Test func oncePerCalendarDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Bratislava")!
        let morning = calendar.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 8))!
        let evening = calendar.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 23, minute: 59))!
        let nextDay = calendar.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 0, minute: 1))!

        #expect(CommunityRates.canLoad(lastLoad: nil, now: morning, calendar: calendar))
        #expect(!CommunityRates.canLoad(lastLoad: morning, now: evening, calendar: calendar))
        #expect(CommunityRates.canLoad(lastLoad: evening, now: nextDay, calendar: calendar))
        #expect(CommunityRates.nextLoad(after: morning, calendar: calendar)
                == calendar.date(from: DateComponents(year: 2026, month: 12, day: 6)))
    }

    @Test func sampleDatesAreUTCDaysWithinAYear() {
        let days = CommunityRates.sampleDates(now: Self.now).map(RateDate.string(from:))
        #expect(days.first == "2026-11-28")
        #expect(days.last == "2025-12-05")
        #expect(days.count == CommunityRates.historyOffsets.count)
    }
}
