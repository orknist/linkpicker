import Foundation
import LinkPickerCore
import XCTest

final class URLValidatorTests: XCTestCase {
    func testPreservesPathQueryFragmentAndEncoding() {
        let raw = "https://example.com/a%20b/c%2Fd?x=1&y=%2F#frag%20ment"
        let link = URLValidator.validate(raw)
        XCTAssertEqual(link?.original, raw)
        XCTAssertEqual(link?.scheme, "https")
        XCTAssertEqual(link?.host, "example.com")
    }

    func testAcceptsHTTPAndUppercaseSchemeWithoutRewritingTheText() {
        let raw = "HTTP://Example.COM/Path"
        let link = URLValidator.validate(raw)
        XCTAssertEqual(link?.original, raw)
        XCTAssertEqual(link?.scheme, "http")
    }

    func testTrimsOnlySurroundingWhitespace() {
        let link = URLValidator.validate("  https://example.com/a  ")
        XCTAssertEqual(link?.original, "https://example.com/a")
    }

    func testAcceptsLocalHostsAndUserinfo() {
        XCTAssertNotNil(URLValidator.validate("http://localhost:8080/health"))
        XCTAssertNotNil(URLValidator.validate("https://127.0.0.1/path"))
        XCTAssertNotNil(URLValidator.validate("https://[::1]/"))
        XCTAssertEqual(
            URLValidator.validate("https://user:secret@example.com/private")?.original,
            "https://user:secret@example.com/private"
        )
    }

    func testRejectsUnsupportedSchemes() {
        for raw in [
            "javascript:alert(1)",
            "file:///etc/passwd",
            "data:text/html,hi",
            "ftp://example.com/file",
            "linkpicker://open",
            "about:blank",
            "blob:https://example.com/id"
        ] {
            XCTAssertNil(URLValidator.validate(raw), raw)
        }
    }

    func testRejectsMalformedLinks() {
        for raw in ["", "   ", "https://", "https:///missing-host", "http:// example.com", "notaurl", "https://ex ample.com"] {
            XCTAssertNil(URLValidator.validate(raw), raw)
        }
    }

    func testSchemeTokenDoesNotIncludeTheRestOfTheLink() {
        XCTAssertEqual(URLValidator.schemeToken(in: "javascript:alert(document.cookie)"), "javascript")
        XCTAssertNil(URLValidator.schemeToken(in: "not a url"))
    }

    func testRedactorOmitsPathQueryAndUserinfo() {
        XCTAssertEqual(
            URLRedactor.forLog("https://user:secret@example.com/private?token=abc#frag"),
            "https://example.com"
        )
        XCTAssertEqual(URLRedactor.forLog("javascript:alert(1)"), "javascript://…")
        XCTAssertFalse(URLRedactor.forLog("https://user:secret@example.com/x").contains("secret"))
    }
}

final class BrowserCatalogTests: XCTestCase {
    func testRemovesDuplicatesAndPrefersApplicationsFolder() {
        let browsers = BrowserCatalog.browsers(
            from: [
                application(id: "com.google.Chrome", name: "Google Chrome", path: "/Users/me/Chrome.app"),
                application(id: "com.google.Chrome", name: "Google Chrome", path: "/Applications/Google Chrome.app"),
                application(id: "com.apple.Safari", name: "Safari", path: "/Applications/Safari.app")
            ],
            defaultBundleIdentifier: "com.apple.Safari",
            selfBundleIdentifier: "app.linkpicker.macos",
            selfBundleURL: nil
        )
        XCTAssertEqual(browsers.map(\.bundleIdentifier), ["com.apple.Safari", "com.google.Chrome"])
        XCTAssertEqual(browsers.first { $0.bundleIdentifier == "com.google.Chrome" }?.bundleURL.path, "/Applications/Google Chrome.app")
        XCTAssertTrue(browsers.first { $0.bundleIdentifier == "com.apple.Safari" }?.isDefault == true)
        XCTAssertFalse(browsers.first { $0.bundleIdentifier == "com.google.Chrome" }?.isDefault == true)
    }

