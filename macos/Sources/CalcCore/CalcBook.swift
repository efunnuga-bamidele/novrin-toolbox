import Foundation
import NovrinKit
import Observation

/// A line that was worked out.
public struct PastLine: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public let line, answer, copy: String
    public let note: String?
    public init(line: String, _ a: Answer) { self.line = line; answer = a.text; copy = a.copy; note = a.note }
}

/// Everything Calc keeps, saved on this Mac only.
@MainActor @Observable public final class CalcBook {
    struct Saved: Codable, Sendable {
        var lines: [PastLine] = []
        var cable = CableForm()
        var loads = LoadForm()
        init() {}
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            lines = try c.decodeIfPresent([PastLine].self, forKey: .lines) ?? []
            cable = try c.decodeIfPresent(CableForm.self, forKey: .cable) ?? cable
            loads = try c.decodeIfPresent(LoadForm.self, forKey: .loads) ?? loads
        }
    }

    public static let most = 200
    /// Newest first.
    public private(set) var lines: [PastLine] = []
    public var cable = CableForm() { didSet { if cable != oldValue { changed() } } }
    public var loads = LoadForm() { didSet { if loads != oldValue { changed() } } }
    /// Something the user should know.
    public var problem: String?

    @ObservationIgnored private let store: JSONStore<Saved>
    @ObservationIgnored private var maySave = true
    @ObservationIgnored private var waiting: Timer?

    public init(folder: AppFolder) {
        store = JSONStore(folder: folder, name: "calc.json")
        do {
            switch try store.load() {
            case .value(let s): lines = s.lines; cable = s.cable; loads = s.loads
            case .missing: break
            case .damaged(let kept): problem = "What Calc had saved was damaged. It starts new; the old file is kept as \(kept.lastPathComponent)."
            }
        } catch {
            maySave = false
            problem = "What Calc had saved could not be read, so nothing new is saved. \(error.localizedDescription)"
        }
        cable.fixSize()
        waiting?.invalidate()                              // reading is not a change
        waiting = nil
    }

    public func add(_ line: String, _ answer: Answer) {
        let line = line.trimmingCharacters(in: .whitespacesAndNewlines)
        lines.removeAll { $0.line == line }
        lines.insert(PastLine(line: line, answer), at: 0)
        if lines.count > Self.most { lines.removeLast(lines.count - Self.most) }
        changed()
    }
    public func delete(_ id: UUID) { lines.removeAll { $0.id == id }; changed() }
    public func clear() { lines = []; changed() }

    private func changed() {
        waiting?.invalidate()
        waiting = .scheduledTimer(withTimeInterval: 0.6, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.save() } }
    }
    /// Writes what is still waiting to be saved.
    public func flush() { if waiting != nil { save() } }

    private func save() {
        waiting?.invalidate()
        waiting = nil
        guard maySave else { return }
        var s = Saved()
        (s.lines, s.cable, s.loads) = (lines, cable, loads)
        do { try store.save(s) } catch { problem = "Calc could not save: \(error.localizedDescription)" }
    }
}
