import Foundation
import LinkPickerCore
import XCTest

final class LinkSessionTests: XCTestCase {
    func testQueueKeepsTheFirstLinkUntilItIsDismissed() {
        var session = LinkSession()
        let environment = environment()
        let now = Date()
        XCTAssertEqual(session.receive(raw: first, source: nil, isPreview: false, at: now, environment: environment), .presenting)
        XCTAssertEqual(session.receive(raw: second, source: nil, isPreview: false, at: now, environment: environment), .queued(position: 1))
        XCTAssertEqual(session.state.current?.link.original, first)
        session.dismiss(at: now.addingTimeInterval(1), environment: environment)
        XCTAssertEqual(session.state.current?.link.original, second)
        session.dismiss(at: now.addingTimeInterval(2), environment: environment)
        XCTAssertNil(session.state.current)
    }

    func testTimeoutDiscardsWithoutLaunchOrCopy() {
        var session = LinkSession()
        let environment = environment(timeout: .three)
        let now = Date()
        _ = session.receive(raw: first, source: nil, isPreview: false, at: now, environment: environment)
        let outcome = session.tick(at: now.addingTimeInterval(3), environment: environment)
        XCTAssertEqual(outcome, .expiredAndClosed)
        XCTAssertNil(session.state.current)
        XCTAssertNil(session.state.deadline)
    }

    func testTimeoutDoesNotFireBeforeTheDeadlineOrWhenDisabled() {
        var session = LinkSession()
        let now = Date()
        _ = session.receive(raw: first, source: nil, isPreview: false, at: now, environment: environment(timeout: .five))
        XCTAssertEqual(session.tick(at: now.addingTimeInterval(4.9), environment: environment(timeout: .five)), .none)
        XCTAssertEqual(session.state.current?.link.original, first)

        var never = LinkSession()
        _ = never.receive(raw: first, source: nil, isPreview: false, at: now, environment: environment(timeout: .never))
        XCTAssertEqual(never.tick(at: now.addingTimeInterval(10_000), environment: environment(timeout: .never)), .none)
        XCTAssertEqual(never.state.current?.link.original, first)
    }

    func testInteractionCancelsTheCountdownUntilTheNextLink() {
        var session = LinkSession()
        let environment = environment(timeout: .five)
        let now = Date()
        _ = session.receive(raw: first, source: nil, isPreview: false, at: now, environment: environment)
        _ = session.receive(raw: second, source: nil, isPreview: false, at: now, environment: environment)
        session.noteUserInteraction()
        XCTAssertNil(session.state.deadline)
        XCTAssertTrue(session.state.countdownHeld)
        XCTAssertEqual(session.tick(at: now.addingTimeInterval(30), environment: environment), .none)
        XCTAssertEqual(session.state.current?.link.original, first)
        session.dismiss(at: now, environment: environment)
        XCTAssertEqual(session.state.current?.link.original, second)
        XCTAssertNotNil(session.state.deadline)
        XCTAssertFalse(session.state.countdownHeld)
    }

    func testSelectionLaunchesOnlyTheChosenBrowserAndKeepsTheLinkUntilConfirmed() {
        var session = LinkSession()
        let environment = environment()
        _ = session.receive(raw: first, source: nil, isPreview: false, at: Date(), environment: environment)
        let effects = session.select(
            bundleIdentifier: "com.apple.Safari",
            profileDirectory: nil,
            containerName: nil,
            temporaryContainer: false,
            environment: environment
        )
        XCTAssertEqual(effects.count, 1)
        guard case .launch(let plan) = effects[0] else {
            return XCTFail("Expected a launch")
        }
        XCTAssertEqual(plan.bundleIdentifier, "com.apple.Safari")
        XCTAssertEqual(plan.originalURL, first)
        XCTAssertEqual(plan.style, .openURL)
        XCTAssertNotNil(session.state.current)
        session.confirmHandled(at: Date(), environment: environment)
        XCTAssertNil(session.state.current)
    }

