import Foundation

struct ClaudeRequest: Codable {
    let model: String
    let maxTokens: Int
    let messages: [ClaudeMessage]

    enum CodingKeys: String, CodingKey {
        case model
        case maxTokens = "max_tokens"
        case messages
    }
}

struct ClaudeMessage: Codable {
    let role: String
    let content: [ContentBlock]
}

struct ContentBlock: Codable {
    let type: String
    var source: ImageSource?
    var text: String?

    init(type: String, source: ImageSource) {
        self.type = type
        self.source = source
        self.text = nil
    }

    init(type: String, text: String) {
        self.type = type
        self.text = text
        self.source = nil
    }
}

struct ImageSource: Codable {
    let type: String
    let mediaType: String
    let data: String

    enum CodingKeys: String, CodingKey {
        case type
        case mediaType = "media_type"
        case data
    }
}

struct ClaudeResponse: Codable {
    let content: [ResponseContent]
    let model: String
    let stopReason: String?

    enum CodingKeys: String, CodingKey {
        case content
        case model
        case stopReason = "stop_reason"
    }
}

struct ResponseContent: Codable {
    let type: String
    let text: String?
}

enum ClaudeError: LocalizedError {
    case notConfigured
    case imageConversionFailed
    case apiError(Int, String)
    case parsingFailed

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Klucz Claude API nie jest skonfigurowany"
        case .imageConversionFailed:
            return "Nie udało się przetworzyć obrazka"
        case .apiError(let code, let msg):
            return "Błąd Claude API \(code): \(msg)"
        case .parsingFailed:
            return "Nie udało się przetworzyć odpowiedzi Claude"
        }
    }
}
