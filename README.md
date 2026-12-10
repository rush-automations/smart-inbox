# Smart Inbox

A quick iOS inbox that is wired **two ways** into Apple Shortcuts:

- **Inbound:** any Shortcut, Personal Automation, or app can push items in (the *Add Inbox Item* action or a `smartinbox://add` URL).
- **Outbound:** every reply or action on an item runs a *named* Shortcut with a JSON payload. A reply goes back out through the account it came in on: Gmail replies leave from Gmail, iMessages are answered by iMessage.

This beats email forwarding because the reply really leaves from the original account and channel, and the inbox knows whether it went out. Shortcuts reports success or failure through x-callback-url.

```
 Mail / Messages / Calendar / any app
        │  Personal Automation → "Add Inbox Item"   (or smartinbox://add?...)
        ▼
 ┌──────────────┐  reply / action   shortcuts://x-callback-url/run-shortcut
 │ Smart Inbox  │ ───────────────►  name="SI · Reply via Gmail", input = JSON payload
 │  (SwiftData) │ ◄───────────────  smartinbox://callback?entry=…&outcome=success|error|cancel
 └──────────────┘
```

## Running it

Open `SmartInbox.xcodeproj` in Xcode 27 and run on an iPhone. Signing is automatic with team `6K96F5BYTN`, and the bundle ID is `smartinbox`. Requires iOS 26+.

Inbound and outbound both work in the Simulator, but the Simulator's Shortcuts app can't run shortcuts, so test real sends on a device.

The project uses Xcode's synced folders: drop a file into `SmartInbox/` and it's in the target. No project generator is needed.

## App Store deployment

