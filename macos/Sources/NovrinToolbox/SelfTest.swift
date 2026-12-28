#if DEBUG
import AppKit
import CalcCore
import ClipCore
import NovrinKit

/// `NOVRIN_SELFTEST=<empty folder>` types into the real fields and presses the real buttons of an unseen window, with a clipboard of its own.
/// Exit code 0 when everything was right.
@MainActor enum SelfTest {
    private static var bad = 0, checks = 0
    private static func say(_ what: String, _ ok: Bool) { checks += 1; if !ok { bad += 1 }; print(ok ? "ok  " : "BAD ", what); fflush(stdout); if bad == 3 { print("BAD  stopped after three"); exit(1) } }
    private static func expect(_ what: String, _ check: () -> Bool) async {
        let end = Date().addingTimeInterval(3)
        while !check(), Date() < end { try? await Task.sleep(for: .milliseconds(20)) }
        say(what, check())
    }

    static func run(_ app: AppDelegate) {
        Task { try? await Task.sleep(for: .seconds(50)); say("done in time", false); exit(1) }
        Task {
            await steps(app)
            Demo.board.releaseGlobally()
            print(bad == 0 ? "ok   all \(checks) checks" : "BAD  \(bad) of \(checks) wrong")
            exit(bad == 0 ? 0 : 1)
        }
    }

    // MARK: Hands

