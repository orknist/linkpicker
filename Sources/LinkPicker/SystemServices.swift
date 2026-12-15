import AppKit
import CoreServices
import Foundation
import LinkPickerCore
import ServiceManagement

struct LoginItemManager {
    static func isEnabled() -> Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}

struct DefaultBrowserService {
    func isRegisteredHandler(bundleIdentifier: String) -> Bool {
        handlerBundleIdentifiers().contains(bundleIdentifier)
    }

    func currentDefaultBundleIdentifier() -> String? {
        guard let probe = URL(string: "https://example.com"),
              let url = NSWorkspace.shared.urlForApplication(toOpen: probe) else {
            return nil
        }
        return bundleIdentifier(of: url)
    }

    func currentDefaultDisplayName() -> String? {
        guard let probe = URL(string: "https://example.com"),
              let url = NSWorkspace.shared.urlForApplication(toOpen: probe) else {
            return nil
        }
        return Bundle(url: url)?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? Bundle(url: url)?.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? url.deletingPathExtension().lastPathComponent
    }

    func isCurrentAppDefault() -> Bool {
        currentDefaultBundleIdentifier() == Bundle.main.bundleIdentifier
    }

    /// Asks macOS to present the system confirmation dialog. A declined dialog leaves
    /// the existing default browser in place. HTTP is requested first so a cancellation
    /// does not produce a second prompt for HTTPS.
    func requestDefaultBrowser() async -> String {
        let bundleURL = Bundle.main.bundleURL
        guard bundleURL.pathExtension == "app" else {
            return "LinkPicker has to run from its application bundle before it can become the default browser."
        }
        do {
            try await NSWorkspace.shared.setDefaultApplication(at: bundleURL, toOpenURLsWithScheme: "http")
        } catch {
            return "The system left the current default browser in place."
        }
        do {
            try await NSWorkspace.shared.setDefaultApplication(at: bundleURL, toOpenURLsWithScheme: "https")
        } catch {
            return "HTTP now opens in LinkPicker. HTTPS was left unchanged."
        }
        activateConfirmationAgent()
        return isCurrentAppDefault()
            ? "LinkPicker is the default web browser."
            : "macOS accepted the request. Confirm it if a system dialog is still open."
    }

    func openDefaultBrowserSettings() {
        let candidates = [
            "x-apple.systempreferences:com.apple.Desktop-Settings.extension?DefaultWebBrowser",
            "x-apple.systempreferences:com.apple.settings.Desktop-Settings.extension?DefaultWebBrowser",
            "x-apple.systempreferences:com.apple.Desktop-Settings.extension"
        ]
        for raw in candidates {
            guard let url = URL(string: raw) else { continue }
            if NSWorkspace.shared.open(url) { return }
        }
    }

    func registerWithLaunchServices() {
        _ = LSRegisterURL(Bundle.main.bundleURL as CFURL, true)
    }

    private func handlerBundleIdentifiers() -> [String] {
        guard let probe = URL(string: "https://example.com") else { return [] }
        return NSWorkspace.shared.urlsForApplications(toOpen: probe).compactMap { bundleIdentifier(of: $0) }
    }

    private func bundleIdentifier(of url: URL) -> String? {
        let plistURL = url.appending(path: "Contents/Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return nil
        }
        return plist["CFBundleIdentifier"] as? String
    }

    private func activateConfirmationAgent() {
        let identifier = "com.apple.coreservices.uiagent"
        for application in NSRunningApplication.runningApplications(withBundleIdentifier: identifier) {
            application.activate(options: [.activateAllWindows])
        }
    }
}
