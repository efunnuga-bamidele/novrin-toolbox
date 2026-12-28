import Foundation

/// The way to an electrical answer in words and numbers.
public struct Explanation: Equatable, Sendable {
    public let formulas, assumptions: [String]
    public static let estimate = "This is an estimate. A qualified electrician and the local rules decide."

    /// Four digits, for the steps in between.
    static func n(_ x: Double) -> String { x.formatted(.number.precision(.significantDigits(1...4)).grouping(.never).locale(Locale(identifier: "en_US_POSIX"))) }

    /// The same for results: away from zero, so that no step looks smaller than it is.
    static func up(_ x: Double) -> String { step(x, .awayFromZero) }
    static func down(_ x: Double) -> String { step(x, .towardZero) }
    private static func step(_ x: Double, _ rule: FloatingPointRoundingRule) -> String {
        guard x != 0, x.isFinite else { return n(x) }
        let ten = pow(10, 3 - log10(abs(x)).rounded(.down)), y = x * ten, near = y.rounded()
        return n((abs(y - near) <= 1e-10 * abs(y) ? near : y.rounded(rule)) / ten)
    }

    public init(_ q: DropQuestion, _ d: Drop) {
        let n = Self.n, up = Self.up, c = d.conductor, isAC = q.circuit != .dc, isThree = q.circuit == .three
        let r = c.resistance * 1000, x = c.reactance * 1000, pf = d.powerFactor, sine = (1 - pf * pf).squareRoot()
        var f = ["R′ = \(n(Conductor.resistivity(c.metal))) · (1 + \(n(Conductor.warming(c.metal))) · (\(n(c.temperature)) − 20)) / \(n(c.area))\(isAC ? " · \(n(c.alternating))" : "") · 1000 = \(up(r)) Ω/km"]
        if isAC { f.append("X′ = \(up(x)) Ω/km, cos φ = \(n(pf)), sin φ = \(n(sine))") }
        let there = isThree ? "" : "2 · ", root = isThree ? "√3 · " : ""
        switch q.load {
        case .current(let i):
            if isAC {
                f.append("a = \(root)\(there)L · I · (R′·cos φ + X′·sin φ) = \(root)\(there)\(n(q.length)) m · \(n(i)) A · \(up(r * pf + x * sine)) Ω/km = \(up((isThree ? 3.0.squareRoot() : 2) * q.length * i * (r * pf + x * sine) / 1000)) V")
                f.append("b = \(root)\(there)L · I · (X′·cos φ − R′·sin φ) = \(up((isThree ? 3.0.squareRoot() : 2) * q.length * i * (x * pf - r * sine) / 1000)) V")
                f.append("drop = a + U − √(U² − b²) = \(up(d.volts)) V")
            } else { f.append("drop = 2 · L · I · R′ = 2 · \(n(q.length)) m · \(n(i)) A · \(up(r)) Ω/km = \(up(d.volts)) V") }
        case .power, .apparent:
            let p: Double = switch q.load { case .power(let p): p; case .apparent(let s): s * pf; case .current: 0 }
            if case .apparent(let s) = q.load { f.append("P = S · cos φ = \(n(s)) VA · \(n(pf)) = \(up(p)) W") }
            if case .power = q.load { f.append("P = \(n(p)) W") }
            f.append("R = \(there)L · R′ = \(up(r * q.length * (isThree ? 1 : 2) / 1000)) Ω" + (isAC ? ", X = \(there)L · X′ = \(up(x * q.length * (isThree ? 1 : 2) / 1000)) Ω, Q = P · tan φ = \(up(p * sine / pf)) var" : ""))
            f.append(isAC ? "(V²)² + (2·(P·R + Q·X) − U²)·V² + (P² + Q²)·(R² + X²) = 0, so V = \(Self.down(d.end)) V at the end" : "V² − U·V + P·R = 0, so V = \(Self.down(d.end)) V at the end")
            f.append("I = P / (\(root)V\(isAC ? " · cos φ" : "")) = \(up(d.current)) A")
            f.append("drop = U − V = \(up(d.volts)) V")
        }
        formulas = f + ["drop / U = \(up(d.volts)) V / \(n(q.voltage)) V = \(up(d.percent)) %"]

        var a = ["Length is one way. The whole load is at the end of the cable."]
        a.append("The \(c.metal == .copper ? "copper" : "aluminium") itself is at \(n(c.temperature)) °C. PVC cable may reach 70 °C, XLPE cable 90 °C. Hotter means more drop.")
        a.append("The resistance includes a margin, so that it holds for solid, stranded and flexible cable of full size.")
        if case .current = q.load {} else { a.append("The power is what the load takes from the line. Its current grows as the voltage falls.") }
        if isAC {
            if q.powerFactor == nil { a.append("Power factor not given: the worst between 0.8 and 1 is used, here \(n(pf)).") }
            a.append(c.laying == .together ? "50 or 60 Hz, all conductors in one cable." : "50 or 60 Hz, separate wires in a pipe or up to about one diameter apart. Further apart the drop is larger.")
        }
        if isThree { a.append("The same current flows in all three phases, and the voltage is the one between two phases.") }
        a.append("Any drop in the supply before this cable comes on top.")
        assumptions = a
    }

