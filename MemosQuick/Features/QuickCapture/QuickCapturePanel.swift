import AppKit
import SwiftUI

final class QuickCapturePanel: NSPanel {
    private let viewModel = QuickCaptureViewModel()

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 440),
            styleMask: [
                .titled,
                .closable,
                .fullSizeContentView,
                .nonactivatingPanel
            ],
            backing: .buffered,
            defer: false
        )

        level = .floating
        isFloatingPanel = true
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isMovableByWindowBackground = true
        titlebarAppearsTransparent = true
        titleVisibility = .hidden

        let rootView = QuickCaptureView(onClose: { [weak self] in self?.orderOut(nil) })
            .environmentObject(viewModel)
            .environmentObject(AppSettings.shared)

        let hostingView = NSHostingView(rootView: rootView)
        hostingView.setFrameSize(frame.size)
        contentView = hostingView

        center()
    }

    func prefill(text: String) {
        viewModel.noteText = text
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // ESC
            orderOut(nil)
        } else {
            super.keyDown(with: event)
        }
    }
}
