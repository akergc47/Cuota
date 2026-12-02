import Foundation

/// Tipos de cambio del día desde servicios públicos y gratuitos (sin llave ni cuenta).
/// Solo se envía la petición de tasas; ningún dato tuyo sale del teléfono.
enum ExchangeRateService {
    private struct OpenERResponse: Decodable {
        let result: String?
        let rates: [String: Double]?
    }

    private struct FrankfurterResponse: Decodable {
        let rates: [String: Double]?
    }

    static func fetchBest() async throws -> ExchangeRates {
        do {
            return try await fetchOpenER()
        } catch {
            return try await fetchFrankfurter()
        }
    }

    private static func get(_ urlString: String) async throws -> Data {
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.timeoutInterval = 15
        req.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return data
    }

    private static func fetchOpenER() async throws -> ExchangeRates {
        let data = try await get("https://open.er-api.com/v6/latest/USD")
        let decoded = try JSONDecoder().decode(OpenERResponse.self, from: data)
        guard let rates = decoded.rates, !rates.isEmpty else { throw URLError(.cannotParseResponse) }
        var out = ExchangeRates()
        out.rates = rates
        out.rates["USD"] = 1
        out.updated = Date()
        return out
    }

    private static func fetchFrankfurter() async throws -> ExchangeRates {
        let data = try await get("https://api.frankfurter.app/latest?from=USD")
        let decoded = try JSONDecoder().decode(FrankfurterResponse.self, from: data)
        guard let rates = decoded.rates, !rates.isEmpty else { throw URLError(.cannotParseResponse) }
        var out = ExchangeRates()
        out.rates = rates
        out.rates["USD"] = 1
        out.updated = Date()
        return out
    }
}
