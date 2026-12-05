import Testing
import Foundation
@testable import MoneyKit

/// The catalog is generated data, so these tests guard the properties the generator is
/// supposed to guarantee — the ones that would silently produce wrong money on screen.
@Suite("Currency catalog")
struct CatalogTests {

    let catalog = CurrencyCatalog.shared

    @Test("loads and is substantially wider than v1's 62 currencies")
    func loads() {
        #expect(catalog.currencies.count > 150)
        #expect(catalog.selectable.count > 140)
    }

    /// The whole reason the product exists. v1 shipped with a default provider that
    /// could not price any of these.
    @Test("covers the long-tail currencies the app exists for",
          arguments: ["UGX", "KES", "CDF", "NPR", "SSP", "MGA", "LAK", "SRD", "TZS", "RWF"])
    func coversLongTail(code: String) {
        let currency = catalog.currency(for: code)
        #expect(currency != nil, "\(code) missing from catalog")
        #expect(currency?.kind == .fiat)
        #expect(currency?.status != .deprecated)
    }

    /// Wrong decimals render "USh 3,664.44" for a currency with no subunit, or hide
    /// real precision on KWD. This is the bug v1 shipped by assuming 2 everywhere.
    @Test("uses correct ISO 4217 minor units",
          arguments: [("UGX", 0), ("JPY", 0), ("KRW", 0), ("VND", 0), ("RWF", 0), ("CLP", 0),
                      ("KWD", 3), ("BHD", 3), ("JOD", 3), ("OMR", 3), ("TND", 3),
                      ("USD", 2), ("EUR", 2), ("KES", 2)])
    func decimals(code: String, expected: Int) {
        #expect(catalog.currency(for: code)?.decimals == expected,
                "\(code) should have \(expected) decimals")
    }

    @Test("marks redenominated codes deprecated and points at their replacement",
          arguments: [("ZWL", "ZWG"), ("SLL", "SLE"), ("VEF", "VES"), ("MRO", "MRU")])
    func deprecated(code: String, replacement: String) {
        let currency = catalog.currency(for: code)
        #expect(currency?.status == .deprecated)
        #expect(currency?.replacedBy == replacement)
    }

    @Test("hides deprecated codes from the default picker")
    func deprecatedHidden() {
        #expect(!catalog.selectable.contains { $0.code == "ZWL" })
        #expect(catalog.selectable.contains { $0.code == "ZWG" })
    }

    /// A currency whose quoted rate is nowhere near obtainable should say so, since
    /// users of this app may act on it.
    @Test("flags restricted currencies with a caveat",
          arguments: ["IRR", "LBP", "VES", "ARS", "SSP"])
    func restricted(code: String) {
        let currency = catalog.currency(for: code)
        #expect(currency?.status == .restricted)
        #expect(currency?.caveat?.isEmpty == false, "\(code) restricted but has no caveat")
    }

    @Test("excludes crypto, and keeps metals out of the default picker")
    func noCrypto() {
        #expect(catalog.currency(for: "BTC") == nil)
        #expect(catalog.currency(for: "ETH") == nil)
        #expect(!catalog.selectable.contains { $0.kind == .metal })
    }

    @Test("has no duplicate codes")
    func noDuplicates() {
        let codes = catalog.currencies.map(\.code)
        #expect(Set(codes).count == codes.count)
    }

    @Test("every code is a well-formed 3-letter uppercase ISO code")
    func wellFormedCodes() {
        for currency in catalog.currencies {
            #expect(currency.code.count == 3, "\(currency.code) is not 3 characters")
            #expect(currency.code == currency.code.uppercased())
            #expect(!currency.name.isEmpty)
            #expect(!currency.country.isEmpty)
            #expect((0...4).contains(currency.decimals))
        }
    }

    @Test("search finds currencies by code, name, and country")
    func search() {
        #expect(catalog.search("UGX").contains { $0.code == "UGX" })
        #expect(catalog.search("Uganda").contains { $0.code == "UGX" })
        #expect(catalog.search("shilling").contains { $0.code == "UGX" })
        #expect(catalog.search("kenya").contains { $0.code == "KES" })   // case-insensitive
    }

    @Test("deprecated codes are findable only when explicitly requested")
    func searchDeprecated() {
        #expect(catalog.search("ZWL").isEmpty)
        #expect(catalog.search("ZWL", includeDeprecated: true).contains { $0.code == "ZWL" })
    }

    @Test("groups every continent, and puts currencies in the right one")
    func grouping() {
        let groups = Dictionary(uniqueKeysWithValues: catalog.groupedByContinent())
        #expect(groups[.africa]?.contains { $0.code == "UGX" } == true)
        #expect(groups[.asia]?.contains { $0.code == "NPR" } == true)
        #expect(groups[.europe]?.contains { $0.code == "EUR" } == true)
        #expect(groups[.southAmerica]?.contains { $0.code == "BRL" } == true)
        #expect(groups[.oceania]?.contains { $0.code == "FJD" } == true)
    }
}
