import Foundation

/// open.er-api.com — the latest-only fallback tier.
///
/// 166 currencies including the long tail, free and keyless, but the free tier has no
/// historical endpoint (measured: `/v6/history/...` returns 404). Its role is to keep
/// *current* rates working when the breadth provider is unreachable, accepting that
/// charts degrade rather than letting the whole app fail.
public struct OpenERAPIProvider: RateProvider {
    public let id = "open.er-api.com"
    public let displayName = "ExchangeRate-API (open)"

    public let capabilities = ProviderCapabilities(
        supportsHistorical: false,
        supportsArbitraryBase: true,
        historicalDepth: nil,
        authority: .aggregate,
        requiresAPIKey: false
    )

    public let supportedCurrencies: Set<String> = []

    private let session: URLSession
    private let host: String

    public init(session: URLSession = .shared,
                host: String = "https://open.er-api.com/v6") {
        self.session = session
        self.host = host
    }

    public func fetchLatest(base: String) async throws -> [Rate] {
        let base = base.uppercased()
        guard let url = URL(string: "\(host)/latest/\(base)") else {
            throw RateProviderError.invalidURL
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(from: url)
        } catch {
            throw RateProviderError.network(error.localizedDescription)
        }

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw RateProviderError.network("HTTP \(http.statusCode)")
        }

        let decoded: Response
        do {
            decoded = try JSONDecoder().decode(Response.self, from: data)
        } catch {
            throw RateProviderError.decoding(String(describing: error))
        }

        guard decoded.result == "success" else {
            throw RateProviderError.network("provider reported '\(decoded.result)'")
        }

        let date = decoded.time_last_update_unix.map { Date(timeIntervalSince1970: $0) } ?? Date()
        return decoded.rates.map { code, value in
            Rate(base: base, quote: code, value: value, date: date,
                 providerID: id, authority: capabilities.authority)
        }
    }

    public func fetchHistorical(
        base: String, quote: String, from: Date, to: Date
    ) async throws -> RateSeries {
        // Not available on the free tier; declared in `capabilities` so the selector
        // never routes history here in the first place.
        throw RateProviderError.historicalUnavailable
    }

    private struct Response: Decodable {
        let result: String
        let rates: [String: Double]
        let time_last_update_unix: TimeInterval?
    }
}
