import Foundation
import NovrinKit
import Testing
@testable import CalcCore

private func close(_ a: Double, _ b: Double, _ part: Double = 1e-7) -> Bool { abs(a - b) <= part * max(abs(a), abs(b)) }
private func question(_ change: (inout DropQuestion) -> Void = { _ in }) -> DropQuestion {
    var q = DropQuestion(circuit: .single, voltage: 230, load: .current(16), powerFactor: 1, length: 25, metal: .copper, laying: .together, temperature: 70)
    change(&q)
    return q
}
private func message(_ work: () throws -> Void) -> String { do { try work(); return "" } catch { return error.localizedDescription } }

@Suite struct DropTests {
    @Test func theSameAsASolvedCircuit() throws {
        for r in referenceDrops {
            let d = try #require(DropQuestion(circuit: r.0, voltage: r.1, load: r.2, powerFactor: r.3, length: r.4, metal: r.5, laying: r.6, temperature: r.8).drop(area: r.7))
            #expect(close(d.volts, r.volts) && close(d.percent, r.percent) && close(d.current, r.amps), "\(r) \(d)")
        }
    }

    /// 12 V, 10 A, 5 m of 6 mm² at 20 °C: 2 · 5 · 10 · 0.0206 / 6 = 0.3433 V.
    @Test func byHand() throws {
        let d = try #require(question { $0.circuit = .dc; $0.voltage = 12; $0.load = .current(10); $0.length = 5; $0.temperature = 20 }.drop(area: 6))
        #expect(close(d.volts, 0.343_333_333) && close(d.percent, 2.861_111_111))
        // 0.0206 · (1 + 0.00393 · 50) = 0.02464790 Ω·mm²/m
        #expect(close(Conductor(circuit: .dc, metal: .copper, laying: .together, area: 1, temperature: 70).resistance, 0.0246479))
        #expect(close(Conductor(circuit: .dc, metal: .aluminium, laying: .together, area: 1, temperature: 70).resistance, 0.03904875))
    }

