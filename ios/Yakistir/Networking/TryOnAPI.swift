import Foundation

/// Client for POST /api/tryon on the Yakıştır backend.
enum TryOnAPI {
    struct Request {
        var person: Data
        var garment: Data
        var garmentType: GarmentType
        var garmentNote: String
        var heightCm: Double?
        var weightKg: Double?
        var bustCm: Double?
        var waistCm: Double?
        var hipCm: Double?
        var bodyType: BodyType?
        var skinTone: SkinTone?
    }

    struct Response {
        let imageData: Data
        let model: String
        let durationMs: Int
        let thinkingLevel: String
        let usage: Usage?
    }

    struct Usage: Decodable {
        var totalTokens: Int?
        var estimatedUsd: Double?
        var estimatedTry: Double?
        var usdTryRate: Double?
    }

    enum APIError: LocalizedError {
        case missingKey
        case server(code: String, status: Int, message: String)
        case network(URLError)
        case invalidResponse

        var errorDescription: String? {
            switch self {
            case .missingKey:
                return "Uygulama anahtarı eksik. Secrets.xcconfig dosyasını doldurup uygulamayı yeniden kur."
            case .network(let error):
                switch error.code {
                case .timedOut: return "Yanıt gecikti, tekrar dene."
                case .notConnectedToInternet, .networkConnectionLost: return "İnternet bağlantısı yok gibi görünüyor."
                default: return "Sunucuya ulaşılamadı. Biraz sonra tekrar dene."
                }
            case .invalidResponse:
                return "Sunucudan beklenmeyen bir yanıt geldi, tekrar dene."
            case .server(let code, let status, let message):
                switch code {
                case "unauthorized": return "Uygulama anahtarı hatalı."
                case "blocked": return "Bu görseli model işlemedi, başka bir giysi dene."
                case "daily_limit": return "Günlük deneme sınırına ulaşıldı. Yarın tekrar dene."
                case "quota": return "Şu an çok yoğun, birazdan tekrar dene."
                case "timeout": return "Yanıt gecikti, tekrar dene."
                case "no_image", "upstream": return "Görsel üretilemedi, tekrar dene."
                case "not_enough_items": return "Bu hava ve ortam için dolabında yeterli parça yok. Biraz daha kıyafet ekle."
                case "bad_request": return "İstek hatalı: \(message). Profil bilgilerini kontrol et."
                default: return "Beklenmeyen bir hata oluştu (\(code), \(status))."
                }
            }
        }
    }

    static let timeout: TimeInterval = 70

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        config.urlCache = nil
        return URLSession(configuration: config)
    }()

    static func tryOn(_ req: Request) async throws -> Response {
        guard AppConfig.hasAppKey else { throw APIError.missingKey }
        let (request, body) = makeRequest(req, baseURL: AppConfig.apiBaseURL, appKey: AppConfig.appKey)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.upload(for: request, from: body)
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw APIError.network(error)
        }
        return try parse(data: data, response: response)
    }

    /// Backend accepts these ranges; values outside are left out rather than rejected.
    static let measurementRanges: [(key: String, range: ClosedRange<Double>)] = [
        ("heightCm", 120...220), ("weightKg", 30...200),
        ("bustCm", 50...180), ("waistCm", 40...180), ("hipCm", 50...200),
    ]

    /// Builds the multipart request and its body.
    static func makeRequest(_ req: Request, baseURL: URL, appKey: String) -> (URLRequest, Data) {
        var form = MultipartForm()
        form.addFile("person", filename: "person.jpg", mimeType: "image/jpeg", data: req.person)
        form.addFile("garment", filename: "garment.jpg", mimeType: "image/jpeg", data: req.garment)
        form.addField("garmentType", req.garmentType.rawValue)
        let note = req.garmentNote.trimmingCharacters(in: .whitespacesAndNewlines)
        if !note.isEmpty { form.addField("garmentNote", String(note.prefix(80))) }
        let values = [req.heightCm, req.weightKg, req.bustCm, req.waistCm, req.hipCm]
        for ((key, range), value) in zip(measurementRanges, values) {
            if let value, range.contains(value) { form.addField(key, String(Int(value.rounded()))) }
        }
        if let bodyType = req.bodyType { form.addField("bodyType", bodyType.rawValue) }
        if let skinTone = req.skinTone { form.addField("skinTone", skinTone.apiValue) }

        var request = URLRequest(url: baseURL.appendingPathComponent("api/tryon"))
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue(appKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "x-app-key")
        request.setValue(form.contentType, forHTTPHeaderField: "Content-Type")
        return (request, form.finalize())
    }

    /// Turns the HTTP response into a result or a typed error.
    static func parse(data: Data, response: URLResponse) throws -> Response {
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }

        let contentType = http.value(forHTTPHeaderField: "Content-Type") ?? ""
        guard http.statusCode == 200, contentType.hasPrefix("image/") else {
            struct Envelope: Decodable { struct E: Decodable { let code: String; let message: String? }; let error: E }
            if let env = try? JSONDecoder().decode(Envelope.self, from: data) {
                throw APIError.server(code: env.error.code, status: http.statusCode, message: env.error.message ?? "")
            }
            if http.statusCode == 200 { throw APIError.invalidResponse }
            throw APIError.server(code: "http_\(http.statusCode)", status: http.statusCode, message: "")
        }

        let usage = http.value(forHTTPHeaderField: "X-Usage")
            .flatMap { $0.data(using: .utf8) }
            .flatMap { try? JSONDecoder().decode(Usage.self, from: $0) }
        return Response(
            imageData: data,
            model: http.value(forHTTPHeaderField: "X-Model") ?? "",
            durationMs: Int(http.value(forHTTPHeaderField: "X-Duration-Ms") ?? "") ?? 0,
            thinkingLevel: http.value(forHTTPHeaderField: "X-Thinking-Level") ?? "default",
            usage: usage
        )
    }
}

struct MultipartForm {
    private let boundary = "Yakistir-\(UUID().uuidString)"
    private var body = Data()

    var contentType: String { "multipart/form-data; boundary=\(boundary)" }

    mutating func addField(_ name: String, _ value: String) {
        body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n")
    }

    mutating func addFile(_ name: String, filename: String, mimeType: String, data: Data) {
        body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"; filename=\"\(filename)\"\r\nContent-Type: \(mimeType)\r\n\r\n")
        body.append(data)
        body.append("\r\n")
    }

    func finalize() -> Data {
        var out = body
        out.append("--\(boundary)--\r\n")
        return out
    }
}

private extension Data {
    mutating func append(_ string: String) { append(Data(string.utf8)) }
}
