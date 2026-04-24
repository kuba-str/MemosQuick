import Foundation
import AppKit

final class ClaudeAPIClient {
    static let shared = ClaudeAPIClient()

    private let session: URLSession
    private let baseURL = URL(string: "https://api.anthropic.com/v1/messages")!

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        self.session = URLSession(configuration: config)
    }

    // Generuje tagi dla obrazka używając Claude z vision capability
    func generateTags(for image: NSImage) async throws -> [String] {
        let apiKey = AppSettings.shared.claudeAPIKey
        guard !apiKey.isEmpty else { throw ClaudeError.notConfigured }

        guard let base64Image = imageToBase64PNG(image) else {
            throw ClaudeError.imageConversionFailed
        }

        let model = AppSettings.shared.claudeModel
        let prompt = AppSettings.shared.taggingPrompt

        let request = ClaudeRequest(
            model: model,
            maxTokens: 256,
            messages: [
                ClaudeMessage(
                    role: "user",
                    content: [
                        ContentBlock(
                            type: "image",
                            source: ImageSource(
                                type: "base64",
                                mediaType: "image/png",
                                data: base64Image
                            )
                        ),
                        ContentBlock(type: "text", text: prompt)
                    ]
                )
            ]
        )

        var urlRequest = URLRequest(url: baseURL)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        urlRequest.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        urlRequest.httpBody = try JSONEncoder().encode(request)

        let (data, response) = try await session.data(for: urlRequest)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw ClaudeError.apiError(0, "Invalid response")
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? "Unknown"
            throw ClaudeError.apiError(httpResponse.statusCode, msg)
        }

        let claudeResponse = try JSONDecoder().decode(ClaudeResponse.self, from: data)
        guard let textContent = claudeResponse.content.first?.text else {
            throw ClaudeError.parsingFailed
        }

        // Spróbuj sparsować JSON array
        if let jsonData = textContent.data(using: .utf8),
           let tags = try? JSONDecoder().decode([String].self, from: jsonData) {
            return tags
        }

        // Fallback: wyciągnij słowa w cudzysłowach
        return extractTagsFallback(from: textContent)
    }

    // MARK: - Private

    private func imageToBase64PNG(_ image: NSImage) -> String? {
        // Ogranicz rozmiar przed wysłaniem do API (limit ~5MB base64)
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
              let pngData = bitmapRep.representation(using: .png, properties: [:]) else {
            return nil
        }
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
