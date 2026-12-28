import Foundation
import Testing
@testable import CalcCore

private func text(_ line: String) -> String { do { return try Calculator.answer(line).text } catch { return "! \(error.localizedDescription)" } }
private func message(_ work: () throws -> Void) -> String { do { try work(); return "" } catch { return error.localizedDescription } }

/// Lines and fields that once gave a wrong or too friendly number.
@Suite struct ReviewTests {
    @Test(arguments: ["5 kW * 0.9 pf / 230 V", "11 kW * 0.9 pf / (sqrt(3) * 400 V)", "5 kVA * 0.9 pf / 230 V", "5 kVA / 0.9 pf / 230 V", "5 kW * 0.9 pf / 230 V to A", "5 kVA * 0.9 pf / 20 A", "10 A + 5 kW * 0.9 pf / 230 V", "10 A + 5 kVA * 0.9 pf / 230 V", "5 kVA * 90 pf", "5 kVA * 1.2 pf", "5 kVA * 0 pf"])
    func aMisusedPowerFactorIsRefused(line: String) { #expect(text(line).hasPrefix("! "), "\(text(line))") }

    @Test func aRightPowerFactorIsNot() {
        #expect(text("10 kW / (230 V * 0.8 pf)") == "≈ 54.34782609 A" && text("5 kVA / 230 V + 1 A") == "≈ 22.73913043 A" && text("11 kVA / (sqrt(3) * 400 V)") == "≈ 15.8771324 A" && text("4.6 kVA / 20 A") == "230 V" && text("5 kVA/m²") == "5 kVA/m²")
    }

    @Test func edgesAroundThem() {
        for line in ["5 kW / 4 kVA", "5 kVA * 0.9 pf / 48 V", "1/(2) m", "1/pi m", "5 Mbar", "5 mvah"] { #expect(text(line).hasPrefix("! "), "\(text(line))") }
        #expect(text("4.5 kW / 5 kVA") == "0.9 pf" && text("5 kVA * 0.9 pf * 2 h") == "9 kWh" && text("5 kVA * 0.9 pf") == "4.5 kW" && text("5 Min") == "5 min")
        #expect(text("atan(0)") == "0°" && text("acos(1)") == "0°" && text("300 K to °C") == "26.85 °C" && text("20 °C + 5 K") == "25 °C" && text("10% * 200 + 5") == "25")
        #expect((try? Field.load("230 V / (10 Ω)", isDC: true)) == .current(23) && (try? Field.demand("50%/2")) == 0.25)
    }

    @Test(arguments: ["3 kW / 230 V", "12.5 kW / 230 V", "5 kVA / 230 V", "5 kW / (230 V * 0.9 pf)"]) func aLoadIsNotDividedByHand(line: String) {
        for isDC in [true, false] { #expect(message { _ = try Field.load(line, isDC: isDC) }.contains("power itself")) }
    }

    @Test func clockTimeIsNotADivision() {
        for t in ["2:30", "0:45", "1:30 h"] { #expect(text(t).contains("30 min")); #expect(message { _ = try Field.hours(t) }.contains("30 min")) }
    }

    @Test(arguments: ["230 V^2 / (10 Ω)", "230 V² / (10 Ω)", "16 A^2 * 0.5 Ω", "(16) A^2 * 0.5 Ω"]) func aSquareOfAMeasuredValueNeedsBrackets(line: String) { #expect(text(line).contains("(") && text(line).hasPrefix("! "), "\(text(line))") }
    @Test func brackets() { #expect(text("(230 V)^2 / (10 Ω)") == "5.29 kW" && text("(16 A)^2 * 0.5 Ω") == "128 W" && text("9.81 m/s^2") == "9.81 m/s²" && text("5 m^2") == "5 m²") }

    @Test(arguments: ["5 ML to m^3", "5 Mg to kg", "1 PJ to kWh", "5 PW to W", "5 PV", "5 MM"]) func megaIsNeverMilli(line: String) { #expect(text(line).hasPrefix("! "), "\(text(line))") }
    @Test func harmlessCapitals() { #expect(text("5 KW") == "5 kW" && text("5 PSI") == "5 psi" && text("60 MPH") == "60 mph" && text("3 Miles") == "3 mi" && text("5 gw") == "5 GW") }

    @Test(arguments: ["tan(pi/2 * 1 rad)", "pi*1e20 - 314159265358979320000", "sqrt(2)^2 - 2"]) func nothingKnownIsNotZero(line: String) { #expect(text(line).hasPrefix("! "), "\(text(line))") }

    @Test(arguments: ["5 m * -1/2 m", "-1/2 in", "(1+2)/4 m", "2^3/4 m", "pi/4 m", "sqrt(3)/2 V", "200 + 10%/2", "5 ft in", "100 km in", "2 K + 3 K to °C", "5 K * 2 to °C"]) func otherDoubtfulLines(line: String) { #expect(text(line).hasPrefix("! "), "\(text(line))") }

    @Test func fieldsAskWhenANumberIsDoubtful() {
        for s in ["3x16 A", "3 × 25 A", "3 X 16"] {
            #expect(message { _ = try Field.fuse(s) }.contains("one line") && message { _ = try Field.limit(s) }.contains("one line") && message { _ = try Field.load(s, isDC: false) }.contains("one line"))
        }
        #expect(message { _ = try Field.power("1.500 W") }.contains("1500") && message { _ = try Field.load("1.500 W", isDC: false) }.contains("1500") && message { _ = try Field.length("1.500") }.contains("1500"))
        #expect((try? Field.length("0.500")) == 0.5 && (try? Field.power("1.525 kW")) == 1525 && (try? Field.power("4 * 60 W")) == 240)
    }

    @Test func anImpossibleLimitIsNotBelieved() throws {
        var f = CableForm()
        f.length = "1 m"
        let size = try #require(f.sizes.first { $0.name == "1.5 mm²" })
        f.limits[f.limitKey(size)] = "270 A"
        #expect(message { _ = try f.sizing() }.contains("270 A"))
        f.limits[f.limitKey(size)] = "26 A"
        #expect(try f.sizing().best?.heat == .allowed(26))
    }

    /// The steps show the same results as the large numbers, and none is rounded down.
    @Test func theStepsAreNotSmaller() throws {
        for r in referenceDrops {
            let q = DropQuestion(circuit: r.0, voltage: r.1, load: r.2, powerFactor: r.3, length: r.4, metal: r.5, laying: r.6, temperature: r.8), d = try #require(q.drop(area: r.7))
            let last = try #require(Explanation(q, d).formulas.last), percent = try #require(Double(last.components(separatedBy: "= ").last!.dropLast(2)))
            #expect(percent >= d.percent * (1 - 1e-9) && percent < d.percent * 1.002)
            if case .power(let p) = r.2 { #expect(Explanation(q, d).formulas.contains { $0.hasPrefix("P = \(Explanation.n(p)) W") }) }
        }
    }
}
