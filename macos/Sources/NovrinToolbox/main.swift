import AppKit
import CalcCore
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
    let calc: CalcTool
    @Bindable var navigation: Navigation
    private let sections = [
        AppSection("home", "Toolbox", emblem: .toolbox, palette: .violet),
        AppSection("clip", "Clip", emblem: .clip, palette: .teal),
        AppSection("calc", "Calc", emblem: .calc, palette: .orange),
        AppSection("settings", "Settings", emblem: .settings, palette: .indigo, atBottom: true),
    ]

    var body: some View {
        Shell(sections, current: $navigation.section, compact: navigation.section == "calc" || navigation.section == "clip" && !clip.history.items.isEmpty) { id in
            switch id {
            case "clip": ClipPage(tool: clip) { navigation.section = "settings" }
            case "calc": CalcPage(calc: calc)
            case "settings": SettingsPage(tool: clip)
            default:
                VStack(spacing: 0) {
                    IntroPage(.toolbox, title: "Toolbox", tagline: "Small tools for your Mac, together in one place.", features: ["Clip: everything you copy, ready to use again", "Calc: units, cable size, voltage drop and loads"]) {
                        Text("More tools will appear here as they are built.").font(.system(size: 14)).foregroundStyle(Tone.secondary)
                    }
                    HStack(spacing: 40) {
                        GoButton("Clip") { navigation.section = "clip" }
                        GoButton("Calc") { navigation.section = "calc" }
                    }
                    .padding(.bottom, 18)
                }
            }
        }
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    let navigation = Navigation()
    let clip = ClipTool(folder: AppDelegate.folder.folder("Clip"), board: AppDelegate.board)
    let calc = CalcTool(folder: AppDelegate.folder.folder("Calc"), board: AppDelegate.board)
    private var status: NSStatusItem?
    private(set) lazy var window: NSWindow = {
        let w = AppWindow.make(title: "Novrin Toolbox", content: RootView(clip: clip, calc: calc, navigation: navigation))
        w.delegate = self
        return w
    }()

    static var folder: AppFolder {
        #if DEBUG
        if let demo = Demo.folder { return demo }
        #endif
        return AppFolder(app: "Novrin Toolbox")
    }

    static var board: NSPasteboard {
        #if DEBUG
        if Demo.folder != nil { return Demo.board }
        if let name = ProcessInfo.processInfo.environment["NOVRIN_BOARD"] { return NSPasteboard(name: .init(name)) }
        #endif
        return .general
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make(app: "Novrin Toolbox")
        #if DEBUG
        if Demo.start(self) { return }
        #endif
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

    func applicationWillTerminate(_ notification: Notification) { clip.stop(); calc.stop() }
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
        add("Open Calc", #selector(openCalc))
        menu.addItem(.separator())
        add("Open Novrin Toolbox", #selector(showWindow))
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @objc private func openClip() { clip.openPanel() }
    @objc private func openCalc() { navigation.section = "calc"; showWindow() }
    @objc private func togglePause() { clip.history.update { $0.paused.toggle() } }
}

IconExport.runIfAsked(emblem: .toolbox, palette: .violet)
let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApp.setActivationPolicy(.accessory)
NSApp.run()
