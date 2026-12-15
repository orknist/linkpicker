import AppKit
import LinkPickerCore

@main
enum LinkPickerMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let controller: AppController
    private var pending: [(String, SourceApplication?)] = []
    private var isReady = false
    private var didReceiveURL = false

    override init() {
        let defaults = UserDefaults(suiteName: LinkPickerIdentity.settingsSuiteName) ?? .standard
        controller = AppController(repository: SettingsRepository(defaults: defaults))
        super.init()
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        if CommandLine.arguments.contains("--unregister-login-item") {
            try? LoginItemManager.setEnabled(false)
            Darwin.exit(EXIT_SUCCESS)
        }
        DefaultBrowserService().registerWithLaunchServices()
        let manager = NSAppleEventManager.shared()
        manager.setEventHandler(
            self,
            andSelector: #selector(handleGetURL(_:withReplyEvent:)),
            forEventClass: AEEventClass(0x4755524C),
            andEventID: AEEventID(0x4755524C)
        )
        manager.setEventHandler(
            self,
            andSelector: #selector(handleGetURL(_:withReplyEvent:)),
            forEventClass: AEEventClass(0x57575721),
            andEventID: AEEventID(0x4F55524C)
        )
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if CommandLine.arguments.contains("--diagnose") {
            controller.start()
            let flag = CommandLine.arguments.firstIndex(of: "--diagnose")
            let path = flag.flatMap { index in
                CommandLine.arguments.indices.contains(index + 1) ? CommandLine.arguments[index + 1] : nil
            }
            let output = path?.hasPrefix("-") == true ? nil : path
            controller.printDiagnostics(to: output)
            Darwin.exit(EXIT_SUCCESS)
        }
        isReady = true
        controller.start()
        let buffered = pending
        pending.removeAll()
        for item in buffered {
            didReceiveURL = true
            controller.receive(raw: item.0, source: item.1)
        }
        for argument in CommandLine.arguments.dropFirst() where argument.hasPrefix("http://") || argument.hasPrefix("https://") {
            didReceiveURL = true
            controller.receive(raw: argument, source: nil)
        }
        if CommandLine.arguments.contains("--preview") {
            controller.showPreview()
            return
        }
        // A link event can arrive just after launch. Wait before deciding so a
        // URL open does not also flash Settings.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self else { return }
            if self.didReceiveURL {
                self.controller.retireIfIdle()
            } else {
                self.controller.showSettings()
            }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        let fallback = urls.map(\.absoluteString)
        deliver(event: event, fallback: fallback)
    }

    @objc func handleGetURL(_ event: NSAppleEventDescriptor, withReplyEvent reply: NSAppleEventDescriptor) {
        deliver(event: event, fallback: [])
    }

    private func deliver(event: NSAppleEventDescriptor?, fallback: [String]) {
        let source = URLEventReader.sourceApplication(from: event)
        let strings = URLEventReader.rawStrings(from: event) ?? fallback
        guard !strings.isEmpty else { return }
        didReceiveURL = true
        if isReady {
            for string in strings {
                controller.receive(raw: string, source: source)
            }
        } else {
            for string in strings {
                pending.append((string, source))
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        controller.showSettings()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !controller.popup.isVisible
    }
}
