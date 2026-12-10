import SwiftUI

struct StarterKitView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ProfileStore.self) private var profiles

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("How it fits together", systemImage: "arrow.left.arrow.right")
                            .font(.headline)
                        Text("**Inbound** automations watch Mail, Messages and your calendar and call **Add Inbox Item**. **Outbound** Shortcuts are named `SI · …`. Smart Inbox runs them with a JSON payload when you reply or tap an action, and they send through the original account.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                Section("Inbound · into Smart Inbox") {
                    ForEach(StarterRecipes.inbound) { recipe in
                        NavigationLink(value: recipe) { RecipeRow(recipe: recipe) }
                    }
                }
                Section {
                    ForEach(StarterRecipes.outbound) { recipe in
                        NavigationLink(value: recipe) { RecipeRow(recipe: recipe) }
                    }
                } header: {
                    Text("Outbound · from Smart Inbox")
                } footer: {
                    Text("Outbound Shortcut names must match exactly. You can rename them under Sources.")
                }
            }
            .navigationTitle("Starter Shortcuts")
            .navigationDestination(for: StarterRecipe.self) { RecipeDetailView(recipe: $0) }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

private struct RecipeRow: View {
    let recipe: StarterRecipe
    @Environment(ProfileStore.self) private var profiles

    var body: some View {
        let p = profiles.profile(for: recipe.sourceID)
        HStack(spacing: 12) {
            Image(systemName: recipe.direction == .inbound ? "arrow.down.circle.fill" : "arrow.up.circle.fill")
                .font(.title2)
                .foregroundStyle(p.color)
            VStack(alignment: .leading, spacing: 2) {
                Text(recipe.name).font(.body.weight(.medium))
                Text(recipe.summary).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
    }
}

struct RecipeDetailView: View {
    let recipe: StarterRecipe
    @Environment(\.openURL) private var openURL
    @Environment(AppRouter.self) private var router

    var body: some View {
        List {
            Section {
                Text(recipe.summary)
                if let name = recipe.shortcutName {
                    HStack {
                        VStack(alignment: .leading) {
                            Text("Name the Shortcut exactly").font(.caption).foregroundStyle(.secondary)
                            Text(name).font(.body.monospaced())
                        }
                        Spacer()
                        Button {
                            UIPasteboard.general.string = name
                            router.show("Copied “\(name)”")
                        } label: {
                            Image(systemName: "doc.on.doc")
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }

            if let trigger = recipe.trigger {
                Section("Trigger") { Text(trigger) }
            }

            Section(recipe.direction == .inbound ? "Actions" : "Steps") {
                ForEach(Array(recipe.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(index + 1)")
                            .font(.caption.weight(.bold))
                            .frame(width: 20, height: 20)
                            .background(Color.accentColor.opacity(0.15), in: Circle())
                        Text(LocalizedStringKey(step))
                    }
                }
            }

            if !recipe.notes.isEmpty {
                Section("Notes") {
                    ForEach(recipe.notes, id: \.self) { note in
                        Label(note, systemImage: "info.circle").font(.subheadline)
                    }
                }
            }

            Section {
                Button {
                    openURL(URL(string: "shortcuts://")!)
                } label: {
                    Label("Open Shortcuts", systemImage: "square.stack.3d.up")
                }
                if let name = recipe.shortcutName {
                    Button {
                        openURL(ShortcutDispatcher.runURL(shortcut: name))
                    } label: {
                        Label("Check It Exists (runs with no input)", systemImage: "play.circle")
                    }
                }
            }
        }
        .navigationTitle(recipe.direction.rawValue)
        .navigationBarTitleDisplayMode(.inline)
    }
}
