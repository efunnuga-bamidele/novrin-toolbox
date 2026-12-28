import Foundation
import Testing
@testable import CalcCore

private func message(_ work: () throws -> Void) -> String { do { try work(); return "" } catch { return error.localizedDescription } }
private func text(_ line: String) -> String { do { return try Calculator.answer(line).text } catch { return "! \(error.localizedDescription)" } }

/// What people write in the fields of the electrical pages, and what must not be read as something else.
@Suite struct TypedFieldTests {
    @Test(arguments: ["3x400 V", "3 x 400 V", "3x400", "3*400 V", "3·400 V", "400/230", "400 V/230 V", "240/120", "400-230", "400 V/2", "1.255"])
    func aVoltageIsOneNumber(typed: String) { #expect(message { _ = try Field.voltage(typed) } != "") }

    @Test(arguments: ["3*16 A", "3·16 A", "3 × 16", "16 A/30 mA", "40/0.03", "16 A/2", "32-16"])
    func aFuseAndALimitAreOneNumber(typed: String) {
        #expect(message { _ = try Field.fuse(typed) } != "")
        #expect(message { _ = try Field.limit(typed) } != "")
    }

    @Test(arguments: ["24/7", "8 h/day", "8 h/d", "35 h/week", "22-6"]) func hoursAreHours(typed: String) { #expect(message { _ = try Field.hours(typed) } != "") }

    @Test(arguments: ["1.255 W", "2.225 W", "2.225", "1.500 kW", "12.345 W"]) func aThousandWithAPoint(typed: String) { #expect(message { _ = try Field.power(typed) }.contains("not clear")) }
    @Test func aLoadOrLengthToo() {
        #expect(message { _ = try Field.load("2.225 VA", isDC: false) }.contains("2225") && message { _ = try Field.length("1.255 m") }.contains("1255"))
        #expect((try? Field.length("1.2550 m")) == 1.255)
    }

    @Test func usualFieldsWork() {
        #expect((try? Field.voltage("400 V")) == 400 && (try? Field.voltage("0.4 kV")) == 400 && (try? Field.voltage(" 12 ")) == 12 && (try? Field.voltage("+230 V")) == nil)
        #expect((try? Field.fuse("16 A")) == 16 && (try? Field.limit("26")) == 26 && (try? Field.hours("2 h + 30 min")) == 2.5 && (try? Field.hours("90 min")) == 1.5)
        #expect((try? Field.length("20 + 5")) == 25 && (try? Field.length("80 ft + 6 in")).map { abs($0 - 24.5364) < 1e-9 } == true && (try? Field.power("1.525 kW")) == 1525 && (try? Field.power("3 * 60 W")) == 180)
        #expect((try? Field.demand("60 %")) == 0.6 && (try? Field.percent("3")) == 3)
    }

    @Test func aProductOfPercentIsNotAPlainNumber() { #expect(message { _ = try Field.demand("3 * 40%") } != "" && message { _ = try Field.percent("2*3%") } != "") }

    @Test(arguments: ["(5 kVA * 0.9 pf / 230 V)^2 * 0.5 Ω", "5 kVA * 0.9 pf / 230 V / 25 A to %"]) func aMisusedFactorCannotHide(line: String) { #expect(text(line).hasPrefix("! ")) }

    /// The worst power factor between 0.8 and 1, looked for in much finer steps.
    @Test func anUnknownFactorIsTheWorst() throws {
        for area in [1.5, 16, 50, 95, 240] {
            for load in [Load.current(60 * area / 16), .power(4000 * area / 16), .apparent(4000 * area / 16)] {
                var q = DropQuestion(circuit: .single, voltage: 230, load: load, powerFactor: nil, length: 40, metal: .copper, laying: .apart, temperature: 70)
                let shown = try #require(q.drop(area: area)).volts
                var worst = 0.0
                for i in 0...20_000 { q.powerFactor = 0.8 + 0.2 * Double(i) / 20_000; worst = max(worst, q.drop(area: area)?.volts ?? .infinity) }
                #expect(shown >= worst * (1 - 1e-5), "\(area) \(load)")
            }
        }
    }

    @Test func aSizeBelowOneThatIsTooSmallIsNotOffered() throws {
        var f = CableForm()
        f.length = "5 m"
        f.limits[f.limitKey(try #require(f.sizes.first { $0.name == "6 mm²" }))] = "10 A"
        #expect(try #require(f.sizing().best).size.area > 6)
    }

    @Test func theNoteOnACurrentIsAlwaysTrue() throws {
        for line in ["12.5 kW / 230 V", "24 kWh / (24 h) / 230 V", "11 kW / (sqrt(3) * 400 V * 0.85)"] { #expect(try Calculator.answer(line).note?.contains("For AC") == true) }
    }

    /// Also on a thread with a small stack.
    @Test func deepLinesDoNotCrash() async {
        let lines = [String(repeating: "(", count: 39) + "1" + String(repeating: ")", count: 39), String(repeating: "sqrt(", count: 39) + "1" + String(repeating: ")", count: 39),
                     String(repeating: "2^(", count: 39) + "1" + String(repeating: ")", count: 39), String(repeating: "1^", count: 190) + "1", String(repeating: "-(", count: 39) + "1" + String(repeating: ")", count: 39)]
        for line in lines {
            await withCheckedContinuation { done in
                let t = Thread { _ = text(line); done.resume() }
                t.stackSize = 512 * 1024
                t.start()
            }
        }
        #expect(text("((((((((((1))))))))))") == "1")
    }
}
