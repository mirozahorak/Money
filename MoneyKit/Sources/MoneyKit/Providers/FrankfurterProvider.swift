import Foundation

/// ECB reference rates, via Frankfurter.
///
/// The authority tier. It covers only ~29 currencies — and **none of UGX, KES, CDF or
/// NPR**, which is precisely why v1 shipped unable to price the currencies it was built
/// for, having made this the default. It must never be the default here.
///
/// What it is good for: those 29 are official ECB reference rates with history back to
/// 1999, so for majors it is both more citable and deeper than the breadth provider.
/// `ProviderSelector` prefers it where it applies and falls back everywhere else.
///
/// Note the host: `api.frankfurter.app` now 301-redirects to `api.frankfurter.dev/v1`.
public struct FrankfurterProvider: RateProvider {
    public let id = "frankfurter.dev"
    public let displayName = "Frankfurter (ECB)"

    public let capabilities = ProviderCapabilities(
        supportsHistorical: true,
        supportsArbitraryBase: true,
        historicalDepth: 60 * 60 * 24 * 365 * 25,   // to 1999
        authority: .institutional,
        requiresAPIKey: false
    )

    /// ECB's published set. Hardcoded rather than discovered because it changes rarely
    /// and callers need to know *before* fetching whether to route here — that routing
    /// decision is the whole point of this provider existing alongside the other.
    public let supportedCurrencies: Set<String> = [
        "EUR", "USD", "JPY", "BGN", "CZK", "DKK", "GBP", "HUF", "PLN", "RON", "SEK",
        "CHF", "ISK", "NOK", "TRY", "AUD", "BRL", "CAD", "CNY", "HKD", "IDR", "ILS",
        "INR", "KRW", "MXN", "MYR", "NZD", "PHP", "SGD", "THB", "ZAR",
    ]

    private let session: URLSession
    private let host: String

    public init(session: URLSession = .shared,
                host: String = "https://api.frankfurter.dev/v1") {
        self.session = session
        self.host = host
    }

    public func fetchLatest(base: String) async throws -> [Rate] {
        let base = base.uppercased()
        guard supportedCurrencies.contains(base) else {
            throw RateProviderError.unsupportedCurrency(base)
        }
        guard let url = URL(string: "\(host)/latest?base=\(base)") else {
            throw RateProviderError.invalidURL
        }

        let response: LatestResponse = try await get(url)
        let date = RateDate.date(from: response.date) ?? Date()
        return response.rates.map { code, value in
            Rate(base: base, quote: code, value: value, date: date,
                 providerID: id, authority: capabilities.authority)
        }
    }

    public func fetchHistorical(
        base: String,
        quote: String,
        from: Date,
        to: Date
    ) async throws -> RateSeries {
        let base = base.uppercased(), quote = quote.uppercased()
        guard supportedCurrencies.contains(base), supportedCurrencies.contains(quote) else {
            throw RateProviderError.unsupportedCurrency("\(base)/\(quote)")
        }

        // A true time-series endpoint: one request for the whole range, unlike the
        // day-at-a-time walk the CDN provider requires.
        let path = "\(RateDate.string(from: from))..\(RateDate.string(from: to))"
        guard let url = URL(string: "\(host)/\(path)?base=\(base)&symbols=\(quote)") else {
            throw RateProviderError.invalidURL
        }

        let response: TimeSeriesResponse = try await get(url)
        let points = response.rates.compactMap { dateString, table -> RatePoint? in
            guard let date = RateDate.date(from: dateString),
                  let value = table[quote] else { return nil }
            return RatePoint(date: date, value: value)
        }

        guard !points.isEmpty else { throw RateProviderError.historicalUnavailable }
        return RateSeries(base: base, quote: quote, points: points,
                          providerID: id, authority: capabilities.authority)
    }

    // MARK: - Internals

    private struct LatestResponse: Decodable {
        let base: String
        let date: String
        let rates: [String: Double]
    }

    private struct TimeSeriesResponse: Decodable {
        let base: String
        let rates: [String: [String: Double]]
    }

    private func get<T: Decodable>(_ url: URL) async throws -> T {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(from: url)
        } catch {
            throw RateProviderError.network(error.localizedDescription)
        }

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            if http.statusCode == 429 { throw RateProviderError.rateLimited }
            throw RateProviderError.network("HTTP \(http.statusCode)")
        }

        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw RateProviderError.decoding(String(describing: error))
        }
    }
}
