import Foundation
import NovrinKit
import Observation

/// Everything kept, newest first, saved on this Mac only.
@MainActor @Observable public final class ClipHistory {
    public private(set) var items: [ClipItem] = []
    public private(set) var settings = ClipSettings()
    /// Something the user should know, such as a history that could not be saved.
    public var problem: String?

    /// Called when recording resumes after a pause.
    @ObservationIgnored var resumed: (() -> Void)?
    /// Each item's text without case and accents, which makes searching fast.
    @ObservationIgnored private var folded: [UUID: Data] = [:]
    @ObservationIgnored private let folder: AppFolder
    @ObservationIgnored private let blobs: AppFolder
    @ObservationIgnored private let itemStore: JSONStore<[ClipItem]>
    @ObservationIgnored private let settingsStore: JSONStore<ClipSettings>
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let disk = DispatchQueue(label: "org.novrin.toolbox.clip")
    /// False when a file is there but could not be read: saving would then replace what it holds.
    @ObservationIgnored private var maySaveItems = true
    @ObservationIgnored private var maySaveSettings = true

    /// The most disk space unpinned items may take together.
    static let maxTotal = 500_000_000
    /// Text lives in the history file itself, which is written after every copy.
    static let maxTotalText = 20_000_000

    public init(folder: AppFolder, now: @escaping () -> Date = Date.init) {
        self.folder = folder
        self.now = now
        blobs = folder.folder("Data")
        itemStore = JSONStore(folder: folder, name: "history.json")
        settingsStore = JSONStore(folder: folder, name: "settings.json")
        load()
    }

    private func load() {
        do {
            try folder.create()
            var url = folder.url
            var values = URLResourceValues()
            values.isExcludedFromBackup = true            // copied text has no place in backups
            try url.setResourceValues(values)
        } catch { problem = "Clip's folder could not be prepared: \(error.localizedDescription)" }
        do {
            switch try settingsStore.load() {
            case .value(let saved): settings = saved
            case .missing: break
            case .damaged:
                settings = .unknown
                saveSettings()                            // or the next launch would find no file and record again
                problem = "Clip's settings were damaged and have been reset. Check the excluded apps, then resume."
            }
        } catch {
            maySaveSettings = false
            settings = .unknown
            problem = "Clip's settings could not be read, so Clip is paused. \(error.localizedDescription)"
        }
        do {
            switch try itemStore.load() {
            case .value(let saved): items = saved; removeStrayBlobs()
            case .missing: break
            case .damaged(let kept):
                // Its pictures go with it; left in place they would be cleared away as strays
                if FileManager.default.fileExists(atPath: blobs.url.path) {
                    try FileManager.default.moveItem(at: blobs.url, to: folder.file(kept.lastPathComponent + "-data"))
                }
                problem = "The clipboard history was damaged. A new one was started; the old file is kept as \(kept.lastPathComponent)."
            }
        } catch {
            maySaveItems = false
            problem = "The clipboard history could not be read, so new items are not saved. \(error.localizedDescription)"
        }
        prune()
        warm()
    }

    // MARK: Adding

    /// Keeps a copy. Something copied before moves to the top instead of appearing twice.
    public func add(_ captured: Captured, from source: ClipItem.Source?) {
        let digest = captured.digest
        if let i = items.firstIndex(where: { $0.digest == digest }) {
            var item = items.remove(at: i)
            item.copiedAt = now()
            if let source { item.source = source }
            items.insert(item, at: 0)
            save()
            return
        }
        let id = UUID()
        var blob: String?
        if let data = captured.data {
            let name = "\(id.uuidString).\(captured.kind == .image ? "png" : "rtf")"
            do {
                try blobs.write(data, to: name)
                blob = name
            } catch {
                problem = "A copied item could not be saved: \(error.localizedDescription)"
                if captured.kind == .image { return }     // without its picture there is nothing to keep
            }
        }
        items.insert(ClipItem(id: id, kind: captured.kind, text: captured.text, files: captured.files, blob: blob, bytes: captured.bytes,
                              digest: digest, source: source, copiedAt: now(), pinned: false), at: 0)
        trim()
        save()
        warm()
    }

    public func data(of item: ClipItem) -> Data? { item.blob.flatMap { try? Data(contentsOf: blobs.file($0)) } }
    public func imageURL(of item: ClipItem) -> URL? { item.kind == .image ? item.blob.map(blobs.file) : nil }

    // MARK: Finding

