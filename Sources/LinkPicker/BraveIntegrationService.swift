import Foundation
import LinkPickerCore

struct BraveIntegrationService: Sendable {
    func load(bundleURL: URL, offerProfiles: Bool, offerContainers: Bool, accessibleFolder: URL?) -> BraveUIState {
        let plistURL = bundleURL.appending(path: "Contents/Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return .empty
        }
        let version = (plist["CFBundleShortVersionString"] as? String) ?? ""
        let productDirectory = (plist["CrProductDirName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let productDirectory, !productDirectory.isEmpty, !productDirectory.contains("..") else {
            return BraveUIState(
                installed: true,
                productDirectory: nil,
                version: version,
                containersEnabled: false,
                supportsContainerSwitch: BraveDataParser.supportsContainerSwitch(version: version),
                supportsTemporaryContainer: BraveDataParser.supportsTemporaryContainer(version: version) && offerContainers,
                profiles: []
            )
        }

        let root = rootURL(productDirectory: productDirectory, accessibleFolder: accessibleFolder)
        let localState = root.appending(path: "Local State")
        let profiles: [ParsedBraveProfile]
        let storageNote: String
        let storageReadable: Bool
        if let data = try? Data(contentsOf: localState), !data.isEmpty {
            profiles = BraveDataParser.profiles(fromLocalState: data)
            storageNote = profiles.isEmpty ? "Brave profile list was empty." : ""
            storageReadable = true
        } else if FileManager.default.fileExists(atPath: localState.path) {
            profiles = []
            storageNote = "macOS is still blocking Brave's profile folder. Full Disk Access does not list LinkPicker on its own: click +, choose the LinkPicker app, turn it on, then Refresh."
            storageReadable = false
        } else if accessibleFolder != nil {
            profiles = []
            storageNote = "The selected folder does not contain Brave's Local State file. Choose the Brave-Browser folder."
            storageReadable = false
        } else {
            profiles = []
            storageNote = "Brave profile data was not found."
            storageReadable = false
        }

        var containers: [String: (enabled: Bool, containers: [ParsedBraveContainer])] = [:]
        for profile in profiles where !profile.isEphemeral {
            let preferences = root.appending(path: profile.directoryName).appending(path: "Preferences")
            if let data = try? Data(contentsOf: preferences) {
                containers[profile.directoryName] = BraveDataParser.containers(fromPreferences: data)
            }
        }

        var state = BraveUIStateBuilder.build(
            profiles: profiles,
            containersByDirectory: containers,
            version: version,
            productDirectory: productDirectory,
            offerProfiles: offerProfiles,
            offerContainers: offerContainers
        )
        state.storageNote = storageNote
        state.storageReadable = storageReadable
        return state
    }

    private func rootURL(productDirectory: String, accessibleFolder: URL?) -> URL {
        let standard = FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Application Support")
            .appending(path: productDirectory)
        let bases = [accessibleFolder, standard].compactMap { $0 }
        for base in bases {
            for candidate in folderCandidates(base, productDirectory: productDirectory) {
                let localState = candidate.appending(path: "Local State")
                if (try? Data(contentsOf: localState)) != nil {
                    return candidate
                }
            }
        }
        return standard
    }

    private func folderCandidates(_ folder: URL, productDirectory: String?) -> [URL] {
        var candidates = [folder, folder.appending(path: "Brave-Browser")]
        if let productDirectory {
            candidates.append(folder.appending(path: productDirectory))
        }
        return candidates
    }
}
