import AppKit

final class ScreenshotManager {

    func captureSelection() async throws -> NSImage {
        // Zapamiętaj aktualny changeCount schowka
        let pasteboard = NSPasteboard.general
        let beforeCount = pasteboard.changeCount

        // Uruchom screencapture w trybie -c (do schowka) — omija problemy z prawami do pliku
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = [
            "-i",   // interactive selection
            "-s",   // rectangle mode
            "-x",   // bez dźwięku
            "-c"    // kopiuj do schowka zamiast pliku
        ]

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            process.terminationHandler = { proc in
                if proc.terminationStatus == 0 {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: ScreenshotError.cancelled)
                }
            }
            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
            }
        }

        // Sprawdź czy schowek się zmienił (użytkownik zrobił screenshot)
        guard pasteboard.changeCount != beforeCount,
              let image = NSImage(pasteboard: pasteboard) else {
            throw ScreenshotError.cancelled
        }

        return image
    }

    enum ScreenshotError: LocalizedError {
        case cancelled

        var errorDescription: String? {
            switch self {
            case .cancelled: return "Przechwytywanie anulowane"
            }
        }
    }
}
