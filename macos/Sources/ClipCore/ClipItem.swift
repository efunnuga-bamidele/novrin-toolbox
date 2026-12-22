import CryptoKit
import Foundation

public enum ClipKind: String, Codable, CaseIterable, Sendable { case text, link, image, files }

/// One thing that was copied.
public struct ClipItem: Codable, Identifiable, Equatable, Sendable {
    public struct Source: Codable, Equatable, Sendable {
        public var id, name: String
        public init(id: String, name: String) { self.id = id; self.name = name }
    }

    public let id: UUID
    public let kind: ClipKind
    /// The text or link; for an image its size; for files their names.
    public let text: String
    /// Full paths, for files only.
    public let files: [String]
    /// The PNG of an image, or the formatting (RTF) of a text, stored beside the history under this name.
    public let blob: String?
    public let bytes: Int
    let digest: String
    public var source: Source?
    public var copiedAt: Date
    public var pinned: Bool
}

/// What was read from the clipboard, before it is kept.
public struct Captured: Equatable, Sendable {
    public let kind: ClipKind
    public let text: String
    public let files: [String]
    public let data: Data?

    public init(kind: ClipKind, text: String, files: [String] = [], data: Data? = nil) {
        self.kind = kind
        self.text = text
        self.files = files
        self.data = data
    }

    var bytes: Int { text.utf8.count + (data?.count ?? 0) }

    /// Two copies of the same content share it. Formatting does not count.
    var digest: String {
        var hash = SHA256()
        hash.update(data: Data(kind.rawValue.utf8))
        if kind == .image, let data { hash.update(data: data) } else { hash.update(data: Data((files.isEmpty ? [text] : files).joined(separator: "\0").utf8)) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
