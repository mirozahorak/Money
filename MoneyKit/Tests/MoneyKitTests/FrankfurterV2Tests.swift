import Testing
import Foundation
@testable import MoneyKit

@Suite("Frankfurter v2")
struct FrankfurterV2Tests {
    @Test("preserves separate observation dates and prices long-tail currencies")
    func latest() async throws {
        let body = Data("""
        [{"date":"2026-10-23","base":"USD","quote":"CDF","rate":2292.61},
         {"date":"2026-10-24","base":"USD","quote":"UGX","rate":4251.33},
         {"date":"2026-10-25","base":"USD","quote":"NPR","rate":151.65}]
        """.utf8)
        let provider = FrankfurterV2Provider(session: StubURLProtocol.session(), host: StubURLProtocol.register(200, body))
        let rates = try await provider.fetchLatest(base: "usd")
        #expect(rates.count == 3)
        #expect(rates.first { $0.quote == "CDF" }?.value == 2292.61)
        #expect(rates.first { $0.quote == "UGX" }?.date == RateDate.date(from: "2026-10-24"))
        #expect(rates.first { $0.quote == "NPR" }?.date == RateDate.date(from: "2026-10-25"))
        #expect(rates.allSatisfy { $0.authority == .aggregate })
    }

    @Test("history sorts real dated observations and filters unrelated pairs")
    func history() async throws {
        let body = Data("""
        [{"date":"2026-10-24","base":"USD","quote":"UGX","rate":4251.33},
         {"date":"2026-10-20","base":"USD","quote":"EUR","rate":0.89},
         {"date":"2026-10-20","base":"USD","quote":"UGX","rate":4200}]
        """.utf8)
        let host = StubURLProtocol.register(200, body)
        let provider = FrankfurterV2Provider(session: StubURLProtocol.session(), host: host)
        let series = try await provider.fetchHistorical(base: "USD", quote: "UGX",
            from: RateDate.date(from: "2026-10-20")!, to: RateDate.date(from: "2026-10-24")!)
        #expect(series.count == 2)
        #expect(series.first?.value == 4200)
        #expect(series.last?.value == 4251.33)
        let request = try #require(StubURLProtocol.lastURL(for: host))
        let query = URLComponents(url: request, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(query.contains(URLQueryItem(name: "base", value: "USD")))
        #expect(query.contains(URLQueryItem(name: "quotes", value: "UGX")))
        #expect(query.contains(URLQueryItem(name: "from", value: "2026-10-20")))
        #expect(query.contains(URLQueryItem(name: "to", value: "2026-10-24")))
    }

    @Test("empty and invalid responses cannot become a fabricated chart")
    func noHistory() async {
        for body in ["[]", "[{\"date\":\"bad\",\"base\":\"USD\",\"quote\":\"UGX\",\"rate\":2}]",
                     "[{\"date\":\"2026-10-24\",\"base\":\"USD\",\"quote\":\"UGX\",\"rate\":-2}]"] {
            let provider = FrankfurterV2Provider(session: StubURLProtocol.session(), host: StubURLProtocol.register(200, Data(body.utf8)))
            await #expect(throws: RateProviderError.historicalUnavailable) {
                try await provider.fetchHistorical(base: "USD", quote: "UGX", from: Date(), to: Date())
            }
        }
    }

    @Test("rate limits remain errors")
    func rateLimited() async {
        let provider = FrankfurterV2Provider(session: StubURLProtocol.session(), host: StubURLProtocol.register(429, Data()))
        await #expect(throws: RateProviderError.rateLimited) { try await provider.fetchLatest(base: "USD") }
    }
}

@Suite("Widget snapshots")
struct WidgetSnapshotTests {
    @Test("round trip keeps watchlist order, source, observation dates, amount and history")
    func roundTrip() throws {
        let name = "money-tests-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let date = RateDate.date(from: "2026-10-24")!
        let rates = [WidgetRateSnapshot(base: "USD", quote: "UGX", value: 4251.33,
            rateDate: date, source: "frankfurter.v2", points: [RatePoint(date: date, value: 4251.33)]),
            WidgetRateSnapshot(base: "USD", quote: "CDF", value: nil, rateDate: nil, source: nil, points: [])]
        let snapshot = WidgetSnapshot(checkedAt: date, amount: 100, rates: rates)
        try WidgetSnapshotStore.write(snapshot, defaults: defaults)
        #expect(WidgetSnapshotStore.read(defaults: defaults) == snapshot)
        #expect(WidgetSnapshotStore.read(defaults: defaults)?.rates.map(\.quote) == ["UGX", "CDF"])
    }

    @Test("missing or corrupt snapshots are an honest empty state")
    func missing() throws {
        let name = "money-tests-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(WidgetSnapshotStore.read(defaults: defaults) == nil)
        defaults.set(Data("broken".utf8), forKey: "money.widget.snapshot.v1")
        #expect(WidgetSnapshotStore.read(defaults: defaults) == nil)
    }
}