    func testExcludesSelfHelpersAgentsAndUnrelatedApps() {
        let browsers = BrowserCatalog.browsers(
            from: [
                application(id: "app.linkpicker.macos", name: "LinkPicker", path: "/Applications/LinkPicker.app"),
                application(id: "com.google.Chrome.helper", name: "Chrome Helper", path: "/Applications/Google Chrome.app/Contents/Frameworks/Helper.app"),
                application(id: "com.tinyspeck.slackmacgap", name: "Slack", path: "/Applications/Slack.app", html: false),
                application(id: "se.johnste.finicky", name: "Finicky", path: "/Applications/Finicky.app", agent: true),
                application(id: "com.brave.Browser", name: "Brave Browser", path: "/Applications/Brave Browser.app")
            ],
            defaultBundleIdentifier: "com.brave.Browser",
            selfBundleIdentifier: "app.linkpicker.macos",
            selfBundleURL: URL(fileURLWithPath: "/Applications/LinkPicker.app")
        )
        XCTAssertEqual(browsers.map(\.bundleIdentifier), ["com.brave.Browser"])
        XCTAssertTrue(browsers[0].isBrave)
        XCTAssertTrue(browsers[0].isDefault)
    }

    func testIncludesUnknownBrowserThatDeclaresHTML() {
        let browsers = BrowserCatalog.browsers(
            from: [
                application(
                    id: "app.example.obscure",
                    name: "Obscure",
                    path: "/Applications/Obscure.app",
                    html: true,
                    xhtml: true,
                    knownSchemes: ["https"]
                )
            ],
            defaultBundleIdentifier: nil,
            selfBundleIdentifier: "app.linkpicker.macos",
            selfBundleURL: nil
        )
        XCTAssertEqual(browsers.map(\.displayName), ["Obscure"])
    }

    func testExcludesAppsThatOnlyClaimHTML() {
        let browsers = BrowserCatalog.browsers(
            from: [
                application(
                    id: "com.googlecode.iterm2",
                    name: "iTerm2",
                    path: "/Applications/iTerm.app",
                    html: true,
                    xhtml: false
                )
            ],
            defaultBundleIdentifier: nil,
            selfBundleIdentifier: "app.linkpicker.macos",
            selfBundleURL: nil
        )
        XCTAssertTrue(browsers.isEmpty)
    }

    func testMetadataReaderKeepsDisplayNameAndMarksHTTPSHandlers() throws {
        let plist: [String: Any] = [
            "CFBundleIdentifier": "com.example.Browser",
            "CFBundleDisplayName": "Example Browser",
            "LSUIElement": false,
            "CFBundleURLTypes": [
                ["CFBundleURLSchemes": ["https", "http"]]
            ],
            "CFBundleDocumentTypes": [
                ["LSItemContentTypes": ["public.html"]]
            ],
            "NSUserActivityTypes": ["NSUserActivityTypeBrowsingWeb"]
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        let record = try XCTUnwrap(ApplicationMetadataReader.record(
            from: data,
            bundleURL: URL(fileURLWithPath: "/Applications/Example Browser.app"),
            canLaunch: true,
            registeredForHTTPS: true
        ))
        XCTAssertEqual(record.displayName, "Example Browser")
        XCTAssertTrue(record.urlSchemes.contains("https"))
        XCTAssertTrue(record.contentTypes.contains("public.html"))
        XCTAssertTrue(BrowserCatalog.isBrowser(record, selfBundleIdentifier: "app.linkpicker.macos", selfBundleURL: nil))
    }

    private func application(
        id: String,
        name: String,
        path: String,
        html: Bool = true,
        xhtml: Bool = true,
        agent: Bool = false,
        knownSchemes: Set<String> = ["http", "https"]
    ) -> DiscoveredApplication {
        var types: Set<String> = []
        if html { types.insert("public.html") }
        if xhtml { types.insert("public.xhtml") }
        return DiscoveredApplication(
            bundleIdentifier: id,
            displayName: name,
            bundleURL: URL(fileURLWithPath: path),
            urlSchemes: knownSchemes,
            contentTypes: types,
            activityTypes: html && xhtml ? ["NSUserActivityTypeBrowsingWeb"] : [],
            isAgent: agent,
            canLaunch: true
        )
    }
}