    func testBraveContainerSelectionCarriesProfileAndDoesNotOpenASecondBrowser() {
        var session = LinkSession()
        let environment = environment()
        _ = session.receive(raw: first, source: nil, isPreview: false, at: Date(), environment: environment)
        let effects = session.select(
            bundleIdentifier: "com.brave.Browser",
            profileDirectory: "Profile 1",
            containerName: "Work",
            temporaryContainer: false,
            environment: environment
        )
        guard case .launch(let plan) = effects.first else {
            return XCTFail("Expected a launch")
        }
        XCTAssertEqual(plan.arguments, ["--profile-directory=Profile 1", "--container=Work", first])
        XCTAssertEqual(plan.bundleIdentifier, "com.brave.Browser")
    }

    func testCopyReturnsTheOriginalAndDoesNotLaunch() {
        var session = LinkSession()
        let environment = environment()
        _ = session.receive(raw: first, source: nil, isPreview: false, at: Date(), environment: environment)
        let effects = session.copy()
        XCTAssertEqual(effects, [.copyToClipboard(first)])
        session.confirmHandled(at: Date(), environment: environment)
        XCTAssertNil(session.state.current)
    }

    func testFailedLaunchStaysOpenWithoutAdvancingTheQueue() {
        var session = LinkSession()
        let environment = environment()
        let now = Date()
        _ = session.receive(raw: first, source: nil, isPreview: false, at: now, environment: environment)
        _ = session.receive(raw: second, source: nil, isPreview: false, at: now, environment: environment)
        _ = session.select(
            bundleIdentifier: "com.apple.Safari",
            profileDirectory: nil,
            containerName: nil,
            temporaryContainer: false,
            environment: environment
        )
        session.noteLaunchFailed("Couldn't open Safari.")
        XCTAssertEqual(session.state.current?.link.original, first)
        XCTAssertEqual(session.state.waiting.map(\.link.original), [second])
        XCTAssertEqual(session.state.errorMessage, "Couldn't open Safari.")
        XCTAssertNil(session.state.deadline)
    }

    func testOverflowDoesNotReplaceThePendingLink() {
        var session = LinkSession(maximumQueueLength: 2)
        let environment = environment()
        let now = Date()
        XCTAssertEqual(session.receive(raw: first, source: nil, isPreview: false, at: now, environment: environment), .presenting)
        XCTAssertEqual(session.receive(raw: second, source: nil, isPreview: false, at: now, environment: environment), .queued(position: 1))
        XCTAssertEqual(session.receive(raw: "https://example.com/third", source: nil, isPreview: false, at: now, environment: environment), .overflow)
        XCTAssertEqual(session.state.current?.link.original, first)
        XCTAssertEqual(session.state.waiting.map(\.link.original), [second])
    }

    func testRulesCanCopyDismissOrOpenWithoutReplacingTheVisibleLink() {
        let source = SourceApplication(bundleIdentifier: "com.example.mail", displayName: "Mail")
        var settings = SettingsSnapshot.default
        settings.rules = [
            AppRule(bundleIdentifier: "com.example.mail", displayName: "Mail", action: .copyURL)
        ]
        var session = LinkSession()
        let now = Date()
        _ = session.receive(raw: first, source: nil, isPreview: false, at: now, environment: environment(settings: settings))
        let outcome = session.receive(raw: second, source: source, isPreview: false, at: now, environment: environment(settings: settings))
        XCTAssertEqual(outcome, .handled([.copyToClipboard(second)]))
        XCTAssertEqual(session.state.current?.link.original, first)

        settings.rules = [
            AppRule(bundleIdentifier: "com.example.mail", displayName: "Mail", action: .dismiss)
        ]
        XCTAssertEqual(
            session.receive(raw: "https://example.com/gone", source: source, isPreview: false, at: now, environment: environment(settings: settings)),
            .droppedByRule
        )
        XCTAssertEqual(session.state.waiting.count, 0)

        settings.rules = [
            AppRule(
                bundleIdentifier: "com.example.mail",
                displayName: "Mail",
                action: .openInBrowser(
                    bundleIdentifier: "com.brave.Browser",
                    profileDirectory: "Default",
                    containerName: nil,
                    temporaryContainer: false
                )
            )
        ]
        let opened = session.receive(raw: second, source: source, isPreview: false, at: now, environment: environment(settings: settings))
        guard case .handled(let effects) = opened, case .launch(let plan) = effects.first else {
            return XCTFail("Expected a ruled launch")
        }
        XCTAssertEqual(plan.arguments, ["--profile-directory=Default", second])
        XCTAssertEqual(session.state.current?.link.original, first)
    }