    /// Pinned items first, then the newest. Every word has to appear, in the content or the app's name; case and accents do not matter.
    public func find(_ query: String = "", kind: ClipKind? = nil, pinnedOnly: Bool = false) -> [ClipItem] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let folded = words.map(Self.fold)
        let found = items.filter { item in
            (kind == nil || item.kind == kind) && (!pinnedOnly || item.pinned) && zip(words, folded).allSatisfy { word, bytes in
                Self.contains(bytes, in: searchable(item)) || item.source?.name.range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            }
        }
        return found.filter(\.pinned) + found.filter { !$0.pinned }
    }

    private nonisolated static func fold(_ s: String) -> Data { Data(s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).utf8) }

    private nonisolated static func contains(_ word: Data, in text: Data) -> Bool {
        text.withUnsafeBytes { t in word.withUnsafeBytes { w in
            guard let a = t.baseAddress, let b = w.baseAddress else { return w.isEmpty }
            return memmem(a, t.count, b, w.count) != nil
        } }
    }

    private func searchable(_ item: ClipItem) -> Data {
        if let ready = folded[item.id] { return ready }
        let made = Self.fold(item.text)
        folded[item.id] = made
        return made
    }

    /// Prepares texts for searching in the background, so the first search does not wait for all of them.
    private func warm() {
        let new = items.filter { folded[$0.id] == nil }.map { ($0.id, $0.text) }
        guard !new.isEmpty else { return }
        Task.detached(priority: .utility) { [weak self] in
            let made = Dictionary(uniqueKeysWithValues: new.map { ($0.0, Self.fold($0.1)) })
            await self?.keep(made)
        }
    }

    private func keep(_ made: [UUID: Data]) {
        for id in items.map(\.id) where folded[id] == nil { folded[id] = made[id] }
    }

    // MARK: Changing

    public func setPinned(_ pinned: Bool, _ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].pinned = pinned
        if !pinned {
            // Its age and place start again, or unpinning something old would delete it on the spot
            var item = items.remove(at: i)
            item.copiedAt = now()
            items.insert(item, at: 0)
        }
        trim()
        save()
    }

    /// Moves an item that was used again to the top.
    public func touch(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        var item = items.remove(at: i)
        item.copiedAt = now()
        items.insert(item, at: 0)
        save()
    }

    public func delete(_ id: UUID) {
        remove { $0.id == id }
        save()
    }

    public func clear(includingPinned: Bool = false) {
        remove { includingPinned || !$0.pinned }
        save()
    }

    public func update(_ change: (inout ClipSettings) -> Void) {
        let wasPaused = settings.paused
        change(&settings)
        if wasPaused, !settings.paused { resumed?() }
        if trim() { save() }
        saveSettings()
    }

    private func saveSettings() {
        guard maySaveSettings else { return }
        let store = settingsStore, value = settings
        write { try store.save(value) }
    }

    /// Drops what is too old or over the limits. Pinned items always stay.
    public func prune() { if trim() { save() } }

    @discardableResult private func trim() -> Bool {
        let before = items.count
        if settings.keepDays > 0 {
            let oldest = now().addingTimeInterval(-Double(settings.keepDays) * 86400)
            remove { !$0.pinned && $0.copiedAt < oldest }
        }
        var count = 0, total = 0, text = 0
        remove { item in
            guard !item.pinned else { return false }
            count += 1
            total += item.bytes
            text += item.text.utf8.count
            return count > settings.limit || (count > 1 && (total > Self.maxTotal || text > Self.maxTotalText))
        }
        return items.count != before
    }

    private func remove(where gone: (ClipItem) -> Bool) {
        var kept: [ClipItem] = [], names: [URL] = []
        for item in items {
            guard gone(item) else { kept.append(item); continue }
            folded[item.id] = nil
            if let blob = item.blob { names.append(blobs.file(blob)) }
        }
        guard kept.count != items.count else { return }
        items = kept
        let doomed = names
        disk.async { for name in doomed { try? FileManager.default.removeItem(at: name) } }
    }

    /// Pictures whose item is gone, left behind if the app stopped between two writes.
    private func removeStrayBlobs() {
        let known = Set(items.compactMap(\.blob)), folder = blobs.url
        disk.async {
            for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where !known.contains(name) {
                try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
            }
        }
    }

    // MARK: Saving

    private func save() {
        guard maySaveItems else { return }
        let store = itemStore, value = items
        write { try store.save(value) }
    }

    /// Writes happen in order, away from the main thread, so copying never makes the Mac wait.
    private func write(_ work: @escaping @Sendable () throws -> Void) {
        disk.async { [weak self] in
            do { try work() } catch {
                let message = error.localizedDescription
                Task { @MainActor in self?.problem = "Clip could not save: \(message)" }
            }
        }
    }

    /// Waits until everything is on disk. Call it before quitting.
    public func flush() { disk.sync {} }
}
