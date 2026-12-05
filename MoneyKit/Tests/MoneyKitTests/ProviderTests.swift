import Testing
import Foundation
@testable import MoneyKit

/// Serves canned responses so parsing is tested against fixed bytes rather than the
/// live internet. Provider JSON shapes are exactly where silent breakage happens when
/// an upstream changes format, and a networked test would be too flaky to trust.
///
/// Registrations are keyed by a **unique host per test**. Swift Testing runs suites in
/// parallel, so a single shared response table gets clobbered mid-flight — which is
/// exactly what happened on the first run: Frankfurter tests 404'd because a JSDelivr
/// test had already reset the table. Per-test hosts remove the shared mutable state
/// instead of papering over it with `.serialized`.
final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var responses: [String: (Int, Data)] = [:]

    nonisolated(unsafe) private static var requests: [String: URL] = [:]

    nonisolated(unsafe) private static var handlers: [String: @Sendable (URL) -> (Int, Data)] = [:]
    nonisolated(unsafe) private static var counts: [String: Int] = [:]

    static func lastURL(for host: String) -> URL? { lock.withLock { requests[host] } }

    /// Number of requests sent to a host from `register` or `register(handler:)`.
    static func requestCount(for host: String) -> Int { lock.withLock { counts[host] ?? 0 } }

    /// Registers a handler that answers each URL under a new unique host.
    static func register(handler: @escaping @Sendable (URL) -> (Int, Data)) -> String {
        let host = "https://stub-\(UUID().uuidString).test"
        lock.withLock { handlers[host] = handler }
        return host
    }

    /// Registers a response and returns a host unique to this registration.
    static func register(_ status: Int = 200, _ body: Data) -> String {
        let host = "https://stub-\(UUID().uuidString).test"
        lock.withLock { responses[host] = (status, body) }
        return host
    }

    /// A host that is reachable but has nothing registered, so requests 404.
    static func emptyHost() -> String { "https://stub-\(UUID().uuidString).test" }

    private static func response(for url: URL) -> (Int, Data)? {
        let string = url.absoluteString
        let handler = lock.withLock { () -> (@Sendable (URL) -> (Int, Data))? in
            if let host = handlers.keys.first(where: { string.hasPrefix($0) }) {
                counts[host, default: 0] += 1
                return handlers[host]
            }
            return nil
        }
        if let handler { return handler(url) }
        return lock.withLock {
            guard let entry = responses.first(where: { string.hasPrefix($0.key) }) else { return nil }
            counts[entry.key, default: 0] += 1
            return entry.value
        }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url?.absoluteString ?? ""
        if let requestURL = request.url {
            Self.lock.withLock {
                if let host = Self.responses.keys.first(where: { url.hasPrefix($0) }) {
                    Self.requests[host] = requestURL
                }
            }
        }

        if let requestURL = request.url, let (status, data) = Self.response(for: requestURL) {
            let response = HTTPURLResponse(url: request.url!, statusCode: status,
                                           httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
        } else {
            let response = HTTPURLResponse(url: request.url!, statusCode: 404,
                                           httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    static func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: config)
    }
}

@Suite("JSDelivr provider")
struct JSDelivrProviderTests {

    /// Real response shape: rates nested under a key named after the base currency,
    /// which is why it cannot be decoded into a fixed Codable struct.
    static let body = Data("""
    {"date":"2026-07-01","usd":{"eur":0.8532,"ugx":3664.4352383,"kes":129.48102398,
     "npr":151.6176585,"btc":1.6918209e-05,"eur_usd":1.17}}
    """.utf8)

    private func provider(_ body: Data = body) -> JSDelivrProvider {
        JSDelivrProvider(session: StubURLProtocol.session(),
                         host: StubURLProtocol.register(200, body))
    }

    @Test("parses the base-keyed response shape")
    func parsesLatest() async throws {
        let rates = try await provider().fetchLatest(base: "USD")
        let byQuote = Dictionary(uniqueKeysWithValues: rates.map { ($0.quote, $0) })

        #expect(byQuote["UGX"]?.value == 3664.4352383)
        #expect(byQuote["KES"]?.value == 129.48102398)
        #expect(byQuote["EUR"]?.value == 0.8532)
        #expect(byQuote["UGX"]?.base == "USD")
        #expect(byQuote["UGX"]?.authority == .aggregate)
    }

    @Test("parses the rate date rather than defaulting to now")
    func parsesDate() async throws {
        let rates = try await provider().fetchLatest(base: "USD")
        #expect(RateDate.string(from: rates[0].date) == "2026-07-01")
    }

    /// Upstream mixes in composite pair keys like `eur_usd`, which are not currencies.
    ///
    /// Note what is *not* filtered here: `btc` passes through. Deciding that Bitcoin
    /// isn't a fiat currency is curation, and curation belongs to `CurrencyCatalog` —
    /// the provider's job is faithful transport. Filtering by shape at this layer would
    /// also be wrong, since `btc` is indistinguishable from `ugx` by shape alone.
    @Test("drops composite keys but leaves curation to the catalog")
    func dropsCompositeKeys() async throws {
        let rates = try await provider().fetchLatest(base: "USD")
        #expect(!rates.contains { $0.quote.contains("_") })
        #expect(rates.contains { $0.quote == "BTC" })
        #expect(CurrencyCatalog.shared.currency(for: "BTC") == nil)
    }

    @Test("maps 404 to historicalUnavailable so callers can fall back")
    func missingDate() async throws {
        let provider = JSDelivrProvider(session: StubURLProtocol.session(),
                                        host: StubURLProtocol.emptyHost())
        await #expect(throws: RateProviderError.historicalUnavailable) {
            _ = try await provider.fetchLatest(base: "USD")
        }
    }

    @Test("rejects a response with no rate table")
    func malformed() async throws {
        let provider = provider(Data(#"{"date":"2026-07-01"}"#.utf8))
        await #expect(throws: (any Error).self) {
            _ = try await provider.fetchLatest(base: "USD")
        }
    }
}

@Suite("Frankfurter provider")
struct FrankfurterProviderTests {

    private func provider(_ body: Data) -> FrankfurterProvider {
        FrankfurterProvider(session: StubURLProtocol.session(),
                            host: StubURLProtocol.register(200, body))
    }

    @Test("parses ECB latest rates")
    func parsesLatest() async throws {
        let provider = provider(Data("""
        {"amount":1.0,"base":"USD","date":"2026-08-06","rates":{"EUR":0.8532,"GBP":0.7421}}
        """.utf8))

        let rates = try await provider.fetchLatest(base: "USD")
        #expect(rates.count == 2)
        #expect(rates.allSatisfy { $0.authority == .institutional })
    }

    @Test("parses a time series into an ordered set of points")
    func parsesHistory() async throws {
        let provider = provider(Data("""
        {"amount":1.0,"base":"USD","rates":{
          "2026-07-01":{"EUR":0.85},"2026-07-03":{"EUR":0.87},"2026-07-02":{"EUR":0.86}}}
        """.utf8))

        let series = try await provider.fetchHistorical(
            base: "USD", quote: "EUR",
            from: RateDate.date(from: "2026-07-01")!,
            to: RateDate.date(from: "2026-07-03")!)

        #expect(series.count == 3)
        #expect(series.values == [0.85, 0.86, 0.87])   // sorted despite unordered JSON
    }

    /// The v1 defect, encoded as a test: ECB does not publish these, so routing them
    /// here must fail loudly rather than return nothing and look like an empty result.
    @Test("refuses currencies the ECB does not publish",
          arguments: ["UGX", "KES", "CDF", "NPR"])
    func rejectsUnsupported(code: String) async throws {
        let provider = FrankfurterProvider(session: StubURLProtocol.session(),
                                           host: StubURLProtocol.emptyHost())
        #expect(!provider.canPrice(base: "USD", quote: code))
        await #expect(throws: RateProviderError.unsupportedCurrency(code)) {
            _ = try await provider.fetchLatest(base: code)
        }
    }
}

