import AppKit
import Foundation
import LinkPickerCore
import os

@MainActor
final class DiagnosticLogger: ObservableObject {
    @Published private(set) var lines: [String] = []
    var threshold: LogLevel = .info

    private let logger = Logger(subsystem: LinkPickerIdentity.bundleIdentifier, category: "app")

    func log(_ level: LogLevel, _ message: String) {
        guard LogLevel.shouldEmit(message: level, threshold: threshold) else { return }
        let stamp = Self.stamp.string(from: Date())
        let line = "\(stamp) [\(level.rawValue)] \(message)"
        lines.append(line)
        if lines.count > 200 {
            lines.removeFirst(lines.count - 200)
        }
        switch level {
        case .error:
            logger.error("\(message, privacy: .public)")
        case .info:
            logger.info("\(message, privacy: .public)")
        case .debug:
            logger.debug("\(message, privacy: .public)")
        }
    }

    private static let stamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()
}

enum TraceLog {
    static func record(_ line: String) {
        guard let path = ProcessInfo.processInfo.environment["LINKPICKER_TRACE_PATH"], !path.isEmpty else {
            return
        }
        let url = URL(fileURLWithPath: path)
        let payload = Data((line + "\n").utf8)
        if FileManager.default.fileExists(atPath: path),
           let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: payload)
        } else {
            try? payload.write(to: url)
        }
    }
}
