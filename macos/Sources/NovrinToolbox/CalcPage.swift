import CalcCore
import NovrinUI
import SwiftUI

/// Calc's page in the window: the calculator and its three helpers.
struct CalcPage: View {
    let calc: CalcTool

    var body: some View {
        VStack(spacing: 10) {
            if let problem = calc.book.problem {
                HStack(spacing: 14) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Tone.warning).accessibilityHidden(true)
                    Text(problem).font(.system(size: 13, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("Dismiss") { calc.book.problem = nil }.buttonStyle(.chip)
                }
                .padding(.horizontal, 14).padding(.vertical, 8).background(.white.opacity(0.1), in: .rect(cornerRadius: 12))
            }
            PaperPanel {
                HStack(spacing: 0) {
                    VStack(spacing: 2) {
                        ForEach(CalcTool.Tool.allCases, id: \.self, content: entry)
                        Spacer()
                    }
                    .padding(12).frame(width: 172)
                    Rectangle().fill(Tone.rule).frame(width: 1)
                    switch calc.tool {
                    case .calculator: CalculatorView(calc: calc)
                    case .drop: DropView(book: calc.book)
                    case .size: SizeView(book: calc.book)
                    case .loads: LoadsView(book: calc.book)
                    }
                }
            }
        }
        .padding([.trailing, .bottom], 8)
    }

    private func entry(_ tool: CalcTool.Tool) -> some View {
        let on = calc.tool == tool
        return Button { calc.tool = tool } label: {
            HStack(spacing: 9) {
                Image(systemName: tool.symbol).frame(width: 18).foregroundStyle(on ? Palette.orange.deep : Tone.inkSecondary).accessibilityHidden(true)
                Text(tool.title)
                Spacer(minLength: 0)
            }
            .font(.system(size: 13, weight: .medium)).padding(.horizontal, 10).padding(.vertical, 8)
            .background(on ? Palette.orange.main.opacity(0.16) : .clear, in: .rect(cornerRadius: 8)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(tool.title).accessibilityAddTraits(on ? .isSelected : [])
    }
}

extension CalcTool.Tool {
    var title: String { switch self { case .calculator: "Calculator"; case .drop: "Voltage drop"; case .size: "Cable size"; case .loads: "Loads" } }
    var symbol: String { switch self { case .calculator: "equal.square"; case .drop: "arrow.down.right"; case .size: "cable.connector"; case .loads: "powerplug" } }
}

// MARK: Calculator

private struct CalculatorView: View {
    let calc: CalcTool
    @FocusState private var typing: Bool
    @State private var askClear = false
    private static let examples = ["12.5 kW / 230 V", "3 in to mm", "100 Ah * 12 V", "20 °C to °F", "5 kVA * 0.9 pf", "sqrt(2) * 230 V"]

    var body: some View {
        @Bindable var calc = calc
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                TextField("Type a calculation, such as 12.5 kW / 230 V", text: $calc.input).textFieldStyle(.plain).font(.system(size: 22, weight: .regular))
                    .focused($typing).onSubmit { calc.enter(); typing = true }
                    .accessibilityLabel("Calculation")
                HStack(alignment: .firstTextBaseline) {
                    switch calc.outcome {
                    case .nothing: Text("Point for decimals. Units belong to the number before them.").font(.system(size: 13)).foregroundStyle(Tone.inkSecondary)
                    case .wrong(let why): Text(why).font(.system(size: 13)).foregroundStyle(Tone.inkSecondary).fixedSize(horizontal: false, vertical: true)
                    case .answer(let a):
                        VStack(alignment: .leading, spacing: 3) {
                            Text(a.text).font(.system(size: 28, weight: .semibold)).monospacedDigit().textSelection(.enabled).lineLimit(2).minimumScaleFactor(0.5)
                            if let note = a.note { Text(note).font(.system(size: 12)).foregroundStyle(Tone.inkSecondary) }
                        }
                        Spacer(minLength: 8)
                        Button("Copy") { calc.copy(a.copy) }.buttonStyle(PaperButton())
                        Button("Keep") { calc.enter(); typing = true }.buttonStyle(PaperButton()).help("Puts the line in the history (↩)")
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 54, alignment: .topLeading)
            }
            .padding(EdgeInsets(top: 20, leading: 22, bottom: 10, trailing: 22))
            Rectangle().fill(Tone.rule).frame(height: 1)
            if calc.book.lines.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Try one of these").font(.system(size: 12)).foregroundStyle(Tone.inkSecondary)
                    ForEach(Self.examples, id: \.self) { e in Button(e) { calc.input = e; typing = true }.buttonStyle(PaperButton()) }
                }
                .padding(22).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(calc.book.lines) { l in
                            PastRow(line: l, again: { calc.input = l.line; typing = true }, copy: { calc.copy(l.copy) }, delete: { calc.book.delete(l.id) })
                        }
                    }
                    .padding(12)
                }
            }
            Rectangle().fill(Tone.rule).frame(height: 1)
            HStack {
                Text(calc.message ?? (calc.book.lines.isEmpty ? "Kept on this Mac only" : "\(calc.book.lines.count) kept on this Mac only")).font(.system(size: 13, weight: .semibold))
                Spacer()
                Button("Clear…") { askClear = true }.buttonStyle(PaperButton()).disabled(calc.book.lines.isEmpty)
            }
            .padding(.horizontal, 14).frame(height: 52)
        }
        .onAppear { typing = true }
        .confirmationDialog("Clear Calc's history?", isPresented: $askClear) { Button("Clear", role: .destructive) { calc.book.clear() } } message: { Text("All kept lines are deleted for good.") }
        .task(id: calc.message) {
            guard calc.message != nil else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { calc.message = nil }
        }
    }
}

