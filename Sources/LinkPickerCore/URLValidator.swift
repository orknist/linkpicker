import Foundation

public struct IncomingLink: Equatable, Sendable {
    /// The URL text that will be opened or copied. Surrounding whitespace is removed.
    /// Path, query, fragment, and percent-encoding are otherwise unchanged.
    public var original: String
    public var scheme: String
    public var host: String

    public init(original: String, scheme: String, host: String) {
        self.original = original
        self.scheme = scheme
        self.host = host
    }
}

public enum URLValidator {
    public static let maximumLength = 100_000

    public static func validate(_ raw: String) -> IncomingLink? {
        let original = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !original.isEmpty, original.count <= maximumLength else { return nil }
        guard !original.unicodeScalars.contains(where: isForbiddenScalar) else { return nil }
        guard !original.contains(where: { $0.isWhitespace }) else { return nil }

        guard let separator = original.range(of: "://") else { return nil }
        let schemeToken = String(original[..<separator.lowerBound])
        guard isSchemeToken(schemeToken) else { return nil }
        let scheme = schemeToken.lowercased()
        guard scheme == "http" || scheme == "https" else { return nil }
        guard original[separator.upperBound...].isEmpty == false else { return nil }

        guard let components = URLComponents(string: original) else { return nil }
        guard components.scheme?.lowercased() == scheme else { return nil }
        guard let host = components.host, !host.isEmpty else { return nil }
        guard components.user == nil || !host.isEmpty else { return nil }

        return IncomingLink(original: original, scheme: scheme, host: host)
    }

    /// Scheme token only, for logs. Never returns the rest of the string.
    public static func schemeToken(in raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let separator = trimmed.range(of: ":") else { return nil }
        let token = String(trimmed[..<separator.lowerBound])
        guard isSchemeToken(token) else { return nil }
        return token.lowercased()
    }

    private static func isSchemeToken(_ token: String) -> Bool {
        guard let first = token.unicodeScalars.first, CharacterSet.letters.contains(first) else {
            return false
        }
        let allowed = CharacterSet.letters
            .union(.decimalDigits)
            .union(CharacterSet(charactersIn: "+.-"))
        return token.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    private static func isForbiddenScalar(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value < 0x20 || scalar.value == 0x7F
    }
}
