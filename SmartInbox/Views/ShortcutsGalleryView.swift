import SwiftUI
import UIKit

enum Platform {
    #if targetEnvironment(macCatalyst)
    static let isMac = true
    #else
    static let isMac = false
    #endif
}

/// The control plane's "connect" screen: ready-made shortcuts, each installed with one tap,
/// plus the doors any shortcut of your own can use.
struct ShortcutsGalleryView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var sharing: SharedFile?
    @State private var importError: String?
    @State private var installed: Set<String> = Set(PresetShortcuts.all.filter(\.isInstalled).map(\.id))

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(Platform.isMac
                         ? "Click Add and Shortcuts opens to add it. Each one uses only Apple's built-in actions and this app's own."
                         : "Tap Add, then choose Shortcuts in the share sheet. Each one uses only Apple's built-in actions and this app's own.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                ForEach(PresetShortcut.Kind.allCases, id: \.self) { kind in
                    Section(kind.rawValue) {
                        ForEach(PresetShortcuts.all.filter { $0.kind == kind }) { preset in
                            PresetRow(preset: preset, installed: installed.contains(preset.id)) { add(preset) }
                        }
                    }
                }

                Section {
                    Button {
                        DropFolder.prepare()
                        #if targetEnvironment(macCatalyst)
                        openURL(DropFolder.url)   // reveals the folder in Finder
                        #else
                        if let url = URL(string: "shareddocuments://" + DropFolder.url.path) { openURL(url) }
                        #endif
                    } label: {
                        Label(Platform.isMac ? "Show the Inbox folder in Finder" : "Open the Inbox folder in Files", systemImage: "folder")
                    }
                    LabeledContent("Add by link", value: "smartinbox://add?title=…")
                        .font(.caption)
                } header: {
                    Text("For your own shortcuts")
                } footer: {
                    Text("Your shortcuts can use the Add Inbox Item, Capture Email and Get Inbox Items actions, save files to the Inbox folder, or open the link. Any shortcut can be a button on items, under Sources or Settings.")
                }
            }
            .navigationTitle("Shortcuts")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(item: $sharing) { file in
                ShareSheet(url: file.url) { completed in
                    if completed {
                        file.preset.isInstalled = true
                        installed.insert(file.preset.id)
                    }
                    sharing = nil
                }
                .presentationDetents([.medium, .large])
            }
            .alert("Couldn't add shortcut", isPresented: Binding(
                get: { importError != nil },
                set: { if !$0 { importError = nil } }
            )) {
                Button("OK") { importError = nil }
            } message: {
                Text(importError ?? "Please try again.")
            }
        }
    }

    private func add(_ preset: PresetShortcut) {
        let url: URL
        do {
            url = try preset.shareableFileURL()
        } catch {
            importError = "The shortcut file couldn't be opened. \(error.localizedDescription)"
            return
        }
        #if targetEnvironment(macCatalyst)
        // On the Mac, opening a .shortcut file shows Shortcuts' own "Add Shortcut" dialog.
        UIApplication.shared.open(url) { opened in
            if opened {
                preset.isInstalled = true
                installed.insert(preset.id)
            } else {
                importError = "Shortcuts couldn't open the file. Check that the Shortcuts app is available and try again."
            }
        }
        #else
        sharing = SharedFile(preset: preset, url: url)
        #endif
    }
}

private struct SharedFile: Identifiable {
    let preset: PresetShortcut
    let url: URL
    var id: String { preset.id }
}

private struct PresetRow: View {
    let preset: PresetShortcut
    let installed: Bool
    let add: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: preset.systemImage)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(preset.name).font(.body.weight(.medium))
                Text(preset.summary).font(.caption).foregroundStyle(.secondary)
                if let tip = preset.tip {
                    Text(tip).font(.caption2).foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 8)
            Button(installed ? "Added" : "Add", action: add)
                .buttonStyle(.bordered)
                .tint(installed ? .green : .accentColor)
                .font(.subheadline.weight(.semibold))
        }
        .padding(.vertical, 4)
    }
}

/// UIActivityViewController for a file; reports whether the user completed a share.
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    let onFinish: (Bool) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        vc.completionWithItemsHandler = { _, completed, _, _ in onFinish(completed) }
        return vc
    }

    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
