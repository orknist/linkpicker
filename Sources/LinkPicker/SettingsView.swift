import AppKit
import LinkPickerCore
import SwiftUI

enum SettingsMetrics {
    static let contentWidth: CGFloat = 540
}

private enum SettingsSection: String, CaseIterable, Identifiable {
    case general, appearance, browsers, rules, advanced

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .appearance: return "Appearance"
        case .browsers: return "Browsers"
        case .rules: return "Rules"
        case .advanced: return "Advanced"
        }
    }
}

struct SettingsRoot: View {
    @EnvironmentObject private var controller: AppController
    @State private var section = SettingsSection.general

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                ForEach(SettingsSection.allCases) { item in
                    Text(item.title)
                        .font(.system(size: 13, weight: section == item ? .semibold : .regular))
                        .foregroundStyle(section == item ? Color.white : Color(nsColor: .labelColor))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            section == item ? Color.accentColor : Color(nsColor: .quaternarySystemFill),
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(Color(nsColor: .separatorColor), lineWidth: section == item ? 0 : 1)
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .onTapGesture { section = item }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAddTraits(section == item ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 6)

            Group {
                switch section {
                case .general:
                    GeneralSettings()
                case .appearance:
                    AppearanceSettings()
                case .browsers:
                    BrowserSettings()
                case .rules:
                    RulesSettings()
                case .advanced:
                    AdvancedSettings()
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(width: SettingsMetrics.contentWidth)
        .frame(maxHeight: settingsHeightLimit)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(nsColor: .windowBackgroundColor))
        .background(SettingsWindowFitter(revision: "\(section.rawValue)-\(controller.braveAccessGranted)"))
        .onAppear(perform: tourSectionsIfRequested)
    }

    private var settingsHeightLimit: CGFloat {
        let screen = NSScreen.main?.visibleFrame.height ?? 1000
        return max(480, screen - 96)
    }

    private func tourSectionsIfRequested() {
        guard ProcessInfo.processInfo.environment["LINKPICKER_SETTINGS_TOUR"] == "1" else { return }
        for (index, next) in SettingsSection.allCases.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45 + Double(index) * 0.7) {
                section = next
            }
        }
    }
}

private struct GeneralSettings: View {
    @EnvironmentObject private var controller: AppController

