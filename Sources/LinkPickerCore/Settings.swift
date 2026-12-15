import Foundation

public enum PopupTimeout: String, Codable, CaseIterable, Sendable {
    case three
    case five
    case eight
    case fifteen
    case never

    public var seconds: TimeInterval? {
        switch self {
        case .three: return 3
        case .five: return 5
        case .eight: return 8
        case .fifteen: return 15
        case .never: return nil
        }
    }

    public var label: String {
        switch self {
        case .three: return "3 seconds"
        case .five: return "5 seconds"
        case .eight: return "8 seconds"
        case .fifteen: return "15 seconds"
        case .never: return "Never close automatically"
        }
    }
}

public enum AppearanceMode: String, Codable, CaseIterable, Sendable {
    case system
    case light
    case dark

    public var label: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
}

public enum LayoutDensity: String, Codable, CaseIterable, Sendable {
    case compact
    case comfortable

    public var label: String {
        switch self {
        case .compact: return "Compact"
        case .comfortable: return "Comfortable"
        }
    }
}

public enum RuleAction: Codable, Equatable, Sendable {
    case showPicker
    case copyURL
    case dismiss
    case openInBrowser(
        bundleIdentifier: String,
        profileDirectory: String?,
        containerName: String?,
        temporaryContainer: Bool
    )

    public var label: String {
        switch self {
        case .showPicker: return "Show picker"
        case .copyURL: return "Copy URL"
        case .dismiss: return "Dismiss"
        case .openInBrowser: return "Open in a browser"
        }
    }
}

public struct AppRule: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var bundleIdentifier: String
    public var displayName: String
    public var isEnabled: Bool
    public var action: RuleAction

    public init(
        id: UUID = UUID(),
        bundleIdentifier: String,
        displayName: String,
        isEnabled: Bool = true,
        action: RuleAction
    ) {
        self.id = id
        self.bundleIdentifier = bundleIdentifier
        self.displayName = displayName
        self.isEnabled = isEnabled
        self.action = action
    }
}

public struct SettingsSnapshot: Codable, Equatable, Sendable {
    public var launchAtLogin: Bool
    public var popupAnchor: PopupAnchor
    public var timeout: PopupTimeout
    public var appearance: AppearanceMode
    public var showBrowserIcons: Bool
    public var showDefaultBrowserIndicator: Bool
    public var showCountdown: Bool
    public var layout: LayoutDensity
    public var rememberLastBrowser: Bool
    public var lastBrowserBundleID: String?
    public var loggingLevel: LogLevel
    public var offerBraveProfiles: Bool
    public var offerBraveContainers: Bool
    public var rules: [AppRule]
    public var didPresentIntroduction: Bool
    public var rememberedOriginX: Double?
    public var rememberedOriginY: Double?

    public static let `default` = SettingsSnapshot(
        launchAtLogin: false,
        popupAnchor: .activeDisplay,
        timeout: .five,
        appearance: .system,
        showBrowserIcons: true,
        showDefaultBrowserIndicator: true,
        showCountdown: true,
        layout: .compact,
        rememberLastBrowser: false,
        lastBrowserBundleID: nil,
        loggingLevel: .info,
        offerBraveProfiles: true,
        offerBraveContainers: true,
        rules: [],
        didPresentIntroduction: false,
        rememberedOriginX: nil,
        rememberedOriginY: nil
    )

