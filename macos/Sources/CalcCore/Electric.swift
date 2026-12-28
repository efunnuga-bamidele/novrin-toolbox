import Foundation

public enum Circuit: String, Codable, CaseIterable, Sendable { case dc, single, three }
public enum Metal: String, Codable, CaseIterable, Sendable { case copper, aluminium }
/// How the conductors lie, which decides their reactance.
public enum Laying: String, Codable, CaseIterable, Sendable { case together, apart }

/// One standard conductor size.
public struct WireSize: Hashable, Identifiable, Sendable {
    /// `2.5 mm²`, `AWG 12`, `250 kcmil`
    public let name: String
    /// mm²
    public let area: Double
    public var id: String { name }

    private static let metric: [WireSize] = [0.5, 0.75, 1, 1.5, 2.5, 4, 6, 10, 16, 25, 35, 50, 70, 95, 120, 150, 185, 240, 300, 400, 500, 630].map { WireSize(name: "\($0.formatted(.number.locale(Locale(identifier: "en_US_POSIX")))) mm²", area: $0) }
    private static let american: [WireSize] = {
        func gauge(_ n: Int) -> Double { let d = 0.127 * pow(92, Double(36 - n) / 39); return .pi / 4 * d * d }
        let numbered = [18, 16, 14, 12, 10, 8, 6, 4, 3, 2, 1].map { WireSize(name: "AWG \($0)", area: gauge($0)) }
        let zeros = (1...4).map { WireSize(name: "AWG \($0)/0", area: gauge(1 - $0)) }
        return numbered + zeros + [250, 300, 350, 400, 500, 600, 750, 1000].map { WireSize(name: "\($0) kcmil", area: Double($0) * .pi / 4 * 0.0254 * 0.0254 * 1000) }
    }()

    public static func all(american isAmerican: Bool, _ metal: Metal) -> [WireSize] {
        (isAmerican ? american : metric).filter { metal == .copper || $0.area > 8 }
    }
}

/// Everything about a conductor that does not depend on the load.
public struct Conductor: Equatable, Sendable {
    public let circuit: Circuit, metal: Metal, laying: Laying, area: Double
    /// Of the conductor itself, °C.
    public let temperature: Double

    public init(circuit: Circuit, metal: Metal, laying: Laying, area: Double, temperature: Double) {
        self.circuit = circuit; self.metal = metal; self.laying = laying; self.area = area; self.temperature = temperature
    }

    /// Ω·mm²/m over the nominal size at 20 °C, high enough for every usual kind of cable; see docs/calc.md.
    public static func resistivity(_ metal: Metal) -> Double { metal == .copper ? 0.0206 : 0.0325 }
    public static func warming(_ metal: Metal) -> Double { metal == .copper ? 0.00393 : 0.00403 }

    private var warmed: Double { 1 + Self.warming(metal) * (temperature - 20) }

    /// How much larger the resistance is for alternating current.
    public var alternating: Double {
        guard circuit != .dc else { return 1 }
        let pure = (metal == .copper ? 0.017241 : 0.028264) * warmed / area
        let x = 8 * Double.pi * 60 * 1e-7 / pure, x4 = x * x
        let y = x4 / (192 + 0.8 * x4)
        return 1 + y + y * 0.7225 * (0.312 * 0.7225 + 1.18 / (y + 0.27))
    }
    /// Ω per metre
    public var resistance: Double { Self.resistivity(metal) * warmed / area * alternating }
    /// Ω per metre
    public var reactance: Double { circuit == .dc ? 0 : laying == .together ? 0.12e-3 : 0.25e-3 }

    /// Above this many amperes a size is passed over unless the user typed its allowed current. Never a permission.
    public var heatGuard: Double { 8.25 * pow(area, area < 1 ? 1.8 : 0.625) * (metal == .copper ? 1 : 0.75) }
}

public enum Load: Equatable, Sendable {
    case current(Double)
    /// Watts taken from the line
    case power(Double)
    /// VA
    case apparent(Double)
}

