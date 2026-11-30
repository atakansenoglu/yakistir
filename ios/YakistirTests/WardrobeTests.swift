import Foundation
import Testing
@testable import Yakistir

@Suite("Wardrobe and outfits")
struct WardrobeTests {
    private let tags = WardrobeAPI.Tags(type: "sweater", colors: ["navy"], undertone: "cool", pattern: "solid", patternScale: "none",
                                        fabric: "wool", fit: "regular", length: "regular", formality: 3, warmth: 4,
                                        waterproof: false, statement: false, styles: ["casual"], seasons: ["winter"])

    @Test func itemEncodesFlatWithID() throws {
        let item = WardrobeAPI.Item(id: "ab12", tags: tags, wornDaysAgo: 2)
        let obj = try JSONSerialization.jsonObject(with: JSONEncoder().encode(item)) as! [String: Any]
        #expect(obj["id"] as? String == "ab12")
        #expect(obj["type"] as? String == "sweater")
        #expect(obj["warmth"] as? Int == 4)
        #expect(obj["wornDaysAgo"] as? Int == 2)
        #expect(obj["tags"] == nil)
    }

    @Test func outfitsRequestHasNoPhotosAndOmitsEmptyOptionals() throws {
        let req = WardrobeAPI.OutfitsRequest(
            items: [WardrobeAPI.Item(id: "a", tags: tags, wornDaysAgo: nil)],
            weather: .init(morningC: 6, noonC: 11, eveningC: 8, rainProb: 70, windKmh: 20),
            occasion: "office", mood: nil, note: nil,
            styleCard: .init(likedColors: ["navy"], dislikedColors: [], styles: [], avoid: [], undertone: nil),
            liked: [], rejected: [])
        let url = URL(string: "https://x.test")!
        let r = try WardrobeAPI.makeOutfitsRequest(req, baseURL: url, appKey: " k ")
        #expect(r.url?.absoluteString == "https://x.test/api/outfits")
        #expect(r.value(forHTTPHeaderField: "x-app-key") == "k")
        let obj = try JSONSerialization.jsonObject(with: r.httpBody!) as! [String: Any]
        #expect(obj["mood"] == nil)
        #expect(obj["note"] == nil)
        let item = (obj["items"] as! [[String: Any]])[0]
        #expect(item["wornDaysAgo"] == nil)
        #expect(item.keys.contains { $0.lowercased().contains("image") } == false)
    }

    @Test func serverErrorsBecomeTypedErrors() {
        let data = Data(#"{"error":{"code":"not_enough_items","message":"x"}}"#.utf8)
        let resp = HTTPURLResponse(url: URL(string: "https://x.test")!, statusCode: 422, httpVersion: nil, headerFields: nil)!
        #expect(throws: TryOnAPI.APIError.self) { try WardrobeAPI.check(data: data, response: resp) }
        let message = TryOnAPI.APIError.server(code: "not_enough_items", status: 422, message: "").errorDescription
        #expect(message?.contains("yeterli parça") == true)
    }

    @Test func weatherParsesMorningNoonEveningAndMaxRain() throws {
        var time: [String] = [], temp: [Double] = [], rain: [Double] = [], wind: [Double] = []
        for d in ["2026-11-30", "2026-12-01"] {
            for h in 0..<24 {
                time.append(String(format: "%@T%02d:00", d, h))
                temp.append(d == "2026-11-30" ? Double(h) : Double(100 + h))
                rain.append(h == 15 ? 80 : 10)
                wind.append(h == 22 ? 99 : 12)
            }
        }
        let body: [String: Any] = ["hourly": ["time": time, "temperature_2m": temp, "precipitation_probability": rain, "wind_speed_10m": wind]]
        let data = try JSONSerialization.data(withJSONObject: body)
        let today = try WeatherService.parse(data, dayOffset: 0)
        #expect(today.morningC == 8 && today.noonC == 13 && today.eveningC == 19)
        #expect(today.rainProb == 80)
        #expect(today.windKmh == 12)   // 22:00 is outside 08–21
        let tomorrow = try WeatherService.parse(data, dayOffset: 1)
        #expect(tomorrow.morningC == 108)
    }

    @Test func colorNamesHaveTurkishLabels() {
        #expect(ColorName.turkish("navy") == "lacivert")
        #expect(ColorName.turkish("Gray") == "gri")
        #expect(ColorName.turkish("teal") == "teal")
    }

    @Test func typesMapToZones() {
        #expect(ItemType.blazer.zone == .outer)
        #expect(ItemType.jeans.zone == .bottom)
        #expect(ItemType.jumpsuit.zone == .onepiece)
    }
}
