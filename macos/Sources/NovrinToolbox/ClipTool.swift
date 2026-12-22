import AppKit
import ApplicationServices
import ClipCore
import NovrinKit
import Observation

/// Clip as a whole: its history, the watch on the clipboard, the shortcut and the panel it opens.
@MainActor @Observable final class ClipTool {
    let history: ClipHistory
    let monitor: ClipMonitor
    private(set) var shortcutWorks = true
    /// Whether macOS lets Toolbox press ⌘V in other apps.
    private(set) var mayPaste = AXIsProcessTrusted()
    @ObservationIgnored private var hourly: Timer?
    @ObservationIgnored private let board: NSPasteboard
    @ObservationIgnored private lazy var panel = ClipPanelController(tool: self)

    init(folder: AppFolder, board: NSPasteboard) {
        self.board = board
        history = ClipHistory(folder: folder)
        monitor = ClipMonitor(history: history, board: board)
    }

    func start() {
        monitor.start()
        hourly = .scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.history.prune() } }
        shortcutWorks = HotKeys.shared.set(history.settings.shortcut, for: "clip") { [weak self] in self?.panel.toggle() }
    }

    func stop() {
        monitor.stop()
        hourly?.invalidate()
        history.flush()
    }

    func openPanel() { panel.show() }

    /// Returns a message when macOS refuses the shortcut; the old one then stays.
    func changeShortcut(_ combo: KeyCombo) -> String? {
        guard combo != history.settings.shortcut || !shortcutWorks else { return nil }
        guard HotKeys.shared.set(combo, for: "clip", action: { [weak self] in self?.panel.toggle() }) else { return "\(combo.label) is taken by another app" }
        shortcutWorks = true
        history.update { $0.shortcut = combo }
        return nil
    }

    func refreshPermissions() {
        let now = AXIsProcessTrusted()
        if now != mayPaste { mayPaste = now }
        monitor.updateAccess()
    }

    func askToPaste() {
        // The constant kAXTrustedCheckOptionPrompt is a global variable, which Swift 6 does not allow here
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    /// Puts the item on the clipboard. Returns what went wrong, or nil.
    @discardableResult func copy(_ item: ClipItem, plain: Bool = false) -> String? {
        do {
            try Clipboard.write(item, blob: history.data(of: item), plain: plain, to: board)
            monitor.ignoreCurrent()
            history.touch(item.id)
            return nil
        } catch {
            monitor.ignoreCurrent()
            return error.localizedDescription
        }
    }

    /// Presses ⌘V in the app the user is in.
    func pressPaste() {
        guard let key = KeyLayout.keyCode(typing: "v"), let source = CGEventSource(stateID: .combinedSessionState) else { return }
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down)
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }
    }
}
