/// What a quantity is made of. Angle and apparent power are kept apart although physics counts them as nothing.
struct Kind: Hashable, Sendable {
    var m = 0, kg = 0, s = 0, A = 0, K = 0, angle = 0, apparent = 0

    static let none = Kind()
    static let length = Kind(m: 1), area = Kind(m: 2), time = Kind(s: 1), current = Kind(A: 1), temperature = Kind(K: 1), angle = Kind(angle: 1)
    static let power = Kind(m: 2, kg: 1, s: -3), energy = Kind(m: 2, kg: 1, s: -2), voltage = Kind(m: 2, kg: 1, s: -3, A: -1)
    static let apparentPower = Kind(m: 2, kg: 1, s: -3, apparent: 1)

    static func + (a: Kind, b: Kind) -> Kind {
        Kind(m: a.m + b.m, kg: a.kg + b.kg, s: a.s + b.s, A: a.A + b.A, K: a.K + b.K, angle: a.angle + b.angle, apparent: a.apparent + b.apparent)
    }
    static func * (a: Kind, n: Int) -> Kind {
        Kind(m: a.m * n, kg: a.kg * n, s: a.s * n, A: a.A * n, K: a.K * n, angle: a.angle * n, apparent: a.apparent * n)
    }
    var all: [Int] { [m, kg, s, A, K, angle, apparent] }
}

struct Unit: Hashable, Sendable {
    let symbol: String
    let size: Number
    let kind: Kind
    /// Where 0 of a temperature scale is, in kelvin.
    let zero: Fraction?

    init(_ symbol: String, _ size: Number, _ kind: Kind, zero: Fraction? = nil) { self.symbol = symbol; self.size = size; self.kind = kind; self.zero = zero }
    init(_ symbol: String, _ size: String, _ kind: Kind) { self.init(symbol, .exact(Fraction(decimal: size)), kind) }

    static func == (a: Unit, b: Unit) -> Bool { a.symbol == b.symbol }
    func hash(into h: inout Hasher) { h.combine(symbol) }
}

enum Units {
    /// Every name that can be typed.
    static let named: [String: Unit] = Dictionary(entries, uniquingKeysWith: { a, _ in a })

    /// Names without regard to capitals, for a wrong capital that can only mean one unit.
    static let folded: [String: Set<String>] = Dictionary(entries.map { ($0.0.lowercased(), [$0.0]) }, uniquingKeysWith: { $0.union($1) })

    /// Names with more than one meaning, and what to write instead.
    static let unclear: [String: String] = [
        "gal": "There are two gallons. Write usgal or ukgal.", "gallon": "There are two gallons. Write usgal or ukgal.", "gallons": "There are two gallons. Write usgal or ukgal.",
        "ton": "There are several tons. Write t for 1000 kg, or use kg or lb.", "tons": "There are several tons. Write t for 1000 kg, or use kg or lb.",
        "cal": "There are several calories. Use J or kJ.", "kcal": "There are several calories. Use J or kJ.",
        "var": "Reactive power (var) is not part of Calc.", "kvar": "Reactive power (var) is not part of Calc.",
        "awg": "AWG sizes are in Cable size, with their mm².",
        "k": "“k” alone is not a unit. Write 5000, or 5 kW and the like.",
    ]

    private static let prefixes: [(String, Int)] = [("T", 12), ("G", 9), ("M", 6), ("k", 3), ("", 0), ("m", -3), ("µ", -6), ("u", -6), ("n", -9), ("p", -12)]

