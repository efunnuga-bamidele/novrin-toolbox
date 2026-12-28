import Foundation

public struct CalcError: Error, Equatable, LocalizedError, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// An exact fraction, always in lowest terms.
struct Fraction: Equatable, Sendable {
    let negative: Bool
    let top, bottom: Whole

    init(negative: Bool = false, _ top: Whole, _ bottom: Whole = .one) {
        let g = Whole.gcd(top, bottom)
        self.top = g == .one ? top : top.divided(by: g).quotient
        self.bottom = g == .one ? bottom : bottom.divided(by: g).quotient
        self.negative = negative && !top.isZero
    }
    init(_ n: Int) { self.init(negative: n < 0, Whole(UInt64(n.magnitude))) }
    /// `"0.0254"`; only for text already known to be a plain decimal number.
    init(decimal s: String) {
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        let after = parts.count > 1 ? parts[1] : ""
        self.init(Whole(digits: String(parts[0]) + after), Whole(10).power(after.count))
    }
    /// The exact value of a finite Double.
    init(_ x: Double) {
        let e = x == 0 ? 0 : Int(x.exponent) - 52
        let m = Whole(UInt64(scalbn(abs(x), -e)))
        self.init(negative: x < 0, e > 0 ? m << e : m, e < 0 ? .one << -e : .one)
    }

    static let zero = Fraction(0), one = Fraction(1)
    var isZero: Bool { top.isZero }
    var isWhole: Bool { bottom == .one }
    var size: Int { max(top.bits, bottom.bits) }
    var double: Double {
        let a = top.scaled, b = bottom.scaled
        return (negative ? -1 : 1) * scalbn(a.value / b.value, a.exponent - b.exponent)
    }
    var int: Int? { isWhole && top.bits < 62 ? Int(text) : nil }
    private var text: String { (negative ? "-" : "") + top.text }

    static prefix func - (a: Fraction) -> Fraction { Fraction(negative: !a.negative, a.top, a.bottom) }
    static func + (a: Fraction, b: Fraction) -> Fraction {
        let x = a.top * b.bottom, y = b.top * a.bottom, d = a.bottom * b.bottom
        if a.negative == b.negative { return Fraction(negative: a.negative, x + y, d) }
        return x >= y ? Fraction(negative: a.negative, x - y, d) : Fraction(negative: b.negative, y - x, d)
    }
    static func - (a: Fraction, b: Fraction) -> Fraction { a + -b }
    static func * (a: Fraction, b: Fraction) -> Fraction { Fraction(negative: a.negative != b.negative, a.top * b.top, a.bottom * b.bottom) }
    /// `b` must not be zero.
    static func / (a: Fraction, b: Fraction) -> Fraction { Fraction(negative: a.negative != b.negative, a.top * b.bottom, a.bottom * b.top) }
    static func < (a: Fraction, b: Fraction) -> Bool { (a - b).negative }

    func power(_ n: Int) -> Fraction {
        let m = n.magnitude, a = top.power(Int(m)), b = bottom.power(Int(m)), minus = negative && m % 2 == 1
        return n < 0 ? Fraction(negative: minus, b, a) : Fraction(negative: minus, a, b)
    }
    /// The largest whole number not above it.
    var floor: Fraction {
        let (q, r) = top.divided(by: bottom)
        return Fraction(negative: negative, negative && !r.isZero ? q + .one : q)
    }
}

/// A number that is exact for as long as that is possible, and otherwise knows how far off it can be.
enum Number: Equatable, Sendable {
    case exact(Fraction)
    case near(Double, off: Double)

    static let pi = Number.near(.pi, off: 2e-16)
    static func int(_ n: Int) -> Number { .exact(Fraction(n)) }

    var double: Double { switch self { case .exact(let f): f.double; case .near(let x, _): x } }
    private var off: Double { switch self { case .exact(let f): f.double.ulp; case .near(_, let e): e } }
    var isZero: Bool { switch self { case .exact(let f): f.isZero; case .near(let x, let e): abs(x) <= e } }
    var isNegative: Bool { switch self { case .exact(let f): f.negative; case .near(let x, _): x < 0 } }
    var fraction: Fraction? { if case .exact(let f) = self { f } else { nil } }

    /// Longer fractions than this are carried on as ordinary numbers.
    private static let longest = 6000

    private static func make(_ f: Fraction) throws -> Number {
        f.size <= longest ? .exact(f) : try near(f.double, f.double.ulp)
    }
    private static func near(_ x: Double, _ off: Double) throws -> Number {
        guard x.isFinite, off.isFinite else { throw CalcError("The result is too large.") }
        // Too small for ordinary numbers: it would wrongly look like 0
        guard x != 0 || off != 0 else { throw CalcError("The result is too small.") }
        return .near(x, off: off + 2 * x.ulp)
    }

    static prefix func - (a: Number) -> Number { switch a { case .exact(let f): .exact(-f); case .near(let x, let e): .near(-x, off: e) } }
    static func + (a: Number, b: Number) throws -> Number {
        if case .exact(let x) = a, case .exact(let y) = b { return try make(x + y) }
        return try near(a.double + b.double, a.off + b.off)
    }
    static func - (a: Number, b: Number) throws -> Number { try a + -b }
    static func * (a: Number, b: Number) throws -> Number {
        if case .exact(let x) = a, case .exact(let y) = b { return try make(x * y) }
        if a.fraction?.isZero == true || b.fraction?.isZero == true { return .int(0) }
        return try near(a.double * b.double, abs(a.double) * b.off + abs(b.double) * a.off)
    }
    static func / (a: Number, b: Number) throws -> Number {
        guard !b.isZero else { throw CalcError("Nothing can be divided by zero.") }
        if case .exact(let x) = a, case .exact(let y) = b { return try make(x / y) }
        if a.fraction?.isZero == true { return .int(0) }
        let low = abs(b.double) - b.off
        return try near(a.double / b.double, (a.off + abs(a.double) * b.off / abs(b.double)) / low)
    }

