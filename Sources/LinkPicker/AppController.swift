import AppKit
import Foundation
import LinkPickerCore

@MainActor
final class AppController: ObservableObject {
    @Published var session = LinkSession()
    @Published var browsers: [BrowserSnapshot] = []
    @Published var braveByBundleID: [String: BraveUIState] = [:]
    @Published var settings: SettingsSnapshot
    @Published var statusMessage = ""
    @Published var lastSource: SourceApplication?
    @Published var braveLookupComplete = false
    @Published var braveAccessGranted = false

    let logger = DiagnosticLogger()
    let popup = PopupWindowController()
    let settingsWindow = SettingsWindowController()

    private let repository: SettingsRepository
    private let discovery = BrowserDiscoveryService()
    private let launcher = BrowserLaunchService()
    private let clipboard = SystemClipboard()
    private let defaultsService = DefaultBrowserService()
    private let braveService = BraveIntegrationService()
    private var timeoutOverride: TimeInterval?
    private var outstandingLaunches = 0
    private var isRetiring = false
    private var lastReceipt: (raw: String, at: Date)?
    private var braveTask: Task<Void, Never>?
    private var braveBookmark: Data?
    private var braveFolderURL: URL?
    private var braveFolderAccessStarted = false

    init(repository: SettingsRepository) {
        self.repository = repository
        var loaded = repository.load()
        if LoginItemManager.isEnabled() != loaded.launchAtLogin {
            loaded.launchAtLogin = LoginItemManager.isEnabled()
        }
        self.settings = loaded
        self.braveBookmark = repository.braveFolderBookmark()
        self.braveAccessGranted = false
        self.logger.threshold = loaded.loggingLevel
        if let raw = ProcessInfo.processInfo.environment["LINKPICKER_TIMEOUT_SECONDS"] {
            if raw == "never" {
                timeoutOverride = 0
            } else if let seconds = TimeInterval(raw), seconds >= 0 {
                timeoutOverride = seconds
            }
        }
    }

    var environment: RoutingEnvironment {
        RoutingEnvironment(
            settings: settings,
            browsers: browsers,
            selfBundleIdentifier: Bundle.main.bundleIdentifier ?? LinkPickerIdentity.bundleIdentifier,
            timeoutOverride: timeoutOverride
        )
    }

    var rememberedOrigin: CGPoint? {
        guard let x = settings.rememberedOriginX, let y = settings.rememberedOriginY else { return nil }
        return CGPoint(x: x, y: y)
    }

    func start() {
        if LoginItemManager.isEnabled() {
            try? LoginItemManager.setEnabled(false)
            settings.launchAtLogin = false
            persistSettings()
        }
        applyRuntimeAppearance()
        activateSavedBraveFolder()
        refreshBrowsers()
        refreshBrave()
        logger.log(.info, "LinkPicker is ready")
        TraceLog.record("ready")
    }

    func receive(raw: String, source: SourceApplication?, isPreview: Bool = false) {
        let now = Date()
        if let lastReceipt, lastReceipt.raw == raw, now.timeIntervalSince(lastReceipt.at) < 0.15 {
            return
        }
        lastReceipt = (raw, now)
        if browsers.isEmpty {
            refreshBrowsers()
        }
        if let source {
            lastSource = source
        }

        var next = session
        let outcome = next.receive(
            raw: raw,
            source: source,
            isPreview: isPreview,
            at: now,
            environment: environment
        )
        session = next

        switch outcome {
        case .rejected:
            let scheme = URLValidator.schemeToken(in: raw) ?? "invalid"
            logger.log(.info, "Rejected \(scheme) link")
            TraceLog.record("rejected \(scheme)")
        case .droppedByRule:
            logger.log(.info, "Rule discarded \(URLRedactor.forLog(raw))")
            TraceLog.record("dismissed-by-rule")
        case .overflow:
            logger.log(.error, "Dropped a link because the queue is full")
            TraceLog.record("overflow")
        case .handled(let effects):
            logger.log(.info, "Rule handled \(URLRedactor.forLog(raw))")
            perform(effects, advancesQueue: false)
        case .presenting, .queued:
            logger.log(.info, "Queued \(URLRedactor.forLog(raw))")
            TraceLog.record("received \(URLRedactor.forLog(raw))")
            refreshBrave()
            popup.present(controller: self)
        }
    }

