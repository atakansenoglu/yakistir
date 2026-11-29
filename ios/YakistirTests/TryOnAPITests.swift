import Foundation
import Testing
@testable import Yakistir

@Suite("TryOnAPI request")
struct TryOnAPIRequestTests {
    private func request(_ mutate: (inout TryOnAPI.Request) -> Void = { _ in }) -> TryOnAPI.Request {
        var r = TryOnAPI.Request(person: Data([0xFF, 0xD8, 0x01]), garment: Data([0xFF, 0xD8, 0x02]),
                                 garmentType: .tshirt, garmentNote: "",
                                 heightCm: nil, weightKg: nil, bustCm: nil, waistCm: nil, hipCm: nil,
                                 bodyType: nil, skinTone: nil)
        mutate(&r)
        return r
    }

    /// Field name → value for the text parts of a multipart body.
    private func fields(_ body: Data) -> [String: String] {
        let text = String(decoding: body, as: UTF8.self)
        var out: [String: String] = [:]
        for part in text.components(separatedBy: "Content-Disposition: form-data; name=\"").dropFirst() {
            guard let nameEnd = part.firstIndex(of: "\"") else { continue }
            let name = String(part[..<nameEnd])
            if part.contains("filename=") { out[name] = "<file>"; continue }
            guard let start = part.range(of: "\r\n\r\n"), let end = part.range(of: "\r\n--") else { continue }
            out[name] = String(part[start.upperBound..<end.lowerBound])
        }
        return out
    }

    @Test func headersAndURL() {
        let (req, _) = TryOnAPI.makeRequest(request(), baseURL: URL(string: "https://example.test")!, appKey: "  secret \n")
        #expect(req.url?.absoluteString == "https://example.test/api/tryon")
        #expect(req.httpMethod == "POST")
        #expect(req.value(forHTTPHeaderField: "x-app-key") == "secret")
        #expect(req.value(forHTTPHeaderField: "Content-Type")?.hasPrefix("multipart/form-data; boundary=") == true)
        #expect(req.timeoutInterval == 70)
    }

    @Test func requiredFields() {
        let (_, body) = TryOnAPI.makeRequest(request(), baseURL: URL(string: "https://x.test")!, appKey: "k")
        let f = fields(body)
        #expect(f["person"] == "<file>")
        #expect(f["garment"] == "<file>")
        #expect(f["garmentType"] == "tshirt")
        #expect(f["garmentNote"] == nil)
        #expect(String(decoding: body, as: UTF8.self).hasSuffix("--\r\n"))
    }

    @Test func optionalFieldsAndApiValues() {
        let (_, body) = TryOnAPI.makeRequest(request {
            $0.garmentType = .outerwear
            $0.garmentNote = "  bej trençkot  "
            $0.heightCm = 168.4
            $0.weightKg = 61.6
            $0.bodyType = .curvy
            $0.skinTone = .veryLight
        }, baseURL: URL(string: "https://x.test")!, appKey: "k")
        let f = fields(body)
        #expect(f["garmentType"] == "outerwear")
        #expect(f["garmentNote"] == "bej trençkot")
        #expect(f["heightCm"] == "168")
        #expect(f["weightKg"] == "62")
        #expect(f["bodyType"] == "curvy")
        #expect(f["skinTone"] == "very-light")
    }

    @Test func outOfRangeMeasurementsAreLeftOut() {
        let (_, body) = TryOnAPI.makeRequest(request {
            $0.heightCm = 17      // typo for 170
            $0.weightKg = 250
            $0.waistCm = 70
        }, baseURL: URL(string: "https://x.test")!, appKey: "k")
        let f = fields(body)
        #expect(f["heightCm"] == nil)
        #expect(f["weightKg"] == nil)
        #expect(f["waistCm"] == "70")
    }