    static let entries: [(String, Unit)] = {
        var out: [(String, Unit)] = []
        func add(_ names: String, _ size: Number, _ kind: Kind, zero: Fraction? = nil) {
            let names = names.split(separator: " ").map(String.init)
            let unit = Unit(names[0], size, kind, zero: zero)
            for n in names { out.append((n, unit)) }
        }
        func add(_ names: String, _ size: String, _ kind: Kind) { add(names, .exact(Fraction(decimal: size)), kind) }
        /// All names with these prefixes. The first name is the one shown.
        func scaled(_ names: String, _ kind: Kind, size: Fraction = .one, _ allowed: String = "T G M k m µ u n p", short: Int = 1) {
            let allowed = Set(allowed.split(separator: " ").map(String.init) + [""])
            let names = names.split(separator: " ").map(String.init)
            for (p, e) in prefixes where allowed.contains(p) {
                let unit = Unit((p == "u" ? "µ" : p) + names[0], .exact(size * Fraction(10).power(e)), kind)
                for (i, n) in names.enumerated() where p.isEmpty || i < short { out.append((p + n, unit)) }
            }
        }
        let force = Kind(m: 1, kg: 1, s: -2), pressure = Kind(m: -1, kg: 1, s: -2), volume = Kind(m: 3), mass = Kind(kg: 1), speed = Kind(m: 1, s: -1), charge = Kind(s: 1, A: 1)
        let resistance = Kind(m: 2, kg: 1, s: -3, A: -2), hour = Fraction(3600)

        scaled("m metre metres meter meters", .length, "k m µ u n")
        add("cm", "0.01", .length); add("dm", "0.1", .length)
        add("in inch inches", "0.0254", .length); add("ft foot feet", "0.3048", .length); add("yd yard yards", "0.9144", .length)
        add("mi mile miles", "1609.344", .length); add("mil", "0.0000254", .length); add("nmi", "1852", .length)
        add("ha", "10000", .area); add("acre acres", "4046.8564224", .area)
        add("kcmil MCM", .exact(Fraction(0)), .area)             // its size is not a fraction; set below
        scaled("L l litre litres liter liters", volume, size: Fraction(decimal: "0.001"), "m µ u", short: 2)
        add("cL cl", "0.00001", volume); add("dL dl", "0.0001", volume); add("usgal", "0.003785411784", volume); add("ukgal", "0.00454609", volume)
        scaled("g gram grams", mass, size: Fraction(decimal: "0.001"), "k m µ u n"); add("t tonne tonnes", "1000", mass)
        add("lb lbs pound pounds", "0.45359237", mass); add("oz", "0.028349523125", mass)
        scaled("s sec second seconds", .time, "m µ u n p")
        add("min minute minutes", "60", .time); add("h hr hour hours", "3600", .time); add("d day days", "86400", .time); add("week weeks", "604800", .time)
        scaled("Hz", Kind(s: -1))
        add("mph", "0.44704", speed); add("kph", .exact(Fraction(Whole(10), Whole(36))), speed); add("kn", .exact(Fraction(Whole(1852), Whole(3600))), speed)
        scaled("N", force, "M k m µ u"); add("lbf", "4.4482216152605", force); add("kgf", "9.80665", force)
        add("N·m Nm", "1", .energy); add("kN·m kNm", "1000", .energy)
        scaled("Pa", pressure, "G M k m"); add("bar", "100000", pressure); add("mbar", "100", pressure); add("atm", "101325", pressure)
        add("psi", .exact(Fraction(decimal: "4.4482216152605") / Fraction(decimal: "0.00064516")), pressure)
        scaled("J joule joules", .energy); scaled("Wh", .energy, size: hour, "T G M k m"); add("BTU Btu", "1055.05585262", .energy)
        scaled("W watt watts", .power); add("PS", "735.49875", .power); add("hp", "745.69987158227022", .power)
        scaled("VA", .apparentPower, "G M k m"); scaled("VAh", .energy + Kind(apparent: 1), size: hour, "M k"); add("pf", .int(1), Kind(apparent: -1))
        scaled("A amp amps ampere amperes", .current); scaled("Ah", charge, size: hour, "k m"); scaled("C", charge, "k m µ u n p")
        scaled("V volt volts", .voltage)
        scaled("Ω ohm Ohm ohms", resistance, "G M k m µ u", short: 3)
        scaled("S", resistance * -1, "k m µ u n"); scaled("F", Kind(m: -2, kg: -1, s: 4, A: 2), "m µ u n p"); scaled("H", Kind(m: 2, kg: 1, s: -2, A: -2), "m µ u n")
        scaled("T", Kind(kg: 1, s: -2, A: -1), "m µ u n"); scaled("Wb", Kind(m: 2, kg: 1, s: -2, A: -1), "m")
        scaled("K kelvin", .temperature, "m")
        add("°C degC celsius", .int(1), .temperature, zero: Fraction(decimal: "273.15"))
        add("°F degF fahrenheit", .exact(Fraction(Whole(5), Whole(9))), .temperature, zero: Fraction(decimal: "459.67") * Fraction(Whole(5), Whole(9)))
        add("° deg degree degrees", .int(1), .angle); add("rad", .near(180 / .pi, off: 3e-14), .angle); add("rev turn turns", .int(360), .angle)
        add("rpm", .int(6), Kind(s: -1, angle: 1))

        // A circular mil is a circle one mil across: π/4 mil²
        let mils = Double.pi / 4 * 0.0254 * 0.0254 * 1e-6 * 1000
        return out.map { $0.1.symbol == "kcmil" ? ($0.0, Unit("kcmil", .near(mils, off: mils * 1e-15), .area)) : $0 }
    }()

    static func find(_ name: String) throws -> Unit {
        if let u = named[name] { return u }
        let low = name.lowercased()
        if let why = unclear[low] { throw CalcError(why) }
        // One letter alone is forgiven only where nothing else is near: "a" for A, but not "M" for m
        if name.count > 1 || ["v", "w", "a"].contains(name), let close = folded[low] {
            let units = Set(close.map(si))
            if let wrong = close.first(where: { swapsPrefix(name, $0) }) {
                throw CalcError("“\(name)” is not clear. " + (wrong.lowercased().hasPrefix("m") ? "Capital M is a million, small m a thousandth. " : "Capital P is not in Calc, small p is a millionth of a millionth. ") + "Write \(units.map(\.symbol).sorted().joined(separator: " or ")) if you mean that.")
            }
            if units.count == 1 { return units.first! }
            throw CalcError("“\(name)” is not clear. Write \(units.map(\.symbol).sorted().joined(separator: " or ")).")
        }
        throw CalcError("“\(name)” is not a unit or function that Calc knows.")
    }

    /// Whether taking `known` for `typed` would turn mega into milli, or peta into pico, or back.
    private static func swapsPrefix(_ typed: String, _ known: String) -> Bool {
        guard let a = typed.first, let b = known.first, a != b, ["m", "p"].contains(known.lowercased().first), let whole = named[String(known.dropFirst())] else { return false }
        return whole.kind == si(known).kind
    }

    static func si(_ symbol: String) -> Unit { named[symbol]! }
}