private struct PastRow: View {
    let line: PastLine
    let again, copy, delete: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 12) {
            Button(action: again) {
                HStack(spacing: 12) {
                    Text(line.line).font(.system(size: 13)).foregroundStyle(Tone.inkSecondary).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 8)
                    Text(line.answer).font(.system(size: 14, weight: .semibold)).monospacedDigit().lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).help(line.note ?? "Use this line again").accessibilityLabel("\(line.line) is \(line.answer)")
            icon("doc.on.doc", "Copy", copy)
            icon("trash", "Delete", delete)
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(hovering ? Color(hex: 0xF8F1EA) : .clear, in: .rect(cornerRadius: 9))
        .onHover { hovering = $0 }
    }
    private func icon(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 26, height: 26).contentShape(Rectangle()) }
            .buttonStyle(.plain).help(label).accessibilityLabel(label).opacity(hovering ? 1 : 0.35)
    }
}

// MARK: Parts of the electrical pages

/// A labelled text field with a red edge while it cannot be read.
struct FormField: View {
    let title: String
    @Binding var text: String
    var hint = ""
    let check: (String) throws -> Void
    private var isWrong: Bool { do { try check(text); return false } catch { return true } }

    init<T>(_ title: String, _ text: Binding<String>, hint: String = "", check: @escaping (String) throws -> T) {
        self.title = title; _text = text; self.hint = hint; self.check = { _ = try check($0) }
    }
    var body: some View {
        FormRow(title) { PaperField(title, text: $text, hint: hint, isWrong: isWrong).frame(width: 128) }
    }
}

struct PaperField: View {
    let title: String
    @Binding var text: String
    let hint: String
    let isWrong: Bool
    init(_ title: String, text: Binding<String>, hint: String = "", isWrong: Bool = false) { self.title = title; _text = text; self.hint = hint; self.isWrong = isWrong }
    var body: some View {
        TextField(hint, text: $text).textFieldStyle(.plain).font(.system(size: 13)).padding(.horizontal, 8).frame(height: 28)
            .background(.white, in: .rect(cornerRadius: 8)).overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(isWrong ? Color(hex: 0xC8372D) : Color(hex: 0xDDD6EA), lineWidth: isWrong ? 1.5 : 1))
            .accessibilityLabel(title).accessibilityHint(isWrong ? "This cannot be read" : "")
    }
}

struct FormRow<Control: View>: View {
    let title: String
    let control: Control
    init(_ title: String, @ViewBuilder control: () -> Control) { self.title = title; self.control = control() }
    var body: some View {
        HStack(spacing: 8) { Text(title).font(.system(size: 13)).fixedSize(horizontal: false, vertical: true); Spacer(minLength: 4); control }
    }
}

struct CircuitPicker: View {
    @Binding var circuit: Circuit
    var body: some View {
        Picker("Circuit", selection: $circuit) { Text("DC").tag(Circuit.dc); Text("1 phase").tag(Circuit.single); Text("3 phases").tag(Circuit.three) }
            .pickerStyle(.segmented).labelsHidden().accessibilityLabel("Circuit")
    }
}

