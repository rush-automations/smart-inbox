import SwiftData
import SwiftUI

@main
struct SmartInboxApp: App {
    @State private var router = AppRouter()
    @State private var profiles = ProfileStore.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            InboxView()
                .environment(router)
                .environment(profiles)
                .onOpenURL { router.handle($0) }
                .onAppear {
                    AppRouterHolder.shared.router = router
                    let n = DropFolder.importAll()
                    if n > 0 { router.show("\(n) new item\(n == 1 ? "" : "s") from Shortcuts") }
                    #if DEBUG
                    ScreenshotMode.prepare(router: router)
                    // Replays URLs from SI_TEST_URLS (space-separated) through the real router.
                    // simctl: SIMCTL_CHILD_SI_TEST_URLS="smartinbox://add?..." xcrun simctl launch …
                    for raw in (ProcessInfo.processInfo.environment["SI_TEST_URLS"] ?? "").split(separator: " ") {
                        if let url = URL(string: String(raw)) { router.handle(url) }
                    }
                    // SI_TEST_REPLY="<source>|<externalID>|<text>" dispatches a reply like the Send button.
                    let parts = (ProcessInfo.processInfo.environment["SI_TEST_REPLY"] ?? "").components(separatedBy: "|")
                    if parts.count == 3, let item = InboxStore.shared.find(source: parts[0], externalID: parts[1]) {
                        _ = try? ShortcutDispatcher.run(shortcut: ProfileStore.shared.replyShortcut(for: item), action: "reply", item: item, text: parts[2])
                    }
                    #endif
                }
                .overlay(alignment: .top) { ToastView(message: router.toast) }
        }
        .modelContainer(InboxStore.shared.container)
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            let n = DropFolder.importAll()
            if n > 0 { router.show("\(n) new item\(n == 1 ? "" : "s") from Shortcuts") }
        }
    }
}

struct ToastView: View {
    let message: String?

    var body: some View {
        if let message {
            Text(message)
                .font(.subheadline.weight(.medium))
                .lineLimit(2)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.thinMaterial, in: Capsule())
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
                .animation(.spring, value: message)
        }
    }
}
