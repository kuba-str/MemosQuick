import SwiftUI
import Combine
import UserNotifications

@MainActor
final class QuickCaptureViewModel: ObservableObject {
    @Published var noteText: String = ""
    @Published var attachments: [AttachmentItem] = []
    @Published var suggestedTags: [String] = []
    @Published var isSubmitting: Bool = false
    @Published var isGeneratingTags: Bool = false
    @Published var errorMessage: String?
    @Published var successMessage: String?
    @Published var shouldClose: Bool = false

    private let screenshotManager = ScreenshotManager()
    private var tagGenerationTask: Task<Void, Never>?

    struct AttachmentItem: Identifiable {
        let id = UUID()
        let image: NSImage
        var isUploading: Bool = false
    }

    // MARK: - Screenshot

    func captureScreenshot(hidePanel: (() -> Void)?, showPanel: (() -> Void)?) async {
        hidePanel?()
        try? await Task.sleep(nanoseconds: 200_000_000)

        do {
            let image = try await screenshotManager.captureSelection()
            showPanel?()
            addAttachment(image)
        } catch ScreenshotManager.ScreenshotError.cancelled {
            showPanel?()
        } catch {
            showPanel?()
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Attachments

    func addAttachment(_ image: NSImage) {
        let item = AttachmentItem(image: image)
        attachments.append(item)
        generateTagsIfEnabled(for: image)
    }

    func removeAttachment(id: UUID) {
        attachments.removeAll { $0.id == id }
    }

    // MARK: - Tag Generation

    private func generateTagsIfEnabled(for image: NSImage) {
        guard AppSettings.shared.autoTaggingEnabled else { return }

        let provider = AppSettings.shared.aiProvider
        let hasKey = provider == "openai"
            ? !AppSettings.shared.openAIApiKey.isEmpty
            : !AppSettings.shared.claudeAPIKey.isEmpty
        guard hasKey else { return }

        tagGenerationTask?.cancel()
        tagGenerationTask = Task {
            isGeneratingTags = true
            defer { isGeneratingTags = false }

            do {
                let tags: [String]
                if provider == "openai" {
                    tags = try await OpenAIAPIClient.shared.generateTags(for: image)
                } else {
                    tags = try await ClaudeAPIClient.shared.generateTags(for: image)
                }
                let newTags = tags.filter { !suggestedTags.contains($0) }
                suggestedTags.append(contentsOf: newTags)
            } catch {
                print("Tag generation skipped: \(error.localizedDescription)")
            }
        }
    }

    func insertTag(_ tag: String) {
        let tagText = "#\(tag)"
        if noteText.isEmpty {
            noteText = tagText
        } else if !noteText.hasSuffix(" ") {
            noteText += " \(tagText)"
        } else {
            noteText += tagText
        }
    }

    func dismissSuggestedTag(_ tag: String) {
        suggestedTags.removeAll { $0 == tag }
    }

    // MARK: - Submit

    func submitNote() async {
        guard !noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
              !attachments.isEmpty else { return }
        guard AppSettings.shared.isConfigured else {
            errorMessage = "Serwer Memos nie jest skonfigurowany. Otwórz Ustawienia (prawy klik na ikonie)."
            return
        }

        isSubmitting = true
        defer { isSubmitting = false }

        do {
            // 1. Upload zasobów
            var resources: [MemoResource] = []
            for i in attachments.indices {
                attachments[i].isUploading = true
                let resource = try await MemosAPIClient.shared.uploadResource(image: attachments[i].image)
                resources.append(resource)
                attachments[i].isUploading = false
            }

            // 2. Zbuduj treść notatki
            var content = noteText
            let baseURL = AppSettings.shared.memosServerURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            for resource in resources {
                let filePath = resource.filename.map { "/file/\(resource.name)/\($0)" } ?? "/\(resource.name)"
                let imageMarkdown = "![](\(baseURL)\(filePath))"
                content += content.isEmpty ? imageMarkdown : "\n\(imageMarkdown)"
            }

            // 3. Utwórz notatkę
            _ = try await MemosAPIClient.shared.createMemo(content: content)

            // 4. Powiadomienie + zamknij panel
            sendSaveNotification(content: noteText, hasAttachments: !attachments.isEmpty)
            NotificationCenter.default.post(name: .memoSaved, object: nil)
            reset()
            shouldClose = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func pasteFromClipboard() {
        let pasteboard = NSPasteboard.general
        if let image = NSImage(pasteboard: pasteboard) {
            addAttachment(image)
        }
    }

    func reset() {
        noteText = ""
        attachments = []
        suggestedTags = []
        shouldClose = false
        tagGenerationTask?.cancel()
    }

    private func sendSaveNotification(content: String, hasAttachments: Bool) {
        let notification = UNMutableNotificationContent()
        notification.title = "Notatka zapisana"
        if !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            notification.body = String(content.prefix(100))
        } else if hasAttachments {
            notification.body = "Obrazek dodany do Memos"
        }
        notification.sound = .default
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: notification,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
