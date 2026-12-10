import Foundation
import UIKit

/// Outbound half of the two-way bridge.
///
/// Every outbound action runs a *named* Shortcut through Shortcuts' x-callback-url API and
/// hands it a flat JSON dictionary (see `payload`). The Shortcut does the real work, e.g.
/// Send Email from the original account, and Shortcuts then opens
/// `smartinbox://callback?...` so the item records whether the dispatch succeeded.
@MainActor
enum ShortcutDispatcher {
    enum DispatchError: LocalizedError {
        case noShortcut
        case couldNotOpenShortcuts

        var errorDescription: String? {
            switch self {
            case .noShortcut: "No Shortcut is configured for this action."
            case .couldNotOpenShortcuts: "Couldn't open the Shortcuts app."
            }
        }
    }

    static let payloadVersion = 1
    /// Bodies are truncated in the payload so the URL stays a reasonable size.
    static let maxBodyInPayload = 4000

    /// Flat keys so a Shortcut can read them with a single "Get Dictionary Value".
    static func payload(action: String, shortcut: String, entryID: UUID, item: InboxItem, text: String?) -> [String: String] {
        var p: [String: String] = [
            "v": String(payloadVersion),
            "action": action,
            "shortcut": shortcut,
            "entry_id": entryID.uuidString,
            "item_id": item.id.uuidString,
            "source": item.sourceID,
            "title": item.title,
            "body": String(item.body.prefix(maxBodyInPayload)),
            "received_at": ISO8601DateFormatter().string(from: item.receivedAt),
            "subject": item.replySubject,
            "callback_url": callbackURL(entry: entryID, item: item.id, outcome: "success").absoluteString,
        ]
        p["text"] = text
        p["to"] = item.replyRecipient
        p["account"] = item.account
        p["sender"] = item.sender
        p["sender_handle"] = item.senderHandle
        p["external_id"] = item.externalID
        p["thread_id"] = item.threadID
        p["original_url"] = item.originalURL
        if let text, item.replyRecipient != nil {
            p["quoted_body"] = quotedReply(text: text, item: item)
        }
        return p
    }

    /// Reply text followed by a conventional quote of the original message.
    static func quotedReply(text: String, item: InboxItem) -> String {
        let when = item.receivedAt.formatted(date: .abbreviated, time: .shortened)
        let who = item.sender ?? item.senderHandle ?? "them"
        let quoted = item.body.prefix(maxBodyInPayload).split(separator: "\n", omittingEmptySubsequences: false)
            .map { "> " + $0 }.joined(separator: "\n")
        return "\(text)\n\nOn \(when), \(who) wrote:\n\(quoted)"
    }

    /// Runs `shortcut` for `item`, recording a pending outbound entry first.
    @discardableResult
    static func run(shortcut: String?, action: String, item: InboxItem, text: String? = nil) throws -> OutboundEntry {
        guard let shortcut = shortcut?.nilIfBlank else { throw DispatchError.noShortcut }
        let entry = OutboundEntry(action: action, shortcut: shortcut, text: text)
        let json = payload(action: action, shortcut: shortcut, entryID: entry.id, item: item, text: text)
        let url = runURL(shortcut: shortcut, inputText: encodeJSON(json), entry: entry.id, item: item.id)

        item.outbound.append(entry)
        InboxStore.shared.save()

        UIApplication.shared.open(url) { opened in
            guard !opened else { return }
            Task { @MainActor in
                update(entry: entry.id, item: item.id, state: .failed, detail: DispatchError.couldNotOpenShortcuts.localizedDescription)
            }
        }
        return entry
    }

    /// Records a reply sent natively (Mail / Messages compose sheet) in the item's history.
    static func recordNative(channel: String, item: InboxItem, text: String, state: DispatchState, detail: String?) {
        guard state != .cancelled || detail != nil else { return } // plain cancel: nothing happened
        item.outbound.append(OutboundEntry(action: "reply", shortcut: channel, text: text, state: state, detail: detail))
        if state == .sent, ProfileStore.shared.markDoneAfterReply { item.markDone() }
        InboxStore.shared.save()
    }