    public init(
        launchAtLogin: Bool,
        popupAnchor: PopupAnchor,
        timeout: PopupTimeout,
        appearance: AppearanceMode,
        showBrowserIcons: Bool,
        showDefaultBrowserIndicator: Bool,
        showCountdown: Bool,
        layout: LayoutDensity,
        rememberLastBrowser: Bool,
        lastBrowserBundleID: String?,
        loggingLevel: LogLevel,
        offerBraveProfiles: Bool,
        offerBraveContainers: Bool,
        rules: [AppRule],
        didPresentIntroduction: Bool,
        rememberedOriginX: Double?,
        rememberedOriginY: Double?
    ) {
        self.launchAtLogin = launchAtLogin
        self.popupAnchor = popupAnchor
        self.timeout = timeout
        self.appearance = appearance
        self.showBrowserIcons = showBrowserIcons
        self.showDefaultBrowserIndicator = showDefaultBrowserIndicator
        self.showCountdown = showCountdown
        self.layout = layout
        self.rememberLastBrowser = rememberLastBrowser
        self.lastBrowserBundleID = lastBrowserBundleID
        self.loggingLevel = loggingLevel
        self.offerBraveProfiles = offerBraveProfiles
        self.offerBraveContainers = offerBraveContainers
        self.rules = rules
        self.didPresentIntroduction = didPresentIntroduction
        self.rememberedOriginX = rememberedOriginX
        self.rememberedOriginY = rememberedOriginY
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = SettingsSnapshot.default
        launchAtLogin = try container.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? defaults.launchAtLogin
        popupAnchor = try container.decodeIfPresent(PopupAnchor.self, forKey: .popupAnchor) ?? defaults.popupAnchor
        timeout = try container.decodeIfPresent(PopupTimeout.self, forKey: .timeout) ?? defaults.timeout
        appearance = try container.decodeIfPresent(AppearanceMode.self, forKey: .appearance) ?? defaults.appearance
        showBrowserIcons = try container.decodeIfPresent(Bool.self, forKey: .showBrowserIcons) ?? defaults.showBrowserIcons
        showDefaultBrowserIndicator = try container.decodeIfPresent(Bool.self, forKey: .showDefaultBrowserIndicator) ?? defaults.showDefaultBrowserIndicator
        showCountdown = try container.decodeIfPresent(Bool.self, forKey: .showCountdown) ?? defaults.showCountdown
        layout = try container.decodeIfPresent(LayoutDensity.self, forKey: .layout) ?? defaults.layout
        rememberLastBrowser = try container.decodeIfPresent(Bool.self, forKey: .rememberLastBrowser) ?? defaults.rememberLastBrowser
        lastBrowserBundleID = try container.decodeIfPresent(String.self, forKey: .lastBrowserBundleID)
        loggingLevel = try container.decodeIfPresent(LogLevel.self, forKey: .loggingLevel) ?? defaults.loggingLevel
        offerBraveProfiles = try container.decodeIfPresent(Bool.self, forKey: .offerBraveProfiles) ?? defaults.offerBraveProfiles
        offerBraveContainers = try container.decodeIfPresent(Bool.self, forKey: .offerBraveContainers) ?? defaults.offerBraveContainers
        rules = try container.decodeIfPresent([AppRule].self, forKey: .rules) ?? []
        didPresentIntroduction = try container.decodeIfPresent(Bool.self, forKey: .didPresentIntroduction) ?? false
        rememberedOriginX = try container.decodeIfPresent(Double.self, forKey: .rememberedOriginX)
        rememberedOriginY = try container.decodeIfPresent(Double.self, forKey: .rememberedOriginY)
    }
}

public final class SettingsRepository {
    private let defaults: UserDefaults
    private let key = "settingsJSON"
    private let bookmarkKey = "braveFolderBookmark"

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public func braveFolderBookmark() -> Data? {
        defaults.data(forKey: bookmarkKey)
    }

    public func saveBraveFolderBookmark(_ data: Data) {
        defaults.set(data, forKey: bookmarkKey)
    }

    public func clearBraveFolderBookmark() {
        defaults.removeObject(forKey: bookmarkKey)
    }

    public func load() -> SettingsSnapshot {
        guard let data = defaults.data(forKey: key) else { return .default }
        guard let snapshot = try? JSONDecoder().decode(SettingsSnapshot.self, from: data) else {
            return .default
        }
        return snapshot
    }

    public func save(_ snapshot: SettingsSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: key)
    }

    public func reset() -> SettingsSnapshot {
        defaults.removeObject(forKey: key)
        defaults.removeObject(forKey: bookmarkKey)
        return .default
    }
}

public enum RuleEngine {
    public static func action(for source: SourceApplication?, rules: [AppRule]) -> RuleAction {
        guard let source else { return .showPicker }
        guard let rule = rules.first(where: {
            $0.isEnabled && $0.bundleIdentifier == source.bundleIdentifier
        }) else {
            return .showPicker
        }
        return rule.action
    }
}
