import Foundation
import LinkPickerCore
import XCTest

final class BraveAndLaunchTests: XCTestCase {
    func testParsesProfilesAndSkipsInvalidDirectories() throws {
        let json = """
        {
          "profile": {
            "last_used": "Profile 1",
            "info_cache": {
              "Default": {"name": "Personal", "is_ephemeral": false},
              "Profile 1": {"name": "Work", "is_ephemeral": false},
              "Guest Profile": {"name": "Guest", "is_ephemeral": true},
              "../etc": {"name": "Bad", "is_ephemeral": false}
            }
          }
        }
        """.data(using: .utf8)!
        let profiles = BraveDataParser.profiles(fromLocalState: json)
        XCTAssertEqual(profiles.map(\.directoryName), ["Default", "Guest Profile", "Profile 1"])
        XCTAssertTrue(profiles.first { $0.directoryName == "Profile 1" }?.isLastUsed == true)
        XCTAssertFalse(profiles.contains { $0.directoryName.contains("..") })
    }

    func testParsesContainersSeparatelyFromProfiles() throws {
        let json = """
        {
          "brave": {
            "containers": {
              "enabled": true,
              "list": [
                {"id": "work", "name": "Work", "icon": 1, "background_color": 16711680},
                {"id": "bad", "name": "-injected", "icon": 1, "background_color": 1},
                {"name": "missing-id"}
              ]
            }
          }
        }
        """.data(using: .utf8)!
        let parsed = BraveDataParser.containers(fromPreferences: json)
        XCTAssertTrue(parsed.enabled)
        XCTAssertEqual(parsed.containers.map(\.name), ["Work"])
        XCTAssertEqual(parsed.containers[0].id, "work")
    }

    func testContainerFlagVersionGate() {
        XCTAssertFalse(BraveDataParser.supportsContainerSwitch(version: "1.92.100"))
        XCTAssertTrue(BraveDataParser.supportsContainerSwitch(version: "1.93.2"))
        XCTAssertFalse(BraveDataParser.supportsTemporaryContainer(version: "1.93.2"))
        XCTAssertTrue(BraveDataParser.supportsTemporaryContainer(version: "1.95.0"))
        XCTAssertTrue(BraveDataParser.supportsContainerSwitch(version: "159.1.101.63"))
        XCTAssertTrue(BraveDataParser.supportsTemporaryContainer(version: "159.1.101.63"))
    }

    func testBuilderKeepsProfileAndContainerApart() {
        let state = BraveUIStateBuilder.build(
            profiles: [
                ParsedBraveProfile(directoryName: "Default", displayName: "Personal", isLastUsed: false, isEphemeral: false),
                ParsedBraveProfile(directoryName: "Profile 1", displayName: "Work", isLastUsed: true, isEphemeral: false),
                ParsedBraveProfile(directoryName: "Guest Profile", displayName: "Guest", isLastUsed: false, isEphemeral: true)
            ],
            containersByDirectory: [
                "Profile 1": (true, [ParsedBraveContainer(id: "social", name: "Social", backgroundColor: 255)])
            ],
            version: "159.1.101.63",
            productDirectory: "BraveSoftware/Brave-Browser",
            offerProfiles: true,
            offerContainers: true
        )
        XCTAssertEqual(state.profiles.map(\.directoryName), ["Default", "Profile 1"])
        XCTAssertEqual(state.profiles[1].containers.map(\.name), ["Social"])
        XCTAssertEqual(state.profiles[1].containers[0].profileDirectory, "Profile 1")
        XCTAssertTrue(state.profiles[0].containers.isEmpty)
        XCTAssertTrue(state.supportsContainerSwitch)
        XCTAssertTrue(state.supportsTemporaryContainer)
    }

