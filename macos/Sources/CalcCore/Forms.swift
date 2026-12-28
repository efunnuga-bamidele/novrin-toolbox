import Foundation

/// What is typed on the voltage drop and cable pages, as typed.
public struct CableForm: Codable, Equatable, Sendable {
    public var circuit = Circuit.single
    public var voltage = "230 V"
    public var load = "16 A"
    /// Empty when it is not known.
    public var powerFactor = ""
    public var length = "25 m"
    public var metal = Metal.copper
    public var laying = Laying.together
    public var temperature = "70 °C"
    public var isAmerican = false
    /// The size on the voltage drop page.
    public var size = "2.5 mm²"
    /// The drop allowed on the cable size page.
    public var percent = "3 %"
    /// Empty when there is none.
    public var fuse = ""
    /// Allowed currents typed by the user, by `limitKey`.
    public var limits: [String: String] = [:]

    public init() {}
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        circuit = try c.decodeIfPresent(Circuit.self, forKey: .circuit) ?? circuit
        voltage = try c.decodeIfPresent(String.self, forKey: .voltage) ?? voltage
        load = try c.decodeIfPresent(String.self, forKey: .load) ?? load
        powerFactor = try c.decodeIfPresent(String.self, forKey: .powerFactor) ?? powerFactor
        length = try c.decodeIfPresent(String.self, forKey: .length) ?? length
        metal = try c.decodeIfPresent(Metal.self, forKey: .metal) ?? metal
        laying = try c.decodeIfPresent(Laying.self, forKey: .laying) ?? laying
        temperature = try c.decodeIfPresent(String.self, forKey: .temperature) ?? temperature
        isAmerican = try c.decodeIfPresent(Bool.self, forKey: .isAmerican) ?? isAmerican
        size = try c.decodeIfPresent(String.self, forKey: .size) ?? size
        percent = try c.decodeIfPresent(String.self, forKey: .percent) ?? percent
        fuse = try c.decodeIfPresent(String.self, forKey: .fuse) ?? fuse
        limits = try c.decodeIfPresent([String: String].self, forKey: .limits) ?? limits
    }

    public var sizes: [WireSize] { WireSize.all(american: isAmerican, metal) }

    /// A size the list does not have any more moves to the nearest larger or, at the end, the largest one.
    public mutating func fixSize() {
        guard !sizes.contains(where: { $0.name == size }) else { return }
        let old = (WireSize.all(american: true, .copper) + WireSize.all(american: false, .copper)).first { $0.name == size }?.area ?? 2.5
        size = (sizes.first { $0.area >= old * 0.999 } ?? sizes.last!).name
    }

    /// A typed limit counts only for this kind of circuit, metal, laying and temperature.
    public func limitKey(_ size: WireSize) -> String {
        let t = (try? Field.temperature(temperature)).map { String($0) } ?? "?"
        return [circuit.rawValue, metal.rawValue, circuit == .dc ? "-" : laying.rawValue, t, size.name].joined(separator: "|")
    }

    public func question() throws -> DropQuestion {
        DropQuestion(circuit: circuit, voltage: try Field.voltage(voltage), load: try Field.load(load, isDC: circuit == .dc), powerFactor: circuit == .dc ? nil : try Field.powerFactor(powerFactor),
                     length: try Field.length(length), metal: metal, laying: laying, temperature: try Field.temperature(temperature))
    }

    public static let impossible = "This cable cannot carry this load: more than the whole voltage would be lost on the way."

    public func drop() throws -> Drop {
        let q = try question()
        guard let wire = sizes.first(where: { $0.name == size }) else { throw CalcError("Choose a cable size.") }
        guard let d = q.drop(area: wire.area) else { throw CalcError(Self.impossible) }
        return d
    }

    public func sizing() throws -> SizeAnswer {
        let q = try question(), most = try Field.percent(percent), fuse = try Field.fuse(fuse)
        var typed: [String: Double] = [:]
        for s in sizes {
            guard let text = limits[limitKey(s)], !Field.isEmpty(text) else { continue }
            let limit = try Field.limit(text), rough = Conductor(circuit: q.circuit, metal: q.metal, laying: q.laying, area: s.area, temperature: q.temperature).heatGuard
            // Far above anything published for this size: a slip, such as 270 for 27
            guard limit <= rough * (s.area < 1 ? 6 : 3.5) else { throw CalcError("Allowed current of \(s.name): \(Rounded.up(limit)) A is far more than such a cable carries. Please check it.") }
            typed[s.name] = limit
        }
        return try SizeAnswer(q, sizes: sizes, percent: most, fuse: fuse) { typed[$0.name] }
    }
}

