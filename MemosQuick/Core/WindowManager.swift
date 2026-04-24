import AppKit
import SwiftUI

final class WindowManager {
    private var quickCapturePanel: QuickCapturePanel?

    func toggleQuickCapture() {
        if let panel = quickCapturePanel, panel.isVisible {
            panel.orderOut(nil)
        } else {
            showQuickCapture()
        }
    }

    func showQuickCapture(withText text: String = "") {
        if quickCapturePanel == nil {
            quickCapturePanel = QuickCapturePanel()
        }
        guard let panel = quickCapturePanel else { return }
        if !text.isEmpty {
            panel.prefill(text: text)
        }
        positionNearCursor(panel)
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func hideQuickCapture() {
        quickCapturePanel?.orderOut(nil)
    }

    private func positionNearCursor(_ panel: NSPanel) {
        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first {
            NSMouseInRect(mouseLocation, $0.frame, false)
        } ?? NSScreen.main

        guard let screenFrame = screen?.visibleFrame else { return }

        var origin = NSPoint(
            x: mouseLocation.x - panel.frame.width / 2,
            y: mouseLocation.y - panel.frame.height / 2
        )
        origin.x = max(screenFrame.minX, min(origin.x, screenFrame.maxX - panel.frame.width))
        origin.y = max(screenFrame.minY, min(origin.y, screenFrame.maxY - panel.frame.height))
        panel.setFrameOrigin(origin)
    }
}
