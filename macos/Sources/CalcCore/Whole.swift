/// A whole number, zero or more, of any length. The smallest part comes first, without zeros at the end.
struct Whole: Equatable, Comparable, Sendable {
    private(set) var parts: [UInt32]

    init(_ n: UInt64) { self.init(parts: [UInt32(truncatingIfNeeded: n), UInt32(n >> 32)]) }
    private init(parts: [UInt32]) {
        self.parts = parts
        while self.parts.last == 0 { self.parts.removeLast() }
    }

    static let zero = Whole(0), one = Whole(1)
    var isZero: Bool { parts.isEmpty }
    var isEven: Bool { (parts.first ?? 0) & 1 == 0 }
    var bits: Int { parts.isEmpty ? 0 : parts.count * 32 - parts.last!.leadingZeroBitCount }

    static func < (a: Whole, b: Whole) -> Bool {
        if a.parts.count != b.parts.count { return a.parts.count < b.parts.count }
        for i in a.parts.indices.reversed() where a.parts[i] != b.parts[i] { return a.parts[i] < b.parts[i] }
        return false
    }

    static func + (a: Whole, b: Whole) -> Whole {
        var out: [UInt32] = [], carry: UInt64 = 0
        for i in 0..<max(a.parts.count, b.parts.count) {
            carry += UInt64(i < a.parts.count ? a.parts[i] : 0) + UInt64(i < b.parts.count ? b.parts[i] : 0)
            out.append(UInt32(truncatingIfNeeded: carry))
            carry >>= 32
        }
        out.append(UInt32(carry))
        return Whole(parts: out)
    }

    /// `a` has to be at least `b`.
    static func - (a: Whole, b: Whole) -> Whole {
        precondition(a >= b)
        var out: [UInt32] = [], borrow: Int64 = 0
        for i in a.parts.indices {
            var d = Int64(a.parts[i]) - Int64(i < b.parts.count ? b.parts[i] : 0) - borrow
            borrow = d < 0 ? 1 : 0
            if d < 0 { d += 1 << 32 }
            out.append(UInt32(d))
        }
        return Whole(parts: out)
    }

    static func * (a: Whole, b: Whole) -> Whole {
        if a.isZero || b.isZero { return .zero }
        var out = [UInt32](repeating: 0, count: a.parts.count + b.parts.count)
        for i in a.parts.indices {
            var carry: UInt64 = 0
            for j in b.parts.indices {
                carry += UInt64(a.parts[i]) * UInt64(b.parts[j]) + UInt64(out[i + j])
                out[i + j] = UInt32(truncatingIfNeeded: carry)
                carry >>= 32
            }
            out[i + b.parts.count] = UInt32(carry)
        }
        return Whole(parts: out)
    }

    static func << (a: Whole, n: Int) -> Whole {
        let low = n % 32
        var out = [UInt32](repeating: 0, count: n / 32), carry: UInt64 = 0
        for p in a.parts {
            carry |= UInt64(p) << low
            out.append(UInt32(truncatingIfNeeded: carry))
            carry >>= 32
        }
        out.append(UInt32(carry))
        return Whole(parts: out)
    }

    static func >> (a: Whole, n: Int) -> Whole {
        let skip = n / 32, low = n % 32
        guard skip < a.parts.count else { return .zero }
        var out: [UInt32] = []
        for i in skip..<a.parts.count {
            let two = UInt64(a.parts[i]) | (i + 1 < a.parts.count ? UInt64(a.parts[i + 1]) << 32 : 0)
            out.append(UInt32(truncatingIfNeeded: two >> low))
        }
        return Whole(parts: out)
    }

