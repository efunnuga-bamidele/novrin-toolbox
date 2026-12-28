import Foundation

/// A typed line and what comes out of it.
public struct Answer: Equatable, Sendable {
    /// `54.35 A`, to read. `≈` in front when digits are missing.
    public let text: String
    /// The same without `≈` and gaps, for the clipboard.
    public let copy: String
    /// Something to know about this answer.
    public let note: String?
}

public enum Calculator {
    public static let longestLine = 400

    /// Works out one line. Throws a `CalcError` that says what is wrong, in plain words.
    public static func answer(_ line: String) throws -> Answer {
        var reader = try LineReader(line)
        let (value, target) = try reader.line()
        let shown = try Shown(value, in: target)
        let written = try Written(shown.number)
        func with(_ s: String) -> String { shown.unit.isEmpty ? s : ["°", "%"].contains(shown.unit) ? s + shown.unit : s + " " + shown.unit }
        var note: String?
        let kind = value.reduced.kind, words = reader.used
        if kind == .current, target == nil || target!.kind == .current, words.contains(where: { $0.kind.kg != 0 && $0.kind.A == 0 }), words.contains(where: { $0.kind == .voltage }),
           !words.contains(where: { $0.kind.apparent != 0 }) {
            note = "For AC, the power factor belongs below the line too, and for three phases √3."
        } else if words.contains(where: { $0.symbol == "hp" }) { note = "hp: 745.7 W. The metric horsepower, PS, is 735.5 W." }
        return Answer(text: (written.isRounded ? "≈ " : "") + with(written.pretty), copy: with(written.plain), note: note)
    }

    /// A number that must have one of these kinds. Without a unit it gets `plain`, when there is one.
    static func quantity(_ text: String, plain: Unit?) throws -> (value: Value, used: [Unit]) {
        var reader = try LineReader(text)
        let (v, target) = try reader.line()
        guard target == nil else { throw CalcError("Only a number and a unit fit here.") }
        // Only what was typed without any unit: 400 V/230 V is not 1.74 V
        guard !v.isPoint, v.kind == .none, !v.isPercent, reader.used.isEmpty, let plain else { return (try v.settled, reader.used) }
        return (Value(try v.number * plain.size, plain.kind), reader.used)
    }
}

struct UnitPower: Equatable, Sendable { let unit: Unit; var power: Int }

/// A quantity in base units, and the units it was typed in.
struct Value: Sendable {
    var number: Number
    var kind: Kind
    var units: [UnitPower] = []
    /// A temperature on a scale, such as 20 °C.
    var isPoint = false
    /// The distance between two such temperatures, or made from one.
    var isDifference = false
    /// Written with %.
    var isPercent = false
    /// A power factor went into it, and it is not settled yet that it went in the right way.
    var usesFactor = false

    init(_ number: Number, _ kind: Kind = .none, units: [UnitPower] = []) { self.number = number; self.kind = kind; self.units = units }

    /// `reduced`, but a power factor must have gone in the right way: a current is W / (V · pf) or VA / V, never W · pf / V.
    var settled: Value {
        get throws {
            if usesFactor, kind.apparent == 0, kind.A != 0 { throw Self.factorError }
            var v = reduced
            if kind.apparent != 0, v.kind.apparent == 0 { v.usesFactor = false }
            return v
        }
    }
    static let factorError = CalcError("The power factor is in the wrong place. For a current write 5 kW / (230 V * 0.9 pf), or 5 kVA / 230 V.")

    /// Angle counts as radians where a length or mass is involved. VA over V is a current like any other, and VA over A a voltage.
    var reduced: Value {
        var v = self
        if kind.angle != 0, kind.m != 0 || kind.kg != 0 {
            guard let turned = try? v.number * Number.near(.pi / 180, off: 4e-18).power(kind.angle) else { return v }
            v.number = turned
            v.kind.angle = 0
            v.units = []
        }
        if v.kind.apparent == 1 {
            var rest = v.kind
            rest.apparent = 0
            if rest == .current || rest == .voltage { v.kind = rest; v.units = [] }
        }
        return v
    }

    static func merge(_ a: [UnitPower], _ b: [UnitPower], _ sign: Int) -> [UnitPower] {
        var out = a
        for u in b {
            if let i = out.firstIndex(where: { $0.unit == u.unit }) { out[i].power += sign * u.power } else { out.append(UnitPower(unit: u.unit, power: sign * u.power)) }
        }
        return out.filter { $0.power != 0 }
    }
}

/// A conversion target: `km/h`, `mm²`, `°C`.
struct Target { let size: Number; let kind: Kind; let name: String; let zero: Fraction? }

/// Reads a line from left to right and works it out on the way.
struct LineReader {
    enum Token: Equatable { case number(Fraction), word(String), sign(Character), end }

