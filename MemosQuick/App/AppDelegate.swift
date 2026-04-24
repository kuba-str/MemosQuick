import AppKit
import SwiftUI
import CoreGraphics
import UserNotifications

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let hotkeyManager = HotkeyManager()
    private let windowManager = WindowManager()
    private var settingsWindow: NSWindow?

    private var recentMemos: [Memo] = []
    private var todayCount: Int = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupStatusItem()
        setupGlobalHotkeys()
        requestScreenCapturePermission()
        requestNotificationPermission()
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(onMemoSaved),
            name: .memoSaved,
            object: nil
        )

        Task { await refreshRecentMemos() }
    }

    private func requestScreenCapturePermission() {
        if !CGPreflightScreenCaptureAccess() {
            CGRequestScreenCaptureAccess()
        }
    }

    private func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    @objc private func onMemoSaved() {
        Task { await refreshRecentMemos() }
    }

    private func refreshRecentMemos() async {
        guard AppSettings.shared.isConfigured else { return }
        do {
            let memos = try await MemosAPIClient.shared.fetchRecentMemos(limit: 5)
            await MainActor.run {
                self.recentMemos = memos
                self.todayCount = memos.filter { $0.isFromToday }.count
            }
        } catch {
            // Nie blokuj na błędzie sieci
        }
    }

    // MARK: - Status Item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(
                systemSymbolName: "note.text.badge.plus",
                accessibilityDescription: "MemosQuick"
            )
            button.action = #selector(statusItemClicked)
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
    }

    @objc private func statusItemClicked() {
        let event = NSApp.currentEvent!
        if event.type == .rightMouseUp {
            showStatusMenu()
        } else {
            toggleQuickCapturePanel()
        }
    }

    private func showStatusMenu() {
        let menu = NSMenu()

        let newNoteItem = NSMenuItem(
            title: "Nowa notatka  ⌘⌥N",
            action: #selector(toggleQuickCapturePanel),
            keyEquivalent: ""
        )
        newNoteItem.target = self
        menu.addItem(newNoteItem)

        let quickShotItem = NSMenuItem(
            title: "Szybki screenshot  ⌘⌥S",
            action: #selector(quickScreenshotAction),
            keyEquivalent: ""
        )
        quickShotItem.target = self
        menu.addItem(quickShotItem)

        let clipItem = NSMenuItem(
            title: "Wklej tekst do Memos  ⌘⌥V",
            action: #selector(openWithClipboardText),
            keyEquivalent: ""
        )
        clipItem.target = self
        menu.addItem(clipItem)

        menu.addItem(.separator())

        // Statystyki dnia
        if todayCount > 0 {
            let statsItem = NSMenuItem(title: "Dziś: \(todayCount) notatk\(todayCount == 1 ? "a" : (todayCount < 5 ? "i" : ""))", action: nil, keyEquivalent: "")
            statsItem.isEnabled = false
            menu.addItem(statsItem)
            menu.addItem(.separator())
        }

        // Ostatnie notatki
        if !recentMemos.isEmpty {
            let headerItem = NSMenuItem(title: "Ostatnie notatki:", action: nil, keyEquivalent: "")
            headerItem.isEnabled = false
            menu.addItem(headerItem)

            for memo in recentMemos.prefix(5) {
                let title = memo.displayTitle
                let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
                item.isEnabled = false
                menu.addItem(item)
            }
            menu.addItem(.separator())
        }

        let settingsItem = NSMenuItem(
            title: "Ustawienia...",
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)
        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Zakończ",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        menu.addItem(quitItem)

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    // MARK: - Hotkeys

    private func setupGlobalHotkeys() {
        hotkeyManager.register(modifiers: [.command, .option], key: .n) { [weak self] in
            DispatchQueue.main.async { self?.toggleQuickCapturePanel() }
        }
        hotkeyManager.register(modifiers: [.command, .option], key: .s) { [weak self] in
            DispatchQueue.main.async { self?.quickScreenshotAction() }
        }
        hotkeyManager.register(modifiers: [.command, .option], key: .v) { [weak self] in
            DispatchQueue.main.async { self?.openWithClipboardText() }
        }
    }

    @objc private func openWithClipboardText() {
        let text = NSPasteboard.general.string(forType: .string) ?? ""
        windowManager.showQuickCapture(withText: text)
    }

    @objc func toggleQuickCapturePanel() {
        windowManager.toggleQuickCapture()
    }

    @objc func quickScreenshotAction() {
        Task { @MainActor in
            windowManager.hideQuickCapture()
            try? await Task.sleep(nanoseconds: 300_000_000)
            do {
                let image = try await ScreenshotManager().captureSelection()
                let resource = try await MemosAPIClient.shared.uploadResource(image: image)
                let baseURL = AppSettings.shared.memosServerURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                let filePath = resource.filename.map { "/file/\(resource.name)/\($0)" } ?? "/\(resource.name)"
                _ = try await MemosAPIClient.shared.createMemo(content: "![](\(baseURL)\(filePath))")
                sendNotification(title: "Screenshot zapisany", body: "Dodano do Memos")
                NotificationCenter.default.post(name: .memoSaved, object: nil)
            } catch ScreenshotManager.ScreenshotError.cancelled {
                // Użytkownik anulował
            } catch {
                sendNotification(title: "Błąd screenshota", body: error.localizedDescription)
            }
        }
    }

    // MARK: - macOS Service

    @objc func addTextToMemos(_ pboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString?>?) {
        guard let text = pboard.string(forType: .string), !text.isEmpty else { return }
        DispatchQueue.main.async {
            self.windowManager.showQuickCapture(withText: text)
        }
    }

    // MARK: - Settings

    @objc private func openSettings() {
        if let win = settingsWindow, win.isVisible {
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let hostingView = NSHostingView(
            rootView: SettingsView()
                .environmentObject(AppSettings.shared)
        )
        hostingView.setFrameSize(NSSize(width: 540, height: 560))

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 540, height: 560),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "MemosQuick — Ustawienia"
        window.contentView = hostingView
        window.center()
        window.isReleasedWhenClosed = false
        settingsWindow = window

        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - Helpers

    private func sendNotification(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
