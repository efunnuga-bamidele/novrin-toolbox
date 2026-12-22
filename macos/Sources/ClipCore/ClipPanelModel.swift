import Foundation
import Observation

/// What the quick panel shows. The list is taken when the panel opens and stays still while the user chooses, so a
/// copy arriving in the meantime cannot move another item under the selection.
@MainActor @Observable public final class ClipPanelModel {
    public var query = "" { didSet { if query != oldValue { refresh(); selection = 0; message = nil } } }
    public private(set) var results: [ClipItem] = []
    public private(set) var selection = 0
    public var message: String?
    /// Changes each time the panel opens, which puts the cursor back in the search field.
    public private(set) var opened = 0
    @ObservationIgnored private let history: ClipHistory

    public init(history: ClipHistory) { self.history = history }

    public var selected: ClipItem? { results.indices.contains(selection) ? results[selection] : nil }
    public var isEmpty: Bool { history.items.isEmpty }
    public func image(_ item: ClipItem) -> URL? { history.imageURL(of: item) }

    private func refresh() { results = history.find(query) }

    public func reset() { query = ""; refresh(); selection = 0; message = nil; opened += 1 }
    public func move(_ by: Int) { selection = min(max(selection + by, 0), max(results.count - 1, 0)) }
    public func pinSelected() {
        guard let item = selected else { return }
        history.setPinned(!item.pinned, item.id)
        refresh()
        selection = results.firstIndex { $0.id == item.id } ?? 0          // it moved; keep it selected
    }
    public func deleteSelected() {
        guard let item = selected else { return }
        history.delete(item.id)
        refresh()
        move(0)
    }
}