    private var tokens: [Token] = []
    private var at = 0
    private var depth = 0
    /// Brackets and powers inside each other, few enough for the smallest stack.
    private static let deepest = 15
    /// Every unit that appeared.
    private(set) var used: [Unit] = []

    private var next: Token { tokens[at] }
    private var after: Token { at + 1 < tokens.count ? tokens[at + 1] : .end }
    private static let functions: Set<String> = ["sqrt", "abs", "round", "ln", "log", "exp", "sin", "cos", "tan", "asin", "acos", "atan"]

    // MARK: Characters to tokens

    init(_ line: String) throws {
        guard line.count <= Calculator.longestLine else { throw CalcError("This line is too long.") }
        let c = Array(line.precomposedStringWithCanonicalMapping)
        let raised: [Character: Character] = ["⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9", "⁻": "-"]
        func isDigit(_ x: Character) -> Bool { x.isASCII && x.isNumber }
        func isLetter(_ x: Character) -> Bool { x.isLetter || x == "°" || x == "%" }
        var i = 0
        while i < c.count {
            let x = c[i]
            if x.isWhitespace { i += 1; continue }
            if isDigit(x) || (x == "." || x == ",") && i + 1 < c.count && isDigit(c[i + 1]) {
                var j = i
                while j < c.count, isDigit(c[j]) || (c[j] == "." || c[j] == ",") && j + 1 < c.count && isDigit(c[j + 1]) { j += 1 }
                var number = try Self.number(String(c[i..<j]))
                if j < c.count, c[j] == "e" || c[j] == "E" {
                    var k = j + 1
                    if k < c.count, "+-−".contains(c[k]) { k += 1 }
                    let start = k
                    while k < c.count, isDigit(c[k]) { k += 1 }
                    if k > start {
                        guard k - start <= 3, let e = Int(String(c[start..<k])) else { throw CalcError("This number is too large.") }
                        number = number * Fraction(10).power(c[j + 1] == "-" || c[j + 1] == "−" ? -e : e)
                        j = k
                    }
                }
                tokens.append(.number(number))
                i = j
            } else if raised[x] != nil {
                var j = i, digits = ""
                while j < c.count, let d = raised[c[j]] { digits.append(d); j += 1 }
                guard let n = Int(digits), abs(n) < 1000 else { throw CalcError("The small raised numbers are not clear.") }
                tokens += [.sign("^")] + (n < 0 ? [.sign("-")] : []) + [.number(Fraction(abs(n)))]
                i = j
            } else if x == "%" {
                tokens.append(.word("%"))
                i += 1
            } else if isLetter(x) {
                var j = i
                while j < c.count, isLetter(c[j]), c[j] != "%" { j += 1 }
                // "mm2" is mm²; the 2 belongs to the word only when it ends there
                if j < c.count, c[j] == "2" || c[j] == "3", j + 1 == c.count || !(isDigit(c[j + 1]) || isLetter(c[j + 1]) || c[j + 1] == "." || c[j + 1] == ",") { j += 1 }
                // Two characters each for ohm and micro look the same
                tokens.append(.word(String(c[i..<j]).replacingOccurrences(of: "\u{2126}", with: "Ω").replacingOccurrences(of: "\u{03BC}", with: "µ")))
                i = j
            } else if (x == "-" || x == "−") && i + 1 < c.count && c[i + 1] == ">" || x == "→" || x == "=" {
                if x == "=" {
                    guard c[(i + 1)...].allSatisfy(\.isWhitespace) else { throw CalcError("Calc works out one line; it does not solve equations.") }
                    i += 1
                } else { tokens.append(.word("to")); i += x == "→" ? 1 : 2 }
            } else if let s = ["+": "+", "-": "-", "−": "-", "–": "-", "*": "*", "×": "*", "·": "*", "⋅": "*", "∙": "*", "/": "/", "÷": "/", "^": "^", "(": "(", ")": ")", "√": "√"][x] as Character? {
                tokens.append(.sign(s))
                i += 1
            } else if x == ":" {
                throw CalcError("“:” is not clear. For a time write 2.5 h, or 2 h + 30 min. To divide, write /.")
            } else { throw CalcError("“\(x)” does not belong in a calculation.") }
        }
        tokens.append(.end)
        for (i, t) in tokens.enumerated() {
            if t == .word("°"), case .word(let n) = tokens[i + 1], ["C", "F", "c", "f"].contains(n) { throw CalcError("Write °\(n.uppercased()) without a space.") }
            if case .word(let w) = t, ["x", "X"].contains(w) { tokens[i] = .sign("*") }
            if t == .word("of") {
                guard i > 0, tokens[i - 1] == .word("%") else { throw CalcError("“of” works only after a percentage, as in 20% of 230 V.") }
                tokens[i] = .sign("*")
            }
        }
        if tokens == [.end] { throw CalcError("Type a calculation.") }
    }