    var body: some View {
        Form {
            Section {
                Text("LinkPicker asks which browser to use when another app opens a web link.\nNothing opens until you choose.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Section("Popup") {
                Picker("Position", selection: setting(\.popupAnchor)) {
                    Text("Center of the active display").tag(PopupAnchor.activeDisplay)
                    Text("Center of the screen under the pointer").tag(PopupAnchor.screenUnderMouse)
                    Text("Centered on the pointer").tag(PopupAnchor.nearMouse)
                    Text("Remembered position").tag(PopupAnchor.remembered)
                }
                Picker("Timeout", selection: setting(\.timeout)) {
                    ForEach(PopupTimeout.allCases, id: \.self) { timeout in
                        Text(timeout.label).tag(timeout)
                    }
                }
                HStack(spacing: 8) {
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                    Button {
                        controller.showPreview()
                    } label: {
                        Text("Show Test Popup")
                            .frame(maxWidth: .infinity)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            Section("Default browser") {
                LabeledContent("Status") {
                    Text(controller.statusMessage.isEmpty ? defaultStatus : controller.statusMessage)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    Button {
                        controller.requestDefaultBrowser()
                    } label: {
                        Text("Set LinkPicker as Default Browser…")
                            .font(.system(size: 11))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    Button {
                        controller.openDefaultBrowserSettings()
                    } label: {
                        Text("Open Desktop & Dock Settings…")
                            .font(.system(size: 11))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .formStyle(.grouped)
        .padding(12)
    }

    private var defaultStatus: String {
        let service = DefaultBrowserService()
        return service.isCurrentAppDefault()
            ? "LinkPicker is the default web browser."
            : "LinkPicker is not the default web browser."
    }

    private func setting<Value>(_ keyPath: WritableKeyPath<SettingsSnapshot, Value>) -> Binding<Value> {
        Binding(
            get: { controller.settings[keyPath: keyPath] },
            set: { newValue in
                controller.updateSettings { $0[keyPath: keyPath] = newValue }
            }
        )
    }
}

private struct AppearanceSettings: View {
    @EnvironmentObject private var controller: AppController

    var body: some View {
        Form {
            Picker("Appearance", selection: setting(\.appearance)) {
                ForEach(AppearanceMode.allCases, id: \.self) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            Toggle("Show browser icons", isOn: setting(\.showBrowserIcons))
            Toggle("Show the system default browser", isOn: setting(\.showDefaultBrowserIndicator))
            Toggle("Show the countdown", isOn: setting(\.showCountdown))
            Picker("Layout", selection: setting(\.layout)) {
                ForEach(LayoutDensity.allCases, id: \.self) { density in
                    Text(density.label).tag(density)
                }
            }
        }
        .formStyle(.grouped)
        .padding(12)
    }

    private func setting<Value>(_ keyPath: WritableKeyPath<SettingsSnapshot, Value>) -> Binding<Value> {
        Binding(
            get: { controller.settings[keyPath: keyPath] },
            set: { newValue in
                controller.updateSettings { $0[keyPath: keyPath] = newValue }
            }
        )
    }
}

private struct BrowserSettings: View {
    @EnvironmentObject private var controller: AppController

    var body: some View {
        Form {
            Section {
                if controller.browsers.isEmpty {
                    Text("No browsers found yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(controller.browsers) { browser in
                        LabeledContent(browser.displayName) {
                            Text(browser.isDefault ? "Default" : browser.bundleIdentifier)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                Toggle("Remember the last browser I chose", isOn: setting(\.rememberLastBrowser))
                Text("The last browser is marked. It is never opened automatically.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } header: {
                HStack(alignment: .firstTextBaseline) {
                    Text("Discovered browsers")
                    Spacer(minLength: 8)
                    Button("Refresh") {
                        controller.refreshBrowsers()
                        controller.refreshBrave()
                    }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                }
            }
            Section("Brave") {
                if !controller.braveLookupComplete && installedBrave.isEmpty {
                    Text("Looking up Brave…")
                        .foregroundStyle(.secondary)
                } else if installedBrave.isEmpty {
                    Text("Brave is not installed.")
                        .foregroundStyle(.secondary)
                } else if !controller.braveAccessGranted {
                    braveAccessNeeded
                } else {
                    Label("Brave folder is readable", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.callout)
                    Toggle("Offer Brave profiles", isOn: setting(\.offerBraveProfiles))
                    Toggle("Offer Brave containers", isOn: setting(\.offerBraveContainers))
                    Text("A profile is a Chromium profile directory. A container is Brave's separate cookie jar, opened with --container and the profile it belongs to.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    braveSummary
                }
            }
        }
        .formStyle(.grouped)
        .padding(12)
        .onAppear {
            if controller.browsers.isEmpty {
                controller.refreshBrowsers()
            }
            controller.refreshBrave()
        }
    }

    private var installedBrave: [BraveUIState] {
        controller.braveByBundleID.values.filter(\.installed)
    }

    private var braveAccessNeeded: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Brave's profile folder is blocked", systemImage: "lock.fill")
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
            Text("Profiles and containers stay hidden until LinkPicker can read that folder. macOS only allows the read through Full Disk Access, and LinkPicker is not in the list until you add it.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button("Allow Full Disk Access…") {
                    controller.revealAppForFullDiskAccess()
                }
                .buttonStyle(.borderedProminent)
                Button("Refresh") {
                    controller.refreshBrowsers()
                    controller.refreshBrave(reportResult: true)
                }
                .buttonStyle(.bordered)
            }
            if !controller.statusMessage.isEmpty {
                Text(controller.statusMessage)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var braveSummary: some View {
        let states = controller.braveByBundleID.values.filter(\.installed)
        if states.isEmpty {
            Text(controller.braveLookupComplete ? "Brave is not in the discovered browser list." : "Looking up Brave profiles…")
                .foregroundStyle(.secondary)
        } else {
            ForEach(Array(states.enumerated()), id: \.offset) { _, state in
                if state.profiles.isEmpty {
                    HStack(alignment: .top, spacing: 0) {
                        Text(state.storageNote.isEmpty ? "No Brave profiles to show." : state.storageNote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Spacer(minLength: 0)
                    }
                }
                ForEach(state.profiles) { profile in
                    let containers = profile.containers.map(\.name).joined(separator: ", ")
                    LabeledContent(profile.displayName) {
                        Text(containers.isEmpty ? "No containers" : containers)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
            }
        }
    }

    private func setting<Value>(_ keyPath: WritableKeyPath<SettingsSnapshot, Value>) -> Binding<Value> {
        Binding(
            get: { controller.settings[keyPath: keyPath] },
            set: { newValue in
                controller.updateSettings { $0[keyPath: keyPath] = newValue }
            }
        )
    }
}

private struct RulesSettings: View {
    @EnvironmentObject private var controller: AppController
    @State private var draft = RuleDraft()
    @State private var showingDraft = false

    var body: some View {
        Form {
            Section("Per-application rules") {
                Text("Rules run only when macOS tells LinkPicker which app sent the link.\nOtherwise the picker is shown.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if let source = controller.lastSource {
                    LabeledContent("Most recent source") {
                        Text("\(source.displayName) · \(source.bundleIdentifier)")
                            .foregroundStyle(.secondary)
                    }
                    Button("Add Rule for \(source.displayName)") {
                        draft = RuleDraft(bundleIdentifier: source.bundleIdentifier, displayName: source.displayName)
                        showingDraft = true
                    }
                }
                if controller.settings.rules.isEmpty {
                    Text("No rules yet.")
                        .foregroundStyle(.secondary)
                }
                ForEach(controller.settings.rules) { rule in
                    VStack(alignment: .leading, spacing: 4) {
                        Toggle(isOn: ruleEnabled(rule.id)) {
                            Text(rule.displayName.isEmpty ? rule.bundleIdentifier : rule.displayName)
                        }
                        Text("\(rule.bundleIdentifier) · \(rule.action.label)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        HStack {
                            Button("Up") { move(rule.id, by: -1) }
                            Button("Down") { move(rule.id, by: 1) }
                            Button("Remove", role: .destructive) { remove(rule.id) }
                        }
                        .controlSize(.small)
                    }
                }
                Button("Add Rule…") {
                    draft = RuleDraft()
                    showingDraft = true
                }
            }
        }
        .formStyle(.grouped)
        .padding(12)
        .sheet(isPresented: $showingDraft) {
            RuleDraftSheet(draft: $draft) {
                addDraft()
            }
            .environmentObject(controller)
        }
    }

    private func ruleEnabled(_ id: UUID) -> Binding<Bool> {
        Binding(
            get: { controller.settings.rules.first { $0.id == id }?.isEnabled ?? false },
            set: { enabled in
                controller.updateSettings { settings in
                    guard let index = settings.rules.firstIndex(where: { $0.id == id }) else { return }
                    settings.rules[index].isEnabled = enabled
                }
            }
        )
    }

    private func move(_ id: UUID, by offset: Int) {
        controller.updateSettings { settings in
            guard let index = settings.rules.firstIndex(where: { $0.id == id }) else { return }
            let next = index + offset
            guard settings.rules.indices.contains(next) else { return }
            settings.rules.swapAt(index, next)
        }
    }

    private func remove(_ id: UUID) {
        controller.updateSettings { settings in
            settings.rules.removeAll { $0.id == id }
        }
    }

    private func addDraft() {
        let bundle = draft.bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard bundle.contains("."), !bundle.contains(" ") else { return }
        let action: RuleAction
        switch draft.kind {
        case .showPicker:
            action = .showPicker
        case .copyURL:
            action = .copyURL
        case .dismiss:
            action = .dismiss
        case .openBrowser:
            let browser = draft.browserIdentifier
            guard !browser.isEmpty else { return }
            let profile = draft.profileDirectory.isEmpty ? nil : draft.profileDirectory
            let container = draft.containerName.isEmpty ? nil : draft.containerName
            action = .openInBrowser(
                bundleIdentifier: browser,
                profileDirectory: profile,
                containerName: draft.temporaryContainer ? nil : container,
                temporaryContainer: draft.temporaryContainer
            )
        }
        let rule = AppRule(
            bundleIdentifier: bundle,
            displayName: draft.displayName.trimmingCharacters(in: .whitespacesAndNewlines),
            action: action
        )
        controller.updateSettings { $0.rules.append(rule) }
        showingDraft = false
    }
}

private struct RuleDraft {
    var bundleIdentifier = ""
    var displayName = ""
    var kind: Kind = .showPicker
    var browserIdentifier = ""
    var profileDirectory = ""
    var containerName = ""
    var temporaryContainer = false

    enum Kind: String, CaseIterable, Identifiable {
        case showPicker, copyURL, dismiss, openBrowser
        var id: String { rawValue }
        var label: String {
            switch self {
            case .showPicker: return "Show picker"
            case .copyURL: return "Copy URL"
            case .dismiss: return "Dismiss"
            case .openBrowser: return "Open in a browser"
            }
        }
    }
}

private struct RuleDraftSheet: View {
    @EnvironmentObject private var controller: AppController
    @Binding var draft: RuleDraft
    var onSave: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Application rule")
                .font(.title3.weight(.semibold))
            TextField("Bundle identifier", text: $draft.bundleIdentifier)
            TextField("Name", text: $draft.displayName)
            Picker("Action", selection: $draft.kind) {
                ForEach(RuleDraft.Kind.allCases) { kind in
                    Text(kind.label).tag(kind)
                }
            }
            if draft.kind == .openBrowser {
                Picker("Browser", selection: $draft.browserIdentifier) {
                    Text("Choose").tag("")
                    ForEach(controller.browsers) { browser in
                        Text(browser.displayName).tag(browser.bundleIdentifier)
                    }
                }
                if let brave = selectedBrave {
                    Picker("Profile", selection: $draft.profileDirectory) {
                        Text("Brave decides").tag("")
                        ForEach(brave.profiles) { profile in
                            Text(profile.displayName).tag(profile.directoryName)
                        }
                    }
                    Picker("Container", selection: $draft.containerName) {
                        Text("No container").tag("")
                        ForEach(containers) { container in
                            Text(container.name).tag(container.name)
                        }
                    }
                    Toggle("Temporary container", isOn: $draft.temporaryContainer)
                }
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Add Rule") { onSave() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 440)
    }

    private var selectedBrave: BraveUIState? {
        guard BrowserIdentity.isBraveBundle(draft.browserIdentifier) else { return nil }
        return controller.braveByBundleID[draft.browserIdentifier]
    }

    private var containers: [BraveContainerOption] {
        guard let profile = selectedBrave?.profiles.first(where: { $0.directoryName == draft.profileDirectory }) else {
            return selectedBrave?.profiles.flatMap(\.containers) ?? []
        }
        return profile.containers
    }
}

private struct AdvancedSettings: View {
    @EnvironmentObject private var controller: AppController
    @State private var confirmReset = false
    @State private var showingDiagnostics = false

    var body: some View {
        Form {
            Picker("Logging", selection: setting(\.loggingLevel)) {
                Text("Errors").tag(LogLevel.error)
                Text("Info").tag(LogLevel.info)
                Text("Debug").tag(LogLevel.debug)
            }
            Text("Logs record the scheme and host only. Full links are not written down.")
                .font(.callout)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Button {
                    controller.refreshBrowsers()
                    controller.refreshBrave()
                    showingDiagnostics = true
                } label: {
                    Text("Diagnostics…")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                Button(role: .destructive) {
                    confirmReset = true
                } label: {
                    Text("Reset Settings…")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
        .formStyle(.grouped)
        .padding(12)
        .alert("Reset settings?", isPresented: $confirmReset) {
            Button("Reset", role: .destructive) { controller.resetSettings() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Local settings return to their defaults. The system default browser is left unchanged.")
        }
        .sheet(isPresented: $showingDiagnostics) {
            DiagnosticsSheet()
                .environmentObject(controller)
        }
    }

    private func setting<Value>(_ keyPath: WritableKeyPath<SettingsSnapshot, Value>) -> Binding<Value> {
        Binding(
            get: { controller.settings[keyPath: keyPath] },
            set: { newValue in
                controller.updateSettings { $0[keyPath: keyPath] = newValue }
            }
        )
    }
}

private struct DiagnosticsSheet: View {
    @EnvironmentObject private var controller: AppController
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Diagnostics")
                .font(.title3.weight(.semibold))
            ScrollView {
                Text(controller.diagnosticsText())
                    .font(.system(size: 11, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            HStack {
                Button(copied ? "Copied" : "Copy Report") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(controller.diagnosticsText(), forType: .string)
                    copied = true
                }
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 640, height: 460)
    }
}
