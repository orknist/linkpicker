import Foundation

public struct DiscoveredApplication: Equatable, Sendable {
    public var bundleIdentifier: String
    public var displayName: String
    public var bundleURL: URL
    public var urlSchemes: Set<String>
    public var contentTypes: Set<String>
    public var activityTypes: Set<String>
    public var isAgent: Bool
    public var canLaunch: Bool

    public init(
        bundleIdentifier: String,
        displayName: String,
        bundleURL: URL,
        urlSchemes: Set<String>,
        contentTypes: Set<String>,
        activityTypes: Set<String>,
        isAgent: Bool,
        canLaunch: Bool
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.displayName = displayName
        self.bundleURL = bundleURL
        self.urlSchemes = urlSchemes
        self.contentTypes = contentTypes
        self.activityTypes = activityTypes
        self.isAgent = isAgent
        self.canLaunch = canLaunch
    }
}

public struct BrowserSnapshot: Equatable, Identifiable, Sendable {
    public var bundleIdentifier: String
    public var displayName: String
    public var bundleURL: URL
    public var isDefault: Bool
    public var isBrave: Bool
    public var canLaunch: Bool

    public var id: String { bundleIdentifier }

    public init(
        bundleIdentifier: String,
        displayName: String,
        bundleURL: URL,
        isDefault: Bool,
        isBrave: Bool,
        canLaunch: Bool
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.displayName = displayName
        self.bundleURL = bundleURL
        self.isDefault = isDefault
        self.isBrave = isBrave
        self.canLaunch = canLaunch
    }
}

public enum BrowserIdentity {
    public static func isBraveBundle(_ bundleIdentifier: String) -> Bool {
        let id = bundleIdentifier.lowercased()
        if id.contains("helper") { return false }
        return id == "com.brave.browser" || id.hasPrefix("com.brave.browser.")
    }

    public static func isKnownBrowserBundle(_ bundleIdentifier: String) -> Bool {
        let id = bundleIdentifier.lowercased()
        if id.contains("helper") || id.contains(".plugin") { return false }
        let prefixes = [
            "com.apple.safari",
            "com.google.chrome",
            "com.brave.browser",
            "com.microsoft.edgemac",
            "com.microsoft.edge",
            "org.mozilla.",
            "company.thebrowser.",
            "com.operasoftware.opera",
            "com.vivaldi.",
            "com.kagi.",
            "org.torproject.",
            "com.duckduckgo.",
            "app.zen-browser.",
            "org.chromium.chromium",
            "com.avast.browser",
            "com.pushplaylabs.sidekick",
            "net.imput.helium"
        ]
        return prefixes.contains { id == $0 || id.hasPrefix($0) }
    }

    public static func sortRank(bundleIdentifier: String) -> Int {
        let id = bundleIdentifier.lowercased()
        if id.hasPrefix("com.brave.") { return 0 }
        if id.hasPrefix("com.apple.safari") { return 1 }
        if id.hasPrefix("com.google.chrome") { return 2 }
        if id.hasPrefix("org.mozilla.") { return 3 }
        if id.hasPrefix("com.microsoft.edge") { return 4 }
        if id.hasPrefix("company.thebrowser.") { return 5 }
        if id.hasPrefix("com.operasoftware.") { return 6 }
        if id.hasPrefix("com.vivaldi.") { return 7 }
        if id.hasPrefix("com.kagi.") { return 8 }
        return 100
    }

    public static func nameLooksLikeBrowser(_ name: String) -> Bool {
        let pattern = "\\b(browser|safari|chrome|chromium|firefox|edge|brave|opera|vivaldi|orion|librewolf|waterfox)\\b"
        return name.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }
}