    func select(
        bundleIdentifier: String,
        profileDirectory: String?,
        containerName: String?,
        temporaryContainer: Bool
    ) {
        var next = session
        let effects = next.select(
            bundleIdentifier: bundleIdentifier,
            profileDirectory: profileDirectory,
            containerName: containerName,
            temporaryContainer: temporaryContainer,
            environment: environment
        )
        session = next
        guard !effects.isEmpty else {
            popup.present(controller: self)
            return
        }
        perform(effects, advancesQueue: true)
    }

    func copyCurrent() {
        var next = session
        let effects = next.copy()
        session = next
        guard !effects.isEmpty else { return }
        perform(effects, advancesQueue: true)
    }

    func dismissCurrent() {
        var next = session
        next.dismiss(at: Date(), environment: environment)
        session = next
        logger.log(.info, "Dismissed the current link")
        TraceLog.record("dismiss")
        syncPopup()
    }

    func dismissAll() {
        var next = session
        next.dismissAll()
        session = next
        logger.log(.info, "Dismissed the queue")
        TraceLog.record("dismiss-all")
        syncPopup()
    }

    func tick() {
        var next = session
        let outcome = next.tick(at: Date(), environment: environment)
        session = next
        switch outcome {
        case .none:
            break
        case .expiredAndAdvanced:
            logger.log(.info, "Timeout discarded a link without opening it")
            TraceLog.record("timeout-advanced")
            syncPopup()
        case .expiredAndClosed:
            logger.log(.info, "Timeout discarded a link without opening it")
            TraceLog.record("timeout")
            syncPopup()
        }
    }

    func noteInteraction() {
        var next = session
        next.noteUserInteraction()
        session = next
    }

    func remember(origin: CGPoint) {
        guard settings.popupAnchor == .remembered else { return }
        settings.rememberedOriginX = origin.x
        settings.rememberedOriginY = origin.y
        persistSettings()
    }

    func refreshBrowsers() {
        let identity = Bundle.main.bundleIdentifier ?? LinkPickerIdentity.bundleIdentifier
        let bundleURL = Bundle.main.bundleURL.pathExtension == "app" ? Bundle.main.bundleURL : nil
        let found = discovery.discover(selfBundleIdentifier: identity, selfBundleURL: bundleURL)
        browsers = found.browsers
        logger.log(.debug, "Discovered \(browsers.count) browsers")
    }

    func refreshBrave(reportResult: Bool = false) {
        braveTask?.cancel()
        let targets = browsers.filter(\.isBrave)
        let offerProfiles = settings.offerBraveProfiles
        let offerContainers = settings.offerBraveContainers
        let folder = braveFolderURL
        braveLookupComplete = targets.isEmpty
        braveTask = Task.detached(priority: .userInitiated) { [targets, offerProfiles, offerContainers, folder] in
            let service = BraveIntegrationService()
            var map: [String: BraveUIState] = [:]
            for browser in targets {
                if Task.isCancelled { return }
                map[browser.bundleIdentifier] = service.load(
                    bundleURL: browser.bundleURL,
                    offerProfiles: offerProfiles,
                    offerContainers: offerContainers,
                    accessibleFolder: folder
                )
            }
            let finished = map
            await MainActor.run {
                guard !Task.isCancelled else { return }
                self.braveByBundleID = finished
                self.braveLookupComplete = true
                self.braveAccessGranted = finished.values.contains(where: \.storageReadable)
                if reportResult {
                    self.statusMessage = self.braveStatusSummary()
                }
            }
        }
    }

    func updateSettings(_ mutate: (inout SettingsSnapshot) -> Void) {
        mutate(&settings)
        logger.threshold = settings.loggingLevel
        persistSettings()
        applyRuntimeAppearance()
    }

    func requestDefaultBrowser() {
        statusMessage = "Waiting for the system confirmation…"
        Task {
            let message = await defaultsService.requestDefaultBrowser()
            statusMessage = message
            refreshBrowsers()
        }
    }

