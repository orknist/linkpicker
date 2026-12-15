import AppKit
import Foundation

struct SystemClipboard {
    var pasteboard: NSPasteboard = .general

    func copyExact(_ string: String) throws {
        pasteboard.clearContents()
        guard pasteboard.setString(string, forType: .string) else {
            throw ClipboardError.failed
        }
    }
}

enum ClipboardError: Error {
    case failed
}