    /// A point is the decimal sign. A comma counts only when it can mean one thing.
    static func number(_ s: String) throws -> Fraction {
        let commas = s.split(separator: ",", omittingEmptySubsequences: false), points = s.split(separator: ".", omittingEmptySubsequences: false)
        guard points.count <= 2 else { throw CalcError("“\(s)” has more than one decimal point.") }
        if commas.count == 1 { return Fraction(decimal: s) }
        let grouped = (1...3).contains(commas[0].count) && commas[0].first != "0" && commas.dropFirst().dropLast().allSatisfy { $0.count == 3 } && commas.last!.prefix { $0 != "." }.count == 3
            && commas.dropLast().allSatisfy { !$0.contains(".") }
        if commas.count == 2, points.count == 1 {
            guard !grouped else { throw CalcError("“\(s)” is not clear. Write \(commas[0]).\(commas[1]) or \(commas[0])\(commas[1]).") }
            return Fraction(decimal: s.replacingOccurrences(of: ",", with: "."))
        }
        guard grouped else { throw CalcError("“\(s)” is not clear. Write it without commas, with a point as the decimal sign.") }
        return Fraction(decimal: s.replacingOccurrences(of: ",", with: ""))
    }

    // MARK: Tokens to a value

    mutating func line() throws -> (Value, Target?) {
        let v = try sum()
        guard isConversion else {
            if next == .sign(")") { throw CalcError("There is a “)” too many.") }
            guard next == .end else { throw CalcError("Something is missing between two parts of this line, such as + or *.") }
            return (v, nil)
        }
        at += 1
        return (v, try target())
    }

    /// Whether the word here is "to", or "in" where it cannot mean inch.
    private var isConversion: Bool {
        guard case .word(let w) = next else { return false }
        if w == "to" { return true }
        guard w == "in", at > 0, case .word(let following) = after, following != "to" else { return false }
        if case .number = tokens[at - 1] { return false }
        return true
    }

    private mutating func sum() throws -> Value {
        var a = try product()
        while case .sign(let s) = next, s == "+" || s == "-" {
            at += 1
            a = try Self.add(a, try product(), minus: s == "-")
        }
        return a
    }

    private static func add(_ x: Value, _ y: Value, minus: Bool) throws -> Value {
        let a = try x.settled, b = try y.settled
        if a.isPercent != b.isPercent { throw CalcError("Adding a percentage is not clear. Write, for example, 200 * 1.10 or 200 + 10% of 200.") }
        if a.kind != b.kind {
            if a.kind.apparent != b.kind.apparent { throw CalcError("W and VA cannot be added. The power factor lies between them: 5 kVA * 0.9 pf gives W.") }
            throw CalcError("\(try name(a)) and \(try name(b)) cannot be \(minus ? "subtracted" : "added").")
        }
        if a.isPoint && b.isPoint && !minus { throw CalcError("Two temperatures cannot be added. Write a difference in K, as in 20 °C + 5 K.") }
        if b.isPoint && !a.isPoint && minus { throw CalcError("A temperature cannot be taken away from a difference.") }
        var out = a
        out.number = minus ? try a.number - b.number : try a.number + b.number
        out.isPercent = a.isPercent
        out.isDifference = a.kind == .temperature
        out.usesFactor = a.usesFactor || b.usesFactor
        if a.isPoint && b.isPoint { out.isPoint = false; out.isDifference = true; out.units = [UnitPower(unit: Units.si("K"), power: 1)] }
        if b.isPoint && !a.isPoint { out.isPoint = true; out.units = b.units }
        if out.isPoint { out.isDifference = false; try checkCold(out) }
        if out.units.isEmpty { out.units = b.units }
        return out
    }

    private static func checkCold(_ v: Value) throws { if v.number.isNegative { throw CalcError("Nothing is colder than −273.15 °C.") } }

    static func name(_ v: Value) throws -> String { v.kind == .none ? "A plain number" : try Shown(v, in: nil).unit }

    /// How one side of a division was written, to refuse what can be read in two ways.
    private struct Part {
        /// A plain number, however it was written: `1`, `-1`, `(1+2)`, `2^3`, `pi`.
        var isPlain = false
        /// Something stands before the units, as in `2 m` or `(2) m`.
        var hasNumber = false
        var units = 0
        /// The part before the units, and the units.
        var first = "", last = ""
    }

