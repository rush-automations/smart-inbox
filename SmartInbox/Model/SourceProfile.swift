import SwiftUI

/// Opinionated per-source configuration: how items from a source look, which Shortcut
/// sends a reply back through the original channel, and which extra actions it offers.
struct SourceProfile: Codable, Hashable, Identifiable {
    enum ReplyKind: String, Codable, CaseIterable {
        case email, message, none
    }

    var id: String
    var name: String
    var systemImage: String
    var tint: String
    var replyKind: ReplyKind
    /// Shortcut run when the user sends a reply. nil = replies disabled for this source.
    var replyShortcut: String?
    /// Optional Shortcut run when an item is marked done (e.g. archive, mark read, log).
    var doneShortcut: String?
    /// Source-specific actions, in addition to the global actions.
    var actions: [ActionBinding]
    /// URL used for "Open Original" when the item has no URL of its own. `{handle}` is substituted.
    var openURLTemplate: String?
    /// nil/true (default): Send runs `replyShortcut` with everything pre-filled.
    /// false: Send opens a native Mail/Messages draft instead.
    var silentReplyViaShortcut: Bool? = nil
    /// The user's address on this source (set during setup); fills in items' Account and the reply's From.
    var accountAddress: String? = nil

    var usesShortcutForReplies: Bool { silentReplyViaShortcut != false && replyShortcut?.nilIfBlank != nil }

    var color: Color {
        switch tint {
        case "red": .red
        case "blue": .blue
        case "green": .green
        case "orange": .orange
        case "purple": .purple
        case "teal": .teal
        case "indigo": .indigo
        case "pink": .pink
        case "yellow": .yellow
        default: .gray
        }
    }

    static let tints = ["red", "orange", "yellow", "green", "teal", "blue", "indigo", "purple", "pink", "gray"]
}

enum SourceCatalog {
    /// One send shortcut for every email source; it reads `account` from the payload to pick the From address.
    static let replyViaMail = "SI · Reply via Mail"
    static let replyViaMessages = "SI · Reply via Messages"
    static let addToReminders = "SI · Add to Reminders"
    static let blockTime = "SI · Block Time"

    static let builtins: [SourceProfile] = [
        SourceProfile(
            id: "mail", name: "Mail", systemImage: "envelope.fill", tint: "blue",
            replyKind: .email, replyShortcut: replyViaMail, doneShortcut: nil,
            actions: [], openURLTemplate: "message://"
        ),
        SourceProfile(
            id: "gmail", name: "Gmail", systemImage: "envelope.fill", tint: "red",
            replyKind: .email, replyShortcut: replyViaMail, doneShortcut: nil,
            actions: [], openURLTemplate: "googlegmail://"
        ),
        SourceProfile(
            id: "outlook", name: "Outlook", systemImage: "envelope.badge.fill", tint: "blue",
            replyKind: .email, replyShortcut: replyViaMail, doneShortcut: nil,
            actions: [], openURLTemplate: "ms-outlook://"
        ),
        SourceProfile(
            id: "icloud", name: "iCloud Mail", systemImage: "icloud.fill", tint: "teal",
            replyKind: .email, replyShortcut: replyViaMail, doneShortcut: nil,
            actions: [], openURLTemplate: "message://"
        ),
        SourceProfile(
            id: "messages", name: "Messages", systemImage: "message.fill", tint: "green",
            replyKind: .message, replyShortcut: replyViaMessages, doneShortcut: nil,
            actions: [], openURLTemplate: "sms:{handle}"
        ),
        SourceProfile(
            id: "calendar", name: "Calendar", systemImage: "calendar", tint: "orange",
            replyKind: .none, replyShortcut: nil, doneShortcut: nil,
            actions: [], openURLTemplate: "calshow://"
        ),
        SourceProfile(
            id: "reminders", name: "Reminders", systemImage: "checklist", tint: "yellow",
            replyKind: .none, replyShortcut: nil, doneShortcut: nil,
            actions: [], openURLTemplate: "x-apple-reminderkit://"
        ),
        SourceProfile(
            id: "shortcut", name: "Shortcut", systemImage: "square.stack.3d.up.fill", tint: "indigo",
            replyKind: .none, replyShortcut: nil, doneShortcut: nil,
            actions: [], openURLTemplate: nil
        ),
    ]

    static let defaultGlobalActions: [ActionBinding] = [
        ActionBinding(label: "Remind Me", shortcut: addToReminders, systemImage: "checklist"),
        ActionBinding(label: "Block Time", shortcut: blockTime, systemImage: "calendar.badge.plus"),
    ]

    static func builtin(_ id: String) -> SourceProfile? { builtins.first { $0.id == id } }

    /// Profile for a source id nobody configured yet: a neutral, reply-less profile.
    static func generic(_ id: String) -> SourceProfile {
        SourceProfile(
            id: id, name: id.prefix(1).uppercased() + id.dropFirst(), systemImage: "tray.fill", tint: "gray",
            replyKind: .none, replyShortcut: nil, doneShortcut: nil, actions: [], openURLTemplate: nil
        )
    }

    /// Normalises user/shortcut-supplied source names ("Gmail", " GMAIL ") to ids.
    static func normalize(_ raw: String?) -> String {
        let s = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if s.isEmpty { return "shortcut" }
        if let match = builtins.first(where: { $0.id == s || $0.name.lowercased() == s }) { return match.id }
        switch s {
        case "imessage", "sms", "message": return "messages"
        case "exchange", "work", "office365", "o365": return "outlook"
        case "google", "googlemail": return "gmail"
        case "email", "e-mail", "apple mail": return "mail"
        default: return s.replacingOccurrences(of: " ", with: "-")
        }
    }
}
