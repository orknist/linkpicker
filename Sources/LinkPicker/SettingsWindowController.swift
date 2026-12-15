import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var hosting: NSHostingView<SettingsHost>?
    private weak var controller: AppController?

    var isVisible: Bool {
        window?.isVisible == true
    }

    func show(controller: AppController) {
        self.controller = controller
        let window = ensureWindow(controller: controller)
        hosting?.rootView = SettingsHost(controller: controller)
        NSApp.activate(ignoringOtherApps: true)
        if !window.isVisible {
            window.center()
        }
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        DispatchQueue.main.async { [weak controller] in
            controller?.retireIfIdle()
        }
    }

    private func ensureWindow(controller: AppController) -> NSWindow {
        if let window {
            return window
        }
        let hosting = NSHostingView(rootView: SettingsHost(controller: controller))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: SettingsMetrics.contentWidth, height: 540),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "LinkPicker Settings"
        window.contentView = hosting
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.setContentSize(NSSize(width: SettingsMetrics.contentWidth, height: 480))
        self.hosting = hosting
        self.window = window
        return window
    }
}

struct SettingsWindowFitter: NSViewRepresentable {
    var revision: String

    func makeNSView(context: Context) -> NSView {
        let view = SettingsFitView()
        view.schedule()
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        (nsView as? SettingsFitView)?.schedule()
    }
}

private final class SettingsFitView: NSView {
    private var scheduled = false
    private var snapshotCount = 0

    func schedule() {
        guard !scheduled else { return }
        scheduled = true
        DispatchQueue.main.async { [weak self] in
            self?.scheduled = false
            self?.fit()
        }
    }

    private func fit() {
        guard let window, let content = window.contentView else { return }
        content.layoutSubtreeIfNeeded()
        let fitted = content.fittingSize
        guard fitted.width > 200, fitted.height > 200 else { return }
        let limit = (window.screen ?? NSScreen.main)?.visibleFrame.height ?? 1000
        let target = NSSize(width: SettingsMetrics.contentWidth, height: min(ceil(fitted.height), max(480, limit - 96)))
        let current = window.contentRect(forFrameRect: window.frame).size
        guard abs(current.width - target.width) > 1 || abs(current.height - target.height) > 1 else {
            writeSnapshotIfRequested()
            return
        }
        var frame = window.frame
        let contentRect = NSRect(origin: .zero, size: target)
        let next = window.frameRect(forContentRect: contentRect)
        let top = frame.maxY
        frame.size = next.size
        frame.origin.y = top - frame.height
        if let visible = (window.screen ?? NSScreen.main)?.visibleFrame {
            if frame.maxY > visible.maxY {
                frame.origin.y = visible.maxY - frame.height
            }
            if frame.minY < visible.minY {
                frame.origin.y = visible.minY
            }
            if frame.minX < visible.minX {
                frame.origin.x = visible.minX
            }
        }
        window.setFrame(frame, display: true)
        writeSnapshotIfRequested()
    }

    private func writeSnapshotIfRequested() {
        guard ProcessInfo.processInfo.environment["LINKPICKER_SETTINGS_TOUR"] == "1",
              let view = window?.contentView,
              view.bounds.width > 1,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        snapshotCount += 1
        let url = URL(fileURLWithPath: "/tmp/lp-settings-\(snapshotCount).png")
        try? data.write(to: url)
    }
}

private struct SettingsHost: View {
    @ObservedObject var controller: AppController

    var body: some View {
        SettingsRoot()
            .environmentObject(controller)
    }
}
