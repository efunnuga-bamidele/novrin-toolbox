import Foundation
import Testing
@testable import CalcCore

private func text(_ line: String) -> String {
    do { return try Calculator.answer(line).text.replacingOccurrences(of: "\u{202F}", with: " ") } catch { return "! \(error.localizedDescription)" }
}

@Suite struct NumberTests {
    @Test func longDivisionFitsBack() {
        var random = SystemRandomNumberGenerator()
        func big(_ parts: Int) -> Whole {
            (0..<parts).reduce(.zero) { a, _ in
                // Many zeros and ones, which is where long division goes wrong
                (a << 32) + Whole([0, 1, 0xFFFF_FFFF, 0x8000_0000, UInt64.random(in: 0...0xFFFF_FFFF, using: &random)].randomElement()!)
            }
        }
        for _ in 0..<20_000 {
            let a = big(.random(in: 1...9)), b = big(.random(in: 1...6)) + .one
            let (q, r) = a.divided(by: b)
            #expect(r < b && q * b + r == a)
        }
        #expect(Whole(digits: "340282366920938463463374607431768211456") == Whole.one << 128)
        #expect((Whole.one << 128).text == "340282366920938463463374607431768211456")
        #expect(Whole(digits: "1000000000000000000000").text == "1000000000000000000000")
        #expect((Whole.one << 200).root == Whole.one << 100 && ((Whole.one << 200) + .one).root == nil)
    }

    @Test(arguments: referenceLines) func theSameAsPythonsFractions(line: String, expected: String) throws {
        var reader = try LineReader(line)
        let f = try #require(try reader.line().0.number.fraction)
        #expect((f.negative ? "-" : "") + f.top.text + "/" + f.bottom.text == expected)
    }

