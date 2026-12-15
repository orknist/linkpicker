import CoreGraphics
import Foundation

public enum PopupAnchor: String, Codable, CaseIterable, Sendable {
    case activeDisplay
    case screenUnderMouse
    case nearMouse
    case remembered
}

public struct ScreenFrame: Equatable, Sendable {
    public var frame: CGRect
    public var visibleFrame: CGRect

    public init(frame: CGRect, visibleFrame: CGRect) {
        self.frame = frame
        self.visibleFrame = visibleFrame
    }
}

public enum PopupGeometry {
    public static func origin(
        windowSize: CGSize,
        mode: PopupAnchor,
        screens: [ScreenFrame],
        activeScreenIndex: Int?,
        mouse: CGPoint?,
        rememberedOrigin: CGPoint?
    ) -> CGPoint {
        guard !screens.isEmpty, windowSize.width > 0, windowSize.height > 0 else {
            return .zero
        }

        let active = screen(at: activeScreenIndex, in: screens) ?? screens[0]
        switch mode {
        case .activeDisplay:
            return centered(size: windowSize, in: active.visibleFrame)
        case .screenUnderMouse:
            let screen = screen(containing: mouse, in: screens) ?? active
            return centered(size: windowSize, in: screen.visibleFrame)
        case .nearMouse:
            let screen = screen(containing: mouse, in: screens) ?? active
            let point = mouse ?? CGPoint(x: screen.visibleFrame.midX, y: screen.visibleFrame.midY)
            let proposed = CGPoint(
                x: point.x - windowSize.width / 2,
                y: point.y - windowSize.height / 2
            )
            return clamp(origin: proposed, size: windowSize, to: screen.visibleFrame)
        case .remembered:
            guard let rememberedOrigin else {
                return centered(size: windowSize, in: active.visibleFrame)
            }
            let center = CGPoint(
                x: rememberedOrigin.x + windowSize.width / 2,
                y: rememberedOrigin.y + windowSize.height / 2
            )
            let screen = screen(containing: center, in: screens)
                ?? screen(containing: rememberedOrigin, in: screens)
                ?? active
            return clamp(origin: rememberedOrigin, size: windowSize, to: screen.visibleFrame)
        }
    }

    public static func centered(size: CGSize, in visible: CGRect) -> CGPoint {
        clamp(
            origin: CGPoint(
                x: visible.midX - size.width / 2,
                y: visible.midY - size.height / 2
            ),
            size: size,
            to: visible
        )
    }

    public static func clamp(origin: CGPoint, size: CGSize, to visible: CGRect) -> CGPoint {
        var x = origin.x
        var y = origin.y
        if size.width >= visible.width {
            x = visible.minX
        } else {
            x = min(max(x, visible.minX), visible.maxX - size.width)
        }
        if size.height >= visible.height {
            y = visible.minY
        } else {
            y = min(max(y, visible.minY), visible.maxY - size.height)
        }
        return CGPoint(x: x, y: y)
    }

    private static func screen(at index: Int?, in screens: [ScreenFrame]) -> ScreenFrame? {
        guard let index, screens.indices.contains(index) else { return nil }
        return screens[index]
    }

    private static func screen(containing point: CGPoint?, in screens: [ScreenFrame]) -> ScreenFrame? {
        guard let point else { return nil }
        return screens.first { $0.frame.contains(point) }
    }
}
