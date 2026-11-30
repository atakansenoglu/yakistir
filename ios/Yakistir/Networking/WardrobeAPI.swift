import Foundation

/// Client for POST /api/tag and POST /api/outfits.
/// Tagging sends one item photo once; outfit requests send only tags and ids, never photos.
enum WardrobeAPI {
    struct Tags: Codable, Equatable {
        var type: String
        var colors: [String]
        var undertone: String
        var pattern: String
        var patternScale: String
        var fabric: String
        var fit: String
        var length: String
        var formality: Int
        var warmth: Int
        var waterproof: Bool
        var statement: Bool
        var styles: [String]
        var seasons: [String]
    }

    struct Weather: Codable, Equatable {
        var morningC: Double
        var noonC: Double
        var eveningC: Double
        var rainProb: Double
        var windKmh: Double
    }

    struct StyleCard: Encodable {
        var likedColors: [String]
        var dislikedColors: [String]
        var styles: [String]
        var avoid: [String]
        var undertone: String?
    }

    struct Item: Encodable {
        var id: String
        var tags: Tags
        var wornDaysAgo: Int?

        func encode(to encoder: Encoder) throws {
            try tags.encode(to: encoder)
            enum K: String, CodingKey { case id, wornDaysAgo }
            var c = encoder.container(keyedBy: K.self)
            try c.encode(id, forKey: .id)
            try c.encodeIfPresent(wornDaysAgo, forKey: .wornDaysAgo)
        }
    }

    struct OutfitsRequest: Encodable {
        var items: [Item]
        var weather: Weather
        var occasion: String
        var mood: String?
        var note: String?
        var styleCard: StyleCard
        var liked: [[String]]
        var rejected: [[String]]
    }

    struct Outfit: Decodable, Equatable {
        var itemIds: [String]
        var reason: String
    }

    private struct TagResponse: Decodable { let tags: Tags }
    private struct OutfitsResponse: Decodable { let outfits: [Outfit] }

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 65
        config.timeoutIntervalForResource = 65
        config.urlCache = nil
        return URLSession(configuration: config)
    }()

    static func tag(jpeg: Data) async throws -> Tags {
        let (request, body) = makeTagRequest(jpeg: jpeg, baseURL: AppConfig.apiBaseURL, appKey: AppConfig.appKey)
        let data = try await send(request, body: body)
        return try JSONDecoder().decode(TagResponse.self, from: data).tags
    }

    static func outfits(_ req: OutfitsRequest) async throws -> [Outfit] {
        let request = try makeOutfitsRequest(req, baseURL: AppConfig.apiBaseURL, appKey: AppConfig.appKey)
        let data = try await send(request, body: request.httpBody ?? Data())
        return try JSONDecoder().decode(OutfitsResponse.self, from: data).outfits
    }

    static func makeTagRequest(jpeg: Data, baseURL: URL, appKey: String) -> (URLRequest, Data) {
        var form = MultipartForm()
        form.addFile("image", filename: "item.jpg", mimeType: "image/jpeg", data: jpeg)
        var request = URLRequest(url: baseURL.appendingPathComponent("api/tag"))
        request.httpMethod = "POST"
        request.timeoutInterval = 35
        request.setValue(appKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "x-app-key")
        request.setValue(form.contentType, forHTTPHeaderField: "Content-Type")
        return (request, form.finalize())
    }

    static func makeOutfitsRequest(_ req: OutfitsRequest, baseURL: URL, appKey: String) throws -> URLRequest {
        var request = URLRequest(url: baseURL.appendingPathComponent("api/outfits"))
        request.httpMethod = "POST"
        request.timeoutInterval = 65
        request.setValue(appKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "x-app-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(req)
        return request
    }

    private static func send(_ request: URLRequest, body: Data) async throws -> Data {
        guard AppConfig.hasAppKey else { throw TryOnAPI.APIError.missingKey }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.upload(for: request, from: body)
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw TryOnAPI.APIError.network(error)
        }
        return try check(data: data, response: response)
    }

    static func check(data: Data, response: URLResponse) throws -> Data {
        guard let http = response as? HTTPURLResponse else { throw TryOnAPI.APIError.invalidResponse }
        guard http.statusCode == 200 else {
            struct Envelope: Decodable { struct E: Decodable { let code: String; let message: String? }; let error: E }
            if let env = try? JSONDecoder().decode(Envelope.self, from: data) {
                throw TryOnAPI.APIError.server(code: env.error.code, status: http.statusCode, message: env.error.message ?? "")
            }
            throw TryOnAPI.APIError.server(code: "http_\(http.statusCode)", status: http.statusCode, message: "")
        }
        return data
    }
}
