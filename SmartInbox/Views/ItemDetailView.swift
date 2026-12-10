import SwiftData
import SwiftUI

struct ItemDetailView: View {
    let itemID: UUID
    @Query private var matches: [InboxItem]

    init(itemID: UUID) {
        self.itemID = itemID
        _matches = Query(filter: #Predicate<InboxItem> { $0.id == itemID })
    }

    var body: some View {
        if let item = matches.first {
            ItemDetailContent(item: item)
        } else {
            ContentUnavailableView("Item not found", systemImage: "questionmark.folder")
        }
    }
}

private struct ItemDetailContent: View {
    @Bindable var item: InboxItem
    @Environment(ProfileStore.self) private var profiles
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    @State private var replyText = ""
    @State private var errorMessage: String?
    @State private var draft: ReplyDraft?
    /// Used when the item arrived without a reply address.
    @State private var manualTo = ""
    @FocusState private var replyFocused: Bool

    private var profile: SourceProfile { profiles.profile(for: item.sourceID) }
    private var replyShortcut: String? { profiles.replyShortcut(for: item) }
    private var recipient: String? { item.replyRecipient ?? manualTo.nilIfBlank }
    private var canReply: Bool { profile.replyKind != .none && recipient != nil }

    var body: some View {
        List {
            Section { header }

            if !item.body.isEmpty {
                Section {
                    Text(item.body)
                        .textSelection(.enabled)
                        .font(.body)
                }
            }

            if profile.replyKind != .none {
                Section {
                    replyComposer
                } header: {
                    Text("Reply via \(profile.name)")
                } footer: {
                    replyFooter
                }
            }

            Section("Actions") { actionButtons }

            if !item.outbound.isEmpty {
                Section {
                    ForEach(item.outbound.reversed()) { entry in
                        OutboundRow(entry: entry)
                            .contextMenu {
                                if entry.state == .pending {
                                    // Shortcuts never called back (e.g. it was dismissed): let the user settle it.
                                    Button { resolve(entry, .sent) } label: { Label("Mark as Sent", systemImage: "checkmark") }
                                    Button { resolve(entry, .failed) } label: { Label("Mark as Failed", systemImage: "xmark") }
                                }
                                Button { run(entry.shortcut, action: entry.action, text: entry.text) } label: {
                                    Label("Run Again", systemImage: "arrow.clockwise")
                                }
                            }
                    }
                } header: {
                    Text("Outbound")
                } footer: {
                    Text("Long-press an entry to retry it, or to settle one that's stuck as pending.")
                }
            }

            Section("Details") { details }
        }
        .navigationTitle(profile.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .onAppear {
            if !item.isRead { item.isRead = true; try? context.save() }
        }
        .sheet(item: $draft) { d in
            ReplyComposer(draft: d) { state, detail in
                ShortcutDispatcher.recordNative(
                    channel: d.channel == .mail ? "Mail" : "Messages", item: item, text: replyText,
                    state: state, detail: detail
                )
                if state == .sent { replyText = "" }
            }
            .ignoresSafeArea()
        }
        .alert("Couldn't send", isPresented: .constant(errorMessage != nil), presenting: errorMessage) { _ in
            Button("OK") { errorMessage = nil }
        } message: { Text($0) }
    }

    // MARK: Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            SourceBadge(profile: profile, account: item.account)
            Text(item.title).font(.title3.weight(.semibold))
            HStack {
                if let sender = item.senderDisplayName ?? item.senderHandle {
                    Text(sender).font(.subheadline)
                }
                Spacer()
                Text(item.receivedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            statusLine
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var statusLine: some View {
        switch item.effectiveStatus() {
        case .done:
            Label("Done \(item.completedAt?.formatted(.relative(presentation: .named)) ?? "")", systemImage: "checkmark.circle.fill")
                .font(.caption).foregroundStyle(.green)
        case .snoozed:
            Label("Snoozed until \(item.snoozedUntil?.formatted(date: .abbreviated, time: .shortened) ?? "")", systemImage: "clock")
                .font(.caption).foregroundStyle(.orange)
        case .open:
            EmptyView()
        }
    }

    private var replyComposer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let to = item.replyRecipient {
                Text("To: \(to)").font(.caption).foregroundStyle(.secondary)
            } else {
                TextField(profile.replyKind == .email ? "To (email address)" : "To (phone or email)", text: $manualTo)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(profile.replyKind == .email ? .emailAddress : .default)
                    .font(.subheadline)
            }
            if profile.replyKind == .email {
                Text("Subject: \(item.replySubject)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            TextField("Write a reply…", text: $replyText, axis: .vertical)
                .lineLimit(3...10)
                .focused($replyFocused)
            HStack {
                Button {
                    openDraft()
                } label: {
                    Label("Open Draft", systemImage: "square.and.pencil")
                }
                .buttonStyle(.bordered)
                .disabled(!canReply)
                Spacer()
                Button {
                    sendReply()
                } label: {
                    Label("Send", systemImage: "paperplane.fill")
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canReply || replyText.nilIfBlank == nil)
            }
        }
    }

    @ViewBuilder
    private var replyFooter: some View {
        if recipient == nil {
            Text("This item arrived without a reply address. Enter one above and it's saved on the item.")
        } else if profile.usesShortcutForReplies, let replyShortcut {
            Text("Send runs “\(replyShortcut)” with the recipient, subject and quoted reply filled in. Open Draft shows it in \(profile.replyKind == .email ? "Mail" : "Messages") first. No shortcut yet? Add it from ☰ › Shortcuts.")
        } else {
            Text("Send opens a ready-to-send draft\(item.account.map { " from \($0)" } ?? "").")
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        if let url = ShortcutDispatcher.openOriginalURL(for: item, profile: profile) {
            Button { openURL(url) } label: { Label("Open in \(profile.name)", systemImage: "arrow.up.forward.app") }
        }
        ForEach(profiles.actions(for: item)) { action in
            Button { run(action.shortcut, action: action.label) } label: {
                HStack {
                    Label(action.label, systemImage: action.systemImage)
                    Spacer()
                    Text(action.shortcut).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
    }

    @ViewBuilder
    private var details: some View {
        LabeledContent("Source", value: item.sourceID)
        if let v = item.account { LabeledContent("Account", value: v) }
        if let v = item.senderHandle { LabeledContent("Handle", value: v) }
        if let v = item.externalID { LabeledContent("External ID", value: v) }
        if let v = item.threadID { LabeledContent("Thread", value: v) }
        LabeledContent("Added", value: item.createdAt.formatted(date: .abbreviated, time: .shortened))
        Button {
            UIPasteboard.general.string = "smartinbox://item/\(item.id.uuidString)"
            router.show("Link copied")
        } label: {
            Label("Copy Item Link", systemImage: "link")
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .bottomBar) {
            if item.effectiveStatus() == .open {
                Menu { SnoozeMenu(item: item) } label: { Label("Snooze", systemImage: "clock") }
                Spacer()
                Button { complete() } label: { Label("Done", systemImage: "checkmark.circle") }
            } else {
                Spacer()
                Button { item.reopen(); try? context.save() } label: { Label("Move to Inbox", systemImage: "tray.and.arrow.down") }
            }
        }
    }

    // MARK: Actions

    private func openDraft() {
        guard let to = recipient else { return }
        replyFocused = false
        sendNatively(text: replyText, to: to)
    }

    private func sendReply() {
        guard let text = replyText.nilIfBlank, let to = recipient else { return }
        if item.replyRecipient == nil {
            item.senderHandle = to
            try? context.save()
        }
        replyFocused = false
        if !profile.usesShortcutForReplies {
            sendNatively(text: text, to: to)
            return
        }
        do {
            try ShortcutDispatcher.run(shortcut: replyShortcut, action: "reply", item: item, text: text)
            replyText = ""
            replyFocused = false
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Native draft from the original account; falls back to mailto:/sms: if compose isn't available.
    private func sendNatively(text: String, to: String) {
        switch profile.replyKind {
        case .email:
            let body = ShortcutDispatcher.quotedReply(text: text, item: item)
            if ReplyComposer.canSendMail {
                draft = ReplyDraft(channel: .mail, to: to, subject: item.replySubject, body: body, from: item.account)
            } else {
                var c = URLComponents()
                c.scheme = "mailto"
                c.path = to
                c.queryItems = [URLQueryItem(name: "subject", value: item.replySubject), URLQueryItem(name: "body", value: body)]
                if let url = c.url { openURL(url) }
            }
        case .message:
            if ReplyComposer.canSendText {
                draft = ReplyDraft(channel: .message, to: to, subject: "", body: text, from: nil)
            } else if let url = URL(string: "sms:\(to)") {
                openURL(url)
            }
        case .none:
            break
        }
    }

    private func resolve(_ entry: OutboundEntry, _ state: DispatchState) {
        ShortcutDispatcher.handleCallback([
            "entry": entry.id.uuidString, "item": item.id.uuidString,
            "outcome": state == .sent ? "success" : "error", "errorMessage": state == .sent ? "" : "Marked failed",
        ])
    }

    private func run(_ shortcut: String, action: String, text: String? = nil) {
        do {
            try ShortcutDispatcher.run(shortcut: shortcut, action: action, item: item, text: text)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func complete() {
        item.markDone()
        try? context.save()
        if let hook = profile.doneShortcut?.nilIfBlank {
            run(hook, action: "done")
        } else {
            dismiss()
        }
    }
}

private struct OutboundRow: View {
    let entry: OutboundEntry

    var body: some View {
        HStack(alignment: .top) {
            OutboundStateIcon(state: entry.state)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(entry.action.capitalized).font(.subheadline.weight(.medium))
                    Text("· \(entry.shortcut)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                if let text = entry.text {
                    Text(text).font(.subheadline).lineLimit(4)
                }
                HStack {
                    Text(entry.state.rawValue.capitalized)
                    Text(entry.createdAt.formatted(.relative(presentation: .named)))
                    if let detail = entry.detail { Text("· \(detail)").lineLimit(1) }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }
}