@Suite("Provider selection")
struct ProviderSelectorTests {

    let selector = ProviderSelector.standard()

    /// The core routing rule: official rates where they exist, breadth everywhere else.
    @Test("prefers the institutional source for currencies the ECB publishes")
    func prefersInstitutionalForMajors() {
        let ordered = selector.providersForLatest(base: "USD", quote: "EUR")
        #expect(ordered.first?.capabilities.authority == .institutional)
    }

    @Test("falls back to the breadth source for long-tail currencies")
    func usesBreadthForExotic() {
        let ordered = selector.providersForLatest(base: "USD", quote: "UGX")
        #expect(!ordered.isEmpty)
        #expect(ordered.allSatisfy { $0.capabilities.authority == .aggregate },
                "ECB cannot price UGX, so it must not appear")
    }

    /// Prevents asking a latest-only provider for charts.
    @Test("never routes history to a provider without it")
    func excludesNonHistoricalFromHistory() {
        let ordered = selector.providersForHistory(base: "USD", quote: "UGX")
        #expect(ordered.allSatisfy { $0.capabilities.supportsHistorical })
        #expect(!ordered.contains { $0.id == "open.er-api.com" })
    }

    @Test("picks the most authoritative rate when sources disagree")
    func bestRate() {
        let now = Date()
        let best = selector.bestRate(from: [
            Rate(base: "USD", quote: "EUR", value: 0.85, date: now,
                 providerID: "a", authority: .aggregate),
            Rate(base: "USD", quote: "EUR", value: 0.86, date: now,
                 providerID: "b", authority: .institutional),
        ])
        #expect(best?.providerID == "b")
    }
}
