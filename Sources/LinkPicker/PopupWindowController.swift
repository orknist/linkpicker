import AppKit
import LinkPickerCore
import SwiftUI

@MainActor
final class PopupWindowController: NSObject, NSWindowDelegate {
    private var panel: LinkPickerPanel?
    private var hosting: NSHostingView<PopupView>?
    private var timer: Timer?
    private var keyMonitor: Any?
    private var mouseMonitor: Any?
    private var programmaticMove = false
    private var closingFromController = false
    private var snapshotCount = 0
    private weak var controller: AppController?

    var isVisible: Bool {
        panel?.isVisible == true
    }

    func present(controller: AppController) {
        NSApp.activate(ignoringOtherApps: true)
        self.controller = controller
        let panel = ensurePanel()
        let hosting = ensureHosting(controller: controller)
        hosting.rootView = PopupView(controller: controller)
        panel.contentView = hosting
        let size = contentSize(for: controller)
        let wasVisible = panel.isVisible
        panel.setContentSize(size)
        hosting.frame = NSRect(origin: .zero, size: size)
        if !wasVisible {
            place(controller: controller)
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            panel.makeKey()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                panel.animator().alphaValue = 1
            }
        }
        startTimer()
        installMonitors()
        scheduleSnapshot()
    }

    func close() {
        timer?.invalidate()
        timer = nil
        removeMonitors()
        closingFromController = true
        panel?.orderOut(nil)
        closingFromController = false
    }

    func windowDidMove(_ notification: Notification) {
        guard !programmaticMove, let panel, let controller else { return }
        controller.remember(origin: panel.frame.origin)
    }

    func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        timer = nil
        removeMonitors()
        if !closingFromController {
            controller?.dismissAll()
        }
    }

    private func ensurePanel() -> LinkPickerPanel {
        if let panel { return panel }
        let panel = LinkPickerPanel(
            contentRect: NSRect(x: 0, y: 0, width: 408, height: 360),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.level = .popUpMenu
        panel.isFloatingPanel = true
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovable = true
        panel.isMovableByWindowBackground = true
        panel.title = "LinkPicker"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.delegate = self
        panel.animationBehavior = .none
        self.panel = panel
        return panel
    }

    private func ensureHosting(controller: AppController) -> NSHostingView<PopupView> {
        if let hosting { return hosting }
        let hosting = NSHostingView(rootView: PopupView(controller: controller))
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        hosting.layer?.cornerRadius = 16
        hosting.layer?.masksToBounds = true
        self.hosting = hosting
        return hosting
    }

    private func contentSize(for controller: AppController) -> NSSize {
        let compact = controller.settings.layout == .compact
        let width: CGFloat = compact ? 408 : 468
        let row: CGFloat = compact ? 40 : 48
        let visible = CGFloat(min(max(controller.browsers.count, 1), 7))
        var height: CGFloat = compact ? 156 : 176
        height += visible * row
        if controller.session.state.errorMessage != nil { height += 40 }
        if controller.session.state.current?.isPreview == true { height += 26 }
        if controller.session.state.current?.source != nil { height += 18 }
        if controller.session.state.waitingCount > 0 { height += 4 }
        if controller.settings.showCountdown, controller.environment.timeoutSeconds != nil {
            height += 3
        }
        return NSSize(width: width, height: height)
    }

    private func place(controller: AppController) {
        guard let panel else { return }
        let screens = NSScreen.screens.map { ScreenFrame(frame: $0.frame, visibleFrame: $0.visibleFrame) }
        let activeIndex = NSScreen.screens.firstIndex { $0 == NSScreen.main }
        let origin = PopupGeometry.origin(
            windowSize: panel.frame.size,
            mode: controller.settings.popupAnchor,
            screens: screens,
            activeScreenIndex: activeIndex,
            mouse: NSEvent.mouseLocation,
            rememberedOrigin: controller.rememberedOrigin
        )
        programmaticMove = true
        panel.setFrameOrigin(origin)
        programmaticMove = false
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.controller?.tick()
            }
        }
        if let timer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    private func installMonitors() {
        if keyMonitor == nil {
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, event.window === self.panel else { return event }
                return self.handleKey(event) ? nil : event
            }
        }
        if mouseMonitor == nil {
            mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
                guard let self, event.window === self.panel else { return event }
                self.controller?.noteInteraction()
                return event
            }
        }
    }

    private func scheduleSnapshot() {
        guard let path = ProcessInfo.processInfo.environment["LINKPICKER_SNAPSHOT_PATH"], !path.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.writeSnapshot(to: path)
        }
    }

    private func writeSnapshot(to path: String) {
        guard let view = panel?.contentView, view.bounds.width > 1, view.bounds.height > 1 else { return }
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        snapshotCount += 1
        let requested = URL(fileURLWithPath: path)
        let destination: URL
        if snapshotCount == 1 {
            destination = requested
        } else {
            let stem = requested.deletingPathExtension().lastPathComponent
            destination = requested.deletingLastPathComponent().appendingPathComponent("\(stem)-\(snapshotCount).png")
        }
        try? data.write(to: destination)
        TraceLog.record("snapshot \(Int(view.bounds.width))x\(Int(view.bounds.height))")
    }

    private func removeMonitors() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if let mouseMonitor {
            NSEvent.removeMonitor(mouseMonitor)
            self.mouseMonitor = nil
        }
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        guard let controller else { return false }
        controller.noteInteraction()
        if event.keyCode == 53 {
            if event.modifierFlags.contains(.shift) {
                controller.dismissAll()
            } else {
                controller.dismissCurrent()
            }
            return true
        }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.command), event.charactersIgnoringModifiers?.lowercased() == "c" {
            controller.copyCurrent()
            return true
        }
        if flags.intersection([.command, .option, .control]).isEmpty,
           let text = event.characters, text.count == 1, let digit = Int(text),
           (1...9).contains(digit) {
            let index = digit - 1
            guard controller.browsers.indices.contains(index) else { return false }
            let browser = controller.browsers[index]
            guard browser.canLaunch else { return true }
            controller.select(
                bundleIdentifier: browser.bundleIdentifier,
                profileDirectory: nil,
                containerName: nil,
                temporaryContainer: false
            )
            return true
        }
        return false
    }
}

final class LinkPickerPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
