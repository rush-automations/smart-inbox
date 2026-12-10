#if DEBUG
import Foundation
import SwiftData

/// Debug-only launch switches for App Store screenshots (never in Release builds):
///   SI_SCREENSHOT=1        replace the inbox with a realistic, fictional sample inbox
///   SI_SHEET=ask|shortcuts open that sheet at launch
///   SI_OPEN=<externalID>   open that item
///   SI_ASK="question"      send a question in Ask at launch
enum ScreenshotMode {
    static var env: [String: String] { ProcessInfo.processInfo.environment }
    static var isOn: Bool { env["SI_SCREENSHOT"] == "1" }

    @MainActor
    static func prepare(router: AppRouter) {
        guard isOn else { return }
        let store = InboxStore.shared
        for item in store.items(status: nil, source: nil, limit: 5000) { store.context.delete(item) }
        store.save()
        let now = Date.now
        func ago(_ minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }
        let drafts: [ItemDraft] = [
            ItemDraft(sourceID: "outlook", title: "Q1 roadmap: need your call on scope by Thursday",
                      body: "Can you confirm whether we're cutting template sharing from Q1? I need a decision before Thursday's review so I can update the plan.\n\nThanks,\nPriya",
                      account: "you@work.example", sender: "Priya Shah <priya@work.example>", receivedAt: ago(12), externalID: "shot-1"),
            ItemDraft(sourceID: "messages", title: "Flight moved to 6:40am — still want a ride?",
                      body: "Flight moved to 6:40am — still want a ride?", sender: "Alex", senderHandle: "+15555550123",
                      receivedAt: ago(26), externalID: "shot-2"),
            ItemDraft(sourceID: "calendar", title: "Design review", body: "Design review, 2:00–3:00 PM, Studio B",
                      receivedAt: ago(40), externalID: "shot-3"),
            ItemDraft(sourceID: "gmail", title: "Your lease renewal: please sign by Dec 15",
                      body: "Your renewal documents are ready. Please review and sign by December 15 to lock in your current rate.\n\nLeasing Office",
                      account: "you@gmail.example", sender: "Leasing Office <leasing@homes.example>", receivedAt: ago(75), externalID: "shot-4"),
            ItemDraft(sourceID: "reminders", title: "Submit expense report", body: "Due today",
                      receivedAt: ago(90), externalID: "shot-5"),
            ItemDraft(sourceID: "gmail", title: "Your flight to SFO is confirmed",
                      body: "Confirmation K7Q2LM. Departs Friday 6:40 AM, BOS → SFO. Seat 14C.",
                      account: "you@gmail.example", sender: "Skyline Air <noreply@skyline.example>", receivedAt: ago(130), externalID: "shot-6"),
            ItemDraft(sourceID: "icloud", title: "Dinner Saturday?",
                      body: "We're thinking 7pm at the new place on Main. Are you in? Bring Sam!",
                      account: "you@icloud.example", sender: "Jordan Lee <jordan@icloud.example>", receivedAt: ago(200), externalID: "shot-7"),
            ItemDraft(sourceID: "calendar", title: "Dentist", body: "Dentist, 5:30 PM",
                      receivedAt: ago(220), externalID: "shot-8"),
            ItemDraft(sourceID: "outlook", title: "Lunch next week?",
                      body: "Want to grab lunch Tuesday or Wednesday? My treat.", account: "you@work.example",
                      sender: "Dev Patel <dev@work.example>", receivedAt: ago(320), externalID: "shot-9"),
            ItemDraft(sourceID: "shortcut", title: "The case for a calmer inbox",
                      body: "Saved from Safari: https://example.com/calm-inbox", receivedAt: ago(400), externalID: "shot-10"),
        ]
        for d in drafts { store.upsert(d) }
        if let id = env["SI_OPEN"], let item = store.items(status: nil, source: nil, limit: 100).first(where: { $0.externalID == id }) {
            router.path = [item.id]
        }
    }
}
#endif
