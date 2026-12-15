import Foundation

public struct LaunchRequest: Equatable, Sendable {
    public var bundleIdentifier: String
    public var applicationURL: URL
    public var displayName: String
    public var originalURL: String
    public var isBrave: Bool
    public var profileDirectory: String?
    public var containerName: String?
    public var temporaryContainer: Bool

    public init(
        bundleIdentifier: String,
        applicationURL: URL,
        displayName: String,
        originalURL: String,
        isBrave: Bool,
        profileDirectory: String?,
        containerName: String?,
        temporaryContainer: Bool
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.applicationURL = applicationURL
        self.displayName = displayName
        self.originalURL = originalURL
        self.isBrave = isBrave
        self.profileDirectory = profileDirectory
        self.containerName = containerName
        self.temporaryContainer = temporaryContainer
    }
}

public struct LaunchPlan: Equatable, Sendable {
    public enum Style: Equatable, Sendable {
        /// One Launch Services open of this exact URL in this application.
        case openURL
        /// A new application instance whose argv carries the flags and the original URL once.
        case applicationArguments
    }

    public var style: Style
    public var applicationURL: URL
    public var bundleIdentifier: String
    public var originalURL: String
    public var arguments: [String]

    public init(
        style: Style,
        applicationURL: URL,
        bundleIdentifier: String,
        originalURL: String,
        arguments: [String]
    ) {
        self.style = style
        self.applicationURL = applicationURL
        self.bundleIdentifier = bundleIdentifier
        self.originalURL = originalURL
        self.arguments = arguments
    }
}

public enum LaunchPlanError: Equatable, Error, Sendable {
    case emptyURL
    case targetsSelf
    case notBrave
    case invalidProfileDirectory
    case invalidContainerName
    case containerUnsupported
}

public enum LaunchPlanner {
    /// Builds a single launch. Profile selection and container selection are separate
    /// argv flags. `--profile-directory` never selects a Brave Container.
    /// `--container=<name>` is Brave's documented switch (1.93.2+) and matches the
    /// container name, not its id. The URL is one argv element, never a shell string.
    public static func plan(
        _ request: LaunchRequest,
        selfBundleIdentifier: String
    ) -> Result<LaunchPlan, LaunchPlanError> {
        guard !request.originalURL.isEmpty else { return .failure(.emptyURL) }
        guard request.bundleIdentifier != selfBundleIdentifier else { return .failure(.targetsSelf) }

        let wantsProfile = request.profileDirectory != nil
        let wantsContainer = request.containerName != nil || request.temporaryContainer
        if wantsProfile || wantsContainer {
            guard request.isBrave, BrowserIdentity.isBraveBundle(request.bundleIdentifier) else {
                return .failure(.notBrave)
            }
        }

        var arguments: [String] = []
        if let directory = request.profileDirectory {
            guard BraveDataParser.isValidProfileDirectory(directory) else {
                return .failure(.invalidProfileDirectory)
            }
            arguments.append("--profile-directory=\(directory)")
        }
        if request.temporaryContainer {
            arguments.append("--temporary-container")
        } else if let container = request.containerName {
            guard BraveDataParser.isValidContainerName(container) else {
                return .failure(.invalidContainerName)
            }
            arguments.append("--container=\(container)")
        }

        if arguments.isEmpty {
            return .success(
                LaunchPlan(
                    style: .openURL,
                    applicationURL: request.applicationURL,
                    bundleIdentifier: request.bundleIdentifier,
                    originalURL: request.originalURL,
                    arguments: []
                )
            )
        }

        arguments.append(request.originalURL)
        let urlCount = arguments.filter { $0 == request.originalURL }.count
        guard urlCount == 1 else { return .failure(.emptyURL) }
        return .success(
            LaunchPlan(
                style: .applicationArguments,
                applicationURL: request.applicationURL,
                bundleIdentifier: request.bundleIdentifier,
                originalURL: request.originalURL,
                arguments: arguments
            )
        )
    }
}