    private mutating func product() throws -> Value {
        var (a, part) = try factor()
        var divided: Part?
        while case .sign(let s) = next, s == "*" || s == "/" {
            at += 1
            let (b, right) = try factor()
            if s == "/" {
                if part.isPlain, right.hasNumber, right.units > 0 {
                    throw CalcError("This can be read in two ways. Write (\(part.first)/\(right.first)) \(right.last) or \(part.first)/(\(right.first) \(right.last)).")
                }
                if right.units > 1 { throw CalcError("It is not clear what is below the line. Put it in brackets, as in 5 W/(m·K).") }
                divided = right
            } else {
                // 5 W/m·K: is K above or below the line?
                if let d = divided, d.units > 0, !right.hasNumber, right.units > 0 { throw CalcError("It is not clear what is below the line. Put it in brackets, as in 5 W/(m·K).") }
                divided = nil
            }
            guard !a.isPoint, !b.isPoint else { throw Self.pointError }
            var out = Value(s == "*" ? try a.number * b.number : try a.number / b.number, a.kind + b.kind * (s == "*" ? 1 : -1), units: Value.merge(a.units, b.units, s == "*" ? 1 : -1))
            // Twice 5 K is a difference, not a point on a scale
            out.isDifference = a.isDifference || b.isDifference || out.kind == .temperature
            out.isPercent = s == "/" && a.isPercent && b.kind == .none && !b.isPercent
            out.usesFactor = a.usesFactor || b.usesFactor
            // At once, before a square or a division hides the current
            if out.usesFactor, out.kind.apparent == 0, out.kind.A != 0 { throw Value.factorError }
            try Self.checkKind(out.kind)
            a = out
            part = right
        }
        return a
    }

    private static let pointError = CalcError("A temperature in °C or °F cannot be multiplied or divided. Write a difference in K.")
    private static func checkKind(_ k: Kind) throws { if k.all.contains(where: { abs($0) > 60 }) { throw CalcError("The units have become too complicated.") } }

    /// A signed part: a number with its units, a bracket, a function, or a unit alone.
    private mutating func factor() throws -> (Value, Part) {
        if next == .sign("-") || next == .sign("+") {
            let minus = next == .sign("-")
            at += 1
            guard next != .sign("-"), next != .sign("+") else { throw CalcError("There are two signs in a row.") }
            // −5 °C is five below zero, not the opposite of 5 °C
            if minus, case .number(let n) = next, case .word(let w) = after, let u = try? Units.find(w), u.zero != nil {
                tokens[at] = .number(-n)
                return try factor()
            }
            var (v, part) = try factor()
            guard !v.isPoint else { throw Self.pointError }
            if minus { v.number = -v.number }
            part.first = (minus ? "-" : "+") + part.first
            return (v, part)
        }
        var part = Part(hasNumber: true), v: Value
        let start = at
        switch next {
        case .number(let n):
            at += 1
            v = Value(.exact(n))
            if next == .sign("^") { v = try raise(v) }
        case .sign("("):
            v = try bracket()
            if next == .sign("^") { v = try raise(v) }
        case .sign("√"):
            at += 1
            guard case .number(let n) = next else {
                guard next == .sign("(") else { throw CalcError("Write √ with a number or brackets after it.") }
                v = try Self.function("sqrt", bracket())
                break
            }
            at += 1
            if case .word = next { throw CalcError("It is not clear how far √ reaches. Use brackets.") }
            v = Value(try Number.exact(n).root)
        case .word(let w) where Self.functions.contains(w.lowercased()):
            at += 1
            guard next == .sign("(") else { throw CalcError("Write \(w.lowercased()) with brackets, as in \(w.lowercased())(…).") }
            v = try Self.function(w.lowercased(), bracket())
            if next == .sign("^") { v = try raise(v) }
        case .word(let w) where w.lowercased() == "pi" || w == "π":
            at += 1
            v = Value(.pi)
            if next == .sign("^") { v = try raise(v) }
        case .word("to"): throw CalcError("There is nothing before “to”.")
        case .word:
            v = Value(.int(1))
            v = try unit(on: v)
            part.units = 1
            part.hasNumber = false
        case .sign(let s): throw CalcError(s == ")" ? "There is nothing before “)”." : "There is nothing between the signs.")
        case .end: throw CalcError("The line is not finished.")
        }
        let end = at
        // The units that belong to it
        while case .word(let w) = next, !isConversion {
            if w.lowercased() == "pi" || w == "π" || Self.functions.contains(w.lowercased()) { throw CalcError("Write * before \(w).") }
            if v.isPoint || v.isPercent { throw v.isPoint ? Self.pointError : CalcError("Something is missing after %, such as * or “of”.") }
            if tokens[at - 1] == .word("in") || w == "in" && part.units > 0 { throw CalcError("“in” is not clear here. Write “to” for a conversion, as in 3 in to mm.") }
            v = try unit(on: v)
            part.units += 1
        }
        part.isPlain = v.kind == .none && part.units == 0
        (part.first, part.last) = (Self.text(tokens[start..<end]), Self.text(tokens[end..<at]))
        switch next {
        case .number: throw CalcError(part.units > 0 ? "Something is missing before the second number, as in 5 ft + 3 in." : "Two numbers stand next to each other. Write 1500 without a gap, or 3 + 1/2.")
        case .sign("("): throw CalcError("Write * before the bracket.")
        case .sign("√"): throw CalcError("Write * before √.")
        case .sign("^"): throw CalcError("Use brackets to say what ^ belongs to.")
        default: return (v, part)
        }
    }