/// Everything two pages ask alike.
private struct CableFields: View {
    @Bindable var book: CalcBook
    var body: some View {
        CircuitPicker(circuit: $book.cable.circuit)
        FormField(book.cable.circuit == .three ? "Voltage between phases" : "Voltage", $book.cable.voltage, check: Field.voltage)
        FormField("Load", $book.cable.load, hint: "16 A or 3.5 kW") { try Field.load($0, isDC: book.cable.circuit == .dc) }
        if book.cable.circuit != .dc { FormField("Power factor", $book.cable.powerFactor, hint: "not known", check: Field.powerFactor) }
        FormField("Length, one way", $book.cable.length, check: Field.length)
        FormRow("Metal") {
            Picker("Metal", selection: $book.cable.metal) { Text("Copper").tag(Metal.copper); Text("Aluminium").tag(Metal.aluminium) }.labelsHidden().frame(width: 136)
        }
        if book.cable.circuit != .dc {
            FormRow("Laid as") {
                Picker("Laid as", selection: $book.cable.laying) { Text("One cable").tag(Laying.together); Text("Separate wires").tag(Laying.apart) }.labelsHidden().frame(width: 136)
            }
        }
        FormField("Conductor temperature", $book.cable.temperature, check: Field.temperature)
        FormRow("Sizes in") {
            Picker("Sizes in", selection: $book.cable.isAmerican) { Text("mm²").tag(false); Text("AWG").tag(true) }.labelsHidden().frame(width: 136)
        }
    }
}

private struct FormColumn<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 10) { content }.padding(18) }.frame(width: 290)
        Rectangle().fill(Tone.rule).frame(width: 1)
    }
}

/// A warning on paper.
struct Caution: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color(hex: 0xB4540A)).accessibilityHidden(true)
            Text(text).font(.system(size: 13, weight: .medium)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 9).background(Color(hex: 0xFFF1DC), in: .rect(cornerRadius: 10))
    }
}

struct Workings: View {
    let explanation: Explanation
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(Explanation.estimate).font(.system(size: 13, weight: .semibold)).padding(.bottom, 4)
            head("How it is worked out")
            ForEach(explanation.formulas, id: \.self) { Text($0).font(.system(size: 12, design: .serif)) }
            head("What is assumed").padding(.top, 6)
            ForEach(explanation.assumptions, id: \.self) { a in HStack(alignment: .firstTextBaseline, spacing: 6) { Text("•"); Text(a) }.font(.system(size: 12)).foregroundStyle(Tone.inkSecondary) }
        }
        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
    }
    private func head(_ s: String) -> some View { Text(s).font(.system(size: 12, weight: .bold)).foregroundStyle(Tone.inkSecondary).accessibilityAddTraits(.isHeader) }
}

private struct ResultColumn<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View { ScrollView { VStack(alignment: .leading, spacing: 14) { content }.padding(20).frame(maxWidth: .infinity, alignment: .leading) } }
}

private struct BigNumber: View {
    let title, value: String
    var note = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 12)).foregroundStyle(Tone.inkSecondary)
            Text(value).font(.system(size: 26, weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            if !note.isEmpty { Text(note).font(.system(size: 12)).foregroundStyle(Tone.inkSecondary).fixedSize(horizontal: false, vertical: true) }
        }
        .accessibilityElement(children: .combine)
    }
}

private func missing(_ error: Error) -> some View { Text(error.localizedDescription).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true).accessibilityLabel("No answer. \(error.localizedDescription)") }

// MARK: Voltage drop

private struct DropView: View {
    @Bindable var book: CalcBook
    var body: some View {
        HStack(spacing: 0) {
            FormColumn {
                CableFields(book: book)
                FormRow("Cable size") {
                    Picker("Cable size", selection: $book.cable.size) { ForEach(book.cable.sizes) { Text($0.name).tag($0.name) } }.labelsHidden().frame(width: 136)
                }
            }
            ResultColumn {
                switch Result(catching: { (try book.cable.question(), try book.cable.drop()) }) {
                case .failure(let e): missing(e)
                case .success(let (q, d)):
                    HStack(alignment: .top, spacing: 28) {
                        BigNumber(title: "Voltage drop", value: "\(Rounded.up(d.volts)) V")
                        BigNumber(title: "of \(Rounded.up(q.voltage)) V", value: "\(Rounded.up(d.percent)) %")
                        BigNumber(title: "Left at the end", value: "\(Rounded.down(d.end)) V")
                        BigNumber(title: "Current", value: "\(Rounded.up(d.current)) A")
                    }
                    if d.isAboveGuard { Caution("\(Rounded.up(d.current)) A is much for \(book.cable.size). The cable could get too hot. Compare it with the current this cable is allowed to carry.") }
                    if d.percent > 5 { Caution("This is more than the 5 % that is commonly advised.") } else if d.percent > 3 { Caution("This is more than the 3 % that is commonly advised for lighting.") }
                    Text("This page looks at the voltage only, not at how hot the cable gets.").font(.system(size: 13)).foregroundStyle(Tone.inkSecondary)
                    Workings(explanation: Explanation(q, d))
                }
            }
        }
        .onChange(of: [book.cable.metal.rawValue, "\(book.cable.isAmerican)"]) { book.cable.fixSize() }
    }
}

