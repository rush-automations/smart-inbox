import Foundation

/// Opinionated starter Shortcuts. Inbound recipes are Personal Automations that feed
/// "Add Inbox Item"; outbound recipes are named Shortcuts that Smart Inbox runs with a JSON payload.
struct StarterRecipe: Identifiable, Hashable {
    enum Direction: String { case inbound = "Inbound", outbound = "Outbound" }

    var id: String
    var name: String
    var direction: Direction
    var sourceID: String
    var summary: String
    /// For automations: the trigger to choose. nil for plain Shortcuts.
    var trigger: String?
    var steps: [String]
    var notes: [String] = []
    /// Name the user must give the Shortcut so Smart Inbox can find it (outbound only).
    var shortcutName: String? { direction == .outbound ? name : nil }
}

enum StarterRecipes {
    /// Shared first steps of every outbound recipe: parse the payload Smart Inbox sends.
    private static let parsePayload = [
        "Open the Shortcut's details (ⓘ) and turn on \"Receive input from: Share Sheet / Anywhere\" for Text (or leave the default \"Shortcut Input\").",
        "Add \"Get Dictionary from Input\" with Shortcut Input. Call the result Payload.",
    ]

    private static func emailReply(id: String, name: String, sourceID: String, account: String) -> StarterRecipe {
        StarterRecipe(
            id: id, name: name, direction: .outbound, sourceID: sourceID,
            summary: "Sends your reply from \(account), so it leaves from the account the email arrived on.",
            trigger: nil,
            steps: parsePayload + [
                "Add \"Get Dictionary Value\": Value for key \"to\" in Payload → To.",
                "Add \"Get Dictionary Value\": Value for key \"subject\" in Payload → Subject.",
                "Add \"Get Dictionary Value\": Value for key \"quoted_body\" in Payload → Body. (Use key \"text\" if you don't want the original quoted.)",
                "Add \"Send Email\": Recipients = To, Subject = Subject, Message = Body. Expand it, set From to your \(account) account, and turn OFF \"Show Compose Sheet\".",
            ],
            notes: [
                "The account must be added to Apple Mail on this iPhone (Settings › Apps › Mail › Mail Accounts).",
                "Smart Inbox gets a success callback once the Shortcut finishes, then marks the item done (configurable in Settings).",
                "Apple Mail sends \"Re: subject\" to the original sender but can't set In-Reply-To headers, so some clients may show it as a new thread.",
            ]
        )
    }

