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

Open `SmartInbox.xcodeproj` in Xcode 27 and run on an iPhone, or choose **My Mac** to run the Mac app (Mac Catalyst). Signing is automatic with team `6K96F5BYTN`, and both apps use the bundle ID `smartinbox`, so a single App Store record covers both (universal purchase). Requires iOS 26+ or macOS 26+.

On the Mac:
- **Add** in ☰ › Shortcuts opens Shortcuts' own import dialog.
- The Inbox folder is at `~/Library/Containers/smartinbox/Data/Documents/Inbox`, and Shortcuts can open it in Finder.
- Replies, Shortcuts callbacks and Ask all work the same as on iPhone.
- The Mac build is sandboxed (`Config/SmartInbox-Mac.entitlements`).

The icon is an Icon Composer file (`SmartInbox/AppIcon.icon`). It pairs a black fill with a white glyph layer that `tools/icon/make_icon.swift` draws, so iOS and macOS each render a full-bleed icon in their own shape.

Inbound and outbound both work in the Simulator, but the Simulator's Shortcuts app can't run shortcuts, so test real sends on a device.

The project uses Xcode's synced folders: drop a file into `SmartInbox/` and it's in the target. No project generator is needed.

## App Store deployment

Run **Actions → App Store (iOS + Mac) → Run workflow** in GitHub. Choose **both**, **ios** or **mac**. The default run verifies a Release archive for each. Select `main` and enable **Upload the archive to App Store Connect** to sign the archive and send it to [Smart Notification Center](https://appstoreconnect.apple.com/apps/6845576716/distribution/ios/version/inflight). Mac uploads need macOS added as a platform on that App Store Connect app first.

The release uses the Xcode project's marketing version and a UTC Unix timestamp as its build number. Both can be overridden at dispatch. GitHub Actions uses the `APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID`, and `APP_STORE_CONNECT_API_KEY_P8` repository secrets for destination verification and Xcode cloud signing.

After Apple processes the build, choose it for the version in App Store Connect when preparing an App Review submission.

Before an upload, all eight signed preset files must exist in `SmartInbox/Resources/Shortcuts/`. Generate them with `python3 tools/shortcuts/build_shortcuts.py` on a Mac signed into an Apple Account and commit the resulting `.shortcut` files. Hosted runners may be unable to sign Shortcuts; the App Store Connect API key does not replace that Apple Account. The release workflow reuses existing presets, attempts generation if missing, and rejects an archive missing any preset so gallery buttons cannot silently ship without their files.

For the Guideline 2.1 response, see `assets/app-store/review-notes.txt` and `assets/app-store/4 - Physical device QA and resubmission.md`. The **App Review information** workflow can inspect the live review state and update Notes without exposing the API key. A physical-device recording and QA of the candidate build remain required before resubmission.

## How it connects to Shortcuts

Smart Notification Center is a control plane in front of Apple Shortcuts. It has no mail APIs, servers or bundled shortcuts.

**In:**
- **Inbox drop folder.** Files › On My iPhone › Smart Notification Center › Inbox. Any shortcut can feed the inbox with Apple's built-in *Save File* / *Append to Text File*. Files are imported, then deleted, whenever the app becomes active or you pull to refresh. `DropFolder.swift` accepts these formats:
  - Plain text: the first line is the title.
  - Header lines (`Subject:`, `From:`, `Source:`, optionally `Account:`, `Handle:`, `ID:`, `Thread:`, `URL:`, `Date:`), then a blank line, then the body.
  - `.eml` files.
  - JSON objects or arrays.
  - Several items in one file, separated by `---`.

  Items without an ID get a content hash. A scan that sees the same emails every run therefore never makes duplicates.
- **App actions for shortcuts built in the editor:** *Add Inbox Item*, *Capture Email* (parses a whole email), *Capture Message*, *Get Inbox Items*, and the triage actions.
- **Links:** `smartinbox://add?...`.

**Out:**
- **Reply.** Send runs `SI · Reply via Mail` (or `SI · Reply via Messages`) with `to`, `subject`, `quoted_body` and `account` pre-filled. *Open Draft* opens a native Mail/Messages draft instead.
- **Actions.** Remind Me, Block Time and your own actions run their `SI · …` shortcut with the same JSON payload. Shortcuts reports back through x-callback-url.

**Ready-made shortcuts (☰ › Shortcuts):** one tap each (Add › Shortcuts in the share sheet):

| Shortcut | What it does |
|---|---|
| Send to Smart Inbox | Share sheet: a shared link, text or note becomes an item |
| Clipboard to Smart Inbox | The clipboard becomes an item |
| SI · Sync My Day | Today's calendar events and due reminders, one item each (pair with a Time of Day automation) |
| SI · Capture Email | Adds the email it's given (pair with an Email automation) |
| SI · Reply via Mail / Messages | What Send runs: sends the reply without a draft sheet |
| SI · Add to Reminders / Block Time | What the Remind Me and Block Time buttons run |

They are generated and signed by `tools/shortcuts/build_shortcuts.py` into `SmartInbox/Resources/Shortcuts/`. Every action format in the generator comes from Apple's gallery shortcuts on macOS, ActionKit's parameter names, or Cherri's action definitions; see the script's header.

**Ask (✦ in the inbox toolbar):** a chat with Apple Intelligence's on-device model (FoundationModels). The inbox is never put in the prompt. The model queries it with tools, which are built for a small model:
- **Filters are menus.** `list_items` takes a kind (emails, messages, calendar events, …), a time (today, last 7 days, …) and a status as enums, so the model picks valid filters instead of writing search strings.
- **Keywords are forgiving.** Generic words like "events" or "today" are ignored. Topics expand to related words ("travel" also matches flight and hotel). An empty result widens to all items.
- **Code makes the judgment calls.** `triage` runs a fresh model session per item that only pulls out facts: the request, the deadline, and the gist. Code then decides what needs a reply, what has a deadline and what's FYI.
- **Helpers read the long text.** `ask_items` gives each matching item to a fresh session with a question. `read_item` pages through one item.
- **Actions.** `mark_done` and `snooze_items` accept an item's id or words from its title.

Code is in `SmartInbox/Agent/`.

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

- **Capture Email**: give it the whole email from an Email automation (Email and Email Text). The app parses the RFC 822 message itself, so the shortcut doesn't rely on Shortcuts' property names. It extracts subject, sender, date, Message-ID (used for dedupe) and thread headers, decoding encoded words, quoted-printable and base64. Settings › Capture Log shows exactly what each capture received.
- **Capture Message**: message text and sender, from a Message automation.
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
| `SmartInbox/Starter/PresetShortcuts.swift` | The bundled ready-made shortcuts |
| `tools/shortcuts/build_shortcuts.py` | Generates and signs those shortcuts |
| `SmartInbox/Model/DropFolder.swift` | Inbox drop folder import |
| `SmartInbox/Model/EmailParser.swift` | Minimal RFC 822 / MIME parser for Capture Email |
| `SmartInbox/Views/` | SwiftUI screens |

Debug builds replay URLs passed in the `SI_TEST_URLS` environment variable (space-separated) at launch. They also send a test reply from `SI_TEST_REPLY="<source>|<externalID>|<text>"`. Use this with `SIMCTL_CHILD_…` and `xcrun simctl launch` to test without tapping.

## Known limits

- **Threading.** Shortcuts' *Send Email* can't set `In-Reply-To`/`References`. Replies go to the right person, from the right account, with `Re:`, but some recipients' clients may show them as a new thread. The app deliberately stays Shortcuts-only, so this is a platform limit.
- **Inbound email needs Apple Mail.** The Email automation trigger watches accounts in Apple Mail, not in the Gmail or Outlook apps. Accounts your employer blocks with MDM won't be visible, by design.
- **Message automations need a filter.** Each one needs a Sender or "Contains" value, so make one per VIP group or keyword set.
- **Outbound briefly opens Shortcuts.** That's the only way an app can run an arbitrary user Shortcut. If the hop back gets interrupted, the entry stays *pending*; long-press it to mark it sent or failed, or to retry.
- **Capture input format unverified on device.** It isn't yet confirmed whether Shortcuts hands Capture Email a full RFC 822 file or text only. If it's text only, the first line becomes the title. Check Settings › Capture Log.
- **Gmail in Apple Mail is fetched, not pushed.** Capture speed depends on Mail's Fetch New Data interval.
