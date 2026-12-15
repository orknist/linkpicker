import Foundation

public struct ParsedBraveProfile: Equatable, Sendable {
    public var directoryName: String
    public var displayName: String
    public var isLastUsed: Bool
    public var isEphemeral: Bool

    public init(directoryName: String, displayName: String, isLastUsed: Bool, isEphemeral: Bool) {
        self.directoryName = directoryName
        self.displayName = displayName
        self.isLastUsed = isLastUsed
        self.isEphemeral = isEphemeral
    }
}

public struct ParsedBraveContainer: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var backgroundColor: Int?

    public init(id: String, name: String, backgroundColor: Int?) {
        self.id = id
        self.name = name
        self.backgroundColor = backgroundColor
    }
}

public struct BraveContainerOption: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var profileDirectory: String
    public var backgroundColor: Int?

    public init(id: String, name: String, profileDirectory: String, backgroundColor: Int?) {
        self.id = id
        self.name = name
        self.profileDirectory = profileDirectory
        self.backgroundColor = backgroundColor
    }
}

public struct BraveProfileOption: Equatable, Sendable, Identifiable {
    public var directoryName: String
    public var displayName: String
    public var isLastUsed: Bool
    public var containers: [BraveContainerOption]

    public var id: String { directoryName }

    public init(
        directoryName: String,
        displayName: String,
        isLastUsed: Bool,
        containers: [BraveContainerOption]
    ) {
        self.directoryName = directoryName
        self.displayName = displayName
        self.isLastUsed = isLastUsed
        self.containers = containers
    }
}

public struct BraveUIState: Equatable, Sendable {
    public var installed: Bool
    public var productDirectory: String?
    public var version: String
    public var containersEnabled: Bool
    public var supportsContainerSwitch: Bool
    public var supportsTemporaryContainer: Bool
    public var profiles: [BraveProfileOption]
    /// Why profile data is empty, when it is. Empty when profiles were read.
    public var storageNote: String
    /// True when Brave's Local State file was actually read.
    public var storageReadable: Bool

    public static let empty = BraveUIState(
        installed: false,
        productDirectory: nil,
        version: "",
        containersEnabled: false,
        supportsContainerSwitch: false,
        supportsTemporaryContainer: false,
        profiles: [],
        storageNote: "",
        storageReadable: false
    )

    public init(
        installed: Bool,
        productDirectory: String?,
        version: String,
        containersEnabled: Bool,
        supportsContainerSwitch: Bool,
        supportsTemporaryContainer: Bool,
        profiles: [BraveProfileOption],
        storageNote: String = "",
        storageReadable: Bool = false
    ) {
        self.installed = installed
        self.productDirectory = productDirectory
        self.version = version
        self.containersEnabled = containersEnabled
        self.supportsContainerSwitch = supportsContainerSwitch
        self.supportsTemporaryContainer = supportsTemporaryContainer
        self.profiles = profiles
        self.storageNote = storageNote
        self.storageReadable = storageReadable
    }
}

public enum BraveDataParser {
    public static let maximumFileBytes = 32 * 1024 * 1024

    public static func profiles(fromLocalState data: Data) -> [ParsedBraveProfile] {
        guard data.count <= maximumFileBytes else { return [] }
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }
        let profile = root["profile"] as? [String: Any]
        let info = profile?["info_cache"] as? [String: Any] ?? [:]
        let lastUsed = profile?["last_used"] as? String
        var parsed: [ParsedBraveProfile] = []
        for (directory, value) in info {
            guard isValidProfileDirectory(directory) else { continue }
            let record = value as? [String: Any] ?? [:]
            let ephemeral = (record["is_ephemeral"] as? Bool) ?? false
            let name = (record["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let display = (name?.isEmpty == false) ? name! : directory
            parsed.append(
                ParsedBraveProfile(
                    directoryName: directory,
                    displayName: display,
                    isLastUsed: directory == lastUsed,
                    isEphemeral: ephemeral
                )
            )
        }
        return parsed.sorted(by: profileSort)
    }

    public static func containers(fromPreferences data: Data) -> (enabled: Bool, containers: [ParsedBraveContainer]) {
        guard data.count <= maximumFileBytes else { return (false, []) }
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return (false, [])
        }
        let brave = root["brave"] as? [String: Any]
        let containers = brave?["containers"] as? [String: Any]
        let enabled = (containers?["enabled"] as? Bool) ?? false
        let list = containers?["list"] as? [[String: Any]] ?? []
        var parsed: [ParsedBraveContainer] = []
        for entry in list {
            guard let id = entry["id"] as? String, !id.isEmpty else { continue }
            guard let name = entry["name"] as? String else { continue }
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard isValidContainerName(trimmed) else { continue }
            let color = entry["background_color"] as? Int
            parsed.append(ParsedBraveContainer(id: id, name: trimmed, backgroundColor: color))
        }
        return (enabled, parsed)
    }