    /// Largest products of resistance (Ω/km) and size that standards allow, and copper in American tables at 75 °C.
    @Test func resistanceIsNeverTooLow() {
        for (area, limit) in [(1.5, 12.1), (1.5, 13.3), (1.5, 13.7), (2.5, 7.98), (50, 0.387)] { #expect(Conductor(circuit: .dc, metal: .copper, laying: .together, area: area, temperature: 20).resistance * 1000 >= limit) }
        #expect(Conductor(circuit: .dc, metal: .aluminium, laying: .together, area: 50, temperature: 20).resistance * 1000 >= 0.641)
    }

    @Test func alternatingCurrentAddsInThickCablesOnly() {
        func k(_ a: Double, _ m: Metal = .copper) -> Double { Conductor(circuit: .three, metal: m, laying: .together, area: a, temperature: 70).alternating }
        #expect(k(2.5) < 1.0001 && k(240) > 1.05 && k(240) < 1.08 && k(630) > 1.25 && k(630) < 1.4 && k(240, .aluminium) < k(240))
    }

    @Test func anUnknownPowerFactorTakesTheWorst() throws {
        for load in [Load.current(200), .power(100_000), .apparent(100_000)] {
            for area in [35.0, 95, 240, 630] {
                let q = question { $0.circuit = .three; $0.voltage = 400; $0.load = load; $0.powerFactor = nil; $0.length = 60; $0.laying = .apart }
                guard let worst = q.drop(area: area) else { continue }
                for pf in stride(from: 0.8, through: 1, by: 0.01) {
                    var known = q
                    known.powerFactor = min(1, pf)
                    let d = try #require(known.drop(area: area))
                    #expect(worst.volts >= d.volts * (1 - 1e-12) && worst.current >= d.current * (1 - 1e-12))
                }
            }
        }
    }

    @Test func impossibleLoadsHaveNoAnswer() {
        #expect(question { $0.load = .power(50_000); $0.length = 500 }.drop(area: 1.5) == nil)
        #expect(question { $0.load = .current(500); $0.length = 500 }.drop(area: 1.5) == nil)
    }

    @Test func moreNeverMakesTheDropSmaller() throws {
        for circuit in Circuit.allCases { for metal in Metal.allCases {
            let base = question { $0.circuit = circuit; $0.metal = metal }
            var last = Double.infinity
            for s in WireSize.all(american: false, metal) { let d = base.drop(area: s.area)?.volts ?? .infinity; #expect(d < last || d == .infinity); last = d }
            let d = try #require(base.drop(area: 16)).volts
            for change in [{ $0.length = 26 }, { $0.load = .current(17) }, { $0.temperature = 71 }] as [(inout DropQuestion) -> Void] {
                var q = base
                change(&q)
                #expect(try #require(q.drop(area: 16)).volts > d)
            }
        } }
    }
}

@Suite struct SizeTests {
    @Test func americanSizes() throws {
        // Areas from the definition: 4/0 is 0.46 inch across, 36 is 0.005 inch
        let all = WireSize.all(american: true, .copper)
        #expect(close(try #require(all.first { $0.name == "AWG 4/0" }).area, .pi / 4 * 11.684 * 11.684, 1e-6))
        #expect(close(try #require(all.first { $0.name == "AWG 12" }).area, 3.3088, 1e-3))
        #expect(close(try #require(all.first { $0.name == "250 kcmil" }).area, 126.677, 1e-5))
        #expect(all.map(\.area) == all.map(\.area).sorted() && WireSize.all(american: false, .aluminium).first?.name == "10 mm²")
    }

    @Test func theSmallestThatKeepsTheDrop() throws {
        let q = question { $0.load = .current(10) }
        let a = try SizeAnswer(q, sizes: WireSize.all(american: false, .copper), percent: 3, fuse: nil) { _ in nil }
        // 2 · 25 · 10 · 0.0246479 / A ≤ 6.9 V needs 1.786 mm²
        #expect(a.best?.size.name == "2.5 mm²" && a.best?.heat == .unchecked)
        #expect(a.rows.filter { $0.size.area < 2.5 }.allSatisfy { !$0.keepsDrop })
    }

    @Test func aShortCableIsNotThin() throws {
        // The drop alone would allow 0.5 mm² for 16 A here
        let a = try SizeAnswer(question { $0.length = 1 }, sizes: WireSize.all(american: false, .copper), percent: 3, fuse: nil) { _ in nil }
        #expect(a.rows[0].keepsDrop && a.rows[0].heat == .doubtful && a.best?.size.name == "4 mm²")
    }

    @Test func typedLimitsDecide() throws {
        let sizes = WireSize.all(american: false, .copper), q = question { $0.length = 1 }
        #expect(try SizeAnswer(q, sizes: sizes, percent: 3, fuse: nil) { ["2.5 mm²": 20][$0.name] }.best?.heat == .allowed(20))
        #expect(try SizeAnswer(q, sizes: sizes, percent: 3, fuse: nil) { ["4 mm²": 15.9][$0.name] }.best?.size.name == "6 mm²")
        #expect(try SizeAnswer(q, sizes: sizes, percent: 3, fuse: 25) { ["2.5 mm²": 20][$0.name] }.best?.size.name == "6 mm²")
        #expect(message { _ = try SizeAnswer(q, sizes: sizes, percent: 3, fuse: 10) { _ in nil } }.contains("fuse"))
    }

    @Test func nothingFits() throws {
        #expect(try SizeAnswer(question { $0.length = 9000; $0.load = .current(100) }, sizes: WireSize.all(american: false, .copper), percent: 1, fuse: nil) { _ in nil }.best == nil)
    }

    /// Common published values for the least favourable way of laying: the guard has to lie below.
    @Test func theHeatGuardIsLow() {
        for (area, amps) in [(0.5, 3.0), (0.75, 6), (1, 10), (1.5, 13), (2.5, 17.5), (4, 23), (6, 29), (10, 39), (16, 52), (25, 68), (35, 83), (50, 99), (70, 125), (95, 150), (120, 172), (240, 261)] {
            #expect(Conductor(circuit: .three, metal: .copper, laying: .together, area: area, temperature: 70).heatGuard <= amps, "\(area)")
        }
    }

    @Test func aLimitBelongsToItsKindOfCable() throws {
        var f = CableForm()
        f.length = "1 m"
        let size = try #require(f.sizes.first { $0.name == "2.5 mm²" })
        f.limits[f.limitKey(size)] = "20 A"
        #expect(try f.sizing().best?.heat == .allowed(20))
        for change in [{ $0.circuit = .three }, { $0.laying = .apart }, { $0.temperature = "90" }, { $0.metal = .aluminium }] as [(inout CableForm) -> Void] {
            var other = f
            change(&other)
            #expect(try other.sizing().best?.heat == .unchecked)
        }
        f.temperature = "158 °F"
        #expect(try f.sizing().best?.heat == .allowed(20))
        f.limits[f.limitKey(size)] = "abc"
        #expect(message { _ = try f.sizing() }.hasPrefix("Allowed current:"))
    }

    @Test func changingTheKindKeepsAPossibleSize() {
        var f = CableForm()
        f.metal = .aluminium; f.fixSize()
        #expect(f.size == "10 mm²")
        f.isAmerican = true; f.fixSize()
        #expect(f.size == "AWG 6")
        f.metal = .copper; f.isAmerican = false; f.fixSize()
        #expect(f.size == "16 mm²")
    }
}

@Suite struct FieldTests {
    @Test func unitsInFields() throws {
        #expect(try Field.length("100 ft") == 30.48)
        #expect(try Field.length("25") == 25)
        #expect(try Field.voltage("0.4 kV") == 400)
        #expect(try Field.hours("30 min") == 0.5)
        #expect(try Field.hours("2") == 2)
        #expect(try Field.percent("3") == 3)
        #expect(try Field.percent("2.5 %") == 2.5)
        #expect(try Field.demand("70 %") == 0.7)
        #expect(try Field.demand("70") == 0.7)
        #expect(try Field.load("3.5 kW", isDC: false) == .power(3500))
        #expect(try Field.load("2 kVA", isDC: false) == .apparent(2000))
        #expect(try Field.load("500 mA", isDC: true) == .current(0.5))
        #expect(try Field.temperature("90") == 90)
        #expect(try Field.temperature("158 °F") == 70)
        #expect(try Field.powerFactor("0,9") == 0.9)
        #expect(try Field.powerFactor("") == nil)
        #expect(try Field.power("4 * 60") == 240)
    }
    @Test func badFieldsSaySo() {
        let bad: [(String, () throws -> Void)] = [
            ("unit", { _ = try Field.load("16", isDC: false) }), ("motor", { _ = try Field.load("3 hp", isDC: false) }), ("motor", { _ = try Field.power("3 PS") }), ("needs", { _ = try Field.load("5 m", isDC: false) }), ("DC", { _ = try Field.load("2 kVA", isDC: true) }),
            ("needs", { _ = try Field.length("5 kg") }), ("empty", { _ = try Field.length(" ") }), ("from", { _ = try Field.length("0") }), ("from", { _ = try Field.length("-5") }), ("from", { _ = try Field.voltage("11 kV") }), ("from 0 to 24 h", { _ = try Field.hours("25") }),
            ("from", { _ = try Field.powerFactor("1.2") }), ("from", { _ = try Field.powerFactor("90") }), ("add %", { _ = try Field.demand("0.7") }), ("add %", { _ = try Field.demand("1") }), ("from", { _ = try Field.demand("0 %") }), ("from", { _ = try Field.temperature("-10") }), ("whole", { _ = try Field.quantity("1.5") }),
            ("not clear", { _ = try Field.power("1,500") }), ("needs", { _ = try Field.power("2 A") }), ("needs", { _ = try Field.power("2 kVA") }), ("needs", { _ = try Field.length("5 %") }),
        ]
        for (i, (part, work)) in bad.enumerated() { #expect(message(work).contains(part), "\(i): \(message(work))") }
    }
    @Test func numbersAreNeverMadeSmaller() {
        #expect(Rounded.up(6.0001) == "6.01" && Rounded.up(3.000000000001) == "3" && Rounded.up(54.31) == "54.4" && Rounded.up(1234.2) == "1235" && Rounded.up(0.0001) == "0.01" && Rounded.up(0) == "0" && Rounded.down(223.9) == "223")
    }
}

@Suite struct LoadTests {
    /// 6 lamps of 10 W for 5 h, a fridge of 150 W for 8 h, a kettle of 2 kW for 0.5 h.
    @Test func byHand() {
        let all = [Device(watts: 10, quantity: 6, hours: 5, demand: 1), Device(watts: 150, quantity: 1, hours: 8, demand: 0.5), Device(watts: 2000, quantity: 1, hours: 0.5, demand: 1)]
        let t = LoadTotals(all, circuit: .single, voltage: 230, powerFactor: 1)
        #expect(t.connected == 2210 && t.peak == 2135 && t.energy == 300 + 1200 + 1000 && close(t.current, 2135 / 230.0) && !t.isLargestAlone)
        #expect(close(LoadTotals(all, circuit: .three, voltage: 400, powerFactor: 0.9).current, 2135 / (400 * 0.9 * 1.7320508075688772)))
        #expect(close(LoadTotals(all, circuit: .single, voltage: 230, powerFactor: nil).current, 2135 / 230.0 / 0.8) && close(LoadTotals(all, circuit: .dc, voltage: 24, powerFactor: 0.5).current, 2135 / 24.0))
    }
    @Test func theLargestDeviceRunsAlone() {
        let t = LoadTotals([Device(watts: 3000, quantity: 1, hours: 1, demand: 0.4), Device(watts: 5000, quantity: 0, hours: 1, demand: 1)], circuit: .single, voltage: 230, powerFactor: 1)
        #expect(t.peak == 3000 && t.isLargestAlone && t.connected == 3000 && t.energy == 3000)
    }
    @Test func oneBadLineHidesTheTotal() throws {
        var f = LoadForm()
        #expect(try f.totals() == nil)
        f.lines = [LoadLine(name: "Lamp", power: "60 W", hours: "4"), LoadLine(name: "Pump", power: "0.5 kW", hours: "")]
        #expect(message { _ = try f.totals() }.contains("Hours"))
        f.lines[1].hours = "1"
        #expect(try f.totals()?.energy == 740)
    }
}

@MainActor @Suite struct BookTests {
    let folder = AppFolder(url: FileManager.default.temporaryDirectory.appendingPathComponent("calc-\(UUID().uuidString)", isDirectory: true))
    private func done() { try? FileManager.default.removeItem(at: folder.url) }

    @Test func everythingStays() throws {
        defer { done() }
        let a = CalcBook(folder: folder)
        #expect(!FileManager.default.fileExists(atPath: folder.url.path))
        a.add("3 in to mm", try Calculator.answer("3 in to mm"))
        a.add("1+1", try Calculator.answer("1+1"))
        a.add(" 3 in to mm ", try Calculator.answer("3 in to mm"))
        a.cable.length = "40 m"
        a.loads.lines = [LoadLine(name: "Lamp", power: "60 W", hours: "4")]
        a.flush()
        let b = CalcBook(folder: folder)
        #expect(b.lines == a.lines && b.lines.map(\.line) == ["3 in to mm", "1+1"] && b.cable == a.cable && b.loads == a.loads && b.problem == nil)
        for i in 0..<300 { b.add("\(i)", try Calculator.answer("\(i)")) }
        #expect(b.lines.count == CalcBook.most && b.lines[0].line == "299")
    }
    @Test func aDamagedFileIsKept() throws {
        defer { done() }
        try folder.write(Data("nonsense".utf8), to: "calc.json")
        let b = CalcBook(folder: folder)
        #expect(b.problem?.contains("damaged") == true && b.lines.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.url.path).contains { $0.contains("damaged") })
    }
    @Test func anUnreadableFileIsNotOverwritten() throws {
        defer { done() }
        try FileManager.default.createDirectory(at: folder.file("calc.json"), withIntermediateDirectories: true)
        let b = CalcBook(folder: folder)
        #expect(b.problem?.contains("not") == true)
        b.add("1", try Calculator.answer("1")); b.flush()
        var isFolder: ObjCBool = false
        #expect(FileManager.default.fileExists(atPath: folder.file("calc.json").path, isDirectory: &isFolder) && isFolder.boolValue)
    }
    @Test func anOlderFileKeepsDefaults() throws {
        defer { done() }
        try folder.write(Data(#"{"cable":{"length":"9 m"}}"#.utf8), to: "calc.json")
        let b = CalcBook(folder: folder)
        #expect(b.cable.length == "9 m" && b.cable.voltage == "230 V" && b.problem == nil)
    }
}