    public init(_ t: LoadTotals, circuit: Circuit, voltage: Double, isFactorKnown: Bool) {
        let n = Self.n, up = Self.up, pf = circuit == .dc ? "" : " · cos φ", pfn = circuit == .dc ? "" : " · \(n(t.powerFactor))"
        let root = circuit == .three ? "√3 · " : ""
        formulas = [
            "connected = Σ number · power = \(up(t.connected)) W",
            t.isLargestAlone ? "peak = the largest device alone = \(up(t.peak)) W" : "peak = Σ number · power · in use together = \(up(t.peak)) W",
            "energy = Σ number · power · hours = \(up(t.energy)) Wh a day",
            "current = peak / (\(root)U\(pf)) = \(up(t.peak)) W / (\(root)\(n(voltage)) V\(pfn)) = \(up(t.current)) A",
        ]
        var a = ["Hours count as hours at full power. “In use together” makes the peak smaller, not the energy.", "Motors take several times their current while they start. That is not included."]
        if circuit != .dc, !isFactorKnown { a.append("Power factor not given: 0.8 is used.") }
        if circuit == .three { a.append("The devices are spread evenly over the three phases. Otherwise one phase carries more.") }
        assumptions = a
    }
}

extension SizeAnswer {
    /// What to say about the answer: a headline, a line below it, and warnings.
    public func words(needed: Double) -> (head: String, line: String, warnings: [String], isChecked: Bool) {
        guard let best, let d = best.drop else {
            let couldCarry = rows.contains { $0.keepsDrop }
            return ("No size here fits", couldCarry ? "Some sizes keep the drop, but \(Rounded.up(needed)) A is much for them. Type the allowed current of a size in the list." : "Every size loses more voltage than you allow. A shorter way, a higher voltage or several cables would help.", [], false)
        }
        var warnings: [String] = []
        if best.size.area < (d.conductor.metal == .aluminium ? 15.9 : best.size.name.hasSuffix("mm²") ? 1.5 : 2.08) { warnings.append("Many rules ask for a thicker cable than this in fixed wiring.") }
        if case .allowed(let limit) = best.heat {
            return (best.size.name, "Loses \(Rounded.up(d.percent)) %. The \(Rounded.down(limit)) A you typed as allowed covers \(Rounded.up(needed)) A.", warnings, true)
        }
        warnings.insert("Not checked for heat. Type the allowed current of \(best.size.name) in the list, from the cable maker or the local rules.", at: 0)
        return ("\(best.size.name) or thicker", "Loses \(Rounded.up(d.percent)) %. This is for the voltage drop only.", warnings, false)
    }
}
