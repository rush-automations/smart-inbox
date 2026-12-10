import SwiftUI

/// "Ask" — chat with Apple Intelligence about what's in the inbox.
struct ChatView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var agent = InboxAgent()
    @State private var draft = ""
    @FocusState private var focused: Bool

    private let suggestions = [
        "What needs a reply from me?",
        "Summarize what came in today",
        "Anything about deadlines or travel?",
        "Snooze the newsletters until tomorrow",
    ]

    var body: some View {
        NavigationStack {
            Group {
                if let reason = agent.unavailableReason {
                    ContentUnavailableView("Apple Intelligence Needed", systemImage: "apple.intelligence", description: Text(reason))
                } else {
                    conversation
                }
            }
            #if DEBUG
            .task { if let q = ScreenshotMode.env["SI_ASK"], agent.messages.isEmpty { agent.send(q) } }
            #endif
            .navigationTitle("Ask Your Inbox")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("New Chat", systemImage: "square.and.pencil") { agent.reset() }
                        .disabled(agent.messages.isEmpty || agent.isResponding)
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if agent.messages.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Ask about anything in your inbox. Runs on-device with Apple Intelligence; it looks items up as it needs them.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            ForEach(suggestions, id: \.self) { s in
                                Button(s) { agent.send(s) }
                                    .buttonStyle(.bordered)
                                    .font(.subheadline)
                            }
                        }
                        .padding(.top, 8)
                    }
                    ForEach(agent.messages) { MessageBubble(message: $0) }
                    if agent.isResponding, agent.messages.last?.role != .assistant {
                        ProgressView().padding(.leading, 6)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding()
            }
            .onChange(of: agent.messages) { withAnimation { proxy.scrollTo("bottom", anchor: .bottom) } }
            .safeAreaInset(edge: .bottom) { inputBar }
        }
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Ask about your inbox", text: $draft, axis: .vertical)
                .lineLimit(1...5)
                .focused($focused)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20))
                .onSubmit(send)
            Button(action: send) {
                Image(systemName: "arrow.up.circle.fill").font(.system(size: 32))
            }
            .disabled(draft.nilIfBlank == nil || agent.isResponding)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func send() {
        agent.send(draft)
        draft = ""
    }
}

private struct MessageBubble: View {
    let message: ChatMessage

    var body: some View {
        switch message.role {
        case .user:
            HStack {
                Spacer(minLength: 40)
                Text(message.text)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 18))
                    .foregroundStyle(.white)
            }
        case .assistant:
            Text(LocalizedStringKey(message.text))
                .textSelection(.enabled)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 40)
        case .activity:
            Label(message.text, systemImage: "magnifyingglass")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.leading, 6)
        case .error:
            Label(message.text, systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(.orange)
                .padding(.leading, 6)
        }
    }
}
