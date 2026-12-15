import AppKit
import LinkPickerCore
import SwiftUI

struct PopupView: View {
    @ObservedObject var controller: AppController

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.05, paused: controller.session.state.deadline == nil)) { timeline in
            content(at: timeline.date)
        }
    }

    private func content(at date: Date) -> some View {
        let compact = controller.settings.layout == .compact
        let width: CGFloat = compact ? 408 : 468
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: compact ? 8 : 12) {
                header(at: date, compact: compact)
                urlBlock(compact: compact)
                if let message = controller.session.state.errorMessage {
                    Text(message)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color(nsColor: .systemOrange))
                        .fixedSize(horizontal: false, vertical: true)
                        .allowsHitTesting(false)
                        .accessibilityLabel(message)
                }
                browserList(compact: compact)
                footer(compact: compact)
            }
            .padding(.horizontal, compact ? 12 : 16)
            .padding(.top, compact ? 12 : 16)
            .padding(.bottom, compact ? 12 : 16)
            if controller.settings.showCountdown, let fraction = progress(at: date) {
                progressBar(fraction)
            } else if showsHeldCountdown {
                progressBar(0)
            }
        }
        .frame(width: width, alignment: .topLeading)
        .background(WindowDragArea())
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(.white.opacity(0.16), lineWidth: 1)
        }
    }

    private func header(at date: Date, compact _: Bool) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: headerIconSide, height: headerIconSide)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("LinkPicker")
                        .font(.system(size: 13, weight: .semibold))
                    Text(headerSubtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if controller.session.state.waitingCount > 0 {
                    Text("1 of \(controller.session.state.waitingCount + 1)")
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.primary.opacity(0.08), in: Capsule())
                }
                if controller.session.state.current?.isPreview == true {
                    Text("Preview")
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(PopupPalette.accent.opacity(0.16), in: Capsule())
                }
                if controller.settings.showCountdown, let seconds = CountdownClock.displaySeconds(deadline: controller.session.state.deadline, at: date) {
                    countdownRing(seconds: seconds, progress: progress(at: date) ?? 0)
                        .allowsHitTesting(false)
                }
            }
            .allowsHitTesting(false)
            Button {
                controller.dismissCurrent()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .frame(width: 22, height: 22)
                    .background(Color.primary.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
    }

    /// Side length of the header mark, equal to the two-line title block.
    private var headerIconSide: CGFloat {
        let title = NSFont.systemFont(ofSize: 13, weight: .semibold).boundingRectForFont.height
        let subtitle = NSFont.systemFont(ofSize: 11).boundingRectForFont.height
        return (title + subtitle + 1).rounded(.up)
    }

    private var headerSubtitle: String {
        if controller.session.state.deadline == nil, !controller.session.state.countdownHeld {
            return "Stays open until you choose"
        }
        return "Choose where to open it"
    }

    private func urlBlock(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(controller.session.state.current?.link.host ?? "")
                .font(.system(size: compact ? 13 : 14, weight: .medium))
                .lineLimit(1)
                .truncationMode(.middle)
            Text(controller.session.state.current?.link.original ?? "")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .truncationMode(.middle)
                .textSelection(.enabled)
            if let source = controller.session.state.current?.source {
                Text("From \(source.displayName)")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }

    private func browserList(compact: Bool) -> some View {
        let rowHeight: CGFloat = compact ? 40 : 48
        let visible = CGFloat(min(max(controller.browsers.count, 1), 7))
        return ScrollView {
            VStack(spacing: 2) {
                if controller.browsers.isEmpty {
                    Text("No browsers were found.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: rowHeight, alignment: .leading)
                } else {
                    ForEach(Array(controller.browsers.enumerated()), id: \.element.id) { index, browser in
                        browserRow(browser, index: index, compact: compact)
                            .frame(height: rowHeight)
                    }
                }
            }
        }
        .frame(height: visible * rowHeight + 4)
        .scrollIndicators(.automatic)
    }

    private func browserRow(_ browser: BrowserSnapshot, index: Int, compact: Bool) -> some View {
        let iconSize: CGFloat = compact ? 20 : 26
        let brave = braveState(for: browser)
        return HStack(spacing: 8) {
            Button {
                controller.select(
                    bundleIdentifier: browser.bundleIdentifier,
                    profileDirectory: nil,
                    containerName: nil,
                    temporaryContainer: false
                )
            } label: {
                HStack(spacing: 8) {
                    if controller.settings.showBrowserIcons {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: browser.bundleURL.path))
                            .resizable()
                            .frame(width: iconSize, height: iconSize)
                    }
                    Text(browser.displayName)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if controller.settings.showDefaultBrowserIndicator, browser.isDefault {
                        badge("Default")
                    }
                    if controller.settings.rememberLastBrowser,
                       controller.settings.lastBrowserBundleID == browser.bundleIdentifier,
                       !browser.isDefault {
                        Text("Last")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PopupRowButtonStyle())
            .disabled(!browser.canLaunch || controller.session.state.isPerformingAction)
            .opacity(browser.canLaunch ? 1 : 0.45)
            .accessibilityLabel("Open in \(browser.displayName)")
            .accessibilityHint(browser.isDefault ? "System default browser" : "")

            HStack(spacing: 4) {
                if showsBraveChoices(browser) {
                    braveMenu(browser: browser, state: brave)
                }
                if index < 9 {
                    keycap(index + 1)
                }
            }
        }
    }

    private func showsBraveChoices(_ browser: BrowserSnapshot) -> Bool {
        guard browser.isBrave, let state = braveState(for: browser) else { return false }
        if !state.storageReadable, state.profiles.isEmpty { return true }
        if controller.settings.offerBraveProfiles, state.profiles.count > 1 { return true }
        guard controller.settings.offerBraveContainers, state.supportsContainerSwitch else { return false }
        return state.profiles.contains { profile in
            !profile.containers.isEmpty || state.supportsTemporaryContainer
        }
    }

    private func keycap(_ number: Int) -> some View {
        Text("\(number)")
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
            .frame(width: 16, height: 16)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func braveMenu(browser: BrowserSnapshot, state: BraveUIState?) -> some View {
        Menu {
            Button("Open in \(browser.displayName)") {
                controller.select(
                    bundleIdentifier: browser.bundleIdentifier,
                    profileDirectory: nil,
                    containerName: nil,
                    temporaryContainer: false
                )
            }
            if let state, controller.settings.offerBraveProfiles, !state.profiles.isEmpty {
                Divider()
                Text("Profiles")
                ForEach(state.profiles) { profile in
                    Button(profile.isLastUsed ? "\(profile.displayName) · Last used" : profile.displayName) {
                        controller.select(
                            bundleIdentifier: browser.bundleIdentifier,
                            profileDirectory: profile.directoryName,
                            containerName: nil,
                            temporaryContainer: false
                        )
                    }
                }
            }
            if let state, controller.settings.offerBraveContainers, state.supportsContainerSwitch {
                ForEach(state.profiles) { profile in
                    if !profile.containers.isEmpty || state.supportsTemporaryContainer {
                        Divider()
                        Text("Containers · \(profile.displayName)")
                        ForEach(profile.containers) { container in
                            Button(container.name) {
                                controller.select(
                                    bundleIdentifier: browser.bundleIdentifier,
                                    profileDirectory: container.profileDirectory,
                                    containerName: container.name,
                                    temporaryContainer: false
                                )
                            }
                        }
                        if state.supportsTemporaryContainer {
                            Button("Temporary Container") {
                                controller.select(
                                    bundleIdentifier: browser.bundleIdentifier,
                                    profileDirectory: profile.directoryName,
                                    containerName: nil,
                                    temporaryContainer: true
                                )
                            }
                        }
                    }
                }
            }
            if state == nil && !controller.braveLookupComplete {
                Divider()
                Text("Looking up Brave profiles…")
            } else if controller.braveLookupComplete, state?.profiles.isEmpty != false {
                Divider()
                Button("Full Disk Access in Settings…") {
                    controller.showSettings()
                }
            }
        } label: {
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .bold))
                .frame(width: 16, height: 16)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(controller.session.state.isPerformingAction)
        .accessibilityLabel("Brave profiles and containers")
        .help("Profiles and containers are separate. A profile opens with --profile-directory. A container opens with --container.")
    }

    private func footer(compact: Bool) -> some View {
        HStack(spacing: 8) {
            Button {
                controller.copyCurrent()
            } label: {
                Label("Copy URL", systemImage: "doc.on.doc")
                    .font(.system(size: 12, weight: .medium))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PopupFooterButtonStyle())
            .disabled(controller.session.state.isPerformingAction)

            Button {
                controller.dismissCurrent()
            } label: {
                Label("Dismiss", systemImage: "escape")
                    .font(.system(size: 12, weight: .medium))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PopupFooterButtonStyle())
            .disabled(controller.session.state.isPerformingAction)
        }
        .controlSize(compact ? .small : .regular)
    }

    private func countdownRing(seconds: Int, progress: Double) -> some View {
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.12), lineWidth: 2)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(PopupPalette.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(max(seconds, 0))")
                .font(.system(size: 9, weight: .semibold).monospacedDigit())
        }
        .frame(width: 26, height: 26)
        .accessibilityLabel("\(max(seconds, 0)) seconds remaining")
    }

    private func progressBar(_ progress: Double) -> some View {
        GeometryReader { proxy in
            Rectangle()
                .fill(PopupPalette.accent)
                .frame(width: max(0, proxy.size.width * progress), height: 3)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .frame(height: 3)
        .background(Color.primary.opacity(0.08))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var showsHeldCountdown: Bool {
        controller.settings.showCountdown
            && controller.session.state.countdownHeld
            && controller.environment.timeoutSeconds != nil
    }

    private func progress(at date: Date) -> Double? {
        guard let presented = controller.session.state.presentedAt,
              let deadline = controller.session.state.deadline else {
            return nil
        }
        return CountdownClock.progress(presentedAt: presented, deadline: deadline, at: date)
    }

    private func braveState(for browser: BrowserSnapshot) -> BraveUIState? {
        guard browser.isBrave else { return nil }
        return controller.braveByBundleID[browser.bundleIdentifier]
    }

    private func badge(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.primary.opacity(0.08), in: Capsule())
    }
}

private struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { WindowDragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

private final class WindowDragView: NSView {
    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct PopupRowButtonStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(configuration.isPressed ? Color.primary.opacity(0.12) : (hovering ? Color.primary.opacity(0.07) : .clear))
            )
            .onHover { hovering = $0 }
    }
}

private struct PopupFooterButtonStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(configuration.isPressed ? Color.primary.opacity(0.14) : (hovering ? Color.primary.opacity(0.08) : Color.primary.opacity(0.05)))
            )
            .onHover { hovering = $0 }
    }
}

enum PopupPalette {
    static let accent = Color(nsColor: NSColor(name: nil, dynamicProvider: { appearance in
        let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return dark
            ? NSColor(srgbRed: 0.62, green: 0.76, blue: 1, alpha: 1)
            : NSColor(srgbRed: 0.18, green: 0.38, blue: 0.86, alpha: 1)
    }))
}