    func power(_ n: Int) throws -> Number {
        if n < 0, isZero { throw CalcError("Nothing can be divided by zero.") }
        if n == 0 {
            guard !isZero else { throw CalcError("0 to the power of 0 has no value.") }
            return .int(1)
        }
        if case .exact(let f) = self {
            if f.isZero || f == .one { return self }
            if f.size <= Self.longest, n.magnitude < UInt(Self.longest), f.size * Int(n.magnitude) <= Self.longest { return .exact(f.power(n)) }
        }
        let out = try apply { pow($0, Double(n)) }
        guard out.double != 0 else { throw CalcError("The result is too small.") }
        return out
    }

    /// A function of ordinary numbers. How far off the result can be is seen by trying both ends.
    func apply(_ f: (Double) -> Double) throws -> Number {
        let x = double, y = f(x)
        guard !y.isNaN else { throw CalcError("This has no answer here.") }
        guard y.isFinite else { throw CalcError("The result is too large.") }
        let ends = [f(x - off), f(x + off)].filter { !$0.isNaN }.map { abs($0 - y) }
        return try Self.near(y, (ends.max() ?? 0) + 4 * y.ulp)
    }

    var exponential: Number {
        get throws {
            let out = try apply(exp)
            guard out.double != 0 else { throw CalcError("The result is too small.") }
            return out
        }
    }

    var root: Number {
        get throws {
            guard !isNegative else { throw CalcError("There is no square root of a number below zero.") }
            if case .exact(let f) = self, let a = f.top.root, let b = f.bottom.root { return .exact(Fraction(a, b)) }
            return try apply { sqrt(max(0, $0)) }
        }
    }
}

/// A number as text.
struct Written: Equatable, Sendable {
    /// With a point, no spaces, and something the calculator can read again.
    let plain: String
    /// Not every digit is there.
    let isRounded: Bool

    init(_ n: Number, digits most: Int = 10) throws {
        switch n {
        case .exact(let f):
            if let all = Written.all(f) { (plain, isRounded) = (all, false) } else { (plain, isRounded) = (Written.rounded(f, most), true) }
        case .near(let x, let off):
            isRounded = true
            guard abs(x) > off else { throw CalcError("This cannot be worked out closely enough: its parts nearly cancel, or a function is at its edge.") }
            // Only digits that can be trusted
            let good = Int(log10(abs(x) / off).rounded(.down))
            guard good >= 3 else { throw CalcError("Too little is left of this result to show it. The numbers in it are nearly equal.") }
            plain = Written.rounded(Fraction(x), min(most, good))
        }
    }

    /// Every digit, when they come to an end soon enough.
    private static func all(_ f: Fraction) -> String? {
        if f.isZero { return "0" }
        if f.isWhole { return f.top.bits <= 132 ? (f.negative ? "-" : "") + f.top.text : nil }
        var rest = f.bottom, places = 0
        // The places needed are the larger number of twos or fives below the line
        var twos = 0, fives = 0
        while rest.isEven { rest = rest >> 1; twos += 1 }
        while case let (q, r) = rest.divided(by: Whole(5)), r.isZero { rest = q; fives += 1 }
        guard rest == .one else { return nil }
        places = max(twos, fives)
        let digits = (f.top * Whole(10).power(places)).divided(by: f.bottom).quotient.text
        guard digits.count <= 15, places <= 18 else { return nil }
        return (f.negative ? "-" : "") + place(digits, places)
    }

    private static func place(_ digits: String, _ places: Int) -> String {
        guard places > 0 else { return digits }
        let long = String(repeating: "0", count: max(0, places + 1 - digits.count)) + digits
        return long.dropLast(places) + "." + long.suffix(places)
    }

    private static func rounded(_ f: Fraction, _ digits: Int) -> String {
        let size = Fraction(f.top, f.bottom), ten = Fraction(10)
        var e = Int((Double(f.top.bits - f.bottom.bits) * 0.30103).rounded(.down))
        while !(size < ten.power(e + 1)) { e += 1 }
        while size < ten.power(e) { e -= 1 }
        var n = (size * ten.power(digits - 1 - e) + Fraction(.one, Whole(2))).floor.top.text
        if n.count > digits { e += 1; n = String(n.dropLast()) }
        while n.count > 1, n.last == "0" { n.removeLast() }
        let sign = f.negative ? "-" : ""
        if e >= 15 || e < -6 { return sign + String(n.first!) + (n.count > 1 ? "." + n.dropFirst() : "") + "e\(e)" }
        if e >= n.count - 1 { return sign + n + String(repeating: "0", count: e + 1 - n.count) }
        return sign + place(n, n.count - 1 - e)
    }

    /// With small gaps between the thousands.
    var pretty: String {
        let sign = plain.hasPrefix("-") ? "−" : ""
        let body = plain.drop { $0 == "-" }
        let whole = body.prefix(while: \.isNumber), rest = body.dropFirst(whole.count)
        guard whole.count > 4 else { return sign + body }
        var out = ""
        for (i, c) in whole.enumerated() { if i > 0, (whole.count - i) % 3 == 0 { out += "\u{202F}" }; out.append(c) }
        return sign + out + rest
    }
}