/// What is asked. Every number has been checked.
public struct DropQuestion: Equatable, Sendable {
    public var circuit: Circuit
    /// Volts at the start; between lines for three phases.
    public var voltage: Double
    public var load: Load
    /// nil when it is not known.
    public var powerFactor: Double?
    /// Metres, one way.
    public var length: Double
    public var metal: Metal
    public var laying: Laying
    public var temperature: Double

    public init(circuit: Circuit, voltage: Double, load: Load, powerFactor: Double?, length: Double, metal: Metal, laying: Laying, temperature: Double) {
        self.circuit = circuit; self.voltage = voltage; self.load = load; self.powerFactor = powerFactor; self.length = length
        self.metal = metal; self.laying = laying; self.temperature = temperature
    }

    /// nil: the cable cannot carry this load at all.
    public func drop(area: Double) -> Drop? {
        let c = Conductor(circuit: circuit, metal: metal, laying: laying, area: area, temperature: temperature)
        let one = { (pf: Double) in self.drop(c, pf) }
        if circuit == .dc { return one(1) }
        if let powerFactor { return one(powerFactor) }
        var worst: Drop?
        // Even steps of the angle, not of the factor: near 1 the drop changes fast
        let steps = 200, widest = acos(0.8)
        for step in 0...steps {
            guard let d = one(step == steps ? 0.8 : cos(widest * Double(step) / Double(steps))) else { return nil }
            if worst == nil || d.volts > worst!.volts { worst = d }
        }
        return worst
    }

    private func drop(_ c: Conductor, _ pf: Double) -> Drop? {
        let there = circuit == .three ? length : 2 * length, m = circuit == .three ? 3.0.squareRoot() : 1
        let r = there * c.resistance, x = there * c.reactance, sine = (1 - pf * pf).squareRoot()
        let current: Double, end: Double
        switch load {
        case .current(let i):
            current = i
            let along = m * i * (r * pf + x * sine), across = m * i * (x * pf - r * sine)
            guard voltage > abs(across) else { return nil }
            end = (voltage * voltage - across * across).squareRoot() - along
        case .power, .apparent:
            let s: Double = switch load { case .power(let p): p / pf; case .apparent(let s): s; case .current: 0 }
            let p = s * pf, q = s * sine
            // V⁴ + bV² + c = 0
            let b = 2 * (p * r + q * x) - voltage * voltage, z = s * s * (r * r + x * x), under = b * b - 4 * z
            guard b < 0, under >= 0 else { return nil }
            end = ((-b + under.squareRoot()) / 2).squareRoot()
            current = s / (m * end)
        }
        guard end > 0 else { return nil }
        return Drop(volts: max(0, voltage - end), percent: max(0, (voltage - end) / voltage * 100), current: current, end: end, powerFactor: pf, conductor: c)
    }
}

public struct Drop: Equatable, Sendable {
    public let volts, percent: Double
    /// Amperes in each line
    public let current: Double
    /// Volts at the end
    public let end: Double
    /// The one it was worked out with
    public let powerFactor: Double
    public let conductor: Conductor
    public var isAboveGuard: Bool { current > conductor.heatGuard }
}

/// One size in the cable list.
public struct SizeRow: Equatable, Identifiable, Sendable {
    public enum Heat: Equatable, Sendable {
        /// Nothing typed, and the current is moderate.
        case unchecked
        /// Nothing typed, and the current is high for this size.
        case doubtful
        case allowed(Double)
        case tooSmall(Double)
    }
    public let size: WireSize
    public let drop: Drop?
    public let keepsDrop: Bool
    public let heat: Heat
    public var id: String { size.id }
    public init(size: WireSize, drop: Drop?, keepsDrop: Bool, heat: Heat) { self.size = size; self.drop = drop; self.keepsDrop = keepsDrop; self.heat = heat }
    public var isPossible: Bool { if keepsDrop { switch heat { case .unchecked, .allowed: true; case .doubtful, .tooSmall: false } } else { false } }
}

