import SwiftUI

struct SourcesView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ProfileStore.self) private var profiles
    @State private var newSourceID = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(profiles.allProfiles) { p in
                        NavigationLink(value: p.id) {
                            HStack(spacing: 12) {
                                Image(systemName: p.systemImage)
                                    .foregroundStyle(p.color)
                                    .frame(width: 28)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.name)
                                    Text(p.replyShortcut.map { "Reply → \($0)" } ?? "No replies")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } footer: {
                    Text("A source is whatever string the inbound Shortcut passes as Source. Configure how each one replies and what actions it offers.")
                }

                Section("Add Custom Source") {
                    HStack {
                        TextField("e.g. slack, school, family", text: $newSourceID)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("Add") {
                            let id = SourceCatalog.normalize(newSourceID)
                            profiles.save(profiles.profile(for: id))
                            newSourceID = ""
                        }
                        .disabled(newSourceID.nilIfBlank == nil)
                    }
                }
            }
            .navigationTitle("Sources")
            .navigationDestination(for: String.self) { SourceEditor(profile: profiles.profile(for: $0)) }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

private struct SourceEditor: View {
    @Environment(ProfileStore.self) private var profiles
    @Environment(\.dismiss) private var dismiss
    @State var profile: SourceProfile
    @State private var newAction = ""

    var body: some View {
        Form {
            Section("Appearance") {
                TextField("Name", text: $profile.name)
                TextField("SF Symbol", text: $profile.systemImage)
                    .textInputAutocapitalization(.never)
                Picker("Color", selection: $profile.tint) {
                    ForEach(SourceProfile.tints, id: \.self) { Text($0.capitalized).tag($0) }
                }
            }

            Section {
                Picker("Reply style", selection: $profile.replyKind) {
                    Text("Email").tag(SourceProfile.ReplyKind.email)
                    Text("Message").tag(SourceProfile.ReplyKind.message)
                    Text("None").tag(SourceProfile.ReplyKind.none)
                }
                Toggle("Send replies via Shortcut", isOn: Binding(
                    get: { profile.silentReplyViaShortcut ?? true },
                    set: { profile.silentReplyViaShortcut = $0 }
                ))
                TextField("Reply Shortcut", text: optional($profile.replyShortcut))
                    .disabled(!(profile.silentReplyViaShortcut ?? true))
                TextField("Done Shortcut (optional)", text: optional($profile.doneShortcut))
                TextField("Open URL (use {handle})", text: optional($profile.openURLTemplate))
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
            } header: {
                Text("Two-way routing")
            } footer: {
                Text("Send runs the Reply Shortcut with everything pre-filled (add it from ☰ › Shortcuts). Turn this off to open a Mail/Messages draft instead. Done Shortcut runs when you mark an item done, e.g. to log it or notify someone. Shortcut names must match exactly.")
            }

            Section {
                ForEach(profile.actions) { a in
                    VStack(alignment: .leading) {
                        Text(a.label)
                        Text(a.shortcut).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .onDelete { profile.actions.remove(atOffsets: $0) }
                HStack {
                    TextField("Label=Shortcut Name", text: $newAction)
                    Button("Add") {
                        if let a = ActionBinding(spec: newAction) { profile.actions.append(a) }
                        newAction = ""
                    }
                    .disabled(ActionBinding(spec: newAction) == nil)
                }
            } header: {
                Text("Actions for \(profile.name) items")
            }

            if SourceCatalog.builtin(profile.id) != nil {
                Section {
                    Button("Reset to Defaults", role: .destructive) {
                        profiles.reset(profile.id)
                        dismiss()
                    }
                }
            }
        }
        .navigationTitle(profile.name)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: profile) { _, new in profiles.save(new) }
    }

    private func optional(_ binding: Binding<String?>) -> Binding<String> {
        Binding(get: { binding.wrappedValue ?? "" }, set: { binding.wrappedValue = $0.nilIfBlank })
    }
}