    func testPlainBrowserOpenDoesNotAddArguments() throws {
        let plan = try plan(brave: false, profile: nil, container: nil, temporary: false)
        XCTAssertEqual(plan.style, .openURL)
        XCTAssertTrue(plan.arguments.isEmpty)
        XCTAssertEqual(plan.originalURL, sampleURL)
        XCTAssertEqual(plan.bundleIdentifier, "com.apple.Safari")
    }

    func testBraveProfileDoesNotSelectAContainer() throws {
        let plan = try plan(brave: true, profile: "Profile 1", container: nil, temporary: false)
        XCTAssertEqual(plan.style, .applicationArguments)
        XCTAssertEqual(plan.arguments, ["--profile-directory=Profile 1", sampleURL])
        XCTAssertFalse(plan.arguments.contains { $0.hasPrefix("--container=") })
    }

    func testBraveContainerIncludesItsProfileAndTheOriginalURLOnce() throws {
        let plan = try plan(brave: true, profile: "Default", container: "Work", temporary: false)
        XCTAssertEqual(
            plan.arguments,
            ["--profile-directory=Default", "--container=Work", sampleURL]
        )
        XCTAssertEqual(plan.arguments.filter { $0 == sampleURL }.count, 1)
    }

    func testTemporaryContainerIsNotANamedContainer() throws {
        let plan = try plan(brave: true, profile: "Default", container: nil, temporary: true)
        XCTAssertEqual(plan.arguments, ["--profile-directory=Default", "--temporary-container", sampleURL])
        XCTAssertFalse(plan.arguments.contains { $0.hasPrefix("--container=") })
    }

    func testContainerOnAnotherBrowserIsRejected() {
        let request = LaunchRequest(
            bundleIdentifier: "com.apple.Safari",
            applicationURL: URL(fileURLWithPath: "/Applications/Safari.app"),
            displayName: "Safari",
            originalURL: sampleURL,
            isBrave: false,
            profileDirectory: nil,
            containerName: "Work",
            temporaryContainer: false
        )
        XCTAssertEqual(
            LaunchPlanner.plan(request, selfBundleIdentifier: "app.linkpicker.macos"),
            .failure(.notBrave)
        )
    }

    func testRejectsProfileValuesThatCouldAddFlags() {
        XCTAssertFalse(BraveDataParser.isValidProfileDirectory("--user-data-dir=/tmp"))
        XCTAssertFalse(BraveDataParser.isValidProfileDirectory("../Default"))
        XCTAssertFalse(BraveDataParser.isValidContainerName("-container"))
        XCTAssertFalse(BraveDataParser.isValidContainerName("Work\n--incognito"))
    }

    func testRefusesToTargetLinkPicker() {
        let request = LaunchRequest(
            bundleIdentifier: "app.linkpicker.macos",
            applicationURL: URL(fileURLWithPath: "/Applications/LinkPicker.app"),
            displayName: "LinkPicker",
            originalURL: sampleURL,
            isBrave: false,
            profileDirectory: nil,
            containerName: nil,
            temporaryContainer: false
        )
        XCTAssertEqual(
            LaunchPlanner.plan(request, selfBundleIdentifier: "app.linkpicker.macos"),
            .failure(.targetsSelf)
        )
    }

    private let sampleURL = "https://example.com/a%2Fb?x=1#frag"

    private func plan(
        brave: Bool,
        profile: String?,
        container: String?,
        temporary: Bool
    ) throws -> LaunchPlan {
        let request = LaunchRequest(
            bundleIdentifier: brave ? "com.brave.Browser" : "com.apple.Safari",
            applicationURL: URL(fileURLWithPath: brave ? "/Applications/Brave Browser.app" : "/Applications/Safari.app"),
            displayName: brave ? "Brave Browser" : "Safari",
            originalURL: sampleURL,
            isBrave: brave,
            profileDirectory: profile,
            containerName: container,
            temporaryContainer: temporary
        )
        return try LaunchPlanner.plan(request, selfBundleIdentifier: "app.linkpicker.macos").get()
    }
}
