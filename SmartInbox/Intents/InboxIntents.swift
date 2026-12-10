import AppIntents
import Foundation

// MARK: - Inbound

/// The core inbound action: any Shortcut or automation can push an item into Smart Inbox.
struct AddInboxItemIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Inbox Item"
    static let description = IntentDescription(
        "Adds an item to Smart Inbox. Items with the same Source and External ID are updated instead of duplicated.",
        categoryName: "Inbound"
    )
    static let openAppWhenRun = false

    @Parameter(title: "Title", description: "Subject line or short summary.")
    var title: String

    @Parameter(title: "Source", description: "gmail, outlook, icloud, messages, calendar, reminders, or any custom name.",
               default: "shortcut", optionsProvider: SourceOptionsProvider())
    var source: String

    @Parameter(title: "Body", description: "Full message or notes.", inputOptions: String.IntentInputOptions(multiline: true))
    var body: String?

    @Parameter(title: "Sender", description: "Display name, or \"Name <address>\".")
    var sender: String?

    @Parameter(title: "Sender Handle", description: "Email address or phone number replies should go to.")
    var senderHandle: String?

    @Parameter(title: "Account", description: "Which of your accounts received it, e.g. you@gmail.com.")
    var account: String?

    @Parameter(title: "Received", description: "Defaults to now.")
    var receivedAt: Date?

    @Parameter(title: "External ID", description: "Stable id from the origin, used to avoid duplicates.")
    var externalID: String?

    @Parameter(title: "Thread ID")
    var threadID: String?

    @Parameter(title: "Original URL", description: "Link that opens the item in its source app.")
    var originalURL: String?

    @Parameter(title: "Reply Shortcut", description: "Overrides the source's reply Shortcut for this item.")
    var replyShortcut: String?

    @Parameter(title: "Extra Actions", description: "Buttons to show on this item. Each is \"Label=Shortcut Name\" or just a Shortcut name.")
    var extraActions: [String]?

    static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$title) from \(\.$source) to Smart Inbox") {
            \.$body
            \.$sender
            \.$senderHandle
            \.$account
            \.$receivedAt
            \.$externalID
            \.$threadID
            \.$originalURL
            \.$replyShortcut
            \.$extraActions
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<InboxItemEntity> {
        // A capture shortcut run by hand (▶ in the editor) gets no email: don't add an empty item.
        guard [title, body ?? "", sender ?? ""].contains(where: { $0.nilIfBlank != nil }) else {
            throw NothingToAdd()
        }
        let draft = ItemDraft(
            sourceID: source,
            title: title,
            body: body ?? "",
            account: account,
            sender: sender,
            senderHandle: senderHandle,
            receivedAt: receivedAt,
            externalID: externalID,
            threadID: threadID,
            originalURL: originalURL,
            replyShortcut: replyShortcut,
            extraActions: (extraActions ?? []).compactMap(ActionBinding.init(spec:))
        )
        // No id from the origin: hash the content so re-running a shortcut doesn't duplicate items.
        let (item, _) = InboxStore.shared.upsert(DropFolder.withStableID(draft))
        return .result(value: InboxItemEntity(item: item))
    }
}

struct NothingToAdd: Error, CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource {
        "Nothing to add: no message was passed in. Capture shortcuts run automatically from an Email or Message automation."
    }
}

// MARK: - Query

struct GetInboxItemsIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Inbox Items"
    static let description = IntentDescription(
        "Returns Smart Inbox items, newest first. Use it to build digests or bulk-act on items.",
        categoryName: "Query"
    )

    @Parameter(title: "Status", default: .open)
    var status: StatusFilter

    @Parameter(title: "Source", optionsProvider: SourceOptionsProvider())
    var source: String?

    @Parameter(title: "Limit", default: 25, inclusiveRange: (1, 500))
    var limit: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Get \(\.$status) inbox items") {
            \.$source
            \.$limit
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[InboxItemEntity]> {
        let items = InboxStore.shared.items(status: status.itemStatus, source: source?.nilIfBlank, limit: limit)
        return .result(value: items.map(InboxItemEntity.init(item:)))
    }
}

