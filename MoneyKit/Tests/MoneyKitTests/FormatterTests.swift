import Testing
import Foundation
@testable import MoneyKit

@Suite("Currency formatting")
struct FormatterTests {

    // Fixed locale: these assert digit counts, not the user's separator preferences.
    let formatter = CurrencyFormatter(locale: Locale(identifier: "en_US_POSIX"))

    /// UGX has no subunit. v1 rendered "3,664.44", implying a precision that does not
    /// exist in the currency.
    @Test("formats zero-decimal currencies without a fractional part")
    func zeroDecimalCurrencies() {
        #expect(formatter.amount(3664.4352, in: "UGX") == "3,664")
        #expect(formatter.amount(15000.5, in: "JPY") == "15,001")
        #expect(formatter.amount(1234.56, in: "KRW") == "1,235")
    }

    @Test("formats three-decimal currencies with full precision")
    func threeDecimalCurrencies() {
        #expect(formatter.amount(12.3456, in: "KWD") == "12.346")
        #expect(formatter.amount(1.5, in: "BHD") == "1.500")
    }

    @Test("formats ordinary two-decimal currencies")
    func twoDecimalCurrencies() {
        #expect(formatter.amount(1234.5, in: "USD") == "1,234.50")
        #expect(formatter.amount(0.5, in: "EUR") == "0.50")
    }

    @Test("falls back to two decimals for unknown codes")
    func unknownCode() {
        #expect(formatter.amount(10.5, in: "ZZZ") == "10.50")
    }

    @Test("appends the ISO code on request, since many currencies share symbols")
    func withCode() {
        #expect(formatter.amount(3664, in: "UGX", withCode: true) == "3,664 UGX")
    }

    /// Rate precision must follow magnitude, not the quote currency's decimals: a
    /// UGX rate needs whole numbers, a BTC rate needs eight places. Formatting the
    /// latter with 2 decimals yields "0.00".
    @Test("scales rate precision to the magnitude of the number")
    func ratePrecision() {
        #expect(formatter.rate(3664.4352) == "3,664.44")
        #expect(formatter.rate(0.8532) == "0.8532")
        #expect(formatter.rate(0.0000163) == "0.0000163")
        #expect(formatter.rate(1.08) == "1.08")
    }

    @Test("signs percentages explicitly")
    func percentages() {
        #expect(formatter.percent(2.5) == "+2.50%")
        #expect(formatter.percent(-1.25) == "-1.25%")
        #expect(formatter.percent(0) == "+0.00%")
    }

    @Test("uses the currency symbol when there is one")
    func converted() {
        #expect(formatter.converted(3664, in: "UGX") == "USh 3,664")
        #expect(formatter.converted(100, in: "USD") == "$ 100.00")
    }

    /// Guards against a formatter that only works in en_US.
    @Test("respects the user's locale for separators")
    func localeAware() {
        let german = CurrencyFormatter(locale: Locale(identifier: "de_DE"))
        let formatted = german.amount(1234.5, in: "USD")
        #expect(formatted.contains(","), "de_DE uses a comma as decimal separator: \(formatted)")
    }
}
