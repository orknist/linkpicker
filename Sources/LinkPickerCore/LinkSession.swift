import Foundation

public struct QueuedLink: Equatable, Identifiable, Sendable {
    public var id: UUID
    public var link: IncomingLink
    public var source: SourceApplication?
    public var isPreview: Bool

    public init(id: UUID = UUID(), link: IncomingLink, source: SourceApplication?, isPreview: Bool) {
        self.id = id
        self.link = link
        self.source = source
        self.isPreview = isPreview
    }
}

public struct SessionState: Equatable, Sendable {
    public var current: QueuedLink?
    public var waiting: [QueuedLink]
    public var presentedAt: Date?
    public var deadline: Date?
    /// The user clicked the popup, so the countdown stays visible at zero and does not close it.
    public var countdownHeld: Bool
    public var errorMessage: String?
    public var isPerformingAction: Bool

    public init(
        current: QueuedLink? = nil,
        waiting: [QueuedLink] = [],
        presentedAt: Date? = nil,
        deadline: Date? = nil,
        countdownHeld: Bool = false,
        errorMessage: String? = nil,
        isPerformingAction: Bool = false
    ) {
        self.current = current
        self.waiting = waiting
        self.presentedAt = presentedAt
        self.deadline = deadline
        self.countdownHeld = countdownHeld
        self.errorMessage = errorMessage
        self.isPerformingAction = isPerformingAction
    }

    public var waitingCount: Int { waiting.count }
}

public struct RoutingEnvironment: Equatable, Sendable {
    public var settings: SettingsSnapshot
    public var browsers: [BrowserSnapshot]
    public var selfBundleIdentifier: String
    /// When set, replaces the persisted timeout for this process only.
    public var timeoutOverride: TimeInterval?

    public init(
        settings: SettingsSnapshot,
        browsers: [BrowserSnapshot],
        selfBundleIdentifier: String,
        timeoutOverride: TimeInterval? = nil
    ) {
        self.settings = settings
        self.browsers = browsers
        self.selfBundleIdentifier = selfBundleIdentifier
        self.timeoutOverride = timeoutOverride
    }

    public var timeoutSeconds: TimeInterval? {
        if let timeoutOverride {
            return timeoutOverride > 0 ? timeoutOverride : nil
        }
        return settings.timeout.seconds
    }
}

public enum SessionEffect: Equatable, Sendable {
    case launch(LaunchPlan)
    case copyToClipboard(String)
}

public enum ReceiveOutcome: Equatable, Sendable {
    case rejected
    case droppedByRule
    case overflow
    case handled([SessionEffect])
    case presenting
    case queued(position: Int)
}

public enum TickOutcome: Equatable, Sendable {
    case none
    case expiredAndAdvanced
    case expiredAndClosed
}

public struct LinkSession: Equatable, Sendable {
    public var state: SessionState
    public var maximumQueueLength: Int

    public init(maximumQueueLength: Int = LinkPickerIdentity.maximumQueuedLinks) {
        self.state = SessionState()
        self.maximumQueueLength = maximumQueueLength
    }

    public mutating func receive(
        raw: String,
        source: SourceApplication?,
        isPreview: Bool,
        at date: Date,
        environment: RoutingEnvironment
    ) -> ReceiveOutcome {
        guard let link = URLValidator.validate(raw) else { return .rejected }
        let item = QueuedLink(id: UUID(), link: link, source: source, isPreview: isPreview)

        if !isPreview {
            switch RuleEngine.action(for: source, rules: environment.settings.rules) {
            case .showPicker:
                break
            case .copyURL:
                return .handled([.copyToClipboard(link.original)])
            case .dismiss:
                return .droppedByRule
            case .openInBrowser(let bundleIdentifier, let profile, let container, let temporary):
                if case .plan(let plan) = makePlan(
                    bundleIdentifier: bundleIdentifier,
                    profileDirectory: profile,
                    containerName: container,
                    temporaryContainer: temporary,
                    originalURL: link.original,
                    environment: environment
                ) {
                    return .handled([.launch(plan)])
                }
            }
        }
        return enqueue(item, at: date, environment: environment)
    }

    public mutating func select(
        bundleIdentifier: String,
        profileDirectory: String?,
        containerName: String?,
        temporaryContainer: Bool,
        environment: RoutingEnvironment
    ) -> [SessionEffect] {
        guard let original = state.current?.link.original, !state.isPerformingAction else { return [] }
        switch makePlan(
            bundleIdentifier: bundleIdentifier,
            profileDirectory: profileDirectory,
            containerName: containerName,
            temporaryContainer: temporaryContainer,
            originalURL: original,
            environment: environment
        ) {
        case .plan(let plan):
            state.errorMessage = nil
            state.isPerformingAction = true
            state.deadline = nil
            return [.launch(plan)]
        case .rejected(let message):
            state.errorMessage = message
            return []
        }
    }

