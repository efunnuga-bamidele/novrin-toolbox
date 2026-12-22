import AppKit
import ClipCore
import NovrinUI
import SwiftUI

/// Clip's page in the window: the whole history, to look through and tidy.
struct ClipPage: View {
    let tool: ClipTool
    let openSettings: () -> Void
    private enum Filter: Hashable { case all, pinned, kind(ClipKind) }
    @State private var filter = Filter.all
    @State private var query = ""
    @State private var askClear = false
    @State private var message: String?

    private var history: ClipHistory { tool.history }

    var body: some View {
        if history.items.isEmpty {
            VStack(spacing: 0) {
                IntroPage(.clip, title: "Clip", tagline: "Everything you copy, ready to use again.", features: [
                    "Text, links, images and files", "Search and pin what matters", "Passwords from password managers are never kept",
                ]) {
                    Text(tool.shortcutWorks ? "Press \(history.settings.shortcut.label) in any app to open it." : "\(history.settings.shortcut.label) is taken by another app. Choose another shortcut in Settings.")
                        .font(.system(size: 14)).foregroundStyle(tool.shortcutWorks ? Tone.secondary : Tone.warning)
                    notice.padding(.top, 14)
                }
                GoButton("Open") { tool.openPanel() }.padding(.bottom, 18)
            }
        } else {
            VStack(spacing: 10) {
                notice
                PaperPanel { manager }
            }
            .padding([.trailing, .bottom], 8)
        }
    }

    @ViewBuilder private var notice: some View {
        if let problem = history.problem {
            banner(problem, "Dismiss") { history.problem = nil }
        } else if tool.monitor.access == .denied {
            banner("macOS is not letting Toolbox see what you copy.", "Open Privacy settings", action: Privacy.openPaste)
        } else if tool.monitor.access == .asks {
            banner("macOS asks each time you copy. Allow Toolbox under “Paste from Other Apps” to stop that.", "Open Privacy settings", action: Privacy.openPaste)
        } else if history.settings.paused {
            banner("Recording is paused. New copies are not kept.", "Resume") { history.update { $0.paused = false } }
        }
    }

    private func banner(_ text: String, _ button: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Tone.warning).accessibilityHidden(true)
            Text(text).font(.system(size: 13, weight: .medium)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(button, action: action).buttonStyle(.chip)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(.white.opacity(0.1), in: .rect(cornerRadius: 12))
    }

    private var shown: [ClipItem] {
        switch filter {
        case .all: history.find(query)
        case .pinned: history.find(query, pinnedOnly: true)
        case .kind(let kind): history.find(query, kind: kind)
        }
    }

    private var manager: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Clipboard history").font(.system(size: 14, weight: .bold)).accessibilityAddTraits(.isHeader)
                Spacer()
                TextField("Search", text: $query).textFieldStyle(.plain).padding(.horizontal, 9).frame(width: 190, height: 28)
                    .background(.white, in: .rect(cornerRadius: 8)).overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(hex: 0xDDD6EA)))
            }
            .padding(.horizontal, 16).frame(height: 52)
            line
            HStack(spacing: 0) {
                VStack(spacing: 2) {
                    area("All", .all, history.items.count)
                    area("Pinned", .pinned, history.items.count { $0.pinned })
                    ForEach(ClipKind.allCases, id: \.self) { kind in area(kind.title, .kind(kind), history.items.count { $0.kind == kind }) }
                    Spacer()
                }
                .padding(12).frame(width: 190)
                Rectangle().fill(Tone.rule).frame(width: 1)
                let items = shown
                if items.isEmpty {
                    Text(query.isEmpty ? "Nothing here yet." : "Nothing matches “\(query)”.").foregroundStyle(Tone.inkSecondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(items) { item in
                                ClipRow(item: item, image: history.imageURL(of: item),
                                        copy: { message = tool.copy(item) ?? "Copied" }, pin: { history.setPinned(!item.pinned, item.id) }, delete: { history.delete(item.id) })
                            }
                        }
                        .padding(12)
                    }
                }
            }
            line
            HStack {
                Text(message ?? "\(history.items.count) kept on this Mac only").font(.system(size: 13, weight: .semibold))
                Spacer()
                Button("Settings", action: openSettings).buttonStyle(PaperButton())
                Button("Clear history…") { askClear = true }.buttonStyle(PaperButton()).disabled(!history.items.contains { !$0.pinned })
            }
            .padding(.horizontal, 14).frame(height: 58)
        }
        .confirmationDialog("Clear the clipboard history?", isPresented: $askClear) {
            Button("Clear", role: .destructive) { history.clear() }
        } message: { Text("Everything except pinned items is deleted for good.") }
        .task(id: message) {
            guard message != nil else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { message = nil }
        }
    }

    private var line: some View { Rectangle().fill(Tone.rule).frame(height: 1) }

    private func area(_ title: String, _ value: Filter, _ count: Int) -> some View {
        Button { filter = value } label: {
            HStack { Text(title); Spacer(); Text("\(count)").foregroundStyle(Tone.inkSecondary).monospacedDigit() }
                .font(.system(size: 13, weight: .medium)).padding(.horizontal, 10).padding(.vertical, 8)
                .background(filter == value ? Palette.teal.main.opacity(0.2) : .clear, in: .rect(cornerRadius: 8)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(filter == value ? .isSelected : [])
    }
}

struct PaperButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 13, weight: .semibold)).padding(.horizontal, 14).frame(height: 32)
            .background(configuration.isPressed ? Tone.rule : .white, in: .rect(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color(hex: 0xDDD6EA))).opacity(enabled ? 1 : 0.45)
    }
}

private struct ClipRow: View {
    let item: ClipItem
    let image: URL?
    let copy, pin, delete: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 12) {
            ClipThumb(item: item, image: image).frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.preview).font(.system(size: 13, weight: .semibold)).lineLimit(2)
                ClipMeta(item: item).foregroundStyle(Tone.inkSecondary)
            }
            Spacer(minLength: 8)
            icon("doc.on.doc", "Copy", copy).opacity(hovering ? 1 : 0.35)
            icon(item.pinned ? "pin.fill" : "pin", item.pinned ? "Unpin" : "Pin", pin).opacity(hovering || item.pinned ? 1 : 0.35)
            icon("trash", "Delete", delete).opacity(hovering ? 1 : 0.35)
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(hovering ? Color(hex: 0xF1F6F6) : .clear, in: .rect(cornerRadius: 9))
        .onHover { hovering = $0 }
        .contextMenu { Button("Copy", action: copy); Button(item.pinned ? "Unpin" : "Pin", action: pin); Divider(); Button("Delete", action: delete) }
    }

    private func icon(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 28, height: 28).contentShape(Rectangle()) }.buttonStyle(.plain).help(label).accessibilityLabel(label)
    }
}

@MainActor enum Privacy {
    static func openPaste() { open("Privacy_Pasteboard") }
    static func openAccessibility() { open("Privacy_Accessibility") }
    private static func open(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") { NSWorkspace.shared.open(url) }
    }
}
