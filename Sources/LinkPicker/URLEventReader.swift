import AppKit
import Foundation
import LinkPickerCore

enum URLEventReader {
    private static let senderPID: AEKeyword = 0x73706964 // 'spid'

    static func rawStrings(from event: NSAppleEventDescriptor?) -> [String]? {
        guard let direct = event?.paramDescriptor(forKeyword: keyDirectObject) else { return nil }
        if let value = direct.stringValue, !value.isEmpty {
            return [value]
        }
        guard direct.numberOfItems > 0 else { return nil }
        var strings: [String] = []
        for index in 1...direct.numberOfItems {
            if let value = direct.atIndex(index)?.stringValue, !value.isEmpty {
                strings.append(value)
            }
        }
        return strings.isEmpty ? nil : strings
    }

    static func sourceApplication(from event: NSAppleEventDescriptor?) -> SourceApplication? {
        guard let event else { return nil }
        let pid = event.attributeDescriptor(forKeyword: senderPID)?.int32Value ?? 0
        guard pid > 0, let application = NSRunningApplication(processIdentifier: pid) else { return nil }
        guard let bundleIdentifier = application.bundleIdentifier, !bundleIdentifier.isEmpty else { return nil }
        let lowered = bundleIdentifier.lowercased()
        if lowered.contains("coreservices") || lowered.contains("launchservices") {
            return nil
        }
        let name = application.localizedName ?? bundleIdentifier
        return SourceApplication(bundleIdentifier: bundleIdentifier, displayName: name)
    }
}
