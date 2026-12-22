import AppKit
import ClipCore
import NovrinUI
import SwiftUI

/// The small window the shortcut opens. It takes the keyboard without making Toolbox the active app, so the app
/// the user was in stays in front and receives the paste.
@MainActor final class ClipPanelController: NSObject, NSWindowDelegate {
    private let tool: ClipTool
    private let model: ClipPanelModel
    private let panel: KeyPanel

    init(tool: ClipTool) {
        self.tool = tool
        model = ClipPanelModel(history: tool.history)
        panel = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: 460, height: 540), styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: true)
        super.init()
        panel.title = "Clip"
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.delegate = self
        panel.contentView = NSHostingView(rootView: ClipPanelView(model: model, choose: { [weak self] in self?.choose($0, plain: $1) }))
        panel.onKey = { [weak self] in self?.handle($0) ?? false }
    }

    func toggle() { panel.isVisible ? hide() : show() }

    func show() {
        tool.refreshPermissions()
        tool.monitor.look()             // a copy made just now belongs in the list
        tool.history.prune()
        model.reset()
        let mouse = NSEvent.mouseLocation
        let area = (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main)?.visibleFrame ?? .zero
        panel.setFrameOrigin(NSPoint(x: area.midX - panel.frame.width / 2, y: area.midY - panel.frame.height / 2 + area.height * 0.06))
        panel.makeKeyAndOrderFront(nil)
    }

    func hide() { panel.orderOut(nil) }
    func windowDidResignKey(_ notification: Notification) { hide() }

    private func choose(_ item: ClipItem, plain: Bool) {
        if let problem = tool.copy(item, plain: plain) { model.message = problem; return }
        // With Toolbox's own window in front there is no other app to paste into
        guard tool.history.settings.pasteDirectly, tool.mayPaste, !NSApp.isActive else { hide(); return }
        hide()
        Task {
            try? await Task.sleep(for: .milliseconds(80))        // the other app's window takes the keyboard back
            tool.pressPaste()
        }
    }

    private func handle(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        switch (event.keyCode, flags) {
        case (53, []): model.query.isEmpty ? hide() : (model.query = "")
        case (125, []): model.move(1)
        case (126, []): model.move(-1)
        case (36, []), (76, []): if let item = model.selected { choose(item, plain: false) }
        case (36, .shift): if let item = model.selected { choose(item, plain: true) }
        case (51, .command): model.deleteSelected()
        case (_, .command):
            if event.commandKey == "p" { model.pinSelected() } else if let n = event.digit {
                if model.results.indices.contains(n - 1) { choose(model.results[n - 1], plain: false) }
            } else { return false }
        default: return false
        }
        return true
    }
}

private extension NSEvent {
    /// The letter with ⌘ held, which is a Latin one on Russian, Greek and similar keyboards too.
    var commandKey: String { (characters ?? "").lowercased() }
    /// 1 to 9 by the key's place, since French keyboards need ⇧ for digits, or by the character on a number pad.
    var digit: Int? {
        if let i = [18, 19, 20, 21, 23, 22, 26, 28, 25].firstIndex(of: Int(keyCode)) { return i + 1 }
        return Int(commandKey).flatMap { (1...9).contains($0) ? $0 : nil }
    }
}

final class KeyPanel: NSPanel {
    var onKey: ((NSEvent) -> Bool)?
    override var canBecomeKey: Bool { true }

    /// While an input method is composing (Chinese, Japanese, accents), the keys belong to it.
    private var composing: Bool { (firstResponder as? NSTextView)?.hasMarkedText() ?? false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, !composing, onKey?(event) == true { return }
        super.sendEvent(event)
    }

    /// ⌘ keys arrive here first. A borderless panel has no menu to give text fields ⌘A, ⌘C, ⌘V and ⌘X.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if composing { return super.performKeyEquivalent(with: event) }
        if onKey?(event) == true { return true }
        let actions: [String: Selector] = ["a": #selector(NSText.selectAll(_:)), "c": #selector(NSText.copy(_:)), "v": #selector(NSText.paste(_:)), "x": #selector(NSText.cut(_:))]
        if event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command,
           let action = actions[event.commandKey], firstResponder?.tryToPerform(action, with: nil) == true { return true }
        return super.performKeyEquivalent(with: event)
    }
}

struct ClipPanelView: View {
    @Bindable var model: ClipPanelModel
    let choose: (ClipItem, Bool) -> Void
    @FocusState private var searching: Bool

    var body: some View {
        let results = model.results, selected = model.selected?.id
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(Tone.secondary).accessibilityHidden(true)
                TextField("Search what you copied", text: $model.query).textFieldStyle(.plain).font(.system(size: 17)).focused($searching)
            }
            .padding(.horizontal, 18).frame(height: 54)
            Divider().overlay(.white.opacity(0.12))
            if results.isEmpty {
                VStack(spacing: 10) {
                    EmblemView(.clip).frame(width: 84)
                    Text(model.isEmpty ? "Nothing copied yet" : "Nothing matches “\(model.query)”").font(.system(size: 15, weight: .medium))
                    if model.isEmpty { Text("Copy something in any app and it appears here.").font(.system(size: 13)).foregroundStyle(Tone.secondary) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(Array(results.enumerated()), id: \.element.id) { index, item in
                                row(item, index: index, on: item.id == selected)
                            }
                        }
                        .padding(8)
                    }
                    .onChange(of: model.selection) { if let id = model.selected?.id { scroll.scrollTo(id) } }
                    .onChange(of: model.opened) { if let id = results.first?.id { scroll.scrollTo(id, anchor: .top) } }
                }
            }
            Divider().overlay(.white.opacity(0.12))
            Text(model.message ?? "↩ paste   ⇧↩ plain   ⌘P pin   ⌘⌫ delete   ⎋ close")
                .font(.system(size: 12, weight: model.message == nil ? .regular : .semibold))
                .foregroundStyle(model.message == nil ? Tone.secondary : Tone.failure)
                .lineLimit(1).frame(maxWidth: .infinity).frame(height: 36).padding(.horizontal, 12)
        }
        .foregroundStyle(.white)
        .frame(width: 460, height: 540)
        .background(Backdrop(.teal))
        .clipShape(.rect(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.18)))
        .environment(\.colorScheme, .dark)
        .onAppear { searching = true }
        .onChange(of: model.opened) { searching = true }
    }

    private func row(_ item: ClipItem, index: Int, on: Bool) -> some View {
        Button { choose(item, NSEvent.modifierFlags.contains(.shift)) } label: {
            HStack(spacing: 12) {
                ClipThumb(item: item, image: model.image(item)).frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.preview).font(.system(size: 13, weight: .medium)).lineLimit(2).multilineTextAlignment(.leading)
                    ClipMeta(item: item).foregroundStyle(Tone.secondary)
                }
                Spacer(minLength: 4)
                if item.pinned { Image(systemName: "pin.fill").font(.system(size: 11)).accessibilityLabel("Pinned") }
                if index < 9 { Text("⌘\(index + 1)").font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(Tone.tertiary).accessibilityHidden(true) }
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(.white.opacity(on ? 0.18 : 0), in: .rect(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(.white.opacity(on ? 0.2 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
