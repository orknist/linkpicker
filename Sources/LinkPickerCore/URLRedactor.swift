import Foundation

public enum URLRedactor {
    /// Scheme and host only. Path, query, fragment, and userinfo are omitted.
    public static func forLog(_ raw: String) -> String {
        guard let link = URLValidator.validate(raw) else {
            if let scheme = URLValidator.schemeToken(in: raw) {
                return "\(scheme)://…"
            }
            return "invalid-link"
        }
        return "\(link.scheme)://\(link.host)"
    }
}

public enum LogLevel: String, Codable, CaseIterable, Sendable {
    case error
    case info
    case debug

    /// Higher values emit more detail.
    public var verbosity: Int {
        switch self {
        case .error: return 0
        case .info: return 1
        case .debug: return 2
        }
    }

    public static func shouldEmit(message: LogLevel, threshold: LogLevel) -> Bool {
        message.verbosity <= threshold.verbosity
    }
}
