import CryptoKit
import Foundation

/// A folder in Files (On My iPhone › Smart Notification Center › Inbox) that any shortcut can
/// save into with the built-in Save File / Append to Text File actions. Files are imported when
/// the app becomes active, then deleted.
///
/// Accepted contents:
/// - An email (.eml), or text with header lines, then a blank line, then the body:
///       Subject: Lunch Friday?
///       From: Alex <alex@example.com>
///       Source: gmail
///       (optional: Account, Handle, ID, Thread, URL, Date)
///
///       body…
/// - Plain text: the first line is the title, the rest is the body.
/// - JSON: an object or array of objects with title, body, source, sender, handle, account, id, url.
/// Several items can share one text file, separated by a line containing only `---`.
enum DropFolder {
    static var url: URL { URL.documentsDirectory.appendingPathComponent("Inbox", isDirectory: true) }

    static func prepare() {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let readme = URL.documentsDirectory.appendingPathComponent("About the Inbox folder.txt")
        if !FileManager.default.fileExists(atPath: readme.path) {
            try? """
            Anything saved into the Inbox folder shows up in Smart Notification Center.

            Text: first line is the title, the rest is the body.
            Or header lines, a blank line, then the body:
            Subject: …
            From: Name <address>
            Source: gmail

            Separate several items in one file with a line containing only ---
            """.write(to: readme, atomically: true, encoding: .utf8)
        }
    }

    /// Imports and deletes every file in the folder. Returns the number of new items.
    @MainActor
    @discardableResult
    static func importAll() -> Int {
        prepare()
        let files = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
        var created = 0
        for file in files where !file.lastPathComponent.hasPrefix(".") {
            guard let data = try? Data(contentsOf: file) else { continue }
            for draft in drafts(from: data, fileName: file.lastPathComponent) {
                if InboxStore.shared.upsert(draft).created { created += 1 }
            }
            try? FileManager.default.removeItem(at: file)
        }
        return created
    }

    static func drafts(from data: Data, fileName: String) -> [ItemDraft] {
        if let json = try? JSONSerialization.jsonObject(with: data) {
            let objects = (json as? [[String: Any]]) ?? ((json as? [String: Any]).map { [$0] } ?? [])
            return objects.compactMap(draft(fromJSON:))
        }
        if fileName.lowercased().hasSuffix(".eml"), let email = EmailParser.parse(data) {
            return [withStableID(email.draft(source: "email"))]
        }
        let text = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\r\n", with: "\n")
        return text.components(separatedBy: "\n---\n").compactMap(draft(fromText:))
    }

    static func draft(fromText chunk: String) -> ItemDraft? {
        let text = chunk.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let (headerBlock, body) = EmailParser.splitHeaders(text)
        let h = EmailParser.parseHeaders(headerBlock)
        let known = ["subject", "from", "source", "title", "sender"]
        guard h.keys.contains(where: known.contains) else {
            // Plain text: first line is the title.
            return withStableID(ItemDraft(sourceID: "shortcut", title: EmailParser.firstLine(text) ?? text, body: text))
        }
        // Real emails carry MIME headers; let the full parser handle encodings.
        if h["content-type"] != nil, let email = EmailParser.parse(Data(text.utf8)) {
            var d = email.draft(source: h["source"] ?? "email")
            d.account = h["account"] ?? h["delivered-to"]
            return withStableID(d)
        }
        return withStableID(ItemDraft(
            sourceID: h["source"] ?? "shortcut",
            title: (h["subject"] ?? h["title"]).map(EmailParser.decodeEncodedWords) ?? EmailParser.firstLine(body) ?? "(untitled)",
            body: body.trimmingCharacters(in: .whitespacesAndNewlines),
            account: h["account"],
            sender: (h["from"] ?? h["sender"]).map(EmailParser.decodeEncodedWords),
            senderHandle: h["handle"] ?? h["reply-to"],
            receivedAt: h["date"].flatMap(EmailParser.parseDate) ?? h["date"].flatMap { ISO8601DateFormatter().date(from: $0) },
            externalID: h["id"] ?? h["message-id"].flatMap(EmailParser.firstAngleID),
            threadID: h["thread"],
            originalURL: h["url"]
        ))
    }

    static func draft(fromJSON o: [String: Any]) -> ItemDraft? {
        func s(_ k: String) -> String? { (o[k] as? String)?.nilIfBlank ?? (o[k] as? NSNumber)?.stringValue }
        guard let title = s("title") ?? s("subject") ?? s("body").flatMap(EmailParser.firstLine) else { return nil }
        return withStableID(ItemDraft(
            sourceID: s("source") ?? "shortcut", title: title, body: s("body") ?? "",
            account: s("account"), sender: s("sender") ?? s("from"), senderHandle: s("handle"),
            receivedAt: s("date").flatMap { ISO8601DateFormatter().date(from: $0) },
            externalID: s("id"), threadID: s("thread"), originalURL: s("url")
        ))
    }

    /// Without an explicit id, derive one from the content so re-saving the same thing
    /// (e.g. a scan that sees the same 10 emails every run) never duplicates it.
    static func withStableID(_ d: ItemDraft) -> ItemDraft {
        guard d.externalID?.nilIfBlank == nil else { return d }
        var d = d
        let key = [d.sourceID, d.title, d.sender ?? "", d.receivedAt.map { "\($0.timeIntervalSince1970)" } ?? String(d.body.prefix(200))]
            .joined(separator: "\u{1F}")
        d.externalID = "h:" + SHA256.hash(data: Data(key.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
        return d
    }
}
