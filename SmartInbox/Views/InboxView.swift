import Combine
import SwiftData
import SwiftUI

struct InboxView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case inbox = "Inbox", snoozed = "Snoozed", done = "Done"
        var id: String { rawValue }
        var status: ItemStatus {
            switch self {
            case .inbox: .open
            case .snoozed: .snoozed
            case .done: .done
            }
        }
    }

    enum Sheet: String, Identifiable {
        case ask, shortcuts, sources, settings, add
        var id: String { rawValue }
    }

    @Environment(AppRouter.self) private var router
    @Environment(ProfileStore.self) private var profiles
    @Environment(\.modelContext) private var context
    @Query(sort: \InboxItem.receivedAt, order: .reverse) private var allItems: [InboxItem]

    @State private var tab: Tab = .inbox
    @State private var sourceFilter: String?
    @State private var now = Date.now
    @State private var sheet: Sheet?
    @State private var search = ""

    private let tick = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    private var tabItems: [InboxItem] {
        allItems.filter { $0.effectiveStatus(at: now) == tab.status }
    }

    private var visibleItems: [InboxItem] {
        var items = tabItems
        if let sourceFilter { items = items.filter { $0.sourceID == sourceFilter } }
        if let q = search.nilIfBlank?.lowercased() {
            items = items.filter {
                $0.title.lowercased().contains(q) || $0.body.lowercased().contains(q)
                    || ($0.sender?.lowercased().contains(q) ?? false) || ($0.senderHandle?.lowercased().contains(q) ?? false)
            }
        }
        return items
    }

    /// (source id, count) for the coverage strip, in a stable order.
    private var sourceCounts: [(String, Int)] {
        let counts = Dictionary(grouping: tabItems, by: \.sourceID).mapValues(\.count)
        return counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
    }

    var body: some View {
        @Bindable var router = router
        NavigationStack(path: $router.path) {
            List {
                Picker("View", selection: $tab) {
                    ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowSeparator(.hidden)
                if !sourceCounts.isEmpty {
                    Section { coverageStrip }
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                ForEach(visibleItems) { item in
                    NavigationLink(value: item.id) {
                        ItemRow(item: item, profile: profiles.profile(for: item.sourceID), now: now)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) { trailingSwipe(item) }
                    .swipeActions(edge: .leading) { leadingSwipe(item) }
                    .contextMenu { SnoozeMenu(item: item) }
                }
            }
            .listStyle(.plain)
            .overlay { if visibleItems.isEmpty { emptyState } }
            .navigationTitle(tab == .inbox ? "Smart Inbox" : tab.rawValue)
            .navigationDestination(for: UUID.self) { id in ItemDetailView(itemID: id) }
            .toolbar { toolbar }
            #if DEBUG
            .onAppear {
                switch ScreenshotMode.env["SI_SHEET"] {
                case "ask": sheet = .ask
                case "shortcuts": sheet = .shortcuts
                default: break
                }
            }
            #endif
            .sheet(item: $sheet) { sheet in
                switch sheet {
                case .ask: ChatView()
                case .shortcuts: ShortcutsGalleryView()
                case .sources: SourcesView()
                case .settings: SettingsView()
                case .add: AddItemView()
                }
            }
            .searchable(text: $search, prompt: "Search senders, subjects, text")
            .refreshable {
                let n = DropFolder.importAll()
                if n > 0 { router.show("\(n) new item\(n == 1 ? "" : "s") from Shortcuts") }
            }
            .onReceive(tick) { now = $0 }
            .onChange(of: tab) { sourceFilter = nil }
        }
    }

    private var coverageStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(label: "All", systemImage: "tray.full", color: .accentColor, count: tabItems.count, selected: sourceFilter == nil) {
                    sourceFilter = nil
                }
                ForEach(sourceCounts, id: \.0) { id, count in
                    let p = profiles.profile(for: id)
                    chip(label: p.name, systemImage: p.systemImage, color: p.color, count: count, selected: sourceFilter == id) {
                        sourceFilter = sourceFilter == id ? nil : id
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
    }

    private func chip(label: String, systemImage: String, color: Color, count: Int, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage).foregroundStyle(selected ? .white : color)
                Text(label)
                Text("\(count)").foregroundStyle(selected ? .white.opacity(0.8) : .secondary)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(selected ? color : Color(.secondarySystemFill), in: Capsule())
            .foregroundStyle(selected ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func trailingSwipe(_ item: InboxItem) -> some View {
        if tab == .done {
            Button { item.reopen(); save() } label: { Label("Reopen", systemImage: "arrow.uturn.backward") }
                .tint(.blue)
        } else {
            Button { complete(item) } label: { Label("Done", systemImage: "checkmark") }
                .tint(.green)
            Menu { SnoozeMenu(item: item) } label: { Label("Snooze", systemImage: "clock") }
                .tint(.orange)
        }
    }

    @ViewBuilder
    private func leadingSwipe(_ item: InboxItem) -> some View {
        Button {
            item.isRead.toggle()
            save()
        } label: {
            Label(item.isRead ? "Unread" : "Read", systemImage: item.isRead ? "envelope.badge" : "envelope.open")
        }
        .tint(.blue)
    }

    private func complete(_ item: InboxItem) {
        item.markDone()
        save()
        if let hook = profiles.profile(for: item.sourceID).doneShortcut?.nilIfBlank {
            _ = try? ShortcutDispatcher.run(shortcut: hook, action: "done", item: item)
        }
    }

    private func save() { try? context.save() }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Menu {
                Button { sheet = .shortcuts } label: { Label("Shortcuts", systemImage: "square.stack.3d.up") }
                Button { sheet = .sources } label: { Label("Sources", systemImage: "point.3.connected.trianglepath.dotted") }
                Button { sheet = .settings } label: { Label("Settings", systemImage: "gearshape") }
            } label: {
                Image(systemName: "slider.horizontal.3")
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { sheet = .ask } label: { Image(systemName: "apple.intelligence") }
                .accessibilityLabel("Ask your inbox")
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { sheet = .add } label: { Image(systemName: "square.and.pencil") }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        switch tab {
        case .inbox:
            ContentUnavailableView {
                Label(allItems.isEmpty ? "Nothing flowing in yet" : "Inbox zero", systemImage: allItems.isEmpty ? "tray" : "checkmark.circle")
            } description: {
                Text(allItems.isEmpty
                     ? "Shortcuts fill this inbox. Add a ready-made shortcut from ☰ › Shortcuts, or add an item by hand."
                     : "Everything is handled or snoozed.")
            } actions: {
                if allItems.isEmpty {
                    Button("Add Shortcuts") { sheet = .shortcuts }
                        .buttonStyle(.borderedProminent)
                    Button("Add Sample Items") { SampleData.insert(into: context) }
                }
            }
        case .snoozed:
            ContentUnavailableView("Nothing snoozed", systemImage: "clock")
        case .done:
            ContentUnavailableView("Nothing done yet", systemImage: "checkmark.circle")
        }
    }
}

struct SnoozeMenu: View {
    @Environment(\.modelContext) private var context
    let item: InboxItem

    var body: some View {
        ForEach(SnoozeOption.allCases) { option in
            Button {
                item.snooze(until: option.date())
                try? context.save()
            } label: {
                Label(option.title, systemImage: option.systemImage)
            }
        }
    }
}

enum SnoozeOption: String, CaseIterable, Identifiable {
    case oneHour, thisEvening, tomorrow, nextWeek
    var id: String { rawValue }

    var title: String {
        switch self {
        case .oneHour: "In 1 Hour"
        case .thisEvening: "This Evening"
        case .tomorrow: "Tomorrow Morning"
        case .nextWeek: "Next Week"
        }
    }

    var systemImage: String {
        switch self {
        case .oneHour: "clock"
        case .thisEvening: "moon"
        case .tomorrow: "sunrise"
        case .nextWeek: "calendar"
        }
    }

    func date(from now: Date = .now, calendar: Calendar = .current) -> Date {
        func at(_ hour: Int, daysAhead: Int) -> Date {
            let day = calendar.date(byAdding: .day, value: daysAhead, to: calendar.startOfDay(for: now))!
            return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)!
        }
        switch self {
        case .oneHour:
            return now.addingTimeInterval(3600)
        case .thisEvening:
            let evening = at(18, daysAhead: 0)
            return evening > now ? evening : at(18, daysAhead: 1)
        case .tomorrow:
            return at(8, daysAhead: 1)
        case .nextWeek:
            let monday = calendar.nextDate(after: now, matching: DateComponents(weekday: 2), matchingPolicy: .nextTime)!
            return calendar.date(bySettingHour: 8, minute: 0, second: 0, of: monday)!
        }
    }
}