    func testDismissAllClearsTheQueue() {
        var session = LinkSession()
        let environment = environment()
        let now = Date()
        _ = session.receive(raw: first, source: nil, isPreview: false, at: now, environment: environment)
        _ = session.receive(raw: second, source: nil, isPreview: false, at: now, environment: environment)
        session.dismissAll()
        XCTAssertNil(session.state.current)
        XCTAssertTrue(session.state.waiting.isEmpty)
    }

    func testContainerChoiceOnSafariIsRejected() {
        var session = LinkSession()
        let environment = environment()
        _ = session.receive(raw: first, source: nil, isPreview: false, at: Date(), environment: environment)
        let effects = session.select(
            bundleIdentifier: "com.apple.Safari",
            profileDirectory: nil,
            containerName: "Work",
            temporaryContainer: false,
            environment: environment
        )
        XCTAssertTrue(effects.isEmpty)
        XCTAssertEqual(session.state.errorMessage, "Profiles and containers are only available in Brave.")
        XCTAssertEqual(session.state.current?.link.original, first)
    }

    private let first = "https://example.com/first?q=1#a"
    private let second = "https://example.com/second%20x"

    private func environment(
        timeout: PopupTimeout = .five,
        settings: SettingsSnapshot? = nil
    ) -> RoutingEnvironment {
        var snapshot = settings ?? .default
        snapshot.timeout = timeout
        return RoutingEnvironment(
            settings: snapshot,
            browsers: [
                BrowserSnapshot(
                    bundleIdentifier: "com.brave.Browser",
                    displayName: "Brave Browser",
                    bundleURL: URL(fileURLWithPath: "/Applications/Brave Browser.app"),
                    isDefault: false,
                    isBrave: true,
                    canLaunch: true
                ),
                BrowserSnapshot(
                    bundleIdentifier: "com.apple.Safari",
                    displayName: "Safari",
                    bundleURL: URL(fileURLWithPath: "/Applications/Safari.app"),
                    isDefault: true,
                    isBrave: false,
                    canLaunch: true
                )
            ],
            selfBundleIdentifier: "app.linkpicker.macos"
        )
    }
}

final class SettingsAndGeometryTests: XCTestCase {
    func testSettingsRoundTripAndReset() throws {
        let suite = "app.linkpicker.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let repository = SettingsRepository(defaults: defaults)
        var snapshot = SettingsSnapshot.default
        snapshot.timeout = .fifteen
        snapshot.popupAnchor = .nearMouse
        snapshot.rememberLastBrowser = true
        snapshot.lastBrowserBundleID = "com.brave.Browser"
        snapshot.rules = [
            AppRule(bundleIdentifier: "com.example.mail", displayName: "Mail", action: .copyURL)
        ]
        repository.save(snapshot)
        let loaded = repository.load()
        XCTAssertEqual(loaded.timeout, .fifteen)
        XCTAssertEqual(loaded.popupAnchor, .nearMouse)
        XCTAssertEqual(loaded.rules.first?.action, .copyURL)
        XCTAssertFalse(loaded.rules.isEmpty)
        let encoded = try JSONEncoder().encode(loaded)
        let json = try XCTUnwrap(String(data: encoded, encoding: .utf8))
        XCTAssertFalse(json.contains("http://"))
        XCTAssertFalse(json.contains("https://"))
        XCTAssertEqual(repository.reset().timeout, .five)
        XCTAssertEqual(repository.load().rules.count, 0)
    }

    func testCorruptSettingsFallBackToDefaults() throws {
        let suite = "app.linkpicker.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data("not-json".utf8), forKey: "settingsJSON")
        XCTAssertEqual(SettingsRepository(defaults: defaults).load(), .default)
    }