    @Test(arguments: [
        ("0.1 + 0.2", "0.3"), ("1/3 * 3", "1"), ("1/3", "≈ 0.3333333333"), ("2/3", "≈ 0.6666666667"), ("2^100", "1 267 650 600 228 229 401 496 703 205 376"),
        ("2^-3", "0.125"), ("-2^2", "−4"), ("(-2)^2", "4"), ("2^3^2", "512"), ("4^0.5", "≈ 2"), ("sqrt(2)", "≈ 1.414213562"), ("sqrt(1/4)", "0.5"), ("√16", "4"),
        ("sqrt(2)^2 - 2", "≈ 0"), ("10^30", "1 000 000 000 000 000 000 000 000 000 000"), ("10^60", "≈ 1e60"), ("1/10^9", "0.000000001"), ("1/3/10^9", "≈ 3.333333333e-10"),
        ("0.99999999999999999", "≈ 1"), ("7 - 10", "−3"), ("3 × 4 − 2 ÷ 4", "11.5"), ("3 x 4", "12"), ("12.5e3", "12 500"), ("1.5E-3 * 2", "0.003"), ("123456.75", "123 456.75"),
        ("20% of 230", "46"), ("230 * 3%", "6.9"), ("10% + 5%", "0.15"), ("0.15 to %", "15%"), ("200 * 1.10", "220"), ("200 + 10% of 200", "220"),
        ("12,5 * 2", "25"), ("0,125", "0.125"), ("1,234.5", "1 234.5".replacingOccurrences(of: " ", with: "")), ("1,234,567", "1 234 567"), ("2 * (3 + 4) =", "14"),
        ("round(2.5)", "3"), ("round(-2.5)", "−3"), ("abs(-3)", "3"), ("ln(1)", "0"), ("log(1000)", "≈ 3"), ("exp(0)", "1"), ("2 * pi", "≈ 6.283185307"), ("0^2", "0"),
        ("sin(30°)", "0.5"), ("cos(60°)", "0.5"), ("sin(180°)", "0"), ("cos(90 deg)", "0"), ("tan(45°)", "1"), ("tan(135°)", "−1"), ("sin(-30°)", "−0.5"), ("sin(1 rad)", "≈ 0.8414709848"), ("acos(0.5)", "≈ 60°"),
        ("tan(60°)", "≈ 1.732050808"), ("sin(pi/6 * 1 rad)", "≈ 0.5"),
    ]) func plainNumbers(line: String, expected: String) { #expect(text(line) == expected) }

    @Test(arguments: ["1/0", "1/(0.1+0.2-0.3)", "1/(sqrt(2)^2-2)", "0^0", "0^-1", "sqrt(-1)", "ln(0)", "tan(90°)", "asin(2)", "(-8)^(1/3)", "10^999 * 10^999 * sqrt(2)", "9^99999", "exp(-9999)", "", "  ", "1 +", "(1", "1)", "()", "1 2", "3 1/2",
                      "2(3)", "(2)(3)", "6/2(1+2)", "1..2", "1.2.3", "1,500", "1,50,000", "1.234,5", "1,234,56", "2 @ 3", "x = 3", "--1", "1 * / 2", "5 + 10%", "200 - 10%", "5 % 3", "3 of 4", "√2 m", "sqrt 4", "foo", "2 sin(30°)", "2 pi", "sin(30)", "sin(5 m)", "2^2 m^2^2"])
    func isRefused(line: String) { #expect(text(line).hasPrefix("! ")) }
}

@Suite struct UnitTests {
    @Test func everyNameHasOneMeaning() {
        for (name, all) in Dictionary(grouping: Units.entries, by: \.0) { #expect(Set(all.map(\.1.symbol)).count == 1, "\(name): \(all.map(\.1.symbol))") }
        for (symbol, all) in Dictionary(grouping: Units.entries, by: \.1.symbol) { #expect(all.allSatisfy { $0.1.size == all[0].1.size && $0.1.kind == all[0].1.kind }, "\(symbol)") }
        // What is shown can be typed again
        for (_, u) in Units.entries where u.symbol != "N·m" && u.symbol != "kN·m" { #expect(Units.named[u.symbol] == u, "\(u.symbol)") }
    }

    /// Factors from the definitions, worked out by hand.
    @Test(arguments: [
        ("3 in to mm", "76.2 mm"), ("3 in in mm", "76.2 mm"), ("5 ft in in", "60 in"), ("5 ft + 3 in to cm", "160.02 cm"), ("(2+1) in", "3 in"), ("(2+1) in to mm", "76.2 mm"), ("(1/2) in to mm", "12.7 mm"), ("1 mi to km", "1.609344 km"),
        ("3 in * 2", "6 in"), ("100 km/h to m/s", "≈ 27.77777778 m/s"), ("36 km/h to m/s", "10 m/s"), ("100 km / 2 h", "50 km/h"), ("60 mph to km/h", "96.56064 km/h"), ("1 kn to km/h", "1.852 km/h"),
        ("12.5 kW / 230 V", "≈ 54.34782609 A"), ("12.5kW/230V", "≈ 54.34782609 A"), ("230 V * 16 A", "3.68 kW"), ("230 V · 16 A to W", "3680 W"), ("5 mA * 10 kΩ", "50 V"), ("230 V / 10 ohm", "23 A"), ("1/(20 ms)", "50 Hz"), ("230 V / 460 mA", "500 Ω"),
        ("5 kW * 3 h", "15 kWh"), ("15 kWh to MJ", "54 MJ"), ("10 kWh / 2 h", "5 kW"), ("100 Ah * 12 V", "1.2 kWh"), ("100 Ah / 5 A", "20 h"), ("2 A * 3 h", "6 Ah"), ("10 kWh / 24 h to W", "≈ 416.6666667 W"),
        ("0.0178 Ω·mm²/m * 100 m / (2.5 mm²)", "0.712 Ω"), ("0.0178 ohm mm2/m", "0.0178 Ω·mm²/m"), ("10 mm * 5 mm", "50 mm²"), ("2 m * 30 cm", "0.6 m²"), ("2.5 mm2 to m²", "0.0000025 m²"), ("(2 m)^2", "4 m²"), ("sqrt(9 m²)", "3 m"), ("2 m^2", "2 m²"), ("1 L to cm3", "1000 cm³"),
        ("1 usgal to L", "3.785411784 L"), ("250 kcmil to mm2", "≈ 126.6768698 mm²"), ("14.5 psi to bar", "≈ 0.9997398075 bar"), ("1 atm to psi", "≈ 14.69594878 psi"), ("1 hp to W", "≈ 745.6998716 W"), ("1 PS to W", "735.49875 W"), ("1 BTU to J", "1055.05585262 J"), ("1 lb to g", "453.59237 g"),
        ("20 °C to °F", "68 °F"), ("-40 °C to °F", "−40 °F"), ("212 °F to °C", "100 °C"), ("20 °C to K", "293.15 K"), ("0 K to °C", "−273.15 °C"), ("20 °C + 5 K", "25 °C"), ("30 °C - 10 °C", "20 K"), ("30 °C - 5 K", "25 °C"), ("10 - 5", "5"), ("(20+5) °C to °F", "77 °F"),
        ("20 N·m * 1500 rpm", "≈ 3.141592654 kW"), ("3.1415926535897932 kW / (20 N·m) to rpm", "! J cannot"), ("1 rev to °", "360°"), ("180° to rad", "≈ 3.141592654 rad"), ("1500 rpm to rad/s", "≈ 157.0796327 rad/s"), ("1500 rpm * 0.1 m", "≈ 15.70796327 m/s"),
        ("5 kVA * 0.9 pf", "4.5 kW"), ("4.5 kW / 0.9 pf", "5 kVA"), ("5 kVA / 230 V", "≈ 21.73913043 A"), ("10 kW / (230 V * 0.8 pf)", "≈ 54.34782609 A"), ("4.5 kW / 5 kVA", "0.9 pf"), ("5 kw to W", "5000 W"), ("10 KWH to MJ", "36 MJ"), ("5 v", "5 V"),
        ("5 W/(m²·K)", "5 W/(m²·K)"), ("1 h + 30 min", "1.5 h"), ("90 min to h", "1.5 h"), ("2 m * 3 m * 10 cm", "0.6 m³"), ("5 kVA * 2 h", "10 kVAh"), ("3 kWh / 1.5 kW", "2 h"), ("1000 kg/m³ * 2 L", "2 kg"), ("1 kg*m/s² to N", "1 N"), ("5 µF", "5 µF"), ("5 uF", "5 µF"), ("20% of 230 V", "46 V"), ("230 V * 3% to V", "6.9 V"), ("10 Nm", "10 N·m"), ("6.2 V / 230 V to %", "≈ 2.695652174%"), ("1 GW to kW", "1 000 000 kW".replacingOccurrences(of: "1 000", with: "1 000")),
    ]) func quantities(line: String, expected: String) {
        if expected.hasPrefix("!") { #expect(text(line).hasPrefix("!")) } else { #expect(text(line) == expected) }
    }

    @Test(arguments: [
        ("5 m + 3 kg", "cannot be added"), ("5 m + 3", "cannot be added"), ("230 V to A", "cannot become"), ("5 to mm", "plain number"), ("5 kVA to kW", "power factor"), ("5 kVA + 3 kW", "power factor"), ("5 kW to kVA", "power factor"),
        ("1/2 in", "(1/2) in or 1/(2 in)"), ("1/2 in to mm", "two ways"), ("5 mm * 1/2 in", "two ways"), ("1/50 Hz", "two ways"), ("5 W/m K", "below the line"), ("5 W/m·K", "below the line"), ("10 J / 2 N·m", "below the line"), ("10 J / 2 N m", "below the line"),
        ("5 mw", "MW or mW"), ("5 ma", "MA or mA"), ("5 nM", "N·m or nm"), ("5 M", "not a unit"), ("5 k", "alone"), ("5 gal", "usgal"), ("5 ton", "1000 kg"), ("5 kvar", "Reactive"), ("50 Hz to rpm", "turns"),
        ("5 ft 3 in", "+ 3 in"), ("3 in mm", "3 in to mm"), ("20 °C + 5 °C", "in K"), ("20 °C * 2", "in K"), ("-(20 °C)", "in K"), ("5 W/°C", "write K"), ("-300 °C", "colder"), ("5 °C - 300 K", "colder"), ("(30 °C - 20 °C) to °C", "difference"), ("(30 °C - 20 °C) * 2 to °F", "difference"),
        ("20 C to F", "write °C"), ("20 C to K", "write °C"), ("20° C", "°C"), ("100 Ah to Wh", "voltage"), ("sqrt(2 m)", "no unit"), ("2^(3 m)", "plain number"), ("5 m^1.5", "whole number"), ("5 m to", "missing"), ("5 m to 3 mm", "missing"), ("(5 m to mm) + 3", "end of the line"), ("5 m to mm + 3 mm", "Only a unit"),
        ("5 kW * 0.9 pf", "mixed up"), ("5 W/m to W/m·K", "below the line"), ("5%%", "after %"), ("5 m%", "plain number"), ("5 K + 3 m", "cannot"),
    ]) func isRefusedWithAReason(line: String, reason: String) { #expect(text(line).hasPrefix("! ") && text(line).contains(reason), "\(text(line))") }

    @Test func copiesCanBeReadAgain() throws {
        for line in ["12.5 kW / 230 V", "2^100", "1/3/10^9", "7 - 10", "20 °C to °F", "100 km / 2 h", "5 W/(m²·K)", "0.0178 Ω·mm²/m * 1", "sin(20°) * 1 m", "123456.75 m", "acos(0.5)"] {
            let a = try Calculator.answer(line), again = try Calculator.answer(a.copy)
            #expect(again.copy == a.copy, "\(line): \(a.copy)")
        }
    }
    @Test func aNoteWhereThePowerFactorMatters() throws {
        #expect(try Calculator.answer("12.5 kW / 230 V").note?.contains("power factor") == true)
        #expect(try Calculator.answer("5 kVA / 230 V").note == nil)
        #expect(try Calculator.answer("5 A").note == nil)
    }
    /// Whatever is typed, there is an answer or a message, never a crash.
    @Test func nonsenseIsHarmless() {
        let parts = ["1", "2.5", "0", "1e99", "1e-99", " ", "+", "-", "*", "/", "^", "(", ")", "m", "V", "kW", "°C", "°", "%", "in", "to", "pi", "sqrt", "sin", "²", "⁻", ",", ".", "of", "pf", "rpm", "kVA", "h", "=", "√", "->", "🙂", "é", "mm2", "2x"]
        var random = SystemRandomNumberGenerator()
        for _ in 0..<60_000 {
            let line = (0..<Int.random(in: 1...9, using: &random)).map { _ in parts.randomElement(using: &random)! }.joined(separator: Bool.random() ? "" : " ")
            _ = try? Calculator.answer(line)
        }
    }
}
