import Foundation
import Observation

/// Handles the `smartinbox://` URL scheme and in-app navigation.
///
///   smartinbox://add?title=…&body=…&source=gmail&sender=…&handle=…&account=…
///                    &id=<external id>&thread=…&url=…&reply=<shortcut>&actions=Label=Shortcut|…
///                    [&open=1]
///   smartinbox://callback?entry=…&item=…&outcome=success|error|cancel   (from Shortcuts)
///   smartinbox://item/<uuid>
///   smartinbox://open
@Observable
@MainActor
final class AppRouter {
    var path: [UUID] = []
    var toast: String?

    func handle(_ url: URL) {
        guard url.scheme == "smartinbox" else { return }
        let query = Self.queryDictionary(url)
        switch url.host() {
        case "add":
            let draft = Self.draft(from: query)
            let (item, created) = InboxStore.shared.upsert(draft)
            show(created ? "Added · \(item.title)" : "Updated · \(item.title)")
            if query["open"] == "1" { path = [item.id] }
        case "callback":
            if let message = ShortcutDispatcher.handleCallback(query) { show(message) }
        case "item":
            if let id = UUID(uuidString: url.lastPathComponent) { path = [id] }
        default:
            path = []
        }
    }

    func show(_ message: String) {
        toast = message
        Task {
            try? await Task.sleep(for: .seconds(3))
            if toast == message { toast = nil }
        }
    }

    static func draft(from q: [String: String]) -> ItemDraft {
        ItemDraft(
            sourceID: q["source"] ?? "shortcut",
            title: q["title"] ?? q["subject"] ?? "",
            body: q["body"] ?? "",
            account: q["account"],
            sender: q["sender"],
            senderHandle: q["handle"],
            receivedAt: q["date"].flatMap { ISO8601DateFormatter().date(from: $0) },
            externalID: q["id"],
            threadID: q["thread"],
            originalURL: q["url"],
            replyShortcut: q["reply"],
            extraActions: (q["actions"] ?? "").split(separator: "|").compactMap { ActionBinding(spec: String($0)) }
        )
    }

    static func queryDictionary(_ url: URL) -> [String: String] {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return Dictionary(items.compactMap { i in i.value.map { (i.name, $0) } }, uniquingKeysWith: { _, last in last })
    }
}
