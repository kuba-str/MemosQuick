import Foundation

struct CreateMemoRequest: Codable {
    let content: String
    let visibility: String
}

struct Memo: Codable {
    let name: String
    let content: String
    let createTime: String?

    var displayTitle: String {
        let lines = content.trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: "\n")
        let firstLine = lines.first ?? ""
        let clean = firstLine.trimmingCharacters(in: CharacterSet(charactersIn: "#* "))
        if clean.isEmpty { return "Notatka bez tytułu" }
        return String(clean.prefix(60))
    }

    var isFromToday: Bool {
        guard let time = createTime else { return false }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: time) {
            return Calendar.current.isDateInToday(date)
        }
        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: time) {
            return Calendar.current.isDateInToday(date)
        }
        return false
    }
}

struct MemosListResponse: Codable {
    let memos: [Memo]?
    let nextPageToken: String?
}

struct Resource: Codable {
    let name: String
    let filename: String?
    let type: String?
}

typealias MemoResource = Resource

enum MemoVisibility: String, CaseIterable {
    case `private` = "PRIVATE"
    case protected = "PROTECTED"
    case `public` = "PUBLIC"

    var displayName: String {
        switch self {
        case .private: return "Prywatna"
        case .protected: return "Chroniona"
        case .public: return "Publiczna"
        }
    }
}

enum APIError: LocalizedError {
    case notConfigured
    case invalidResponse
    case imageConversionFailed
    case serverError(statusCode: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Serwer Memos nie jest skonfigurowany. Otwórz Ustawienia."
        case .invalidResponse:
            return "Nieprawidłowa odpowiedź serwera"
        case .imageConversionFailed:
            return "Nie udało się przekonwertować obrazka"
        case .serverError(let code, let msg):
            return "Błąd serwera \(code): \(msg)"
        }
    }
}

extension Notification.Name {
    static let memoSaved = Notification.Name("com.memosquick.memoSaved")
}
