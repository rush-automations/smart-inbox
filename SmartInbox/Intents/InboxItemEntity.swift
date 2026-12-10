import AppIntents
import Foundation

/// An inbox item as Shortcuts sees it. Every field is readable in Shortcuts via
/// "Get Details of Inbox Item", so outbound shortcuts can route on source, account, etc.
struct InboxItemEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = TypeDisplayRepresentation(
        name: "Inbox Item", numericFormat: "\(placeholder: .int) inbox items"
    )
    static let defaultQuery = InboxItemQuery()

    var id: UUID

    @Property(title: "Title") var title: String
    @Property(title: "Body") var body: String
    @Property(title: "Source") var source: String
    @Property(title: "Account") var account: String?
    @Property(title: "Sender") var sender: String?
    @Property(title: "Sender Handle") var senderHandle: String?
    @Property(title: "Received") var receivedAt: Date
    @Property(title: "Status") var status: String
    @Property(title: "Snoozed Until") var snoozedUntil: Date?
    @Property(title: "External ID") var externalID: String?
    @Property(title: "Thread ID") var threadID: String?
    @Property(title: "Original URL") var originalURL: String?
    @Property(title: "Reply Subject") var replySubject: String
    @Property(title: "Deep Link") var deepLink: URL

    var displayRepresentation: DisplayRepresentation {
        let who = sender ?? senderHandle ?? ""
        return DisplayRepresentation(
            title: "\(title)",
            subtitle: "\(source)\(who.isEmpty ? "" : " · \(who)")"
        )
    }

    @MainActor
    init(item: InboxItem) {
        id = item.id
        title = item.title
        body = item.body
        source = item.sourceID
        account = item.account
        sender = item.sender
        senderHandle = item.senderHandle
        receivedAt = item.receivedAt
        status = item.effectiveStatus().rawValue
        snoozedUntil = item.snoozedUntil
        externalID = item.externalID
        threadID = item.threadID
        originalURL = item.originalURL
        replySubject = item.replySubject
        deepLink = URL(string: "smartinbox://item/\(item.id.uuidString)")!
    }
}

struct InboxItemQuery: EntityStringQuery {
    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [InboxItemEntity] {
        identifiers.compactMap { InboxStore.shared.item(id: $0) }.map(InboxItemEntity.init(item:))
    }

    @MainActor
    func entities(matching string: String) async throws -> [InboxItemEntity] {
        InboxStore.shared.search(string).map(InboxItemEntity.init(item:))
    }

    @MainActor
    func suggestedEntities() async throws -> [InboxItemEntity] {
        InboxStore.shared.items(status: .open, source: nil, limit: 30).map(InboxItemEntity.init(item:))
    }
}

/// Suggested values for the free-form "Source" parameter. Any string is accepted.
struct SourceOptionsProvider: DynamicOptionsProvider {
    func results() async throws -> [String] {
        SourceCatalog.builtins.map(\.id)
    }
}

enum StatusFilter: String, AppEnum {
    case open, snoozed, done, all

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Status"
    static let caseDisplayRepresentations: [StatusFilter: DisplayRepresentation] = [
        .open: "Open",
        .snoozed: "Snoozed",
        .done: "Done",
        .all: "Any",
    ]

    var itemStatus: ItemStatus? {
        switch self {
        case .open: .open
        case .snoozed: .snoozed
        case .done: .done
        case .all: nil
        }
    }
}