public struct LoadLine: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var name = "", power = "", quantity = "1", hours = "", demand = "100 %"
    public init(name: String = "", power: String = "", quantity: String = "1", hours: String = "", demand: String = "100 %") {
        self.name = name; self.power = power; self.quantity = quantity; self.hours = hours; self.demand = demand
    }
    public func device() throws -> Device {
        Device(watts: try Field.power(power), quantity: try Field.quantity(quantity), hours: try Field.hours(hours), demand: try Field.demand(demand))
    }
}

public struct LoadForm: Codable, Equatable, Sendable {
    public var circuit = Circuit.single
    public var voltage = "230 V"
    public var powerFactor = ""
    public var lines: [LoadLine] = []
    public init() {}

    /// nil without any device.
    public func totals() throws -> LoadTotals? {
        let volts = try Field.voltage(voltage), pf = circuit == .dc ? nil : try Field.powerFactor(powerFactor)
        let devices = try lines.map { try $0.device() }
        return devices.isEmpty ? nil : LoadTotals(devices, circuit: circuit, voltage: volts, powerFactor: pf)
    }
}

/// Reads one field. Every field takes a number, or a small calculation with units.
public enum Field {
    static func isEmpty(_ s: String) -> Bool { s.allSatisfy(\.isWhitespace) }

    /// `1.500 W` is 1.5 W here and 1500 W in many countries. In a field nobody would see which one was taken.
    /// Three decimals are fine after a 0 and with a prefix: `0.125`, `1.525 kW`.
    private static func checkDots(_ s: String) throws {
        var rest = s[...]
        func isPart(_ c: Character) -> Bool { c.isASCII && c.isNumber || c == "." || c == "," }
        while let start = rest.firstIndex(where: isPart) {
            let n = rest[start...].prefix(while: isPart)
            rest = rest[n.endIndex...]
            let p = n.split(separator: ".", omittingEmptySubsequences: false)
            guard p.count == 2, (1...3).contains(p[0].count), !p[0].hasPrefix("0"), !n.contains(","), p[1].count == 3 else { continue }
            let unit = rest.drop(while: \.isWhitespace)
            if p[1].last != "0", unit.count > 1, ["k", "M", "G"].contains(unit.first) { continue }
            throw CalcError("“\(n)” is not clear. Write \(p[0])\(p[1]), or \(p[1].last == "0" ? "\(try Written(.exact(Fraction(decimal: String(n)))).plain) with fewer zeros" : "\(n)0 if the point is a decimal point").")
        }
    }
    private static func quantity(_ s: String, plain: String?) throws -> (value: Value, used: [Unit]) {
        try checkDots(s)
        let out = try Calculator.quantity(s, plain: plain.map(Units.si))
        // 24/7, 8-17, 400/230: not meant as a calculation
        if out.used.isEmpty, !out.value.isPercent, s.drop(while: \.isWhitespace).dropFirst().contains(where: { "/÷-−–".contains($0) }) { throw CalcError("“\(s.trimmingCharacters(in: .whitespaces))” is not clear here. Write one number.") }
        return out
    }
    /// `3x16 A` is what a fuse for three phases is called, `3x400 V` a supply. They mean 16 A in each line and 400 V, not 48 A and 1200 V.
    private static func checkSingle(_ name: String, _ s: String, _ signs: String, _ advice: String) throws {
        if s.contains(where: { signs.contains($0) }) { throw CalcError("\(name): write \(advice).") }
    }
    private static let anySign = "xX×*·⋅∙/÷:+-−–^√()"
    private static let oneLine = "the current of one line, as in 16 A"

    private static func read(_ name: String, _ text: String, plain: String?, _ kind: Kind, _ range: ClosedRange<Double>, _ unit: String, per: Double = 1) throws -> Double {
        guard !isEmpty(text) else { throw CalcError("\(name): this is empty.") }
        do {
            let v = try quantity(text, plain: plain).value
            guard v.kind == kind, !v.isPercent else { throw CalcError("this needs \(unit).") }
            return try check(v.number.double / per, range, unit)
        } catch let e as CalcError { throw CalcError("\(name): \(e.message)") }
    }
    private static func check(_ x: Double, _ range: ClosedRange<Double>, _ unit: String) throws -> Double {
        guard range.contains(x) else {
            let f = { (d: Double) in d.formatted(.number.grouping(.never).locale(Locale(identifier: "en_US_POSIX"))) }
            throw CalcError("this has to be from \(f(range.lowerBound)) to \(f(range.upperBound)) \(unit).")
        }
        return x
    }

