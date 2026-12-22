import Foundation
import NovrinKit

public struct ClipSettings: Codable, Equatable, Sendable {
    public struct App: Codable, Equatable, Hashable, Identifiable, Sendable {
        public var id, name: String
        public init(id: String, name: String) { self.id = id; self.name = name }
    }

    public var paused = false
    public var limit = 500
    /// 0 keeps items until the limit is reached.
    public var keepDays = 30
    /// Paste into the app you came from, rather than only copying.
    public var pasteDirectly = true
    public var shortcut = KeyCombo(keyCode: 9, command: true, control: true)
    /// Nothing copied in these apps is kept.
    public var excluded = ClipSettings.passwordManagers

    public static let limits = [100, 500, 1000, 2000]
    public static let days = [1, 7, 30, 90, 0]

    /// Password managers mark what they copy as private, which is always respected; this list is a second guard.
    public static let passwordManagers = [
        App(id: "com.apple.Passwords", name: "Passwords"), App(id: "com.apple.keychainaccess", name: "Keychain Access"),
        App(id: "com.1password.1password", name: "1Password"), App(id: "com.agilebits.onepassword7", name: "1Password 7"),
        App(id: "com.bitwarden.desktop", name: "Bitwarden"), App(id: "org.keepassxc.keepassxc", name: "KeePassXC"),
    ]

    public init() {}

    /// What stands in for settings that could not be read. It records nothing, because the list of excluded apps
    /// is lost, and keeps as much as possible, because the real limits are not known.
    static var unknown: ClipSettings {
        var s = ClipSettings()
        s.paused = true
        s.keepDays = 0
        s.limit = limits.max()!
        return s
    }

    /// A setting that a file from an older version lacks keeps its default.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        paused = try c.decodeIfPresent(Bool.self, forKey: .paused) ?? paused
        limit = max(1, try c.decodeIfPresent(Int.self, forKey: .limit) ?? limit)
        keepDays = max(0, try c.decodeIfPresent(Int.self, forKey: .keepDays) ?? keepDays)
        pasteDirectly = try c.decodeIfPresent(Bool.self, forKey: .pasteDirectly) ?? pasteDirectly
        shortcut = try c.decodeIfPresent(KeyCombo.self, forKey: .shortcut) ?? shortcut
        excluded = try c.decodeIfPresent([App].self, forKey: .excluded) ?? excluded
    }
}