    /// Chromium-aligned Brave builds report versions such as `159.1.101.63`.
    /// Those are newer than the 1.93.2 release that added `--container`.
    public static func supportsContainerSwitch(version: String) -> Bool {
        versionIsAtLeast(version, LinkPickerIdentity.braveContainerSwitchVersion)
    }

    public static func supportsTemporaryContainer(version: String) -> Bool {
        versionIsAtLeast(version, LinkPickerIdentity.braveTemporaryContainerVersion)
    }

    public static func isValidProfileDirectory(_ name: String) -> Bool {
        guard !name.isEmpty, name.count <= 64 else { return false }
        guard !name.hasPrefix("-"), !name.contains("/"), !name.contains("\\"), !name.contains("..") else {
            return false
        }
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 ._()-")
        return name.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    public static func isValidContainerName(_ name: String) -> Bool {
        guard !name.isEmpty, name.count <= 80 else { return false }
        guard !name.hasPrefix("-") else { return false }
        guard !name.contains(where: { $0.isNewline || $0.unicodeScalars.contains(where: { $0.value < 0x20 }) }) else {
            return false
        }
        return true
    }

    private static func versionIsAtLeast(
        _ version: String,
        _ minimum: (major: Int, minor: Int, patch: Int)
    ) -> Bool {
        let parts = version.split(whereSeparator: { $0 == "." || $0 == "-" }).prefix(3).map { Int($0) ?? 0 }
        guard let major = parts.first else { return false }
        // Chromium-aligned Brave version numbers jumped past 100.
        if major >= 100 { return true }
        let minor = parts.count > 1 ? parts[1] : 0
        let patch = parts.count > 2 ? parts[2] : 0
        if major != minimum.major { return major > minimum.major }
        if minor != minimum.minor { return minor > minimum.minor }
        return patch >= minimum.patch
    }

    private static func profileSort(_ lhs: ParsedBraveProfile, _ rhs: ParsedBraveProfile) -> Bool {
        if lhs.directoryName == "Default" { return true }
        if rhs.directoryName == "Default" { return false }
        return lhs.directoryName.localizedStandardCompare(rhs.directoryName) == .orderedAscending
    }
}

public enum BraveUIStateBuilder {
    public static func build(
        profiles: [ParsedBraveProfile],
        containersByDirectory: [String: (enabled: Bool, containers: [ParsedBraveContainer])],
        version: String,
        productDirectory: String?,
        offerProfiles: Bool,
        offerContainers: Bool
    ) -> BraveUIState {
        let usable = profiles.filter { !$0.isEphemeral }
        let supportsContainers = BraveDataParser.supportsContainerSwitch(version: version)
        let supportsTemporary = BraveDataParser.supportsTemporaryContainer(version: version)
        let anyEnabled = containersByDirectory.values.contains { $0.enabled || !$0.containers.isEmpty }
        let names = usable.map(\.displayName)
        let duplicateNames = Set(names.filter { name in names.filter { $0 == name }.count > 1 })

        _ = offerProfiles
        let options: [BraveProfileOption] = usable.map { profile in
            let display = duplicateNames.contains(profile.displayName)
                ? "\(profile.displayName) (\(profile.directoryName))"
                : profile.displayName
            let parsed = containersByDirectory[profile.directoryName]?.containers ?? []
            let containers = offerContainers && supportsContainers
                ? parsed.map {
                    BraveContainerOption(
                        id: "\(profile.directoryName)/\( $0.id)",
                        name: $0.name,
                        profileDirectory: profile.directoryName,
                        backgroundColor: $0.backgroundColor
                    )
                }
                : []
            return BraveProfileOption(
                directoryName: profile.directoryName,
                displayName: display,
                isLastUsed: profile.isLastUsed,
                containers: containers
            )
        }

        return BraveUIState(
            installed: true,
            productDirectory: productDirectory,
            version: version,
            containersEnabled: anyEnabled,
            supportsContainerSwitch: supportsContainers,
            supportsTemporaryContainer: supportsTemporary && offerContainers,
            profiles: options
        )
    }
}
