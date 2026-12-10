import Foundation
import SwiftData

/// Everything an inbound source can tell us about a new item.
struct ItemDraft {
    var sourceID: String
    var title: String
    var body: String = ""
    var account: String?
    var sender: String?
    var senderHandle: String?
    var receivedAt: Date?
    var externalID: String?
    var threadID: String?
    var originalURL: String?
    var replyShortcut: String?
    var extraActions: [ActionBinding] = []
}

/// Single shared SwiftData container, used by both the UI and App Intents
/// (intents run in the app process, so they see the same store).
@MainActor
final class InboxStore {
    static let shared = InboxStore()

    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    private init() {
        do {
            container = try ModelContainer(for: InboxItem.self)
        } catch {
            fatalError("Could not open Smart Inbox store: \(error)")
        }
    }

    /// Inserts a new item, or updates the existing one with the same (source, externalID).
    /// Re-ingesting a known item refreshes its content but keeps its triage state.
    @discardableResult
    func upsert(_ draft: ItemDraft) -> (item: InboxItem, created: Bool) {
        let source = SourceCatalog.normalize(draft.sourceID)
        if let ext = draft.externalID?.nilIfBlank, let existing = find(source: source, externalID: ext) {
            apply(draft, to: existing)
            save()
            return (existing, false)
        }
        let item = InboxItem(
            sourceID: source,
            title: draft.title.nilIfBlank ?? "(untitled)",
            body: draft.body,
            receivedAt: draft.receivedAt ?? .now,
            externalID: draft.externalID?.nilIfBlank
        )
        apply(draft, to: item)
        context.insert(item)
        save()
        return (item, true)
    }

    private func apply(_ d: ItemDraft, to item: InboxItem) {
        if let t = d.title.nilIfBlank { item.title = t }
        if !d.body.isEmpty { item.body = d.body }
        if let v = d.account?.nilIfBlank { item.account = v }
        if let v = d.sender?.nilIfBlank { item.sender = v }
        if let v = d.senderHandle?.nilIfBlank { item.senderHandle = Self.cleanHandle(v) }
        if let v = d.receivedAt { item.receivedAt = v }
        if let v = d.threadID?.nilIfBlank { item.threadID = v }
        if let v = d.originalURL?.nilIfBlank { item.originalURL = v }
        if let v = d.replyShortcut?.nilIfBlank { item.replyShortcutOverride = v }
        if !d.extraActions.isEmpty { item.extraActions = d.extraActions }
        if item.account == nil, let address = ProfileStore.shared.profile(for: item.sourceID).accountAddress?.nilIfBlank {
            item.account = address
        }
        // If no explicit handle was given but the sender looks like an address, use it.
        if item.senderHandle == nil, let s = item.sender, let h = Self.extractAddress(s) {
            item.senderHandle = h
        }
    }

    func find(source: String, externalID: String) -> InboxItem? {
        let ext: String? = externalID
        var fd = FetchDescriptor<InboxItem>(predicate: #Predicate { $0.sourceID == source && $0.externalID == ext })
        fd.fetchLimit = 1
        return try? context.fetch(fd).first
    }

    func item(id: UUID) -> InboxItem? {
        var fd = FetchDescriptor<InboxItem>(predicate: #Predicate { $0.id == id })
        fd.fetchLimit = 1
        return try? context.fetch(fd).first
    }

    func items(status: ItemStatus?, source: String?, limit: Int) -> [InboxItem] {
        let fd = FetchDescriptor<InboxItem>(sortBy: [SortDescriptor(\.receivedAt, order: .reverse)])
        let all = (try? context.fetch(fd)) ?? []
        let now = Date.now
        let sourceID = source.map { SourceCatalog.normalize($0) }
        return Array(all.lazy
            .filter { status == nil || $0.effectiveStatus(at: now) == status }
            .filter { sourceID == nil || $0.sourceID == sourceID }
            .prefix(max(limit, 1)))
    }

    func search(_ text: String, limit: Int = 25) -> [InboxItem] {
        let q = text.lowercased()
        return items(status: nil, source: nil, limit: 1000).filter {
            $0.title.lowercased().contains(q) || $0.body.lowercased().contains(q)
                || ($0.sender?.lowercased().contains(q) ?? false)
        }.prefix(limit).map { $0 }
    }

    func save() {
        try? context.save()
    }

    // MARK: - Address helpers

    /// "Jane Doe <jane@x.com>" → "jane@x.com"; plain addresses / phone numbers pass through.
    static func extractAddress(_ s: String) -> String? {
        if let lt = s.firstIndex(of: "<"), let gt = s.lastIndex(of: ">"), lt < gt {
            return String(s[s.index(after: lt)..<gt]).nilIfBlank
        }
        let t = s.trimmingCharacters(in: .whitespaces)
        if t.contains("@"), !t.contains(" ") { return t }
        let digits = t.filter { "+0123456789".contains($0) }
        if digits.count >= 7, digits.count >= t.filter({ !$0.isWhitespace }).count - 4 { return t }
        return nil
    }

    static func cleanHandle(_ s: String) -> String { extractAddress(s) ?? s.trimmingCharacters(in: .whitespaces) }
}
