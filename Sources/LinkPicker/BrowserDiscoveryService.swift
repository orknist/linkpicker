import AppKit
import Foundation
import LinkPickerCore

struct BrowserDiscoveryService {
    func discover(selfBundleIdentifier: String, selfBundleURL: URL?) -> (browsers: [BrowserSnapshot], defaultBundleIdentifier: String?) {
        guard let probe = URL(string: "https://example.com") else { return ([], nil) }
        let urls = NSWorkspace.shared.urlsForApplications(toOpen: probe)
        let defaultURL = NSWorkspace.shared.urlForApplication(toOpen: probe)
        let defaultBundleIdentifier = defaultURL.flatMap { bundleIdentifier(of: $0) }
        let applications = urls.compactMap { record(for: $0) }
        let browsers = BrowserCatalog.browsers(
            from: applications,
            defaultBundleIdentifier: defaultBundleIdentifier,
            selfBundleIdentifier: selfBundleIdentifier,
            selfBundleURL: selfBundleURL
        )
        return (browsers, defaultBundleIdentifier)
    }

    private func record(for bundleURL: URL) -> DiscoveredApplication? {
        let plistURL = bundleURL.appending(path: "Contents/Info.plist")
        guard let data = try? Data(contentsOf: plistURL) else { return nil }
        let executable = executableURL(bundleURL: bundleURL, plistData: data)
        let canLaunch = executable.map { FileManager.default.isExecutableFile(atPath: $0.path) } ?? false
        return ApplicationMetadataReader.record(
            from: data,
            bundleURL: bundleURL,
            canLaunch: canLaunch,
            registeredForHTTPS: true
        )
    }

    private func executableURL(bundleURL: URL, plistData: Data) -> URL? {
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
              let name = plist["CFBundleExecutable"] as? String,
              !name.isEmpty else {
            return nil
        }
        return bundleURL.appending(path: "Contents/MacOS").appending(path: name)
    }

    private func bundleIdentifier(of bundleURL: URL) -> String? {
        let plistURL = bundleURL.appending(path: "Contents/Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let identifier = plist["CFBundleIdentifier"] as? String else {
            return nil
        }
        return identifier
    }
}
