import Foundation

/// Fetches the forecast. Open-Meteo gets nothing but a rough position: rounded to about five kilometres, so that it
/// never says where the user lives or works. No key, no account; free for private use (open-meteo.com/en/terms).
@MainActor
final class WeatherService {
    private struct Kept<Value> { let value: Value, at: Date }

    private var weather: [String: Kept<WeatherReport>] = [:]
    private var air: [String: Kept<AirReport>] = [:]
    /// The free service allows 10,000 requests a day for one internet address, and a mobile network shares an address
    /// among many people: it can be used up without any fault of the user's
    private(set) var limitReached = false
    private static let tooManyRequests = 429
    private static let freshFor: TimeInterval = 600
    private static let timeout: TimeInterval = 8
    /// Steps per degree: 0.05 degrees, about five kilometres
    private static let steps = 20.0

    private static let day: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Asia/Seoul")
        f.dateFormat = "yyyyMMdd"
        return f
    }()

    func forecast(at point: PlacePlanner.Point) async -> WeatherReport? {
        await load(point, "https://api.open-meteo.com/v1/forecast", WeatherReport.query, kept: \.weather)
    }

    func airQuality(at point: PlacePlanner.Point) async -> AirReport? {
        await load(point, "https://air-quality-api.open-meteo.com/v1/air-quality", AirReport.query, kept: \.air)
    }

    private func load<Value: Decodable>(_ point: PlacePlanner.Point, _ address: String, _ query: [String: String],
                                        kept: ReferenceWritableKeyPath<WeatherService, [String: Kept<Value>]>) async -> Value? {
        let latitude = String(format: "%.2f", (point.latitude * Self.steps).rounded() / Self.steps)
        let longitude = String(format: "%.2f", (point.longitude * Self.steps).rounded() / Self.steps)
        // The first day of an answer is the day it was fetched on: one from before midnight would call yesterday "오늘"
        let key = "\(Self.day.string(from: Date())),\(latitude),\(longitude)"
        if let old = self[keyPath: kept][key], Date().timeIntervalSince(old.at) < Self.freshFor { return old.value }
        var parts = URLComponents(string: address)
        parts?.queryItems = [URLQueryItem(name: "latitude", value: latitude), URLQueryItem(name: "longitude", value: longitude)]
            + query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = parts?.url else { return nil }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: Self.timeout)
        limitReached = false
        guard let (data, response) = try? await URLSession.shared.data(for: request) else { return nil }
        let status = (response as? HTTPURLResponse)?.statusCode
        limitReached = status == Self.tooManyRequests
        guard status == 200, let value = try? JSONDecoder().decode(Value.self, from: data) else { return nil }
        self[keyPath: kept] = self[keyPath: kept].filter { Date().timeIntervalSince($0.value.at) < Self.freshFor }
        self[keyPath: kept][key] = Kept(value: value, at: Date())
        return value
    }
}
