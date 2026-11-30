import Foundation
import CoreLocation

/// Today's or tomorrow's weather from Open-Meteo (free, no key). The request goes straight from the
/// phone to Open-Meteo with a coarse (city-level) location; our server and Gemini only ever see the
/// summary numbers.
enum WeatherService {
    struct City: Identifiable, Hashable {
        let name: String
        let lat: Double
        let lon: Double
        var id: String { name }
    }

    static let cities: [City] = [
        City(name: "İstanbul", lat: 41.01, lon: 28.97), City(name: "Ankara", lat: 39.93, lon: 32.86),
        City(name: "İzmir", lat: 38.42, lon: 27.14), City(name: "Bursa", lat: 40.19, lon: 29.06),
        City(name: "Antalya", lat: 36.90, lon: 30.70), City(name: "Eskişehir", lat: 39.78, lon: 30.52),
        City(name: "Kocaeli", lat: 40.77, lon: 29.92), City(name: "Adana", lat: 37.00, lon: 35.32),
        City(name: "Konya", lat: 37.87, lon: 32.48), City(name: "Trabzon", lat: 41.00, lon: 39.72),
    ]

    /// AppStorage key: "auto" (phone location) or a city name from `cities`.
    static let placeKey = "weatherPlace"

    struct DayWeather: Equatable {
        var weather: WardrobeAPI.Weather
        var place: String
        var isTomorrow: Bool

        /// e.g. "Sabah 6°, öğle 11°, akşam 8° · yağmur %70"
        var summary: String {
            let t = { (v: Double) in "\(Int(v.rounded()))°" }
            var s = "Sabah \(t(weather.morningC)), öğle \(t(weather.noonC)), akşam \(t(weather.eveningC))"
            if weather.rainProb >= 30 { s += " · yağmur %\(Int(weather.rainProb))" }
            if weather.windKmh >= 30 { s += " · rüzgârlı" }
            return s
        }

        var symbol: String {
            if weather.rainProb >= 50 { return "cloud.rain.fill" }
            if max(weather.morningC, weather.noonC, weather.eveningC) >= 26 { return "sun.max.fill" }
            if min(weather.morningC, weather.noonC, weather.eveningC) < 5 { return "snowflake" }
            return "cloud.sun.fill"
        }
    }

    enum WeatherError: LocalizedError {
        case failed
        var errorDescription: String? { "Hava durumu alınamadı. İnternet bağlantını kontrol et." }
    }

    private static var cache: [String: (DayWeather, Date)] = [:]

    @MainActor
    static func load(place: String, tomorrow: Bool) async throws -> DayWeather {
        let cacheKey = "\(place)|\(tomorrow)"
        if let (w, at) = cache[cacheKey], Date.now.timeIntervalSince(at) < 3600 { return w }

        var city = cities.first { $0.name == place } ?? cities[0]
        var placeName = city.name
        if place == "auto", let loc = await LocationOnce.coarse() {
            city = City(name: "Konumun", lat: (loc.coordinate.latitude * 100).rounded() / 100,
                        lon: (loc.coordinate.longitude * 100).rounded() / 100)
            placeName = "Bulunduğun yer"
        }
        let w = try await fetch(lat: city.lat, lon: city.lon, dayOffset: tomorrow ? 1 : 0)
        let day = DayWeather(weather: w, place: placeName, isTomorrow: tomorrow)
        cache[cacheKey] = (day, .now)
        return day
    }

    static func fetch(lat: Double, lon: Double, dayOffset: Int) async throws -> WardrobeAPI.Weather {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [
            .init(name: "latitude", value: String(format: "%.2f", lat)),
            .init(name: "longitude", value: String(format: "%.2f", lon)),
            .init(name: "hourly", value: "temperature_2m,precipitation_probability,wind_speed_10m"),
            .init(name: "forecast_days", value: "2"),
            .init(name: "timezone", value: "auto"),
        ]
        do {
            let (data, response) = try await URLSession.shared.data(from: c.url!)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw WeatherError.failed }
            return try parse(data, dayOffset: dayOffset)
        } catch let e as URLError where e.code == .cancelled {
            throw CancellationError()
        } catch {
            throw WeatherError.failed
        }
    }

    /// Picks 08:00, 13:00 and 19:00 of the day; rain and wind are the maximum between 08:00 and 21:00.
    static func parse(_ data: Data, dayOffset: Int) throws -> WardrobeAPI.Weather {
        struct Body: Decodable {
            struct Hourly: Decodable {
                let time: [String]
                let temperature_2m: [Double?]
                let precipitation_probability: [Double?]
                let wind_speed_10m: [Double?]
            }
            let hourly: Hourly
        }
        let h = try JSONDecoder().decode(Body.self, from: data).hourly
        let days = Array(NSOrderedSet(array: h.time.map { String($0.prefix(10)) })) as? [String] ?? []
        guard dayOffset < days.count else { throw WeatherError.failed }
        let day = days[dayOffset]
        func index(_ hour: Int) -> Int? { h.time.firstIndex(of: String(format: "%@T%02d:00", day, hour)) }
        guard let m = index(8), let n = index(13), let e = index(19), let last = index(21) else { throw WeatherError.failed }
        func at(_ a: [Double?], _ i: Int) -> Double { a.indices.contains(i) ? (a[i] ?? 0) : 0 }
        let range = m...last
        return WardrobeAPI.Weather(
            morningC: at(h.temperature_2m, m), noonC: at(h.temperature_2m, n), eveningC: at(h.temperature_2m, e),
            rainProb: range.map { at(h.precipitation_probability, $0) }.max() ?? 0,
            windKmh: range.map { at(h.wind_speed_10m, $0) }.max() ?? 0)
    }
}

/// One coarse location fix, or nil if permission is denied or it takes too long.
@MainActor
final class LocationOnce: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocation?, Never>?

    static func coarse() async -> CLLocation? {
        let finder = LocationOnce()
        return await finder.run()
    }

    private func run() async -> CLLocation? {
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyReduced
        return await withCheckedContinuation { cont in
            continuation = cont
            switch manager.authorizationStatus {
            case .notDetermined: manager.requestWhenInUseAuthorization()
            case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
            default: finish(nil)
            }
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(8))
                self?.finish(nil)
            }
        }
    }

    private func finish(_ location: CLLocation?) {
        continuation?.resume(returning: location)
        continuation = nil
        manager.delegate = nil
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            switch manager.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
            case .notDetermined: break
            default: self.finish(nil)
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in self.finish(locations.last) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(nil) }
    }
}
