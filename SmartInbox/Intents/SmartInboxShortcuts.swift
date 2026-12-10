import AppIntents

struct SmartInboxShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenSmartInboxIntent(),
            phrases: ["Open \(.applicationName)", "Show my \(.applicationName)"],
            shortTitle: "Open Inbox",
            systemImageName: "tray.full"
        )
        AppShortcut(
            intent: AddInboxItemIntent(),
            phrases: ["Add to \(.applicationName)", "Add an item to \(.applicationName)"],
            shortTitle: "Add Item",
            systemImageName: "tray.and.arrow.down"
        )
        AppShortcut(
            intent: GetInboxItemsIntent(),
            phrases: ["What's in my \(.applicationName)", "Get my \(.applicationName) items"],
            shortTitle: "Get Items",
            systemImageName: "list.bullet.rectangle"
        )
    }

    static let shortcutTileColor: ShortcutTileColor = .lightBlue
}
