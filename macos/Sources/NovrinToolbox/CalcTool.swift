import AppKit
import CalcCore
import NovrinKit
import Observation

/// Calc as a whole: what it keeps, and what is open now.
@MainActor @Observable final class CalcTool {
    enum Tool: String, CaseIterable { case calculator, drop, size, loads }

    let book: CalcBook
    var tool = Tool.calculator
    var input = ""
    /// Shown for a moment, such as "Copied".
    var message: String?
    @ObservationIgnored private let board: NSPasteboard

    init(folder: AppFolder, board: NSPasteboard) {
        book = CalcBook(folder: folder)
        self.board = board
    }

    enum Outcome { case nothing, answer(Answer), wrong(String) }
    var outcome: Outcome {
        guard !input.allSatisfy(\.isWhitespace) else { return .nothing }
        do { return .answer(try Calculator.answer(input)) } catch { return .wrong(error.localizedDescription) }
    }

    /// Return: the line goes to the history.
    func enter() {
        guard case .answer(let a) = outcome else { return }
        book.add(input, a)
        input = ""
    }

    func copy(_ text: String) {
        board.clearContents()
        message = board.setString(text, forType: .string) ? "Copied" : "macOS did not take the copy"
    }
    func stop() { book.flush() }
}