    private mutating func bracket() throws -> Value {
        depth += 1
        guard depth <= Self.deepest else { throw CalcError("There are too many brackets.") }
        at += 1
        let v = try sum()
        if isConversion { throw CalcError("A conversion can only stand at the end of the line.") }
        guard next == .sign(")") else { throw CalcError(next == .end ? "A “)” is missing." : "Something is missing inside the brackets.") }
        at += 1
        depth -= 1
        return v
    }

    private mutating func wholePower() throws -> Int? {
        guard next == .sign("^") else { return nil }
        at += 1
        let minus = next == .sign("-")
        if minus { at += 1 }
        guard case .number(let f) = next, let n = f.int, n <= 9 else { throw CalcError("A unit can only have a small whole number as its power.") }
        at += 1
        return minus ? -n : n
    }

    /// The unit named by a word, with the 2 of "mm2".
    private mutating func named() throws -> (Unit, Int) {
        guard case .word(let w) = next else { throw CalcError("A unit is missing.") }
        var found: (Unit, Int)
        if let last = w.last, last == "2" || last == "3" { found = (try Units.find(String(w.dropLast())), last == "2" ? 2 : 3) } else { found = (try Units.find(w), 1) }
        at += 1
        if let p = try wholePower() {
            guard found.1 == 1 else { throw CalcError("This unit has two powers.") }
            found.1 = p
        }
        if !used.contains(found.0) { used.append(found.0) }
        return found
    }

    private mutating func unit(on v: Value) throws -> Value {
        if next == .word("%") {
            guard v.kind == .none, case .exact = v.number, at > 0, tokens[at - 1] != .sign("/") else { throw CalcError("% belongs after a plain number.") }
            if case .word = tokens[at - 1] { throw CalcError("% belongs after a plain number.") }
            if case .sign(let s) = tokens[at - 1], s != ")" { throw CalcError("% belongs after a number.") }
            at += 1
            var out = Value(try v.number * .exact(Fraction(.one, Whole(100))))
            out.isPercent = true
            return out
        }
        var before = Token.end
        if at > 0 { before = tokens[at - 1] }
        let (u, p) = try named()
        if let zero = u.zero {
            var isAfterNumber = before == .sign(")")
            if case .number = before { isAfterNumber = true }
            guard isAfterNumber, p == 1, v.kind == .none, v.units.isEmpty else { throw CalcError("\(u.symbol) is a point on a scale. For a difference, write K.") }
            var out = Value(try v.number * u.size + .exact(zero), .temperature, units: [UnitPower(unit: u, power: 1)])
            out.isPoint = true
            try Self.checkCold(out)
            return out
        }
        var isAfterNumber = before == .sign(")"), typed = "…", alone = "(…)"
        if case .number = before { isAfterNumber = true; typed = Self.text([before]); alone = typed }
        // 5 m² is an area, but 230 V² is mostly meant as (230 V)²
        if p > 1, isAfterNumber, u.kind != .length, u.kind != .time {
            throw CalcError("This can be read in two ways. Write (\(typed) \(u.symbol))^\(p) or \(alone) * \(u.symbol)^\(p).")
        }
        let isFactor = u.symbol == "pf"
        if isFactor {
            guard isAfterNumber, p == 1, v.kind == .none, v.units.isEmpty, !v.number.isNegative, !v.number.isZero, v.number.double <= 1 else { throw CalcError("A power factor is a number above 0 and up to 1, as in 0.9 pf.") }
        }
        var out = Value(try v.number * u.size.power(p), v.kind + u.kind * p, units: Value.merge(v.units, [UnitPower(unit: u, power: p)], 1))
        out.isDifference = v.isDifference
        out.usesFactor = v.usesFactor || isFactor
        try Self.checkKind(out.kind)
        return out
    }