    /// Long division, as on paper but with 32 bits as one digit (Knuth's algorithm D).
    func divided(by d: Whole) -> (quotient: Whole, rest: Whole) {
        precondition(!d.isZero)
        if self < d { return (.zero, self) }
        if d.parts.count == 1 {
            var out = [UInt32](repeating: 0, count: parts.count), rest: UInt64 = 0
            for i in parts.indices.reversed() {
                let now = rest << 32 | UInt64(parts[i])
                out[i] = UInt32(now / UInt64(d.parts[0]))
                rest = now % UInt64(d.parts[0])
            }
            return (Whole(parts: out), Whole(rest))
        }
        let shift = d.parts.last!.leadingZeroBitCount, v = (d << shift).parts, n = v.count, base: UInt64 = 1 << 32
        var u = (self << shift).parts
        while u.count <= parts.count { u.append(0) }
        var out = [UInt32](repeating: 0, count: u.count - n)
        for j in out.indices.reversed() {
            let top = UInt64(u[j + n]) << 32 | UInt64(u[j + n - 1])
            var q = top / UInt64(v[n - 1]), r = top % UInt64(v[n - 1])
            while q >= base || q * UInt64(v[n - 2]) > (r << 32 | UInt64(u[j + n - 2])) {
                q -= 1
                r += UInt64(v[n - 1])
                if r >= base { break }
            }
            var borrow: Int64 = 0, carry: UInt64 = 0
            for i in 0..<n {
                carry += q * UInt64(v[i])
                let t = Int64(u[i + j]) - borrow - Int64(carry & 0xFFFF_FFFF)
                u[i + j] = UInt32(truncatingIfNeeded: t)
                borrow = t < 0 ? 1 : 0
                carry >>= 32
            }
            let t = Int64(u[j + n]) - borrow - Int64(carry)
            u[j + n] = UInt32(truncatingIfNeeded: t)
            if t < 0 {
                q -= 1
                var c: UInt64 = 0
                for i in 0..<n {
                    c += UInt64(u[i + j]) + UInt64(v[i])
                    u[i + j] = UInt32(truncatingIfNeeded: c)
                    c >>= 32
                }
                u[j + n] = u[j + n] &+ UInt32(c)
            }
            out[j] = UInt32(q)
        }
        return (Whole(parts: out), Whole(parts: Array(u[0..<n])) >> shift)
    }

    static func gcd(_ a: Whole, _ b: Whole) -> Whole {
        var (a, b) = (a, b)
        while !b.isZero { (a, b) = (b, a.divided(by: b).rest) }
        return a
    }

    func power(_ n: Int) -> Whole {
        var out = Whole.one, base = self, n = n
        while n > 0 { if n & 1 == 1 { out = out * base }; n >>= 1; if n > 0 { base = base * base } }
        return out
    }

    /// The square root, when it is a whole number.
    var root: Whole? {
        if isZero { return .zero }
        var x = Whole.one << ((bits + 1) / 2)
        while true {                                       // Newton, from above
            let next = (x + divided(by: x).quotient) >> 1
            if next >= x { break }
            x = next
        }
        return x * x == self ? x : nil
    }

    var text: String {
        if isZero { return "0" }
        var groups: [UInt64] = [], rest = self
        while !rest.isZero {
            let (q, r) = rest.divided(by: Whole(1_000_000_000))
            groups.append(UInt64(r.parts.first ?? 0))
            rest = q
        }
        return groups.reversed().enumerated().map { i, g in
            let s = String(g)
            return i == 0 ? s : String(repeating: "0", count: 9 - s.count) + s
        }.joined()
    }

    init(digits: some StringProtocol) {
        self = digits.utf8.reduce(.zero) { $0 * Whole(10) + Whole(UInt64($1 - 48)) }
    }

    /// The number as `value · 2^exponent`, with 64 bits kept.
    var scaled: (value: Double, exponent: Int) {
        let cut = max(0, bits - 64), top = self >> cut
        return (top.parts.enumerated().reduce(0) { $0 + Double($1.element) * ($1.offset == 0 ? 1 : 4_294_967_296) }, cut)
    }
}
