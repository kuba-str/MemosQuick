import Foundation
import AppKit

final class OpenAIAPIClient {
    static let shared = OpenAIAPIClient()

    private let session: URLSession
    private let baseURL = URL(string: "https://api.openai.com/v1/chat/completions")!

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        self.session = URLSession(configuration: config)
    }

    func generateTags(for image: NSImage) async throws -> [String] {
        let apiKey = AppSettings.shared.openAIApiKey
        guard !apiKey.isEmpty else { throw OpenAIError.notConfigured }

        guard let base64Image = imageToBase64PNG(image) else {
            throw OpenAIError.imageConversionFailed
        }

        let prompt = AppSettings.shared.taggingPrompt
        let model = AppSettings.shared.openAIModel

        let body: [String: Any] = [
            "model": model,
            "max_tokens": 256,
            "messages": [
                [
                    "role": "user",
                    "content": [
                        [
                            "type": "image_url",
                            "image_url": ["url": "data:image/png;base64,\(base64Image)"]
                        ],
                        [
                            "type": "text",
                            "text": prompt
                        ]
                    ]
                ]
            ]
        ]

        var request = URLRequest(url: baseURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)

        guard let http = response as? HTTPURLResponse else {
            throw OpenAIError.apiError(0, "Invalid response")
        }
        guard (200..<300).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? "Unknown"
            throw OpenAIError.apiError(http.statusCode, String(msg.prefix(200)))
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw OpenAIError.parsingFailed
        }

        if let jsonData = content.data(using: .utf8),
           let tags = try? JSONDecoder().decode([String].self, from: jsonData) {
            return tags
        }

        return extractTagsFallback(from: content)
    }

    // MARK: - Private

    private func imageToBase64PNG(_ image: NSImage) -> String? {
        let maxDimension: CGFloat = 1024
        let size = image.size
        if size.width > maxDimension || size.height > maxDimension {
            return resizedImageToBase64(image, maxDimension: maxDimension)
        }
        guard let tiffData = image.tiffRepresentation,
              let bitmapRep = NSBitmapImageRep(data: tiffData),
              let pngData = bitmapRep.representation(using: .png, properties: [:]) else {
            return nil
        }
        if pngData.count > 3_000_000 {
            return resizedImageToBase64(image, maxDimension: maxDimension)
        }
        return pngData.base64EncodedString()
    }

    private func resizedImageToBase64(_ image: NSImage, maxDimension: CGFloat) -> String? {
        let size = image.size
        let scale = min(maxDimension / size.width, maxDimension / size.height)
        let newSize = NSSize(width: size.width * scale, height: size.height * scale)
        let resized = NSImage(size: newSize)
        resized.lockFocus()
        image.draw(
            in: NSRect(origin: .zero, size: newSize),
            from: NSRect(origin: .zero, size: size),
            operation: .copy,
            fraction: 1.0
        )
        resized.unlockFocus()
        guard let tiffData = resized.tiffRepresentation,
              let bitmapRep = NSBitmapImageRep(data: tiffData),
              let pngData = bitmapRep.representation(using: .png, properties: [:]) else { return nil }
        return pngData.base64EncodedString()
    }

    private func extractTagsFallback(from text: String) -> [String] {
        let pattern = #""([a-z][a-z0-9-]*)""#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap {
            Range($0.range(at: 1), in: text).map { String(text[$0]) }
        }
    }
}

enum OpenAIError: LocalizedError {
    case notConfigured
    case imageConversionFailed
    case apiError(Int, String)
    case parsingFailed

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "Klucz API OpenAI nie jest skonfigurowany"
        case .imageConversionFailed: return "Nie udało się przekonwertować obrazka"
        case .apiError(let code, let msg): return "Błąd OpenAI \(code): \(msg)"
        case .parsingFailed: return "Nie udało się sparsować odpowiedzi OpenAI"
        }
    }
}