    private mutating func raise(_ base: Value) throws -> Value {
        at += 1
        var minus = false
        if next == .sign("-") { minus = true; at += 1 }
        var e: Value
        switch next {
        case .number(let n):
            at += 1
            e = Value(.exact(n))
            if next == .sign("^") {
                depth += 1
                guard depth <= Self.deepest else { throw CalcError("There are too many powers.") }
                e = try raise(e)
                depth -= 1
            }
        case .sign("("): e = try bracket()
        default: throw CalcError("A number is missing after ^.")
        }
        if next == .sign("^") { throw CalcError("Use brackets to say what ^ belongs to.") }
        guard e.kind == .none, !e.isPercent else { throw CalcError("A power has to be a plain number.") }
        guard !base.isPoint else { throw Self.pointError }
        if minus { e.number = -e.number }
        if case .exact(let f) = e.number, let n = f.int, abs(n) <= 100_000 {
            if base.kind == .none { return Value(try base.number.power(n)) }
            guard abs(n) <= 9 else { throw CalcError("The units have become too complicated.") }
            var out = Value(try base.number.power(n), base.kind * n, units: n == 0 ? [] : base.units.map { UnitPower(unit: $0.unit, power: $0.power * n) })
            out.isDifference = base.isDifference
            out.usesFactor = base.usesFactor
            try Self.checkKind(out.kind)
            return out
        }
        guard base.kind == .none else { throw CalcError("A quantity with a unit can only have a whole number as its power.") }
        guard !base.number.isNegative else { throw CalcError("A number below zero can only have a whole number as its power.") }
        if base.number.isZero { guard !e.number.isNegative else { throw CalcError("Nothing can be divided by zero.") }; return Value(.int(0)) }
        // Both numbers may be a little off: ln first, then multiply, then back
        return Value(try (try base.number.apply(log) * e.number).exponential)
    }

    private static func function(_ name: String, _ x: Value) throws -> Value {
        guard !x.isPoint else { throw pointError }
        switch name {
        case "sqrt":
            let v = try x.settled
            guard v.kind.all.allSatisfy({ $0 % 2 == 0 }) else { throw CalcError("The root of \(try Self.name(v)) has no unit.") }
            let k = Kind(m: v.kind.m / 2, kg: v.kind.kg / 2, s: v.kind.s / 2, A: v.kind.A / 2, K: v.kind.K / 2, angle: v.kind.angle / 2, apparent: v.kind.apparent / 2)
            var out = Value(try v.number.root, k, units: v.units.allSatisfy { $0.power % 2 == 0 } ? v.units.map { UnitPower(unit: $0.unit, power: $0.power / 2) } : [])
            out.usesFactor = v.usesFactor
            out.isDifference = k == .temperature
            return out
        case "abs":
            var v = x
            if v.number.isNegative { v.number = -v.number }
            return v
        case "round":
            guard x.kind == .none else { throw CalcError("round takes a plain number.") }
            switch x.number {
            case .exact(let f):
                let half = Fraction(.one, Whole(2)), up = (Fraction(f.top, f.bottom) + half).floor
                return Value(.exact(f.negative ? -up : up))
            case .near(let n, let off):
                guard abs(n) < 1e15 else { throw CalcError("This number is too large to round.") }
                let low = (n - off).rounded(), high = (n + off).rounded()
                guard low == high else { throw CalcError("This number is too close to the middle to round.") }
                return Value(.exact(Fraction(low)))
            }
        case "sin", "cos", "tan":
            guard x.kind == .angle else {
                throw CalcError(x.kind == .none ? "\(name) needs an angle. Write \(name)(30°) or \(name)(0.5 rad)." : "\(name) needs an angle.")
            }
            return Value(try circle(name, x.number))
        case "asin", "acos", "atan":
            guard x.kind == .none else { throw CalcError("\(name) takes a plain number.") }
            if name != "atan", abs(x.number.double) > 1 { throw CalcError("\(name) takes a number from −1 to 1.") }
            // Zero comes out exact, so that it is not taken for a result nothing is known about
            if x.number.fraction == (name == "acos" ? .one : .zero) { return Value(.int(0), .angle, units: [UnitPower(unit: Units.si("°"), power: 1)]) }
            let f: (Double) -> Double = name == "asin" ? { asin(min(1, max(-1, $0))) } : name == "acos" ? { acos(min(1, max(-1, $0))) } : { atan($0) }
            return Value(try x.number.apply { f($0) * 180 / .pi }, .angle, units: [UnitPower(unit: Units.si("°"), power: 1)])
        default:                                            // ln, log, exp
            guard x.kind == .none else { throw CalcError("\(name) takes a plain number.") }
            if name == "exp" { return Value(x.number.fraction?.isZero == true ? .int(1) : try x.number.exponential) }
            guard !x.number.isNegative, !x.number.isZero else { throw CalcError("\(name) takes a number above zero.") }
            if x.number.fraction == .one { return Value(.int(0)) }
            return Value(try x.number.apply(name == "ln" ? log : log10))
        }
    }

