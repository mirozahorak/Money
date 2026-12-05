import Foundation
import Testing
@testable import MoneyKit

@Suite("Regional default watchlist")
struct DefaultWatchlistTests {
    private let available = Set(CurrencyCatalog.shared.selectable.map(\.code))

    @Test("a Slovak user gets the majors and Central European neighbours, never their own euro")
    func slovakia() {
        let list = DefaultWatchlist.suggested(region: "SK", excluding: ["EUR"], available: available)
        #expect(list == ["USD", "GBP", "CZK", "PLN", "HUF"])
    }

    @Test("a US user gets the euro, the pound and North American neighbours")
    func unitedStates() {
        #expect(DefaultWatchlist.suggested(region: "us", excluding: ["USD"], available: available)
                == ["EUR", "GBP", "CAD", "MXN", "JPY"])
    }

    @Test("an unknown region falls back to the global list, without the base currency")
    func unknownRegion() {
        let list = DefaultWatchlist.suggested(region: nil, excluding: ["USD"], available: available)
        #expect(list == ["EUR", "GBP", "JPY", "CHF", "CNY"])
        #expect(!DefaultWatchlist.suggested(region: "ZZ", excluding: ["USD", "EUR"], available: available).contains("USD"))
    }

    @Test("every suggested code exists in the catalogue and the list has no duplicates")
    func everyRegionIsValid() {
        for region in DefaultWatchlist.neighbours.keys {
            let list = DefaultWatchlist.suggested(region: region, excluding: [], available: available)
            #expect(list.count == 5, "region \(region)")
            #expect(Set(list).count == list.count, "region \(region)")
            #expect(list.allSatisfy(available.contains), "region \(region)")
        }
        for codes in DefaultWatchlist.neighbours.values {
            #expect(codes.allSatisfy(available.contains), "unknown code in \(codes)")
        }
    }
}

@Suite("Widget deep link")
struct MoneyDeepLinkTests {
    @Test("a pair round-trips through its URL")
    func roundTrip() throws {
        let url = try #require(MoneyDeepLink.pairURL(base: "usd", quote: "UGX"))
        #expect(url.absoluteString == "sk-misia-money://pair/USD-UGX")
        let pair = try #require(MoneyDeepLink.pair(from: url))
        #expect(pair.base == "USD" && pair.quote == "UGX")
    }

    @Test("malformed or foreign links are ignored")
    func rejectsOthers() {
        for text in ["https://pair/USD-UGX", "sk-misia-money://settings/USD-UGX", "sk-misia-money://pair/USD",
                     "sk-misia-money://pair/USD-UG1", "sk-misia-money://pair/USDX-UGX", "sk-misia-money://pair/USD-EUR-GBP"] {
            #expect(MoneyDeepLink.pair(from: URL(string: text)!) == nil, "\(text)")
        }
        #expect(MoneyDeepLink.pairURL(base: "US", quote: "EUR") == nil)
    }
}