    static let all: [StarterRecipe] = [
        // MARK: Inbound
        StarterRecipe(
            id: "in-gmail", name: "Gmail → Smart Inbox", direction: .inbound, sourceID: "gmail",
            summary: "Every new email in your Gmail account (in Apple Mail) becomes an inbox item.",
            trigger: "Automation › New › Email. Account: your Gmail account. Leave Sender/Subject empty to catch everything, or set them to catch only VIPs. Choose \"Run Immediately\".",
            steps: [
                "Add \"Add Inbox Item\" (Smart Inbox).",
                "Title = Shortcut Input › Subject.",
                "Source = gmail.",
                "Expand it. Body = Shortcut Input › Contents. Sender = Shortcut Input › Sender. Received = Shortcut Input › Date Received.",
                "Account = your Gmail address (type it in), so you can tell accounts apart.",
            ],
            notes: [
                "Sender usually looks like \"Name <address>\". Smart Inbox pulls the address out and uses it as the reply handle.",
                "Turn off \"Notify When Run\" to keep it silent.",
            ]
        ),
        StarterRecipe(
            id: "in-outlook", name: "Outlook / Exchange → Smart Inbox", direction: .inbound, sourceID: "outlook",
            summary: "New work email from your Exchange/Outlook account (in Apple Mail) becomes an inbox item.",
            trigger: "Automation › New › Email. Account: your work account. Optionally restrict by Sender (manager, VIPs). Run Immediately.",
            steps: [
                "Add \"Add Inbox Item\". Title = Subject, Source = outlook.",
                "Body = Contents, Sender = Sender, Received = Date Received, Account = your work address.",
            ],
            notes: [
                "If your employer manages the account and blocks sharing work data with other apps (MDM), this automation won't see it. That's expected.",
                "The Outlook app itself has no new-mail trigger. Add the account to Apple Mail (it can stay hidden) so the trigger can fire.",
            ]
        ),
        StarterRecipe(
            id: "in-messages", name: "Messages → Smart Inbox", direction: .inbound, sourceID: "messages",
            summary: "Messages from chosen people, or with chosen keywords, become inbox items.",
            trigger: "Automation › New › Message. Set Sender (e.g. family, your manager) or Message Contains (e.g. \"flight\", \"deadline\"). Run Immediately.",
            steps: [
                "Add \"Add Inbox Item\". Title = Shortcut Input (the message text), Source = messages.",
                "Body = Shortcut Input. Sender = Shortcut Input › Sender.",
                "Sender Handle = Shortcut Input › Sender › Phone Number (or Email Address), so replies go back to them.",
            ],
            notes: [
                "iOS requires a Sender or Contains filter for message automations. Make one per VIP group or keyword set.",
            ]
        ),
        StarterRecipe(
            id: "in-agenda", name: "Morning Agenda → Smart Inbox", direction: .inbound, sourceID: "calendar",
            summary: "Every morning, today's events and due reminders land in the inbox as one queue.",
            trigger: "Automation › New › Time of Day, 7:30 AM, Daily. Run Immediately.",
            steps: [
                "Add \"Find Calendar Events\" where Start Date is today.",
                "Add \"Repeat with Each\". Inside it: \"Add Inbox Item\" with Title = Repeat Item › Title, Source = calendar, Received = Repeat Item › Start Date, Body = Repeat Item › Notes, External ID = Repeat Item › Title + Start Date (so re-runs don't duplicate).",
                "Add \"Find Reminders\" where Due Date is today and Is Not Completed.",
                "Repeat with Each → \"Add Inbox Item\" with Title = Repeat Item, Source = reminders, External ID = Repeat Item › Title.",
            ]
        ),
        StarterRecipe(
            id: "in-url", name: "Anything → Smart Inbox (URL)", direction: .inbound, sourceID: "shortcut",
            summary: "Any app that can open a URL can add items, even outside Shortcuts.",
            trigger: nil,
            steps: [
                "Open smartinbox://add?title=Call%20dentist&source=personal&body=…",
                "Optional parameters: sender, handle, account, id (external id), thread, url (open-original link), reply (Shortcut name), actions (Label=Shortcut|Label=Shortcut), date (ISO 8601), open=1 (jump to the item).",
            ]
        ),

        // MARK: Outbound
        emailReply(id: "out-gmail", name: SourceCatalog.replyViaGmail, sourceID: "gmail", account: "Gmail"),
        emailReply(id: "out-outlook", name: SourceCatalog.replyViaOutlook, sourceID: "outlook", account: "work (Exchange/Outlook)"),
        emailReply(id: "out-icloud", name: SourceCatalog.replyViaICloud, sourceID: "icloud", account: "iCloud"),
        StarterRecipe(
            id: "out-messages", name: SourceCatalog.replyViaMessages, direction: .outbound, sourceID: "messages",
            summary: "Sends your reply as an iMessage/SMS to whoever messaged you.",
            trigger: nil,
            steps: parsePayload + [
                "Add \"Get Dictionary Value\": key \"text\" → Reply. Add another: key \"to\" → To.",
                "Add \"Send Message\": Message = Reply, Recipients = To. Expand it and turn OFF \"Show When Run\".",
            ]
        ),
        StarterRecipe(
            id: "out-reminders", name: SourceCatalog.addToReminders, direction: .outbound, sourceID: "reminders",
            summary: "\"Remind Me\" on any item turns it into a Reminder that links back to the item.",
            trigger: nil,
            steps: parsePayload + [
                "Get Dictionary Value \"title\" → Title. Get Dictionary Value \"item_id\" → ID.",
                "Add \"Text\": smartinbox://item/[ID] → Link.",
                "Add \"Add New Reminder\": Title = Title, Notes = Link. Optionally set an alert for later today.",
            ]
        ),
        StarterRecipe(
            id: "out-block", name: SourceCatalog.blockTime, direction: .outbound, sourceID: "calendar",
            summary: "\"Block Time\" puts a 30-minute focus block on your calendar to handle the item.",
            trigger: nil,
            steps: parsePayload + [
                "Get Dictionary Value \"title\" → Title.",
                "Add \"Adjust Date\": Add 1 hour to Current Date → Start. Add \"Adjust Date\": Add 30 minutes to Start → End.",
                "Add \"Add New Event\": Title = Handle: [Title], Start = Start, End = End, Calendar = your work or personal calendar.",
            ]
        ),
        StarterRecipe(
            id: "out-custom", name: "Your own action", direction: .outbound, sourceID: "shortcut",
            summary: "Any Shortcut can become a button on items: post to Slack, file in Notion, forward to an assistant, call a webhook.",
            trigger: nil,
            steps: parsePayload + [
                "Read what you need from Payload: title, body, source, account, sender, sender_handle, external_id, thread_id, original_url, item_id, text.",
                "Do anything. \"Get Contents of URL\" can POST the payload to any API or webhook.",
                "Attach it to items in one of three ways: Sources › (source) › Actions; Settings › Global Actions; or per item via \"Add Inbox Item\" › Extra Actions = \"Label=Shortcut Name\".",
            ]
        ),
    ]

    static var inbound: [StarterRecipe] { all.filter { $0.direction == .inbound } }
    static var outbound: [StarterRecipe] { all.filter { $0.direction == .outbound } }
}
