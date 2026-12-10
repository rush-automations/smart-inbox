import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ProfileStore.self) private var profiles
    @Environment(\.modelContext) private var context
    @State private var newAction = ""
    @State private var confirmClear = false

    var body: some View {
        @Bindable var profiles = profiles
        NavigationStack {
            Form {
                Section {
                    Toggle("Mark done after a reply is sent", isOn: $profiles.markDoneAfterReply)
                } footer: {
                    Text("Only once Shortcuts reports success.")
                }

                Section {
                    ForEach(profiles.globalActions) { a in
                        VStack(alignment: .leading) {
                            Text(a.label)
                            Text(a.shortcut).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { profiles.globalActions.remove(atOffsets: $0) }
                    .onMove { profiles.globalActions.move(fromOffsets: $0, toOffset: $1) }
                    HStack {
                        TextField("Label=Shortcut Name", text: $newAction)
                        Button("Add") {
                            if let a = ActionBinding(spec: newAction) { profiles.globalActions.append(a) }
                            newAction = ""
                        }
                        .disabled(ActionBinding(spec: newAction) == nil)
                    }
                } header: {
                    Text("Global Actions")
                } footer: {
                    Text("Shown on every item. Each runs the named Shortcut with the item's payload.")
                }

                Section {
                    NavigationLink("Capture Log") { CaptureLogView() }
                } footer: {
                    Text("What the last captures received from Shortcuts. Useful if items arrive with missing details.")
                }

                Section("URL Scheme") {
                    LabeledContent("Add", value: "smartinbox://add?title=…")
                    LabeledContent("Open item", value: "smartinbox://item/<id>")
                }
                .font(.caption)

                Section {
                    Button("Add Sample Items") { SampleData.insert(into: context) }
                    Button("Delete All Items", role: .destructive) { confirmClear = true }
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .confirmationDialog("Delete every item?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Delete All", role: .destructive) {
                    try? context.delete(model: InboxItem.self)
                    try? context.save()
                }
            }
        }
    }
}

struct AddItemView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ProfileStore.self) private var profiles
    @State private var title = ""
    @State private var source = "shortcut"
    @State private var sender = ""
    @State private var body_ = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $title)
                Picker("Source", selection: $source) {
                    ForEach(profiles.allProfiles) { Text($0.name).tag($0.id) }
                }
                TextField("From (name or address)", text: $sender)
                    .textInputAutocapitalization(.never)
                TextField("Notes", text: $body_, axis: .vertical).lineLimit(3...8)
            }
            .navigationTitle("New Item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        InboxStore.shared.upsert(ItemDraft(sourceID: source, title: title, body: body_, sender: sender.nilIfBlank))
                        dismiss()
                    }
                    .disabled(title.nilIfBlank == nil)
                }
            }
        }
    }
}

enum SampleData {
    @MainActor
    static func insert(into context: ModelContext) {
        let now = Date.now
        let drafts: [ItemDraft] = [
            ItemDraft(sourceID: "outlook", title: "Q1 roadmap review: need your call on scope by Thursday",
                      body: "Hi Nathan,\n\nCan you confirm whether we're cutting the template-sharing work from Q1? I need a decision before Thursday's review.\n\nThanks,\nPriya",
                      account: "work", sender: "Priya Shah <priya@example.com>", receivedAt: now.addingTimeInterval(-900), externalID: "sample-1"),
            ItemDraft(sourceID: "messages", title: "Flight moved to 6:40am, still want a ride?",
                      body: "Flight moved to 6:40am, still want a ride?", sender: "Alex", senderHandle: "+15555550123",
                      receivedAt: now.addingTimeInterval(-2400), externalID: "sample-2"),
            ItemDraft(sourceID: "gmail", title: "Your apartment lease renewal: sign by Dec 15",
                      body: "Please review and sign your renewal documents by December 15 to lock in your rate.",
                      account: "personal", sender: "Leasing Office <leasing@example.com>",
                      receivedAt: now.addingTimeInterval(-7200), externalID: "sample-3"),
            ItemDraft(sourceID: "calendar", title: "Conflict: Strategy section overlaps 1:1 with advisor",
                      body: "Strategy section 10:30–11:50 overlaps 1:1 with advisor 11:00–11:30.",
                      receivedAt: now.addingTimeInterval(-10800), externalID: "sample-4"),
            ItemDraft(sourceID: "reminders", title: "Submit expense report", receivedAt: now.addingTimeInterval(-20000), externalID: "sample-5"),
        ]
        for d in drafts { InboxStore.shared.upsert(d) }
        try? context.save()
    }
}

struct CaptureLogView: View {
    @State private var entries = CaptureLog.load().reversed().map { $0 }

    var body: some View {
        List(entries) { e in
            VStack(alignment: .leading, spacing: 4) {
                Text("\(e.source) · \(e.at.formatted(date: .abbreviated, time: .shortened))").font(.subheadline.weight(.medium))
                Text("File: \(e.fileName ?? "none") \(e.fileType ?? "") \(e.fileSize.map { "\($0) bytes" } ?? "")")
                    .font(.caption).foregroundStyle(.secondary)
                if let t = e.textPreview { Text("Text: \(t)").font(.caption).lineLimit(4) }
                if let f = e.filePreview { Text("File starts: \(f)").font(.caption.monospaced()).lineLimit(6) }
                if let x = e.extra { Text("Extra: \(x)").font(.caption) }
            }
        }
        .overlay { if entries.isEmpty { ContentUnavailableView("No captures yet", systemImage: "tray") } }
        .navigationTitle("Capture Log")
    }
}
