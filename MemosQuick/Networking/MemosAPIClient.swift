import Foundation
import AppKit

final class MemosAPIClient {
    static let shared = MemosAPIClient()

    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        self.session = URLSession(configuration: config)
    }

    // MARK: - Create Memo

    func createMemo(content: String) async throws -> Memo {
        let settings = AppSettings.shared
        let url = try buildURL(path: "/api/v1/memos", settings: settings)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(settings.memosAPIToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let visibility = MemoVisibility(rawValue: settings.defaultVisibility) ?? .private
        let body = CreateMemoRequest(content: content, visibility: visibility.rawValue)
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await session.data(for: request)
        try validateResponse(response, data: data)
        return try JSONDecoder().decode(Memo.self, from: data)
    }

    // MARK: - Upload Resource

    func uploadResource(image: NSImage) async throws -> Resource {
        let settings = AppSettings.shared

        guard let pngData = image.pngData() else {
            throw APIError.imageConversionFailed
        }

        let filename = "image-\(UUID().uuidString).png"
        let base64 = pngData.base64EncodedString()

        // Memos 0.27+: POST /api/v1/attachments, płaski JSON (potwierdzone testami)
        let url = try buildURL(path: "/api/v1/attachments", settings: settings)
        let bodyDict: [String: Any] = [
            "filename": filename,
            "type": "image/png",
            "content": base64
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(settings.memosAPIToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: bodyDict)

        let (data, response) = try await session.data(for: request)
        // Debug: pokaż pełny URL w błędzie
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw APIError.serverError(statusCode: http.statusCode, message: "[\(url.absoluteString)] \(body)")
        }
        try validateResponse(response, data: data)
        return try JSONDecoder().decode(Resource.self, from: data)
    }

    // MARK: - Fetch Recent Memos

    func fetchRecentMemos(limit: Int = 5) async throws -> [Memo] {
        let settings = AppSettings.shared
        guard !settings.memosServerURL.isEmpty else { throw APIError.notConfigured }
        var urlString = settings.memosServerURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        urlString += "/api/v1/memos?pageSize=\(limit)"
        guard let url = URL(string: urlString) else { throw APIError.notConfigured }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(settings.memosAPIToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await session.data(for: request)
        try validateResponse(response, data: data)

        // Memos returns { "memos": [...], "nextPageToken": "..." }
        if let wrapper = try? JSONDecoder().decode(MemosListResponse.self, from: data),
           let memos = wrapper.memos {
            return memos
        }
        return (try? JSONDecoder().decode([Memo].self, from: data)) ?? []
    }

    // MARK: - Test Connection

    func testConnection() async throws {
        let settings = AppSettings.shared
        // Używamy identycznego buildURL co createMemo — skoro zapis działa, to i test powinien
        let url = try buildURL(path: "/api/v1/memos", settings: settings)
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(settings.memosAPIToken)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.data(for: request)
        try validateResponse(response, data: data)
    }

    // MARK: - Helpers

    private func buildURL(path: String, settings: AppSettings) throws -> URL {
        guard !settings.memosServerURL.isEmpty else {
            throw APIError.notConfigured
        }
        var urlString = settings.memosServerURL
        if urlString.hasSuffix("/") {
            urlString = String(urlString.dropLast())
        }
        guard let url = URL(string: urlString + path) else {
            throw APIError.notConfigured
        }
        return url
    }

    private func validateResponse(_ response: URLResponse, data: Data) throws {
        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw APIError.serverError(statusCode: httpResponse.statusCode, message: message)
        }
    }
}

// MARK: - Extensions

private extension NSImage {
    func pngData() -> Data? {
        guard let tiffData = tiffRepresentation,
              let bitmapRep = NSBitmapImageRep(data: tiffData) else { return nil }
        return bitmapRep.representation(using: .png, properties: [:])
    }
}

private extension String {
    var utf8Data: Data { data(using: .utf8) ?? Data() }
}
