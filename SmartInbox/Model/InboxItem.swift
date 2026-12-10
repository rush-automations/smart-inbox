import Foundation
import SwiftData

enum ItemStatus: String, Codable, CaseIterable {
    case open, snoozed, done
}

enum DispatchState: String, Codable {
    case pending, sent, failed, cancelled
}

/// One outbound dispatch (a reply, a done-hook, or a custom action) that Smart Inbox
/// handed to a Shortcut. State is updated when Shortcuts calls back via x-callback-url.
struct OutboundEntry: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var action: String
    var shortcut: String
    var text: String?
    var createdAt: Date = .now
    var state: DispatchState = .pending
    var detail: String?
}

/// An action an item can trigger: a label shown in the UI and the Shortcut it runs.
struct ActionBinding: Codable, Hashable, Identifiable {
    var label: String
    var shortcut: String
    var systemImage: String = "bolt"

    var id: String { label + "→" + shortcut }

    /// Parses "Label=Shortcut Name" or just "Shortcut Name".
    init?(spec: String) {
        let trimmed = spec.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let eq = trimmed.firstIndex(of: "=") {
            let label = trimmed[..<eq].trimmingCharacters(in: .whitespaces)
            let shortcut = trimmed[trimmed.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            guard !shortcut.isEmpty else { return nil }
            self.label = label.isEmpty ? shortcut : label
            self.shortcut = shortcut
        } else {
            self.label = trimmed
            self.shortcut = trimmed
        }
    }

    init(label: String, shortcut: String, systemImage: String = "bolt") {
        self.label = label
        self.shortcut = shortcut
        self.systemImage = systemImage
    }

    var spec: String { label == shortcut ? shortcut : "\(label)=\(shortcut)" }
}

@Model
final class InboxItem {
    @Attribute(.unique) var id: UUID
    /// Source profile id, e.g. "gmail", "outlook", "messages", or any custom string.
    var sourceID: String
    /// Which account within the source (e.g. "me@gmail.com"), used for display and routing.
    var account: String?
    var sender: String?
    /// Address the reply goes to: an email address or phone number/iMessage handle.
    var senderHandle: String?
    var title: String
    var body: String
    var receivedAt: Date
    var createdAt: Date
    /// Stable id from the origin system; (sourceID, externalID) dedupes re-ingestion.
    var externalID: String?
    var threadID: String?
    var originalURL: String?
    /// Per-item override of the source profile's reply Shortcut.
    var replyShortcutOverride: String?
    /// Newline-separated ActionBinding specs attached by the inbound Shortcut.
    var extraActionsRaw: String?
    var statusRaw: String
    var snoozedUntil: Date?
    var completedAt: Date?
    var isRead: Bool
    var outboundData: Data?

    init(
        sourceID: String,
        title: String,
        body: String = "",
        account: String? = nil,
        sender: String? = nil,
        senderHandle: String? = nil,
        receivedAt: Date = .now,
        externalID: String? = nil,
        threadID: String? = nil,
        originalURL: String? = nil
    ) {
        self.id = UUID()
        self.sourceID = sourceID
        self.title = title
        self.body = body
        self.account = account
        self.sender = sender
        self.senderHandle = senderHandle
        self.receivedAt = receivedAt
        self.createdAt = .now
        self.externalID = externalID
        self.threadID = threadID
        self.originalURL = originalURL
        self.statusRaw = ItemStatus.open.rawValue
        self.isRead = false
    }

    var status: ItemStatus {
        get { ItemStatus(rawValue: statusRaw) ?? .open }
        set { statusRaw = newValue.rawValue }
    }

    /// Snoozed items whose time has passed count as open again.
    func effectiveStatus(at now: Date = .now) -> ItemStatus {
        if status == .snoozed, let until = snoozedUntil, until <= now { return .open }
        return status
    }

    var extraActions: [ActionBinding] {
        get { (extraActionsRaw ?? "").split(separator: "\n").compactMap { ActionBinding(spec: String($0)) } }
        set { extraActionsRaw = newValue.isEmpty ? nil : newValue.map(\.spec).joined(separator: "\n") }
    }

    var outbound: [OutboundEntry] {
        get {
            guard let outboundData else { return [] }
            return (try? JSONDecoder().decode([OutboundEntry].self, from: outboundData)) ?? []
        }
        set { outboundData = try? JSONEncoder().encode(newValue) }
    }

    var lastOutbound: OutboundEntry? { outbound.last }

    /// "Jane Doe <jane@x.com>" → "Jane Doe".
    var senderDisplayName: String? {
        guard let sender = sender?.nilIfBlank else { return nil }
        if let lt = sender.firstIndex(of: "<"), let name = String(sender[..<lt]).trimmingCharacters(in: .whitespaces.union(.init(charactersIn: "\""))).nilIfBlank {
            return name
        }
        return sender
    }

    /// Where a reply should be addressed.
    var replyRecipient: String? { senderHandle?.nilIfBlank ?? sender?.nilIfBlank }

    var replySubject: String {
        let lower = title.lowercased()
        return (lower.hasPrefix("re:") || lower.hasPrefix("re ")) ? title : "Re: \(title)"
    }

    func markDone() {
        status = .done
        completedAt = .now
        snoozedUntil = nil
    }

    func snooze(until date: Date) {
        status = .snoozed
        snoozedUntil = date
    }

    func reopen() {
        status = .open
        snoozedUntil = nil
        completedAt = nil
    }
}

extension String {
    var nilIfBlank: String? {
        let t = trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}