    public mutating func copy() -> [SessionEffect] {
        guard let current = state.current, !state.isPerformingAction else { return [] }
        state.isPerformingAction = true
        state.deadline = nil
        return [.copyToClipboard(current.link.original)]
    }

    public mutating func confirmHandled(at date: Date, environment: RoutingEnvironment) {
        state.isPerformingAction = false
        state.errorMessage = nil
        advance(at: date, environment: environment)
    }

    public mutating func noteLaunchFailed(_ message: String) {
        state.isPerformingAction = false
        state.errorMessage = message
        state.deadline = nil
    }

    public mutating func noteCopyFailed(_ message: String) {
        state.isPerformingAction = false
        state.errorMessage = message
        state.deadline = nil
    }

    public mutating func dismiss(at date: Date, environment: RoutingEnvironment) {
        guard state.current != nil, !state.isPerformingAction else { return }
        advance(at: date, environment: environment)
    }

    public mutating func dismissAll() {
        guard !state.isPerformingAction else { return }
        state.current = nil
        state.waiting.removeAll()
        state.presentedAt = nil
        state.deadline = nil
        state.countdownHeld = false
        state.errorMessage = nil
    }

    public mutating func tick(at date: Date, environment: RoutingEnvironment) -> TickOutcome {
        guard !state.isPerformingAction, let deadline = state.deadline, date >= deadline else {
            return .none
        }
        let hadWaiting = !state.waiting.isEmpty
        advance(at: date, environment: environment)
        if state.current == nil { return .expiredAndClosed }
        return hadWaiting ? .expiredAndAdvanced : .expiredAndClosed
    }

    /// A click means the popup is in use. The countdown stays on screen at zero and no longer closes it.
    /// Pointer movement alone does not call this. The next queued link gets its own countdown.
    public mutating func noteUserInteraction() {
        guard state.current != nil, !state.isPerformingAction else { return }
        state.deadline = nil
        state.countdownHeld = true
    }

    private mutating func enqueue(
        _ item: QueuedLink,
        at date: Date,
        environment: RoutingEnvironment
    ) -> ReceiveOutcome {
        let total = (state.current == nil ? 0 : 1) + state.waiting.count
        if total >= maximumQueueLength { return .overflow }
        if state.current == nil {
            present(item, at: date, environment: environment)
            return .presenting
        }
        state.waiting.append(item)
        return .queued(position: state.waiting.count)
    }

    private mutating func advance(at date: Date, environment: RoutingEnvironment) {
        state.isPerformingAction = false
        state.errorMessage = nil
        guard !state.waiting.isEmpty else {
            state.current = nil
            state.presentedAt = nil
            state.deadline = nil
            state.countdownHeld = false
            return
        }
        let next = state.waiting.removeFirst()
        present(next, at: date, environment: environment)
    }

    private mutating func present(_ item: QueuedLink, at date: Date, environment: RoutingEnvironment) {
        state.current = item
        state.presentedAt = date
        state.countdownHeld = false
        state.errorMessage = nil
        if let seconds = environment.timeoutSeconds {
            state.deadline = date.addingTimeInterval(seconds)
        } else {
            state.deadline = nil
        }
    }

    private enum PlanOutcome {
        case plan(LaunchPlan)
        case rejected(String)
    }

    private func makePlan(
        bundleIdentifier: String,
        profileDirectory: String?,
        containerName: String?,
        temporaryContainer: Bool,
        originalURL: String,
        environment: RoutingEnvironment
    ) -> PlanOutcome {
        guard let browser = environment.browsers.first(where: { $0.bundleIdentifier == bundleIdentifier }) else {
            return .rejected("That browser is no longer available.")
        }
        guard browser.canLaunch else {
            return .rejected("\(browser.displayName) can't be opened.")
        }
        let wantsBraveTarget = profileDirectory != nil || containerName != nil || temporaryContainer
        if wantsBraveTarget && !browser.isBrave {
            return .rejected("Profiles and containers are only available in Brave.")
        }
        let request = LaunchRequest(
            bundleIdentifier: browser.bundleIdentifier,
            applicationURL: browser.bundleURL,
            displayName: browser.displayName,
            originalURL: originalURL,
            isBrave: browser.isBrave,
            profileDirectory: profileDirectory,
            containerName: temporaryContainer ? nil : containerName,
            temporaryContainer: temporaryContainer
        )
        switch LaunchPlanner.plan(request, selfBundleIdentifier: environment.selfBundleIdentifier) {
        case .success(let plan):
            return .plan(plan)
        case .failure(.notBrave):
            return .rejected("Profiles and containers are only available in Brave.")
        case .failure(.invalidProfileDirectory):
            return .rejected("That Brave profile can't be selected.")
        case .failure(.invalidContainerName):
            return .rejected("That Brave container can't be selected.")
        case .failure(.targetsSelf):
            return .rejected("LinkPicker won't open itself.")
        case .failure:
            return .rejected("That browser can't be opened.")
        }
    }
}