    public static func voltage(_ s: String) throws -> Double { try checkSingle("Voltage", s, anySign, "one number, as in 230 V or 400 V"); return try read("Voltage", s, plain: "V", .voltage, 1...1500, "V") }
    public static func length(_ s: String) throws -> Double { try read("Length", s, plain: "m", .length, 0.01...10_000, "m") }
    public static func limit(_ s: String) throws -> Double { try checkSingle("Allowed current", s, anySign, oneLine); return try read("Allowed current", s, plain: "A", .current, 0.1...10_000, "A") }
    public static func fuse(_ s: String) throws -> Double? { try checkSingle("Fuse", s, anySign, oneLine); return isEmpty(s) ? nil : try read("Fuse", s, plain: "A", .current, 0.1...10_000, "A") }
    public static func hours(_ s: String) throws -> Double { try read("Hours a day", s, plain: "h", .time, 0...24, "h", per: 3600) }

    public static func power(_ s: String) throws -> Double {
        if usesHorsepower(s) { throw horsepower("Power") }
        return try read("Power", s, plain: "W", .power, 0...1e9, "W")
    }
    public static func quantity(_ s: String) throws -> Int {
        let n = try read("Number", s, plain: nil, .none, 0...100_000, "pieces")
        guard n == n.rounded() else { throw CalcError("Number: this has to be a whole number.") }
        return Int(n)
    }

    /// `3 %` or `3`
    static func share(_ name: String, _ s: String, _ range: ClosedRange<Double>) throws -> Double {
        guard !isEmpty(s) else { throw CalcError("\(name): this is empty.") }
        do {
            let v = try quantity(s, plain: nil).value
            guard v.kind == .none else { throw CalcError("this needs a percentage.") }
            // 3 * 40% is not 1.2 %
            if !v.isPercent, s.contains("%") { throw CalcError("write one percentage, as in 80 %.") }
            // Is 1 one percent, or everything?
            if !v.isPercent, v.number.double <= 1 { throw CalcError("add %, as in 80 %.") }
            return try check(v.isPercent ? (v.number * .int(100)).double : v.number.double, range, "%")
        } catch let e as CalcError { throw CalcError("\(name): \(e.message)") }
    }
    public static func percent(_ s: String) throws -> Double { try share("Allowed drop", s, 0.1...20) }
    public static func demand(_ s: String) throws -> Double { try share("In use together", s, 1...100) / 100 }

    /// nil when empty: not known.
    public static func powerFactor(_ s: String) throws -> Double? {
        guard !isEmpty(s) else { return nil }
        do {
            let v = try quantity(s, plain: nil).value
            guard v.kind == .none || v.kind == Kind(apparent: -1) else { throw CalcError("this is a plain number.") }
            return try check(v.number.double, 0.1...1, "")
        } catch let e as CalcError { throw CalcError("Power factor: \(e.message.replacingOccurrences(of: " .", with: "."))") }
    }

    public static func temperature(_ s: String) throws -> Double {
        guard !isEmpty(s) else { throw CalcError("Conductor temperature: this is empty.") }
        do {
            try checkDots(s)
            var reader = try LineReader(s)
            let (v, target) = try reader.line()
            guard target == nil, v.isPoint || v.kind == .none && !v.isPercent else { throw CalcError("this needs °C or °F.") }
            // Rounded, so that 158 °F is 70 °C
            return try check(v.isPoint ? ((v.number.double - 273.15) * 1e6).rounded() / 1e6 : v.number.double, 20...120, "°C")
        } catch let e as CalcError { throw CalcError("Conductor temperature: \(e.message)") }
    }

    public static func load(_ s: String, isDC: Bool) throws -> Load {
        guard !isEmpty(s) else { throw CalcError("Load: this is empty.") }
        try checkSingle("Load", s, "xX×", oneLine + ", or the whole power, as in 3 kW")
        if usesHorsepower(s) { throw horsepower("Load") }
        do {
            let (v, used) = try quantity(s, plain: nil), x = v.number.double
            switch v.kind {
            case .current:
                // 3 kW / 230 V forgets the power factor, the √3 and the voltage that is lost
                guard !used.contains(where: { $0.kind.kg != 0 && $0.kind.A == 0 }) else { throw CalcError("write the power itself, as in 3 kW. Calc works out the current.") }
                return .current(try check(x, 0.001...100_000, "A"))
            case .power: return .power(try check(x, 0.01...1e9, "W"))
            case .apparentPower:
                guard !isDC else { throw CalcError("DC has no VA. Write W.") }
                return .apparent(try check(x, 0.01...1e9, "VA"))
            case .none: throw CalcError("add a unit, as in 16 A or 3.5 kW.")
            default: throw CalcError("this needs A, W, kW or kVA.")
            }
        } catch let e as CalcError { throw CalcError("Load: \(e.message)") }
    }

    private static func usesHorsepower(_ s: String) -> Bool { (try? Calculator.quantity(s, plain: nil).used.contains { ["hp", "PS"].contains($0.symbol) }) ?? false }
    private static func horsepower(_ name: String) -> CalcError { CalcError("\(name): horsepower is what a motor gives, not what it takes. Use the A or kW it takes, from its plate.") }
}
