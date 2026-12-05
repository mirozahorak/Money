import Foundation

/// The community feed `@fawazahmed0/currency-api`, served from the jsDelivr CDN.
///
/// It carries ~340 entries including long-tail currencies no institutional source
/// publishes (UGX, CDF, SSP, NPR, MGA…) and needs no API key. The app does not use it
/// automatically: `CommunityRates` loads it on request, at most once a day, with a fixed
/// small request budget, because it is a volunteer project on a shared CDN.
///
/// History works by pinning a date in the package version:
/// ```
/// @latest/v1/currencies/usd.json        → today
/// @2026-07-01/v1/currencies/usd.json    → that day
/// ```
/// One mechanism for both, which is why a single provider can serve charts for
/// currencies no institutional source publishes.
///
/// **Known limits** (measured, see `docs/PROVIDERS.md`):
/// - History reaches back roughly two years; older dates 404.
/// - Community-maintained, so no SLA — never rely on it alone.
/// - The raw catalog mixes deprecated codes with current ones, which is why
///   `CurrencyCatalog` curates rather than exposing this list directly.
public struct JSDelivrProvider: RateProvider {
    public let id = "jsdelivr.currency-api"
    public let displayName = "Currency API (jsDelivr)"

    public let capabilities = ProviderCapabilities(
        supportsHistorical: true,
        supportsArbitraryBase: true,
        // ~2 years, measured: 2025-01-02 resolves, 2023-01-03 does not.
        historicalDepth: 60 * 60 * 24 * 730,
        authority: .aggregate,
        requiresAPIKey: false
    )

    /// Empty means "not enumerated ahead of time" — this source prices essentially
    /// everything, so `canPrice` treats it permissively rather than gating on a list
    /// that would need constant maintenance.
    public let supportedCurrencies: Set<String> = []

    private let session: URLSession
    private let host: String

    public init(session: URLSession = .shared,
                host: String = "https://cdn.jsdelivr.net") {
        self.session = session
        self.host = host
    }

    /// Fetches every quote available for `base` in a single request.
    public func fetchLatest(base: String) async throws -> [Rate] {
        try await fetch(base: base, version: "latest")
    }

    /// Fetches every quote for `base` as published on `day` (one request).
    /// Used by `CommunityRates` to serve all rare currencies from a single file.
    public func fetchSnapshot(base: String, on day: Date) async throws -> [Rate] {
        try await fetch(base: base, version: RateDate.string(from: day))
    }

    public func fetchHistorical(
        base: String,
        quote: String,
        from: Date,
        to: Date
    ) async throws -> RateSeries {
        let days = RateDate.days(from: from, to: to)
        let baseLower = base.lowercased()
        let quoteLower = quote.lowercased()

        // One request per day, bounded concurrency. A 90-day chart is 90 small CDN
        // reads; going wider mostly buys throttling, and individual days are allowed
        // to fail because weekends and gaps are normal rather than exceptional.
        let points = await withTaskGroup(of: RatePoint?.self) { group -> [RatePoint] in
            let maxConcurrent = 8
            var iterator = days.makeIterator()
            var inFlight = 0

            func addNext() {
                guard !Task.isCancelled else { return }
                guard let day = iterator.next() else { return }
                inFlight += 1
                group.addTask {
                    try? await self.point(baseLower: baseLower, quoteLower: quoteLower, day: day)
                }
            }

            for _ in 0..<maxConcurrent { addNext() }

            var collected: [RatePoint] = []
            while inFlight > 0, let result = await group.next() {
                inFlight -= 1
                if let result { collected.append(result) }
                addNext()
            }
            return collected
        }

        try Task.checkCancellation()
        guard !points.isEmpty else { throw RateProviderError.historicalUnavailable }

        return RateSeries(
            base: base, quote: quote, points: points,
            providerID: id, authority: capabilities.authority
        )
    }

    // MARK: - Internals

    private func point(baseLower: String, quoteLower: String, day: Date) async throws -> RatePoint? {
        let rates = try await fetchRaw(base: baseLower, version: RateDate.string(from: day))
        guard let value = rates.rates[quoteLower] else { return nil }
        return RatePoint(date: rates.date ?? day, value: value)
    }

    private func fetch(base: String, version: String) async throws -> [Rate] {
        let raw = try await fetchRaw(base: base.lowercased(), version: version)
        let date = raw.date ?? Date()
        return raw.rates.map { code, value in
            Rate(base: base, quote: code.uppercased(), value: value,
                 date: date, providerID: id, authority: capabilities.authority)
        }
    }

    private struct RawResponse {
        let date: Date?
        let rates: [String: Double]
    }

    private func fetchRaw(base: String, version: String) async throws -> RawResponse {
        let urlString = "\(host)/npm/@fawazahmed0/currency-api@\(version)/v1/currencies/\(base).json"
        do { return try await fetchRaw(base: base, urlString: urlString) }
        catch {
            if Task.isCancelled { throw CancellationError() }
            guard host == "https://cdn.jsdelivr.net" else { throw error }
            return try await fetchRaw(base: base,
                urlString: "https://\(version).currency-api.pages.dev/v1/currencies/\(base).json")
        }
    }

    private func fetchRaw(base: String, urlString: String) async throws -> RawResponse {
        try Task.checkCancellation()
        guard let url = URL(string: urlString) else { throw RateProviderError.invalidURL }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(from: url)
        } catch {
            throw RateProviderError.network(error.localizedDescription)
        }

        if let http = response as? HTTPURLResponse {
            switch http.statusCode {
            case 200...299: break
            case 404: throw RateProviderError.historicalUnavailable
            case 429: throw RateProviderError.rateLimited
            default: throw RateProviderError.network("HTTP \(http.statusCode)")
            }
        }

        // Shape: {"date":"2026-07-01","usd":{"eur":0.85,"ugx":3664.4}}
        // The rates live under a key named after the base currency, so it can't be
        // decoded into a fixed struct.
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw RateProviderError.decoding("response was not a JSON object")
        }

        guard let date = (object["date"] as? String).flatMap(RateDate.date(from:)) else {
            throw RateProviderError.decoding("missing observation date")
        }

        guard let table = object[base] as? [String: Any] else {
            throw RateProviderError.decoding("no rate table under key '\(base)'")
        }

        var rates: [String: Double] = [:]
        rates.reserveCapacity(table.count)
        for (code, value) in table {
            // Codes carrying separators are indices and composites rather than
            // currencies; the catalog wouldn't recognise them anyway.
            guard !code.contains("_"), !code.contains("-") else { continue }
            if let double = value as? Double, double.isFinite, double > 0 {
                rates[code] = double
            } else if let number = value as? NSNumber, number.doubleValue.isFinite, number.doubleValue > 0 {
                rates[code] = number.doubleValue
            }
        }

        guard !rates.isEmpty else {
            throw RateProviderError.decoding("rate table was empty")
        }

        return RawResponse(date: date, rates: rates)
    }
}