    func openDefaultBrowserSettings() {
        defaultsService.openDefaultBrowserSettings()
    }

    func revealAppForFullDiskAccess() {
        statusMessage = "In Full Disk Access, click +, select the LinkPicker app Finder just showed,\nand turn it on. Then click Refresh."
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
        openFullDiskAccessSettings()
    }

    func openFullDiskAccessSettings() {
        let candidates = [
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles",
            "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
        ]
        for raw in candidates {
            guard let url = URL(string: raw) else { continue }
            if NSWorkspace.shared.open(url) { return }
        }
        statusMessage = "Open System Settings, then Privacy & Security, then Full Disk Access."
    }

    func showSettings() {
        applyRuntimeAppearance()
        settingsWindow.show(controller: self)
    }

    func retireIfIdle() {
        guard !isRetiring, outstandingLaunches == 0 else { return }
        guard !popup.isVisible, !settingsWindow.isVisible else { return }
        isRetiring = true
        NSApp.terminate(nil)
    }

    func showPreview() {
        receive(
            raw: "https://example.com/linkpicker-preview?source=linkpicker#preview",
            source: nil,
            isPreview: true
        )
    }

    func resetSettings() {
        try? LoginItemManager.setEnabled(false)
        settings = repository.reset()
        settings.launchAtLogin = false
        repository.save(settings)
        braveBookmark = nil
        braveAccessGranted = false
        releaseBraveFolder()
        logger.threshold = settings.loggingLevel
        statusMessage = "Settings were reset. The system default browser was not changed."
        applyRuntimeAppearance()
    }

    func diagnosticsText() -> String {
        let identity = Bundle.main.bundleIdentifier ?? LinkPickerIdentity.bundleIdentifier
        let registered = defaultsService.isRegisteredHandler(bundleIdentifier: identity)
        let defaultName = defaultsService.currentDefaultDisplayName() ?? "Unknown"
        let defaultID = defaultsService.currentDefaultBundleIdentifier() ?? "unknown"
        var lines = [
            "LinkPicker \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? LinkPickerIdentity.version)",
            "Bundle: \(Bundle.main.bundleURL.path)",
            "Bundle ID: \(identity)",
            "Registered for HTTPS: \(registered ? "yes" : "no")",
            "Default browser: \(defaultName) (\(defaultID))",
            "LinkPicker is default: \(defaultsService.isCurrentAppDefault() ? "yes" : "no")",
            "Browsers:"
        ]
        if browsers.isEmpty {
            lines.append("- none")
        } else {
            for browser in browsers {
                lines.append("- \(browser.displayName) [\(browser.bundleIdentifier)] default=\(browser.isDefault) brave=\(browser.isBrave) launch=\(browser.canLaunch)")
            }
        }
        for (bundleID, state) in braveByBundleID {
            lines.append("Brave \(bundleID) version \(state.version)")
            lines.append("Container switch: \(state.supportsContainerSwitch ? "yes" : "no")")
            lines.append("Temporary container: \(state.supportsTemporaryContainer ? "yes" : "no")")
            lines.append("Profiles: \(state.profiles.map(\.displayName).joined(separator: ", "))")
            if !state.storageNote.isEmpty {
                lines.append(state.storageNote)
            }
            for profile in state.profiles {
                let names = profile.containers.map(\.name).joined(separator: ", ")
                lines.append("Containers in \(profile.displayName): \(names.isEmpty ? "none" : names)")
            }
        }
        lines.append("Recent log:")
        lines.append(contentsOf: logger.lines.suffix(30))
        return lines.joined(separator: "\n")
    }

    func printDiagnostics(to path: String? = nil) {
        refreshBrowsers()
        let targets = browsers.filter(\.isBrave)
        var map: [String: BraveUIState] = [:]
        for browser in targets {
            map[browser.bundleIdentifier] = braveService.load(
                bundleURL: browser.bundleURL,
                offerProfiles: settings.offerBraveProfiles,
                offerContainers: settings.offerBraveContainers,
                accessibleFolder: braveFolderURL
            )
        }
        braveByBundleID = map
        let text = diagnosticsText() + "\n"
        if let path {
            try? text.write(toFile: path, atomically: true, encoding: .utf8)
        } else {
            FileHandle.standardOutput.write(Data(text.utf8))
        }
    }

