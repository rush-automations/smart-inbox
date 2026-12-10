import AppIntents
import Foundation
import UniformTypeIdentifiers

/// Capture shortcuts hand the automation's whole input to these intents, and the app pulls
/// out subject/sender/date itself. That keeps the bundled shortcuts to a single action and
/// independent of Shortcuts' per-type property names.

struct CaptureEmailIntent: AppIntent {
    static let title: LocalizedStringResource = "Capture Email"
    static let description = IntentDescription(
        "Adds an email from an Email automation to Smart Inbox. Pass Shortcut Input as both Email and Email Text.",
        categoryName: "Inbound"
    )
    static let openAppWhenRun = false

    @Parameter(title: "Email", supportedContentTypes: [.item])
    var email: IntentFile?

    @Parameter(title: "Email Text", inputOptions: String.IntentInputOptions(multiline: true))
    var text: String?

    @Parameter(title: "Source", default: "gmail", optionsProvider: SourceOptionsProvider())
    var source: String

    static var parameterSummary: some ParameterSummary {
        Summary("Capture \(\.$email) from \(\.$source)") { \.$text }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<InboxItemEntity> {
        let fileData = email?.data
        CaptureLog.record(source: source, file: email, fileData: fileData, text: text)

        var draft: ItemDraft
        if let fileData, let parsed = EmailParser.parse(fileData) {
            draft = parsed.draft(source: source)
            if draft.body.isEmpty, let text { draft.body = text }
        } else if let text = text?.nilIfBlank {
            draft = EmailParser.draft(fromText: text, source: source)
        } else {
            throw NothingToAdd()
        }
        let (item, _) = InboxStore.shared.upsert(draft)
        return .result(value: InboxItemEntity(item: item))
    }
}

struct CaptureMessageIntent: AppIntent {
    static let title: LocalizedStringResource = "Capture Message"
    static let description = IntentDescription(
        "Adds a message from a Message automation to Smart Inbox.", categoryName: "Inbound"
    )
    static let openAppWhenRun = false

    @Parameter(title: "Message", inputOptions: String.IntentInputOptions(multiline: true))
    var text: String?

    @Parameter(title: "Sender")
    var sender: String?

    @Parameter(title: "Attachment", supportedContentTypes: [.item])
    var file: IntentFile?

    static var parameterSummary: some ParameterSummary {
        Summary("Capture message \(\.$text)") {
            \.$sender
            \.$file
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<InboxItemEntity> {
        CaptureLog.record(source: "messages", file: file, fileData: file?.data, text: text, extra: sender)
        guard let text = text?.nilIfBlank else { throw NothingToAdd() }
        let firstLine = text.split(separator: "\n").first.map(String.init) ?? text
        let draft = ItemDraft(
            sourceID: "messages",
            title: String(firstLine.prefix(140)),
            body: text,
            sender: sender?.nilIfBlank,
            senderHandle: sender?.nilIfBlank
        )
        let (item, _) = InboxStore.shared.upsert(draft)
        return .result(value: InboxItemEntity(item: item))
    }
}

// MARK: - Capture log

/// The last few raw inputs capture intents received, to diagnose what Shortcuts passes in.
/// Stored in Application Support/capture-log.json and shown in Settings.
enum CaptureLog {
    struct Entry: Codable, Identifiable {
        var id = UUID()
        var at = Date.now
        var source: String
        var fileName: String?
        var fileType: String?
        var fileSize: Int?
        var filePreview: String?
        var textPreview: String?
        var extra: String?
    }

    static var url: URL {
        URL.applicationSupportDirectory.appendingPathComponent("capture-log.json")
    }

    static func load() -> [Entry] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
    }

    static func record(source: String, file: IntentFile?, fileData: Data?, text: String?, extra: String? = nil) {
        var entries = load()
        entries.append(Entry(
            source: source,
            fileName: file?.filename,
            fileType: file?.type?.identifier,
            fileSize: fileData?.count,
            filePreview: fileData.map { String(decoding: $0.prefix(1500), as: UTF8.self) },
            textPreview: text.map { String($0.prefix(600)) },
            extra: extra
        ))
        if entries.count > 20 { entries.removeFirst(entries.count - 20) }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(entries).write(to: url, options: .atomic)
    }
}