Run **Actions → iOS App Store → Run workflow** in GitHub. The default run verifies a Release archive. Select `main` and enable **Upload the archive to App Store Connect** to sign the archive and send it to [Smart Notification Center](https://appstoreconnect.apple.com/apps/6845576716/distribution/ios/version/inflight).

The release uses the Xcode project's marketing version and a UTC Unix timestamp as its build number. Both can be overridden at dispatch. GitHub Actions uses the `APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID`, and `APP_STORE_CONNECT_API_KEY_P8` repository secrets for destination verification and Xcode cloud signing.

After Apple processes the build, choose it for the version in App Store Connect when preparing an App Review submission.

## Opinionated starter Shortcuts

The full recipes are in the app (☰ › Starter Shortcuts), step by step. The names must match exactly. You can rename them per source under ☰ › Sources.

| Direction | Name | What it does |
|---|---|---|
| In | Gmail → Smart Inbox | Email automation on your Gmail account → Add Inbox Item (source `gmail`) |
| In | Outlook / Exchange → Smart Inbox | Same for your work account (source `outlook`) |
| In | Messages → Smart Inbox | Message automation for VIPs / keywords (source `messages`) |
| In | Morning Agenda → Smart Inbox | 7:30am: today's events and due reminders |
| In | Anything → Smart Inbox | `smartinbox://add?...` from any app |
| Out | `SI · Reply via Gmail` | Send Email *from your Gmail account* to `to`, subject `subject`, body `quoted_body` |
| Out | `SI · Reply via Outlook` | Same, from your work account |
| Out | `SI · Reply via iCloud Mail` | Same, from iCloud |
| Out | `SI · Reply via Messages` | Send Message `text` to `to` |
| Out | `SI · Add to Reminders` | "Remind Me": a Reminder that links back to the item |
| Out | `SI · Block Time` | "Block Time": a 30-min calendar block |

Any Shortcut can become an action button. Attach it to a source (Sources › Actions), to every item (Settings › Global Actions), or to a single item (Add Inbox Item › Extra Actions = `Label=Shortcut Name`).

## Outbound payload contract (v1)

Outbound Shortcuts receive **Text** input holding a flat JSON object. Read it with *Get Dictionary from Input*, then *Get Dictionary Value*.

| Key | Meaning |
|---|---|
| `action` | `reply`, `done`, or the action's label |
| `text` | What the user typed (replies only) |
| `to` | Reply address: the sender handle, or an address parsed from `sender` |
| `subject` | `Re: <title>` |
| `quoted_body` | `text` plus a quote of the original message |
| `title`, `body` | The item (body truncated to 4,000 characters) |
| `source`, `account`, `sender`, `sender_handle` | Where it came from |
| `external_id`, `thread_id`, `original_url` | Whatever the inbound Shortcut supplied |
| `item_id`, `entry_id`, `received_at`, `shortcut`, `v` | Bookkeeping |
| `callback_url` | Optional: open this yourself if you run the Shortcut some other way |

Smart Inbox adds `x-success` / `x-error` / `x-cancel` itself, so a Shortcut needs no extra steps to report back. A successful `reply` marks the item done (Settings toggle).

## Shortcuts actions (App Intents)

- **Add Inbox Item.** Title, Source, Body, Sender, Sender Handle, Account, Received, External ID, Thread ID, Original URL, Reply Shortcut, Extra Actions. It upserts on (Source, External ID), so re-running an automation never duplicates an item.
- **Get Inbox Items** (status / source / limit): build digests, or bulk-act on items.
- **Mark Inbox Item Done**, **Snooze Inbox Item**, **Reopen Inbox Item**.
- **Log Reply on Inbox Item**: record a reply that was sent outside Smart Inbox.
- **Open Smart Inbox**, **Open Inbox Item**.
- Each Inbox Item exposes every field to *Get Details of Inbox Item*, plus a `smartinbox://item/<id>` deep link.

## URL scheme

```
smartinbox://add?title=…&source=gmail&body=…&sender=…&handle=…&account=…
                 &id=<external id>&thread=…&url=<open-original link>
                 &reply=<shortcut>&actions=Label=Shortcut|Label=Shortcut&date=<ISO8601>&open=1
smartinbox://item/<uuid>
smartinbox://callback?entry=…&item=…&outcome=success|error|cancel     (used by Shortcuts)
```

## Code map

| Path | |
|---|---|
| `SmartInbox/Model/InboxItem.swift` | SwiftData model, status/snooze, outbound history |
| `SmartInbox/Model/SourceProfile.swift` | Built-in source profiles (reply Shortcut, color, open URL) |
| `SmartInbox/Model/ProfileStore.swift` | User overrides, global actions, settings |
| `SmartInbox/Model/InboxStore.swift` | Shared container, upsert/dedupe, queries |
| `SmartInbox/Dispatch/ShortcutDispatcher.swift` | Payload, x-callback URL, callback handling |
| `SmartInbox/Dispatch/AppRouter.swift` | `smartinbox://` handling, navigation, toasts |
| `SmartInbox/Intents/` | App Intents, entity and query, App Shortcuts |
| `SmartInbox/Starter/StarterRecipes.swift` | The starter-kit content |
| `SmartInbox/Views/` | SwiftUI screens |

Debug builds replay URLs passed in the `SI_TEST_URLS` environment variable (space-separated) at launch. They also send a test reply from `SI_TEST_REPLY="<source>|<externalID>|<text>"`. Use this with `SIMCTL_CHILD_…` and `xcrun simctl launch` to test without tapping.

## Known limits

- **Threading.** Shortcuts' *Send Email* can't set `In-Reply-To`/`References`. Replies go to the right person, from the right account, with `Re:`, but some recipients' clients may show them as a new thread. True threading needs a direct Gmail API / Microsoft Graph sender (a good v2).
- **Inbound email needs Apple Mail.** The Email automation trigger watches accounts in Apple Mail, not in the Gmail or Outlook apps. Accounts your employer blocks with MDM won't be visible, by design.
- **Message automations need a filter.** Each one needs a Sender or "Contains" value, so make one per VIP group or keyword set.
- **Outbound briefly opens Shortcuts.** That's the only way an app can run an arbitrary user Shortcut. If the hop back gets interrupted, the entry stays *pending*; long-press it to mark it sent or failed, or to retry.
- **Unverified recipe fields.** The recipes' field names (e.g. *Contents*, *Date Received*) follow current Shortcuts UI and haven't been run on a device yet.
