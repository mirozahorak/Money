import Foundation
import Testing
@testable import MoneyKit

@Suite("Release data integrity")
struct ReleaseIntegrityTests {
    @Test("invalid provider dates cannot be normalized into a plausible observation")
    func strictDates() {
        for value in ["2026-02-31", "2026-13-01", "2026-10-24junk", "bad"] {
            #expect(RateDate.date(from: value) == nil)
        }
        #expect(RateDate.date(from: "2026-10-24") != nil)
        #expect(RateDate.display(RateDate.date(from: "2026-10-24")!, locale: Locale(identifier: "en_US")) == "Oct 24, 2026")
    }

    @Test("invalid conversions are unavailable and tiny positive rates remain visible")
    func numericFormatting() {
        let formatter = CurrencyFormatter(locale: Locale(identifier: "en_US"))
        #expect(formatter.amount(.infinity, in: "USD") == "—")
        #expect(formatter.rate(.nan) == "—")
        #expect(formatter.percent(.infinity) == "—")
        #expect(formatter.rate(0.0000000001) != "0")
        let slovak = CurrencyFormatter(locale: Locale(identifier: "sk_SK"))
        #expect(slovak.amount(1234.56, in: "EUR").contains(",56"))
        #expect(slovak.amount(12.345, in: "KWD").contains(",345"))
    }

    @Test("widget rejects invalid saved rates and preserves distinct history provenance")
    func widgetIntegrity() throws {
        let name = "money-integrity-tests-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let bad = WidgetRateSnapshot(base: "USD", quote: "EUR", value: -1,
                                     rateDate: Date(), source: "invalid", points: [])
        try WidgetSnapshotStore.write(WidgetSnapshot(checkedAt: Date(), amount: 100, rates: [bad]), defaults: defaults)
        #expect(WidgetSnapshotStore.read(defaults: defaults) == nil)
        let good = WidgetRateSnapshot(base: "USD", quote: "EUR", value: 0.9,
            rateDate: Date(), source: "exchangerate-api.com", points: [], historySource: "frankfurter.app")
        try WidgetSnapshotStore.write(WidgetSnapshot(checkedAt: Date(), amount: 100, rates: [good]), defaults: defaults)
        #expect(WidgetSnapshotStore.read(defaults: defaults)?.rates.first?.historySource == "frankfurter.app")
    }
}