    @Test func longNoteIsCut() {
        let (_, body) = TryOnAPI.makeRequest(request { $0.garmentNote = String(repeating: "a", count: 120) },
                                             baseURL: URL(string: "https://x.test")!, appKey: "k")
        #expect(fields(body)["garmentNote"]?.count == 80)
    }
}

@Suite("TryOnAPI response")
struct TryOnAPIResponseTests {
    private func http(_ status: Int, _ headers: [String: String]) -> HTTPURLResponse {
        HTTPURLResponse(url: URL(string: "https://x.test/api/tryon")!, statusCode: status, httpVersion: nil, headerFields: headers)!
    }

    @Test func successWithUsage() throws {
        let r = try TryOnAPI.parse(data: Data([1, 2, 3]), response: http(200, [
            "Content-Type": "image/png", "X-Duration-Ms": "17432", "X-Model": "m",
            "X-Thinking-Level": "minimal",
            "X-Usage": #"{"totalTokens":2000,"estimatedUsd":0.04,"estimatedTry":1.37,"usdTryRate":34.2}"#,
        ]))
        #expect(r.imageData == Data([1, 2, 3]))
        #expect(r.durationMs == 17432)
        #expect(r.model == "m")
        #expect(r.thinkingLevel == "minimal")
        #expect(r.usage?.estimatedTry == 1.37)
    }

    @Test func successWithoutUsage() throws {
        let r = try TryOnAPI.parse(data: Data([1]), response: http(200, ["Content-Type": "image/jpeg"]))
        #expect(r.usage == nil)
        #expect(r.thinkingLevel == "default")
    }

    @Test(arguments: [
        (401, "unauthorized", "Uygulama anahtarı hatalı."),
        (422, "blocked", "Bu görseli model işlemedi, başka bir giysi dene."),
        (429, "daily_limit", "Günlük deneme sınırına ulaşıldı. Yarın tekrar dene."),
        (503, "quota", "Günlük deneme sınırına ulaşıldı. Yarın tekrar dene."),
        (504, "timeout", "Yanıt gecikti, tekrar dene."),
        (502, "no_image", "Görsel üretilemedi, tekrar dene."),
    ])
    func errorCodes(status: Int, code: String, message: String) {
        let body = Data(#"{"error":{"code":"\#(code)","message":"x"}}"#.utf8)
        do {
            _ = try TryOnAPI.parse(data: body, response: http(status, ["Content-Type": "application/json"]))
            Issue.record("expected an error")
        } catch {
            #expect(error.localizedDescription == message)
        }
    }

    @Test func nonJSONErrorKeepsStatus() {
        #expect(throws: TryOnAPI.APIError.self) {
            _ = try TryOnAPI.parse(data: Data("oops".utf8), response: http(500, ["Content-Type": "text/plain"]))
        }
    }

    @Test func okButNotAnImage() {
        #expect(throws: TryOnAPI.APIError.self) {
            _ = try TryOnAPI.parse(data: Data("{}".utf8), response: http(200, ["Content-Type": "application/json"]))
        }
    }

    @Test func timeoutMessage() {
        #expect(TryOnAPI.APIError.network(URLError(.timedOut)).localizedDescription == "Yanıt gecikti, tekrar dene.")
    }
}

/// Values the backend accepts (backend/lib/prompt.ts). Update both sides together.
@Suite("Backend contract")
struct BackendContractTests {
    @Test func garmentTypes() {
        #expect(GarmentType.allCases.map(\.rawValue) ==
                ["outerwear", "shirt", "tshirt", "sweater", "trousers", "skirt", "shorts", "dress"])
    }

    @Test func bodyTypes() {
        #expect(Set(BodyType.allCases.map(\.rawValue)) == ["slim", "average", "curvy", "athletic", "plus"])
    }

    @Test func skinTones() {
        #expect(Set(SkinTone.allCases.map(\.apiValue)) == ["very-light", "light", "medium", "tan", "brown", "dark"])
    }
}