    /// Handles `smartinbox://callback?entry=…&item=…&outcome=success|error|cancel`.
    /// Returns a short human-readable status for a toast.
    @discardableResult
    static func handleCallback(_ query: [String: String]) -> String? {
        guard let entryID = query["entry"].flatMap(UUID.init(uuidString:)),
              let itemID = query["item"].flatMap(UUID.init(uuidString:)) else { return nil }
        let state: DispatchState
        switch query["outcome"] {
        case "success": state = .sent
        case "cancel": state = .cancelled
        default: state = .failed
        }
        let detail = query["errorMessage"] ?? query["result"]
        guard let entry = update(entry: entryID, item: itemID, state: state, detail: detail),
              let item = InboxStore.shared.item(id: itemID) else { return nil }

        if state == .sent, entry.action == "reply", ProfileStore.shared.markDoneAfterReply {
            item.markDone()
            InboxStore.shared.save()
        }
        switch state {
        case .sent: return "\(entry.action == "reply" ? "Reply sent" : entry.action) · \(entry.shortcut)"
        case .cancelled: return "Cancelled · \(entry.shortcut)"
        case .failed: return "Failed · \(entry.shortcut)\(detail.map { ": \($0)" } ?? "")"
        case .pending: return nil
        }
    }

    @discardableResult
    private static func update(entry entryID: UUID, item itemID: UUID, state: DispatchState, detail: String?) -> OutboundEntry? {
        guard let item = InboxStore.shared.item(id: itemID) else { return nil }
        var entries = item.outbound
        guard let idx = entries.firstIndex(where: { $0.id == entryID }) else { return nil }
        entries[idx].state = state
        entries[idx].detail = detail?.nilIfBlank
        item.outbound = entries
        InboxStore.shared.save()
        return entries[idx]
    }

    // MARK: - URL building

    static func runURL(shortcut: String, inputText: String, entry: UUID, item: UUID) -> URL {
        let params: [(String, String)] = [
            ("name", shortcut),
            ("input", "text"),
            ("text", inputText),
            ("x-success", callbackURL(entry: entry, item: item, outcome: "success").absoluteString),
            ("x-error", callbackURL(entry: entry, item: item, outcome: "error").absoluteString),
            ("x-cancel", callbackURL(entry: entry, item: item, outcome: "cancel").absoluteString),
        ]
        return URL(string: "shortcuts://x-callback-url/run-shortcut?" + encodeQuery(params))!
    }

    static func runURL(shortcut: String) -> URL {
        URL(string: "shortcuts://run-shortcut?" + encodeQuery([("name", shortcut)]))!
    }

    static func callbackURL(entry: UUID, item: UUID, outcome: String) -> URL {
        URL(string: "smartinbox://callback?" + encodeQuery([
            ("entry", entry.uuidString), ("item", item.uuidString), ("outcome", outcome),
        ]))!
    }

    /// Strict percent-encoding: only unreserved characters survive, so nested URLs,
    /// `+`, `&` and `=` inside values are all safe.
    static func encodeQuery(_ params: [(String, String)]) -> String {
        params.map { "\(percentEncode($0.0))=\(percentEncode($0.1))" }.joined(separator: "&")
    }

    static func percentEncode(_ s: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }

    static func encodeJSON(_ dict: [String: String]) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: dict, options: [.sortedKeys])) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self)
    }

    // MARK: - Open original

    static func openOriginalURL(for item: InboxItem, profile: SourceProfile) -> URL? {
        if let raw = item.originalURL?.nilIfBlank, let url = URL(string: raw) { return url }
        guard let template = profile.openURLTemplate?.nilIfBlank else { return nil }
        let handle = (item.senderHandle ?? "").addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ""
        return URL(string: template.replacingOccurrences(of: "{handle}", with: handle))
    }
}