    /// sin, cos and tan of degrees. The well-known angles come out exact.
    private static func circle(_ name: String, _ degrees: Number) throws -> Number {
        guard case .exact(let whole) = degrees else {
            guard abs(degrees.double) < 1e6 else { throw CalcError("This angle is too large.") }
            return try degrees.apply { x in let r = x * .pi / 180; return name == "sin" ? sin(r) : name == "cos" ? cos(r) : tan(r) }
        }
        func sine(_ d: Fraction) throws -> Number {
            let turn = Fraction(360), r = d - (d / turn).floor * turn
            let half = Number.exact(Fraction(.one, Whole(2)))
            switch r.int {
            case 0, 180: return .int(0)
            case 30, 150: return half
            case 90: return .int(1)
            case 210, 330: return -half
            case 270: return .int(-1)
            default: return try Number.exact(r).apply { sin($0 * .pi / 180) }
            }
        }
        if name == "sin" { return try sine(whole) }
        let c = try sine(whole + Fraction(90))
        if name == "cos" { return c }
        guard c.fraction?.isZero != true else { throw CalcError("tan has no value at this angle.") }
        let half = Fraction(180), r = whole - (whole / half).floor * half
        if r == Fraction(45) { return .int(1) }
        if r == Fraction(135) { return .int(-1) }
        return try sine(whole) / c
    }

    private mutating func target() throws -> Target {
        if next == .word("%") {
            at += 1
            guard next == .end else { throw CalcError("Nothing can come after the unit at the end.") }
            return Target(size: .exact(Fraction(.one, Whole(100))), kind: .none, name: "%", zero: nil)
        }
        var size = Number.int(1), kind = Kind.none, units: [UnitPower] = [], below = false, count = 0, isDivided = false
        while true {
            let (u, p) = try named()
            if let zero = u.zero {
                guard count == 0, p == 1, next == .end else { throw CalcError("\(u.symbol) is a point on a scale. For a difference, write K.") }
                return Target(size: u.size, kind: .temperature, name: u.symbol, zero: zero)
            }
            count += 1
            let q = below ? -p : p
            size = try size * u.size.power(q)
            kind = kind + u.kind * q
            units = Value.merge(units, [UnitPower(unit: u, power: q)], 1)
            switch next {
            case .end:
                try Self.checkKind(kind)
                return Target(size: size, kind: kind, name: Shown.name(units), zero: nil)
            case .sign("*"), .word:
                if isDivided { throw CalcError("It is not clear what is below the line of the unit. Write it as in W/m²/K.") }
                if next == .sign("*") { at += 1 }
            case .sign("/"): at += 1; below = true; isDivided = true
            default: throw CalcError("Only a unit can come after “to”.")
            }
        }
    }

    private static func text(_ tokens: ArraySlice<Token>) -> String {
        tokens.map { t in switch t { case .word(let w): w; case .sign(let c): String(c); case .number(let f): (try? Written(.exact(f)).plain) ?? ""; case .end: "" } }.joined()
    }
}

/// A value in the unit it is shown in.
struct Shown {
    let number: Number
    let unit: String

    init(_ value: Value, in target: Target?) throws {
        let v = try value.settled
        if v.kind == Kind(apparent: -1), v.number.isNegative || v.number.double > 1 + 1e-12 { throw CalcError("A power factor is never above 1 or below 0. The W cannot be more than the VA.") }
        if let target {
            guard v.kind == target.kind else { throw try Self.mismatch(v, target) }
            if let zero = target.zero {
                guard !v.isDifference else { throw CalcError("This is a difference between temperatures, not a point on a scale. It stays in K.") }
                try (number, unit) = ((v.number - .exact(zero)) / target.size, target.name)
                guard !v.number.isNegative else { throw CalcError("Nothing is colder than −273.15 °C.") }
            } else { try (number, unit) = (v.number / target.size, target.name) }
            return
        }
        if v.isPoint, let u = v.units.first?.unit, let zero = u.zero { try (number, unit) = ((v.number - .exact(zero)) / u.size, u.symbol); return }
        if v.kind == .none { (number, unit) = (v.number, ""); return }

        func size(_ units: [UnitPower]) throws -> Number { try units.reduce(.int(1)) { try $0 * $1.unit.size.power($1.power) } }
        // One unit alone stays what was typed
        if v.units.count == 1, v.units[0].power == 1 { try (number, unit) = (v.number / size(v.units), v.units[0].unit.symbol); return }
        func typed(_ symbol: String) -> Bool { value.units.contains { $0.unit.symbol == symbol } }
        let typedHours = value.units.contains { ($0.unit.symbol.hasSuffix("h") || $0.unit.symbol == "kph") }
        if let symbol = Self.names[v.kind] {
            if v.kind == .energy, typedHours { try (number, unit) = Self.scaled(v.number, "Wh"); return }
            if v.kind == Kind(s: 1, A: 1), typedHours { try (number, unit) = Self.scaled(v.number, "Ah"); return }
            if v.kind == .time {
                let u = Units.si(typedHours ? "h" : typed("min") ? "min" : typed("d") ? "d" : "s")
                try (number, unit) = (v.number / u.size, u.symbol)
                return
            }
            if v.kind == .angle || v.kind == .length { try (number, unit) = (v.number / Units.si(symbol).size, symbol); return }
            try (number, unit) = Self.scaled(v.number, symbol)
            return
        }
        if v.kind == Kind(kg: 1) || v.kind == .temperature { (number, unit) = (v.number, v.kind == .temperature ? "K" : "kg"); return }
        if v.kind.apparent != 0, v.kind.apparent != 1 || v.units.isEmpty { throw CalcError("Watts and VA got mixed up in this line. Use pf once: 5 kVA * 0.9 pf, or 4.5 kW / 0.9 pf.") }
        // Several units, each of another kind: km/h stays, m·mm does not
        if !v.units.isEmpty, [1, -1].allSatisfy({ side in let s = v.units.filter { $0.power.signum() == side }.map(\.unit.kind); return Set(s).count == s.count }) { try (number, unit) = (v.number / size(v.units), Self.name(v.units)); return }
        let k = v.kind
        let base = [("m", k.m), ("kg", k.kg), ("s", k.s), ("A", k.A), ("K", k.K), ("°", k.angle)].filter { $0.1 != 0 }
        (number, unit) = (v.number, Self.name(base.map { UnitPower(unit: Units.si($0.0), power: $0.1) }))
    }