    private func perform(_ effects: [SessionEffect], advancesQueue: Bool) {
        for effect in effects {
            switch effect {
            case .launch(let plan):
                let style = plan.style == .openURL ? "openURL" : "arguments"
                logger.log(.info, "Opening in \(plan.bundleIdentifier) via \(style)")
                TraceLog.record("launch \(plan.bundleIdentifier) \(style)")
                outstandingLaunches += 1
                launcher.launch(plan) { [weak self] error in
                    Task { @MainActor in
                        guard let self else { return }
                        self.outstandingLaunches -= 1
                        if let error {
                            self.logger.log(.error, "Browser launch failed for \(plan.bundleIdentifier)")
                            TraceLog.record("launch-failed \(plan.bundleIdentifier)")
                            if advancesQueue {
                                var next = self.session
                                next.noteLaunchFailed("Couldn't open \(self.displayName(for: plan)). Nothing else was opened.")
                                self.session = next
                                self.popup.present(controller: self)
                            }
                            _ = error
                        } else if advancesQueue {
                            self.finishQueueAction(rememberBrowser: plan.bundleIdentifier)
                        }
                        if !advancesQueue {
                            self.retireIfIdle()
                        }
                    }
                }
            case .copyToClipboard(let value):
                do {
                    try clipboard.copyExact(value)
                    logger.log(.info, "Copied \(URLRedactor.forLog(value))")
                    TraceLog.record("copy")
                    if advancesQueue {
                        finishQueueAction(rememberBrowser: nil)
                    }
                } catch {
                    logger.log(.error, "Clipboard copy failed")
                    TraceLog.record("copy-failed")
                    if advancesQueue {
                        var next = session
                        next.noteCopyFailed("Couldn't copy the link.")
                        session = next
                        popup.present(controller: self)
                    }
                }
            }
        }
    }

    private func finishQueueAction(rememberBrowser: String?) {
        if let rememberBrowser, settings.rememberLastBrowser {
            settings.lastBrowserBundleID = rememberBrowser
            persistSettings()
        }
        var next = session
        next.confirmHandled(at: Date(), environment: environment)
        session = next
        logger.log(.info, "Closed the picker without opening another browser")
        syncPopup()
    }

    private func syncPopup() {
        if session.state.current == nil {
            popup.close()
            retireIfIdle()
        } else {
            popup.present(controller: self)
        }
    }

    private func displayName(for plan: LaunchPlan) -> String {
        browsers.first { $0.bundleIdentifier == plan.bundleIdentifier }?.displayName ?? "that browser"
    }

    private func persistSettings() {
        repository.save(settings)
    }

    private func activateSavedBraveFolder() {
        guard let braveBookmark else { return }
        var stale = false
        guard let url = try? URL(
            resolvingBookmarkData: braveBookmark,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ) else { return }
        holdBraveFolder(url)
    }

    private func holdBraveFolder(_ url: URL) {
        if braveFolderAccessStarted {
            braveFolderURL?.stopAccessingSecurityScopedResource()
        }
        braveFolderURL = url
        braveFolderAccessStarted = url.startAccessingSecurityScopedResource()
    }

    private func releaseBraveFolder() {
        if braveFolderAccessStarted {
            braveFolderURL?.stopAccessingSecurityScopedResource()
        }
        braveFolderURL = nil
        braveFolderAccessStarted = false
    }

    private func braveStatusSummary() -> String {
        let profiles = braveByBundleID.values.filter(\.installed).flatMap(\.profiles)
        if profiles.isEmpty {
            return braveByBundleID.values.compactMap { $0.storageNote.isEmpty ? nil : $0.storageNote }.first
                ?? "No Brave profiles were found."
        }
        let containers = profiles.flatMap(\.containers).count
        return "Found \(profiles.count) Brave profiles and \(containers) containers."
    }

    private func applyRuntimeAppearance() {
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
        switch settings.appearance {
        case .system:
            NSApp.appearance = nil
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}
