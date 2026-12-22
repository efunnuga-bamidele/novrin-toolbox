import AppKit
import ClipCore
import NovrinKit
import NovrinUI
import SwiftUI

@MainActor @Observable final class Navigation {
    var section: String
    init() {
        section = "home"
        #if DEBUG
        section = ProcessInfo.processInfo.environment["NOVRIN_SECTION"] ?? section
        #endif
    }
}

struct RootView: View {
    let clip: ClipTool
    @Bindable var navigation: Navigation
    private let sections = [
        AppSection("home", "Toolbox", emblem: .toolbox, palette: .violet),
        AppSection("clip", "Clip", emblem: .clip, palette: .teal),
        AppSection("settings", "Settings", emblem: .settings, palette: .indigo, atBottom: true),
    ]

    var body: some View {
        Shell(sections, current: $navigation.section, compact: navigation.section == "clip" && !clip.history.items.isEmpty) { id in
            switch id {
            case "clip": ClipPage(tool: clip) { navigation.section = "settings" }
            case "settings": SettingsPage(tool: clip)
            default:
                VStack(spacing: 0) {
                    IntroPage(.toolbox, title: "Toolbox", tagline: "Small tools for your Mac, together in one place.", features: ["Clip: everything you copy, ready to use again"]) {
                        Text("More tools will appear here as they are built.").font(.system(size: 14)).foregroundStyle(Tone.secondary)
                    }
                    GoButton("Clip") { navigation.section = "clip" }.padding(.bottom, 18)
                }
            }
        }
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private let navigation = Navigation()
    private let clip = ClipTool(folder: AppFolder(app: "Novrin Toolbox").folder("Clip"), board: AppDelegate.board)
    private var status: NSStatusItem?
    private lazy var window: NSWindow = {
        let w = AppWindow.make(title: "Novrin Toolbox", content: RootView(clip: clip, navigation: navigation))
        w.delegate = self
        return w
    }()

    private static var board: NSPasteboard {
        #if DEBUG
        if let name = ProcessInfo.processInfo.environment["NOVRIN_BOARD"] { return NSPasteboard(name: .init(name)) }
        #endif
        return .general
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make(app: "Novrin Toolbox")
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "briefcase.fill", accessibilityDescription: "Novrin Toolbox")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        status = item
        clip.start()
        let event = NSAppleEventManager.shared().currentAppleEvent
        let atLogin = event?.eventID == kAEOpenApplication && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if clip.history.problem != nil { navigation.section = "clip" }
        if !atLogin || clip.history.problem != nil { showWindow() }
        #if DEBUG
        if ProcessInfo.processInfo.environment["NOVRIN_PANEL"] != nil { clip.openPanel() }
        #endif
    }

    func applicationWillTerminate(_ notification: Notification) { clip.stop() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool { showWindow(); return false }
    func windowWillClose(_ notification: Notification) { NSApp.setActivationPolicy(.accessory) }

    /// The Dock icon is there while the window is, as in Memory Guard.
    @objc private func showWindow() {
        clip.refreshPermissions()
        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector) { menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self }
        add("Open Clip (\(clip.history.settings.shortcut.label))", #selector(openClip))
        add(clip.history.settings.paused ? "Resume Clip" : "Pause Clip", #selector(togglePause))
        menu.addItem(.separator())
        add("Open Novrin Toolbox", #selector(showWindow))
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @objc private func openClip() { clip.openPanel() }
    @objc private func togglePause() { clip.history.update { $0.paused.toggle() } }
}

IconExport.runIfAsked(emblem: .toolbox, palette: .violet)
let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApp.setActivationPolicy(.accessory)
NSApp.run()