    private static let names: [Kind: String] = {
        var out: [Kind: String] = [:]
        for s in ["m", "s", "A", "V", "W", "J", "Ω", "S", "F", "H", "Wb", "T", "C", "N", "Pa", "Hz", "VA", "VAh", "pf", "°"] { out[Units.si(s).kind] = s }
        return out
    }()

    /// With the prefix that gives 1 to 999, for units that have prefixes.
    private static func scaled(_ n: Number, _ symbol: String) throws -> (Number, String) {
        let x = abs(n.double)
        for p in ["G", "M", "k", "", "m", "µ", "n", "p"] {
            guard let u = Units.named[p + symbol], u.symbol == p + symbol, u.kind == Units.si(symbol).kind else { continue }
            if x >= u.size.double * 0.999_999_999_999 { return (try n / u.size, u.symbol) }
        }
        return (try n / Units.si(symbol).size, symbol)
    }

    static func name(_ units: [UnitPower]) -> String {
        let small: [Character: Character] = ["-": "⁻", "0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹"]
        func one(_ u: UnitPower, _ p: Int) -> String { u.unit.symbol + (p == 1 ? "" : String(String(p).map { small[$0]! })) }
        let above = units.filter { $0.power > 0 }, below = units.filter { $0.power < 0 }
        if above.isEmpty { return "1/" + (below.count > 1 ? "(" : "") + below.map { one($0, -$0.power) }.joined(separator: "·") + (below.count > 1 ? ")" : "") }
        let top = above.map { one($0, $0.power) }.joined(separator: "·"), bottom = below.map { one($0, -$0.power) }.joined(separator: "·")
        return bottom.isEmpty ? top : top + "/" + (below.count > 1 ? "(\(bottom))" : bottom)
    }

    private static func mismatch(_ v: Value, _ t: Target) throws -> CalcError {
        let turns = "Hz counts anything that repeats, rpm counts turns. For one repeat a turn, 50 Hz is 3000 rpm."
        var a = v.kind, b = t.kind
        if a.apparent != b.apparent {
            (a.apparent, b.apparent) = (0, 0)
            if a == b { return CalcError("W and VA differ by the power factor. Write 5 kVA * 0.9 pf to get W, or 4.5 kW / 0.9 pf to get VA.") }
        }
        if v.kind == Kind(s: -1), t.kind == Kind(s: -1, angle: 1) { return CalcError(turns) }
        if v.kind == Kind(s: -1, angle: 1), t.kind == Kind(s: -1) { return CalcError(turns) }
        if Set([v.units.first?.unit.symbol, t.name]) == ["C", "F"] || v.units.first?.unit.symbol == "C" && t.kind == .temperature || v.units.first?.unit.symbol == "F" && t.kind == .temperature {
            return CalcError("C is coulomb and F is farad. For temperatures write °C and °F.")
        }
        if v.kind == .none { return CalcError("A plain number cannot become \(t.name). Give it a unit first.") }
        if a == Kind(s: 1, A: 1), b == .energy { return CalcError("Ah and Wh differ by the voltage. Write 100 Ah * 12 V.") }
        return CalcError("\(try LineReader.name(v)) cannot become \(t.name == "%" ? "a percentage" : t.name).")
    }
}
