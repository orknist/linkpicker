import Foundation

public enum LinkPickerIdentity {
    public static let bundleIdentifier = "app.linkpicker.macos"
    public static let settingsSuiteName = "app.linkpicker.macos.settings"
    public static let version = "1.0.0"
    public static let maximumQueuedLinks = 20
    /// Brave's `--container=<name>` switch matches a container by name.
    /// It has been part of Brave since 1.93.2 and is unrelated to profiles.
    public static let braveContainerSwitchVersion = (major: 1, minor: 93, patch: 2)
    /// `--temporary-container` arrived in Brave 1.95.
    public static let braveTemporaryContainerVersion = (major: 1, minor: 95, patch: 0)
}

public struct SourceApplication: Equatable, Codable, Sendable {
    public var bundleIdentifier: String
    public var displayName: String

    public init(bundleIdentifier: String, displayName: String) {
        self.bundleIdentifier = bundleIdentifier
        self.displayName = displayName
    }
}