    func testPartialSettingsKeepNewDefaults() throws {
        let json = #"{"timeout":"eight"}"#.data(using: .utf8)!
        let snapshot = try JSONDecoder().decode(SettingsSnapshot.self, from: json)
        XCTAssertEqual(snapshot.timeout, .eight)
        XCTAssertEqual(snapshot.popupAnchor, .activeDisplay)
        XCTAssertTrue(snapshot.offerBraveContainers)
        XCTAssertFalse(snapshot.launchAtLogin)
    }

    func testPopupCentersOnTheActiveVisibleFrame() {
        let screens = [
            ScreenFrame(
                frame: CGRect(x: 0, y: 0, width: 1000, height: 800),
                visibleFrame: CGRect(x: 0, y: 50, width: 1000, height: 730)
            ),
            ScreenFrame(
                frame: CGRect(x: 1000, y: 0, width: 800, height: 600),
                visibleFrame: CGRect(x: 1000, y: 0, width: 800, height: 580)
            )
        ]
        let size = CGSize(width: 400, height: 300)
        let origin = PopupGeometry.origin(
            windowSize: size,
            mode: .activeDisplay,
            screens: screens,
            activeScreenIndex: 0,
            mouse: CGPoint(x: 1400, y: 200),
            rememberedOrigin: nil
        )
        XCTAssertEqual(origin.x, 300, accuracy: 0.1)
        XCTAssertEqual(origin.y, 265, accuracy: 0.1)

        let near = PopupGeometry.origin(
            windowSize: size,
            mode: .nearMouse,
            screens: screens,
            activeScreenIndex: 0,
            mouse: CGPoint(x: 1400, y: 200),
            rememberedOrigin: nil
        )
        XCTAssertEqual(near.x, 1200, accuracy: 0.1)
        XCTAssertEqual(near.y, 50, accuracy: 0.1)

        let remembered = PopupGeometry.origin(
            windowSize: size,
            mode: .remembered,
            screens: screens,
            activeScreenIndex: 0,
            mouse: nil,
            rememberedOrigin: CGPoint(x: -1000, y: -1000)
        )
        XCTAssertGreaterThanOrEqual(remembered.x, 0)
        XCTAssertGreaterThanOrEqual(remembered.y, 50)
    }

    func testCountdownProgressAndLogLevels() {
        let start = Date()
        let deadline = start.addingTimeInterval(5)
        XCTAssertEqual(CountdownClock.progress(presentedAt: start, deadline: deadline, at: start), 1, accuracy: 0.001)
        XCTAssertEqual(CountdownClock.progress(presentedAt: start, deadline: deadline, at: deadline), 0, accuracy: 0.001)
        XCTAssertEqual(CountdownClock.displaySeconds(deadline: deadline, at: start), 5)
        XCTAssertFalse(CountdownClock.isExpired(deadline: deadline, at: start.addingTimeInterval(4)))
        XCTAssertTrue(CountdownClock.isExpired(deadline: deadline, at: deadline))
        XCTAssertFalse(CountdownClock.isExpired(deadline: nil, at: deadline))
        XCTAssertTrue(LogLevel.shouldEmit(message: .error, threshold: .error))
        XCTAssertFalse(LogLevel.shouldEmit(message: .debug, threshold: .info))
        XCTAssertTrue(LogLevel.shouldEmit(message: .info, threshold: .debug))
    }

    func testRuleEngineUsesTheFirstEnabledMatch() {
        let source = SourceApplication(bundleIdentifier: "com.example.mail", displayName: "Mail")
        let rules = [
            AppRule(bundleIdentifier: "com.example.mail", displayName: "Mail", isEnabled: false, action: .dismiss),
            AppRule(bundleIdentifier: "com.example.mail", displayName: "Mail", action: .copyURL)
        ]
        XCTAssertEqual(RuleEngine.action(for: source, rules: rules), .copyURL)
        XCTAssertEqual(RuleEngine.action(for: nil, rules: rules), .showPicker)
    }
}
