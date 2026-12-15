import Foundation

public enum CountdownClock {
    public static func remaining(deadline: Date?, at date: Date) -> TimeInterval? {
        guard let deadline else { return nil }
        return deadline.timeIntervalSince(date)
    }

    public static func isExpired(deadline: Date?, at date: Date) -> Bool {
        guard let deadline else { return false }
        return date >= deadline
    }

    /// 1 when the popup appears, 0 at the deadline.
    public static func progress(presentedAt: Date, deadline: Date, at date: Date) -> Double {
        let duration = deadline.timeIntervalSince(presentedAt)
        guard duration > 0 else { return 0 }
        let elapsed = date.timeIntervalSince(presentedAt)
        return min(1, max(0, 1 - (elapsed / duration)))
    }

    public static func displaySeconds(deadline: Date?, at date: Date) -> Int? {
        guard let remaining = remaining(deadline: deadline, at: date) else { return nil }
        if remaining <= 0 { return 0 }
        return Int(ceil(remaining - 0.000_1))
    }
}
