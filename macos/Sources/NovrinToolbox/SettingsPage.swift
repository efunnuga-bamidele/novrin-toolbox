import AppKit
import ClipCore
import NovrinKit
import NovrinUI
import SwiftUI
import UniformTypeIdentifiers

struct SettingsPage: View {
    let tool: ClipTool
    @State private var atLogin = LoginItem.isOn
    @State private var loginProblem: String?

    private var history: ClipHistory { tool.history }
    private func setting<T>(_ path: WritableKeyPath<ClipSettings, T>) -> Binding<T> {
        Binding { history.settings[keyPath: path] } set: { new in history.update { $0[keyPath: path] = new } }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                PageHead("Settings").padding(.bottom, 8)
                Card("General") {
                    SettingRow("Open at login", note: loginProblem ?? "Clip can only keep what you copy while Toolbox is running.") {
                        Toggle("Open at login", isOn: Binding(get: { atLogin }, set: setLogin)).toggleStyle(.switch).labelsHidden()
                    }
                }
                Card("Clip", emblem: .clip) {
                    SettingRow("Shortcut", note: tool.shortcutWorks ? "Opens Clip from any app." : "Another app is using this shortcut. Choose a different one.") {
                        ShortcutField(history.settings.shortcut, change: tool.changeShortcut)
                    }
                    .padding(.trailing, 90)
                    SettingRow("Keep what I copy", note: "Switch off to pause. Copies made while paused are never kept.") {
                        Toggle("Keep what I copy", isOn: Binding { !history.settings.paused } set: { on in history.update { $0.paused = !on } }).toggleStyle(.switch).labelsHidden()
                    }
                    SettingRow("Paste straight into the app I was using", note: tool.mayPaste ? "Otherwise the item is only copied." : "Needs Toolbox to be allowed under Accessibility. Until then, items are copied and you press ⌘V.") {
                        if history.settings.pasteDirectly, !tool.mayPaste { Button("Allow…") { tool.askToPaste() }.buttonStyle(.chip) }
                        Toggle("Paste straight into the app I was using", isOn: setting(\.pasteDirectly)).toggleStyle(.switch).labelsHidden()
                    }
                    SettingRow("Items to keep") {
                        Picker("Items to keep", selection: setting(\.limit)) { ForEach(ClipSettings.limits, id: \.self) { Text("\($0)").tag($0) } }.labelsHidden().fixedSize()
                    }
                    SettingRow("Delete after", note: "Pinned items always stay.") {
                        Picker("Delete after", selection: setting(\.keepDays)) {
                            ForEach(ClipSettings.days, id: \.self) { Text($0 == 0 ? "Never" : $0 == 1 ? "1 day" : "\($0) days").tag($0) }
                        }.labelsHidden().fixedSize()
                    }
                }
                Card("Apps Clip ignores") {
                    Text("Nothing copied in these apps is kept. Password managers also mark passwords as private, and Clip always respects that.")
                        .font(.system(size: 12)).foregroundStyle(Tone.secondary).fixedSize(horizontal: false, vertical: true)
                    ForEach(history.settings.excluded) { app in
                        SettingRow(app.name) {
                            Button("Remove") { history.update { s in s.excluded.removeAll { $0.id == app.id } } }.buttonStyle(.chip).accessibilityLabel("Remove \(app.name)")
                        }
                    }
                    Button("Add an app…", action: addApp).buttonStyle(.chip)
                }
            }
            .frame(maxWidth: 680).padding(.horizontal, 40).padding(.bottom, 40).frame(maxWidth: .infinity)
        }
        .onAppear { atLogin = LoginItem.isOn; tool.refreshPermissions() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in tool.refreshPermissions(); atLogin = LoginItem.isOn }
    }

    private func setLogin(_ on: Bool) {
        loginProblem = nil
        do { try LoginItem.set(on) } catch { loginProblem = "macOS did not accept this: \(error.localizedDescription)" }
        if on, LoginItem.needsApproval { loginProblem = "Allow Novrin Toolbox in Login Items to finish."; LoginItem.openSettings() }
        atLogin = LoginItem.isOn
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Ignore"
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return }
        let name = FileManager.default.displayName(atPath: url.path)
        history.update { s in if !s.excluded.contains(where: { $0.id == id }) { s.excluded.append(.init(id: id, name: name)) } }
    }
}