// MARK: Cable size

private struct SizeView: View {
    @Bindable var book: CalcBook
    @State private var showsAll = false

    var body: some View {
        HStack(spacing: 0) {
            FormColumn {
                CableFields(book: book)
                FormField("Allowed drop", $book.cable.percent, check: Field.percent)
                FormField("Fuse or breaker", $book.cable.fuse, hint: "none", check: Field.fuse)
            }
            ResultColumn {
                switch Result(catching: { (try book.cable.question(), try book.cable.sizing(), try Field.fuse(book.cable.fuse)) }) {
                case .failure(let e): missing(e)
                    // The typed limits stay in reach when one of them is the reason
                    limits(book.cable.sizes.map { SizeRow(size: $0, drop: nil, keepsDrop: false, heat: .unchecked) }.filter { !(book.cable.limits[book.cable.limitKey($0.size)] ?? "").isEmpty }, best: nil)
                case .success(let (q, a, fuse)):
                    let shownDrop = a.best?.drop ?? a.rows.last?.drop
                    let words = a.words(needed: max(shownDrop?.current ?? 0, fuse ?? 0))
                    BigNumber(title: words.isChecked ? "Smallest size" : "Smallest size for the drop", value: words.head, note: words.line)
                    ForEach(words.warnings, id: \.self) { Caution($0) }
                    limits(showsAll ? a.rows : around(a), best: a.best)
                    Button(showsAll ? "Show fewer sizes" : "Show all sizes") { showsAll.toggle() }.buttonStyle(PaperButton())
                    if let d = shownDrop { Workings(explanation: Explanation(q, d)) } else { Text(CableForm.impossible).font(.system(size: 13)) }
                    Text("• Not checked: short circuits, how fast the fuse acts, bundles of cables, and the smallest size local rules ask for.").font(.system(size: 12)).foregroundStyle(Tone.inkSecondary)
                }
            }
        }
        .onChange(of: [book.cable.metal.rawValue, "\(book.cable.isAmerican)"]) { book.cable.fixSize() }
    }

    /// Two sizes below the answer and three above, and every one with a typed limit.
    private func around(_ a: SizeAnswer) -> [SizeRow] {
        let i = a.rows.firstIndex { $0.id == a.best?.id } ?? a.rows.count - 1
        return a.rows.enumerated().filter { (i - 2...i + 3).contains($0.offset) || !(book.cable.limits[book.cable.limitKey($0.element.size)] ?? "").isEmpty }.map(\.element)
    }

    @ViewBuilder private func limits(_ rows: [SizeRow], best: SizeRow?) -> some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                HStack { Text("Size").frame(width: 80, alignment: .leading); Text("Drop").frame(width: 58, alignment: .leading); Text("Allowed current").frame(width: 100, alignment: .leading); Spacer() }
                    .font(.system(size: 12)).foregroundStyle(Tone.inkSecondary).padding(.horizontal, 10).padding(.bottom, 4)
                ForEach(rows) { row in
                    let key = book.cable.limitKey(row.size), text = book.cable.limits[key] ?? ""
                    HStack {
                        Text(row.size.name).font(.system(size: 13, weight: row.id == best?.id ? .bold : .regular)).frame(width: 80, alignment: .leading)
                        Text(row.drop.map { "\(Rounded.up($0.percent)) %" } ?? "–").font(.system(size: 13)).monospacedDigit().frame(width: 58, alignment: .leading)
                        PaperField("Allowed current of \(row.size.name)", text: Binding { text } set: { book.cable.limits[key] = $0.isEmpty ? nil : $0 }, hint: "A", isWrong: !text.isEmpty && (try? Field.limit(text)) == nil).frame(width: 74).padding(.trailing, 4)
                        Text(verdict(row)).font(.system(size: 12)).foregroundStyle(Tone.inkSecondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(row.id == best?.id ? Palette.orange.main.opacity(0.13) : .clear, in: .rect(cornerRadius: 9))
                }
                Text("Type the current your cable may carry the way it is laid. It counts only for this circuit, metal, way of laying and temperature.").font(.system(size: 12)).foregroundStyle(Tone.inkSecondary).padding(.horizontal, 10).padding(.top, 6)
            }
        }
    }

    private func verdict(_ r: SizeRow) -> String {
        guard r.drop != nil else { return "cannot carry it" }
        if case .tooSmall = r.heat { return "allowed current too small" }
        guard r.keepsDrop else { return "loses too much" }
        switch r.heat { case .allowed: return "fits"; case .doubtful: return "may get too hot"; default: return "heat not checked" }
    }
}

