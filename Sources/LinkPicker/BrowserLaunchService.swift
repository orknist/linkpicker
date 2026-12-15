import AppKit
import Foundation
import LinkPickerCore

struct BrowserLaunchService {
    func launch(_ plan: LaunchPlan, completion: @escaping (Error?) -> Void) {
        switch plan.style {
        case .openURL:
            guard let url = URL(string: plan.originalURL) else {
                launchApplication(at: plan.applicationURL, arguments: [plan.originalURL], completion: completion)
                return
            }
            let configuration = openConfiguration(arguments: [], newInstance: false)
            NSWorkspace.shared.open(
                [url],
                withApplicationAt: plan.applicationURL,
                configuration: configuration
            ) { _, error in
                completion(error)
            }
        case .applicationArguments:
            launchApplication(at: plan.applicationURL, arguments: plan.arguments, completion: completion)
        }
    }

    private func launchApplication(
        at applicationURL: URL,
        arguments: [String],
        completion: @escaping (Error?) -> Void
    ) {
        let configuration = openConfiguration(arguments: arguments, newInstance: true)
        NSWorkspace.shared.openApplication(at: applicationURL, configuration: configuration) { _, error in
            completion(error)
        }
    }

    private func openConfiguration(arguments: [String], newInstance: Bool) -> NSWorkspace.OpenConfiguration {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        configuration.addsToRecentItems = false
        configuration.hides = false
        configuration.createsNewApplicationInstance = newInstance
        configuration.arguments = arguments
        configuration.promptsUserIfNeeded = false
        return configuration
    }
}