// MARK: - Triage

struct MarkInboxItemDoneIntent: AppIntent {
    static let title: LocalizedStringResource = "Mark Inbox Item Done"
    static let description = IntentDescription("Marks an item done. Does not run the source's done Shortcut.", categoryName: "Triage")

    @Parameter(title: "Item") var item: InboxItemEntity

    static var parameterSummary: some ParameterSummary { Summary("Mark \(\.$item) done") }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<InboxItemEntity> {
        let model = try InboxIntentSupport.model(for: item)
        model.markDone()
        InboxStore.shared.save()
        return .result(value: InboxItemEntity(item: model))
    }
}

struct SnoozeInboxItemIntent: AppIntent {
    static let title: LocalizedStringResource = "Snooze Inbox Item"
    static let description = IntentDescription("Hides an item until the given date.", categoryName: "Triage")

    @Parameter(title: "Item") var item: InboxItemEntity
    @Parameter(title: "Until") var until: Date

    static var parameterSummary: some ParameterSummary { Summary("Snooze \(\.$item) until \(\.$until)") }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<InboxItemEntity> {
        let model = try InboxIntentSupport.model(for: item)
        model.snooze(until: until)
        InboxStore.shared.save()
        return .result(value: InboxItemEntity(item: model))
    }
}

struct ReopenInboxItemIntent: AppIntent {
    static let title: LocalizedStringResource = "Reopen Inbox Item"
    static let description = IntentDescription("Moves a done or snoozed item back to the inbox.", categoryName: "Triage")

    @Parameter(title: "Item") var item: InboxItemEntity

    static var parameterSummary: some ParameterSummary { Summary("Reopen \(\.$item)") }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<InboxItemEntity> {
        let model = try InboxIntentSupport.model(for: item)
        model.reopen()
        InboxStore.shared.save()
        return .result(value: InboxItemEntity(item: model))
    }
}

/// Lets an external flow record that it replied, so the item shows the reply in its history
/// even when the reply did not originate in Smart Inbox.
struct LogInboxItemReplyIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Reply on Inbox Item"
    static let description = IntentDescription("Records a sent reply in the item's history, optionally marking it done.", categoryName: "Triage")

    @Parameter(title: "Item") var item: InboxItemEntity
    @Parameter(title: "Reply Text", inputOptions: String.IntentInputOptions(multiline: true)) var text: String
    @Parameter(title: "Via", default: "external") var via: String
    @Parameter(title: "Mark Done", default: true) var markDone: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Log reply \(\.$text) on \(\.$item)") {
            \.$via
            \.$markDone
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<InboxItemEntity> {
        let model = try InboxIntentSupport.model(for: item)
        model.outbound.append(OutboundEntry(action: "reply", shortcut: via, text: text, state: .sent))
        if markDone { model.markDone() }
        InboxStore.shared.save()
        return .result(value: InboxItemEntity(item: model))
    }
}

// MARK: - Open

struct OpenSmartInboxIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Smart Inbox"
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult { .result() }
}

struct OpenInboxItemIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Inbox Item"
    static let openAppWhenRun = true

    @Parameter(title: "Item") var item: InboxItemEntity

    static var parameterSummary: some ParameterSummary { Summary("Open \(\.$item)") }

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouterHolder.shared.router?.path = [item.id]
        return .result()
    }
}

// MARK: - Support

enum InboxIntentSupport {
    struct ItemNotFound: Error, CustomLocalizedStringResourceConvertible {
        var localizedStringResource: LocalizedStringResource { "That inbox item no longer exists." }
    }

    @MainActor
    static func model(for entity: InboxItemEntity) throws -> InboxItem {
        guard let item = InboxStore.shared.item(id: entity.id) else { throw ItemNotFound() }
        return item
    }
}

/// Lets intents that open the app navigate the live router.
@MainActor
final class AppRouterHolder {
    static let shared = AppRouterHolder()
    weak var router: AppRouter?
}
