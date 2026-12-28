#if DEBUG
import AppKit
import CalcCore
import ClipCore
import NovrinKit

/// `NOVRIN_DEMO=1`, `NOVRIN_SNAPSHOT=out.png` and `NOVRIN_SELFTEST=<empty folder>`: invented data in a folder of their own, a clipboard of
/// their own, no global shortcut and no menu-bar icon, so that a real Toolbox can run at the same time and nothing of it is touched.
/// With `NOVRIN_DATA` as well, that folder is used, and invented data is added only when it is new.
@MainActor enum Demo {
    private static let environment = ProcessInfo.processInfo.environment
    static let folder: AppFolder? = {
        if let test = environment["NOVRIN_SELFTEST"] { return AppFolder(url: URL(fileURLWithPath: test, isDirectory: true)) }
        guard environment["NOVRIN_DEMO"] != nil || environment["NOVRIN_SNAPSHOT"] != nil else { return nil }
        if environment["NOVRIN_DATA"]?.isEmpty == false { return AppFolder(app: "Novrin Toolbox") }
        return AppFolder(url: FileManager.default.temporaryDirectory.appendingPathComponent("novrin-toolbox-demo-\(getpid())", isDirectory: true))
    }()
    static let board = NSPasteboard(name: .init("org.novrin.toolbox.demo.\(getpid())"))

    /// Whether this is such a run. Clip then watches only the clipboard above.
    static func start(_ app: AppDelegate) -> Bool {
        guard folder != nil else { return false }
        let isNew = app.clip.history.items.isEmpty && app.calc.book.lines.isEmpty
        app.clip.monitor.start()
        if environment["NOVRIN_SELFTEST"] != nil { SelfTest.run(app); return true }
        if isNew { fill(app) }
        if let path = environment["NOVRIN_SNAPSHOT"] { snapshot(app, path) } else { app.window.makeKeyAndOrderFront(nil); NSApp.setActivationPolicy(.regular) }
        return true
    }

    private static func fill(_ app: AppDelegate) {
        let book = app.calc.book
        for l in ["3 in to mm", "20 °C to °F", "100 Ah * 12 V", "0.0178 Ω·mm²/m * 100 m / (2.5 mm²)", "sqrt(2) * 230 V", "12.5 kW / 230 V"] { if let a = try? Calculator.answer(l) { book.add(l, a) } }
        book.loads.lines = [LoadLine(name: "Lamps", power: "9 W", quantity: "8", hours: "5"), LoadLine(name: "Fridge", power: "120 W", hours: "9"), LoadLine(name: "Washing machine", power: "2.1 kW", hours: "1", demand: "60 %"), LoadLine(name: "Laptop", power: "65 W", quantity: "2", hours: "6")]
        for t in ["Garden list", "https://novrin.org", "Call the school on Monday"] { app.clip.history.add(Captured(kind: t.hasPrefix("http") ? .link : .text, text: t), from: .init(id: "demo", name: "Notes")) }
    }

    /// `NOVRIN_SECTION` is the page, `NOVRIN_SCENE` is `calculator`, `drop`, `size`, `limit`, `loads` or `wrong`; `NOVRIN_SIZE` is `1200x740` or `smallest`.
    private static func snapshot(_ app: AppDelegate, _ path: String) {
        Task {
            let w = app.window
            unseen(w)
            let size = environment["NOVRIN_SIZE"] == "smallest" ? w.contentMinSize : NSSize(width: 1200, height: 740)
            w.setContentSize(size)
            switch environment["NOVRIN_SCENE"] {
            case "drop": app.calc.tool = .drop
            case "power": app.calc.tool = .drop; app.calc.book.cable.circuit = .three; app.calc.book.cable.voltage = "400 V"; app.calc.book.cable.load = "22 kW"; app.calc.book.cable.length = "60 m"
            case "size": app.calc.tool = .size
            case "limit":
                app.calc.tool = .size
                let four = app.calc.book.cable.sizes.first { $0.name == "4 mm²" }!
                app.calc.book.cable.limits[app.calc.book.cable.limitKey(four)] = "27 A"
                app.calc.book.cable.fuse = "20 A"
            case "loads": app.calc.tool = .loads
            case "wrong": app.calc.input = "1/2 in to mm"
            default: app.calc.input = "12.5 kW / 230 V"
            }
            try? await Task.sleep(for: .seconds(1.2))
            draw(w, to: path)
            cleanUp()
            exit(0)
        }
    }
    static func unseen(_ w: NSWindow) {
        w.setFrameAutosaveName("")
        w.alphaValue = 0
        w.ignoresMouseEvents = true
        w.orderFrontRegardless()
    }
    static func draw(_ w: NSWindow, to path: String) {
        guard let view = w.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
    /// Only ever the folder made above.
    private static func cleanUp() {
        board.releaseGlobally()
        if let folder, folder.url.lastPathComponent.hasPrefix("novrin-toolbox-demo-") { try? FileManager.default.removeItem(at: folder.url) }
    }
}
#endif
