import AppKit
import Observation

/// Which app was in front, and until when: a copy is noticed a moment after it happens, and the user may have switched away.
public struct FrontApps: Sendable {
    public private(set) var current: ClipItem.Source?
    private var left: [(app: ClipItem.Source?, at: Date)] = []
    /// Longer than the time between two looks at the clipboard.
    static let memory: TimeInterval = 1.5

    public init(current: ClipItem.Source?) { self.current = current }

    public mutating func switched(to app: ClipItem.Source?, at date: Date) {
        guard app != current else { return }
        left.removeAll { date.timeIntervalSince($0.at) >= Self.memory }
        left.append((current, date))
        current = app
    }

    /// True when the copy may have come from an excluded app.
    public func mayBeFrom(_ excluded: [ClipSettings.App], at date: Date) -> Bool {
        let ids = Set(excluded.map(\.id))
        if let current, ids.contains(current.id) { return true }
        return left.contains { $0.app.map { ids.contains($0.id) } == true && date.timeIntervalSince($0.at) < Self.memory }
    }
}

/// Looks for new copies. macOS has no notification for this, so it compares a counter a few times a second.
@MainActor @Observable public final class ClipMonitor {
    public enum Access: Equatable { case allowed, asks, denied }
    /// Whether macOS lets this app read what other apps copy.
    public private(set) var access = Access.allowed

    @ObservationIgnored private let history: ClipHistory
    @ObservationIgnored private let board: NSPasteboard
    @ObservationIgnored private var lastCount: Int
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var observer: NSObjectProtocol?
    @ObservationIgnored public var front: FrontApps

    /// What is on the clipboard now is not recorded; recording starts with the next copy.
    public init(history: ClipHistory, board: NSPasteboard = .general) {
        self.history = history
        self.board = board
        lastCount = board.changeCount
        front = FrontApps(current: Self.source(NSWorkspace.shared.frontmostApplication))
        updateAccess()
        history.resumed = { [weak self] in self?.ignoreCurrent() }
    }

    public func start() {
        guard timer == nil else { return }
        lastCount = board.changeCount
        let timer = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        observer = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let source = Self.source(app)
            MainActor.assumeIsolated { self?.front.switched(to: source, at: Date()) }
        }
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
        if let observer { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        observer = nil
    }

    nonisolated static func source(_ app: NSRunningApplication?) -> ClipItem.Source? {
        guard let app, let id = app.bundleIdentifier else { return nil }
        return .init(id: id, name: app.localizedName ?? id)
    }

    /// Records the clipboard if it changed since the last look.
    public func look(at date: Date = Date()) {
        guard board.changeCount != lastCount else { return }
        // Some apps empty the clipboard first and fill it a moment later, without changing the counter again
        if !history.settings.paused, board.types?.isEmpty != false { return }
        lastCount = board.changeCount
        updateAccess()
        // Copies made while paused are never recorded, not even after resuming.
        guard !history.settings.paused, access != .denied, !front.mayBeFrom(history.settings.excluded, at: date) else { return }
        if case .captured(let captured) = Clipboard.read(board), board.changeCount == lastCount { history.add(captured, from: front.current) }
    }

    /// Call after Clip itself writes to the clipboard, so its own writes are not recorded as copies.
    public func ignoreCurrent() { lastCount = board.changeCount }

    public func updateAccess() {
        guard #available(macOS 15.4, *) else { return }
        let now: Access = switch board.accessBehavior {
        case .alwaysDeny: .denied
        case .ask: .asks
        default: .allowed
        }
        if now != access { access = now }
    }
}
