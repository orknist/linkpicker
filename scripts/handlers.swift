import AppKit

let probe = URL(string: "https://example.com")!
let urls = NSWorkspace.shared.urlsForApplications(toOpen: probe)
for url in urls {
    let identifier = Bundle(url: url)?.bundleIdentifier ?? "?"
    print("\(identifier)\t\(url.path)")
}
if let current = NSWorkspace.shared.urlForApplication(toOpen: probe) {
    let identifier = Bundle(url: current)?.bundleIdentifier ?? "?"
    print("DEFAULT\t\(identifier)\t\(current.path)")
}