public struct SizeAnswer: Equatable, Sendable {
    public let rows: [SizeRow]
    /// The smallest that is possible.
    public var best: SizeRow? { rows.first(where: \.isPossible) }

    /// `allowed` gives the user's own limit of a size, in amperes.
    public init(_ q: DropQuestion, sizes: [WireSize], percent: Double, fuse: Double?, allowed: (WireSize) -> Double?) throws {
        var rows = sizes.map { size in
            let d = q.drop(area: size.area)
            var heat = SizeRow.Heat.doubtful
            if let d {
                if let limit = allowed(size) {
                    heat = limit >= max(d.current, fuse ?? 0) ? .allowed(limit) : .tooSmall(limit)
                } else { heat = max(d.current, fuse ?? 0) > d.conductor.heatGuard ? .doubtful : .unchecked }
            }
            return SizeRow(size: size, drop: d, keepsDrop: d.map { $0.percent <= percent } ?? false, heat: heat)
        }
        // Where a thicker one is too small by the user's own number, a thinner one is not offered
        if let last = rows.lastIndex(where: { if case .tooSmall = $0.heat { true } else { false } }) {
            for i in 0..<last where rows[i].heat == .unchecked { rows[i] = SizeRow(size: rows[i].size, drop: rows[i].drop, keepsDrop: rows[i].keepsDrop, heat: .doubtful) }
        }
        self.rows = rows
        if let fuse, let d = best?.drop ?? rows.last(where: { $0.drop != nil })?.drop, d.current > fuse {
            throw CalcError("The load takes \(Rounded.up(d.current)) A, more than this fuse. The fuse would switch off.")
        }
    }
}

/// One line in the list of loads, with checked numbers.
public struct Device: Equatable, Sendable {
    public var watts: Double, quantity: Int, hours: Double, demand: Double
    public init(watts: Double, quantity: Int, hours: Double, demand: Double) { self.watts = watts; self.quantity = quantity; self.hours = hours; self.demand = demand }
}

public struct LoadTotals: Equatable, Sendable {
    public let connected, peak, energy, current: Double
    public let powerFactor: Double
    /// The largest single device decides the peak.
    public let isLargestAlone: Bool

    public init(_ devices: [Device], circuit: Circuit, voltage: Double, powerFactor: Double?) {
        let there = devices.filter { $0.quantity > 0 }
        connected = there.reduce(0) { $0 + $1.watts * Double($1.quantity) }
        energy = there.reduce(0) { $0 + $1.watts * Double($1.quantity) * $1.hours }
        let together = there.reduce(0) { $0 + $1.watts * Double($1.quantity) * $1.demand }, largest = there.map(\.watts).max() ?? 0
        peak = max(together, largest)
        isLargestAlone = largest > together
        self.powerFactor = circuit == .dc ? 1 : powerFactor ?? 0.8
        current = peak / (voltage * self.powerFactor * (circuit == .three ? 3.0.squareRoot() : 1))
    }
}

/// Numbers for the eye, never smaller than they are.
public enum Rounded {
    /// Three digits or more, at least down to hundredths.
    public static func up(_ x: Double) -> String { text(x, places(x), .up) }
    /// For what is left at the end of a cable.
    public static func down(_ x: Double) -> String { text(x, places(x), .down) }
    private static func places(_ x: Double) -> Int { x >= 100 ? 0 : x >= 10 ? 1 : 2 }
    private static func text(_ x: Double, _ places: Int, _ rule: FloatingPointRoundingRule) -> String {
        let ten = pow(10, Double(places)), y = x * ten, near = y.rounded()
        // 3.0000000000001 is 3
        let n = (abs(y - near) <= 1e-9 * max(1, abs(y)) ? near : y.rounded(rule)) / ten
        return n.formatted(.number.precision(.fractionLength(0...places)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
    }
}