public enum ApplicationMetadataReader {
    public static func record(
        from plistData: Data,
        bundleURL: URL,
        canLaunch: Bool,
        registeredForHTTPS: Bool
    ) -> DiscoveredApplication? {
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any] else {
            return nil
        }
        return record(from: plist, bundleURL: bundleURL, canLaunch: canLaunch, registeredForHTTPS: registeredForHTTPS)
    }

    public static func record(
        from plist: [String: Any],
        bundleURL: URL,
        canLaunch: Bool,
        registeredForHTTPS: Bool
    ) -> DiscoveredApplication? {
        let bundleIdentifier = (plist["CFBundleIdentifier"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let displayName = preferredName(in: plist, bundleURL: bundleURL)
        var schemes = schemes(in: plist)
        if registeredForHTTPS {
            schemes.insert("https")
        }
        return DiscoveredApplication(
            bundleIdentifier: bundleIdentifier,
            displayName: displayName,
            bundleURL: bundleURL,
            urlSchemes: schemes,
            contentTypes: contentTypes(in: plist),
            activityTypes: activityTypes(in: plist),
            isAgent: (plist["LSUIElement"] as? Bool) ?? false,
            canLaunch: canLaunch
        )
    }

    private static func preferredName(in plist: [String: Any], bundleURL: URL) -> String {
        let candidates = [
            plist["CFBundleDisplayName"] as? String,
            plist["CFBundleName"] as? String
        ]
        for candidate in candidates {
            let trimmed = candidate?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !trimmed.isEmpty { return trimmed }
        }
        return bundleURL.deletingPathExtension().lastPathComponent
    }

    private static func schemes(in plist: [String: Any]) -> Set<String> {
        var result: Set<String> = []
        for entry in plist["CFBundleURLTypes"] as? [[String: Any]] ?? [] {
            for scheme in entry["CFBundleURLSchemes"] as? [String] ?? [] {
                result.insert(scheme.lowercased())
            }
        }
        return result
    }

    private static func contentTypes(in plist: [String: Any]) -> Set<String> {
        var result: Set<String> = []
        for entry in plist["CFBundleDocumentTypes"] as? [[String: Any]] ?? [] {
            for type in entry["LSItemContentTypes"] as? [String] ?? [] {
                result.insert(type)
            }
        }
        return result
    }

    private static func activityTypes(in plist: [String: Any]) -> Set<String> {
        Set(plist["NSUserActivityTypes"] as? [String] ?? [])
    }
}

public enum BrowserCatalog {
    public static func browsers(
        from applications: [DiscoveredApplication],
        defaultBundleIdentifier: String?,
        selfBundleIdentifier: String,
        selfBundleURL: URL?
    ) -> [BrowserSnapshot] {
        var bestByIdentifier: [String: DiscoveredApplication] = [:]
        for application in applications where isBrowser(
            application,
            selfBundleIdentifier: selfBundleIdentifier,
            selfBundleURL: selfBundleURL
        ) {
            let key = dedupeKey(for: application)
            if let existing = bestByIdentifier[key] {
                if preferenceScore(application) > preferenceScore(existing) {
                    bestByIdentifier[key] = application
                }
            } else {
                bestByIdentifier[key] = application
            }
        }

        return bestByIdentifier.values
            .map { application in
                let identifier = application.bundleIdentifier.isEmpty
                    ? dedupeKey(for: application)
                    : application.bundleIdentifier
                return BrowserSnapshot(
                    bundleIdentifier: identifier,
                    displayName: application.displayName,
                    bundleURL: application.bundleURL,
                    isDefault: identifier == defaultBundleIdentifier,
                    isBrave: BrowserIdentity.isBraveBundle(application.bundleIdentifier),
                    canLaunch: application.canLaunch
                )
            }
            .sorted { lhs, rhs in
                let leftRank = BrowserIdentity.sortRank(bundleIdentifier: lhs.bundleIdentifier)
                let rightRank = BrowserIdentity.sortRank(bundleIdentifier: rhs.bundleIdentifier)
                if leftRank != rightRank { return leftRank < rightRank }
                let order = lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName)
                if order != .orderedSame { return order == .orderedAscending }
                return lhs.bundleIdentifier < rhs.bundleIdentifier
            }
    }

    public static func isBrowser(
        _ application: DiscoveredApplication,
        selfBundleIdentifier: String,
        selfBundleURL: URL?
    ) -> Bool {
        if application.bundleIdentifier == selfBundleIdentifier { return false }
        if let selfBundleURL,
           application.bundleURL.standardizedFileURL == selfBundleURL.standardizedFileURL {
            return false
        }
        let identifier = application.bundleIdentifier.lowercased()
        if identifier.contains("helper") || identifier.contains(".plugin") { return false }
        if !application.urlSchemes.contains("https") { return false }
        if BrowserIdentity.isKnownBrowserBundle(application.bundleIdentifier) { return true }
        if application.isAgent { return false }
        let declaresWebDocuments = application.contentTypes.contains("public.html")
            && application.contentTypes.contains("public.xhtml")
        if declaresWebDocuments { return true }
        if application.activityTypes.contains("NSUserActivityTypeBrowsingWeb")
            && application.contentTypes.contains("public.html") {
            return true
        }
        if BrowserIdentity.nameLooksLikeBrowser(application.displayName)
            && application.contentTypes.contains("public.html") {
            return true
        }
        return false
    }

    private static func dedupeKey(for application: DiscoveredApplication) -> String {
        if !application.bundleIdentifier.isEmpty {
            return application.bundleIdentifier
        }
        return "path:" + application.bundleURL.standardizedFileURL.path
    }

    private static func preferenceScore(_ application: DiscoveredApplication) -> Int {
        var score = application.canLaunch ? 100 : 0
        let path = application.bundleURL.path
        if path.hasPrefix("/Applications/") {
            score += 50
        } else if path.hasPrefix("/System/") {
            score += 40
        } else if path.contains("/Applications/") {
            score += 30
        }
        return score
    }
}