// MARK: Loads

private struct LoadsView: View {
    @Bindable var book: CalcBook
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    CircuitPicker(circuit: $book.loads.circuit).frame(width: 220)
                    Text("Voltage").font(.system(size: 13))
                    PaperField("Voltage", text: $book.loads.voltage, isWrong: (try? Field.voltage(book.loads.voltage)) == nil).frame(width: 80)
                    if book.loads.circuit != .dc {
                        Text("Power factor").font(.system(size: 13))
                        PaperField("Power factor", text: $book.loads.powerFactor, hint: "not known", isWrong: isWrong { try Field.powerFactor(book.loads.powerFactor) }).frame(width: 86)
                    }
                    Spacer(minLength: 0)
                }
                VStack(spacing: 6) {
                    HStack(spacing: 8) {
                        Text("Device").frame(maxWidth: .infinity, alignment: .leading)
                        ForEach(["Power", "Number", "Hours a day", "In use together"], id: \.self) { Text($0).frame(width: 92, alignment: .leading) }
                        Color.clear.frame(width: 26, height: 1)
                    }
                    .font(.system(size: 12)).foregroundStyle(Tone.inkSecondary)
                    ForEach($book.loads.lines) { $line in
                        HStack(spacing: 8) {
                            PaperField("Device", text: $line.name, hint: "Name").frame(maxWidth: .infinity)
                            PaperField("Power", text: $line.power, hint: "60 W", isWrong: isWrong { try Field.power(line.power) }).frame(width: 92)
                            PaperField("Number", text: $line.quantity, isWrong: isWrong { try Field.quantity(line.quantity) }).frame(width: 92)
                            PaperField("Hours a day", text: $line.hours, hint: "4", isWrong: isWrong { try Field.hours(line.hours) }).frame(width: 92)
                            PaperField("In use together", text: $line.demand, isWrong: isWrong { try Field.demand(line.demand) }).frame(width: 92)
                            Button { let id = line.id; book.loads.lines.removeAll { $0.id == id } } label: { Image(systemName: "trash").frame(width: 26, height: 26).contentShape(Rectangle()) }
                                .buttonStyle(.plain).opacity(0.6).help("Remove").accessibilityLabel("Remove \(line.name)")
                        }
                    }
                }
                Button("Add a device") { book.loads.lines.append(LoadLine()) }.buttonStyle(PaperButton())
                Rectangle().fill(Tone.rule).frame(height: 1)
                switch Result(catching: { (try book.loads.totals(), try Field.voltage(book.loads.voltage)) }) {
                case .failure(let e): missing(e)
                case .success((nil, _)): Text("Add the devices, and their total appears here.").font(.system(size: 14)).foregroundStyle(Tone.inkSecondary)
                case .success((let t?, let volts)):
                    HStack(alignment: .top, spacing: 28) {
                        BigNumber(title: "All together", value: watts(t.connected))
                        BigNumber(title: "At the busiest moment", value: watts(t.peak))
                        BigNumber(title: "Current then", value: "\(Rounded.up(t.current)) A")
                        BigNumber(title: "Energy a day", value: watts(t.energy) + "h")
                    }
                    Workings(explanation: Explanation(t, circuit: book.loads.circuit, voltage: volts, isFactorKnown: !book.loads.powerFactor.allSatisfy(\.isWhitespace)))
                }
            }
            .padding(20)
        }
    }
    private func isWrong<T>(_ work: () throws -> T) -> Bool { do { _ = try work(); return false } catch { return true } }
    private func watts(_ x: Double) -> String { x >= 1e6 ? "\(Rounded.up(x / 1e6)) MW" : x >= 1000 ? "\(Rounded.up(x / 1000)) kW" : "\(Rounded.up(x)) W" }
}