    /// Everything VoiceOver would find. SwiftUI's own parts answer to the methods without declaring the protocol.
    private static func parts(_ e: Any?) -> [NSObject] {
        guard let e = e as? NSObject else { return [] }
        let below = e.responds(to: #selector(NSView.accessibilityChildren)) ? e.perform(#selector(NSView.accessibilityChildren))?.takeUnretainedValue() as? [Any] : nil
        return [e] + (below ?? []).flatMap(parts)
    }
    private static func text(_ e: NSObject, _ method: String) -> String? {
        let m = NSSelectorFromString(method)
        return e.responds(to: m) ? e.perform(m)?.takeUnretainedValue() as? String : nil
    }
    private static func pressed(_ e: NSObject) -> Bool {
        let m = #selector(NSView.accessibilityPerformPress)
        guard e.responds(to: m) else { return false }
        typealias Press = @convention(c) (NSObject, Selector) -> Bool
        return unsafeBitCast(e.method(for: m), to: Press.self)(e, m)
    }
    private static func press(_ label: String, in w: NSWindow) async {
        let found = parts(w.contentView).first { [text($0, "accessibilityLabel"), text($0, "accessibilityTitle")].contains(label) && text($0, "accessibilityRole") != "AXStaticText" && text($0, "accessibilityRole") != "AXImage" }
        if !(found.map(pressed) ?? false) { say("the button “\(label)” can be pressed", false) }
        try? await Task.sleep(for: .milliseconds(250))
    }
    private static func fields(_ v: NSView?) -> [NSTextField] { guard let v else { return [] }; return ((v as? NSTextField).flatMap { $0.isEditable ? [$0] : nil } ?? []) + v.subviews.flatMap(fields) }
    /// Replaces what is in a field, as typing does.
    private static func type(_ text: String, into label: String, in w: NSWindow) async {
        let all = fields(w.contentView)
        guard let f = all.first(where: { $0.accessibilityLabel() == label }) else { return say("the field “\(label)” is there, not only \(all.map { $0.accessibilityLabel() ?? "?" })", false) }
        w.makeFirstResponder(f)
        let editor = w.firstResponder as? NSTextView
        editor?.selectAll(nil)
        editor?.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
        try? await Task.sleep(for: .milliseconds(120))
    }
    private static func enter(in w: NSWindow) async { (w.firstResponder as? NSTextView)?.insertNewline(nil); try? await Task.sleep(for: .milliseconds(200)) }

    private static func steps(_ app: AppDelegate) async {
        let w = app.window, calc = app.calc, book = calc.book, clip = app.clip
        /// All text in the window.
        func reads(_ s: String) -> Bool {
            parts(w.contentView).contains { (text($0, "accessibilityLabel") ?? "").contains(s) || (text($0, "accessibilityValue") ?? "").contains(s) }
        }
        say("nothing real is touched", Demo.board != .general && AppDelegate.board != .general && Demo.folder != nil && AppDelegate.folder.url == Demo.folder!.url)
        // As VoiceOver does when it starts; without it SwiftUI does not name its parts
        let on = NSSelectorFromString("accessibilitySetValue:forAttribute:")
        for name in ["AXEnhancedUserInterface", "AXManualAccessibility"] where NSApp.responds(to: on) { NSApp.perform(on, with: true as NSNumber, with: name) }
        Demo.unseen(w)
        w.setContentSize(NSSize(width: 1200, height: 740))
        try? await Task.sleep(for: .milliseconds(500))
        await press("Calc", in: w)
        await expect("Calc opens") { app.navigation.section == "calc" && !fields(w.contentView).isEmpty }

        // Calculator
        await type("12.5 kW / 230 V", into: "Calculation", in: w)
        await expect("the answer appears while typing") { reads("≈ 54.34782609 A") }
        await enter(in: w)
        await expect("Return keeps the line") { book.lines.map(\.line) == ["12.5 kW / 230 V"] && calc.input.isEmpty }
        await type("1/2 in to mm", into: "Calculation", in: w)
        await expect("a doubtful line says why") { reads("two ways") }
        await enter(in: w)
        say("and is not kept", book.lines.count == 1 && calc.input == "1/2 in to mm")
        await type("3 in to mm", into: "Calculation", in: w)
        await press("Copy", in: w)
        await expect("Copy puts the answer on the clipboard") { Demo.board.string(forType: .string) == "76.2 mm" }
        await expect("and Clip keeps it, once") { clip.history.items.map(\.text) == ["76.2 mm"] }
        await press("Keep", in: w)
        await press("12.5 kW / 230 V is ≈ 54.34782609 A", in: w)
        await expect("a kept line comes back") { calc.input == "12.5 kW / 230 V" }

        // Voltage drop
        await press("Voltage drop", in: w)
        await expect("voltage drop shows its answer") { reads("7.89 V") && reads("3.43 %") && reads(Explanation.estimate) }
        await type("100 ft", into: "Length, one way", in: w)
        await expect("feet work") { reads("9.62 V") }
        await type("abc", into: "Length, one way", in: w)
        await expect("a wrong field takes the answer away") { !reads("9.62 V") && reads("Length:") }
        await type("25 m", into: "Length, one way", in: w)
        await type("16", into: "Load", in: w)
        await expect("a load without a unit is refused") { reads("add a unit") }
        await type("40 A", into: "Load", in: w)
        await expect("a high current warns") { reads("40 A is much for 2.5 mm²") }
        await type("16 A", into: "Load", in: w)

        // Cable size
        await press("Cable size", in: w)
        await expect("the size is named, unchecked") { reads("4 mm² or thicker") && reads("Not checked for heat") }
        await type("10 A", into: "Allowed current of 4 mm²", in: w)
        await expect("a small allowed current passes the size over") { reads("6 mm² or thicker") }
        await type("27 A", into: "Allowed current of 4 mm²", in: w)
        await expect("a large one is taken") { reads("27 A you typed") && !reads("Not checked for heat") }
        await type("32 A", into: "Fuse or breaker", in: w)
        await expect("a fuse above it is not") { reads("10 mm² or thicker") }
        await type("10 A", into: "Fuse or breaker", in: w)
        await expect("a fuse below the load is an error") { reads("The fuse would switch off") }
        await type("", into: "Fuse or breaker", in: w)
        await type("90 °C", into: "Conductor temperature", in: w)
        await expect("a typed current does not count at another temperature") { reads("Not checked for heat") }

        // Loads
        await press("Loads", in: w)
        await press("Add a device", in: w)
        await expect("a new device hides the total until it is complete") { book.loads.lines.count == 1 && reads("Power:") }
        await type("Heater", into: "Device", in: w)
        await type("2 kW", into: "Power", in: w)
        await type("3", into: "Hours a day", in: w)
        await expect("the total") { reads("6 kWh") && reads("10.9 A") }

        // Clip as before
        Demo.board.clearContents()
        Demo.board.setString("Garden list", forType: .string)
        await expect("Clip keeps a copy") { clip.history.items.map(\.text) == ["Garden list", "76.2 mm"] }
        await press("Clip", in: w)
        await expect("Clip shows it") { reads("Garden list") }
        await press("Copy", in: w)
        await expect("Clip's own Copy works") { clip.history.items.count == 2 && Demo.board.string(forType: .string) == clip.history.items[0].text }

        calc.stop()
        clip.stop()
        let again = CalcBook(folder: AppDelegate.folder.folder("Calc")), old = ClipHistory(folder: AppDelegate.folder.folder("Clip"))
        say("everything is there after a restart", again.lines == book.lines && again.cable == book.cable && again.loads == book.loads && old.items.count == 2 && old.problem == nil && again.problem == nil)
    }
}
#endif
