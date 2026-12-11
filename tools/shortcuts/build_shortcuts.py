#!/usr/bin/env python3
"""Generate and sign Smart Inbox's preset Shortcuts.

Writes signed .shortcut files into SmartInbox/Resources/Shortcuts/. The app bundles them
and installs each with one tap (share sheet › Shortcuts). Re-run after changing an
intent's parameters, the bundle id, or a preset:

    python3 tools/shortcuts/build_shortcuts.py

Every action and parameter key here is taken from a verified source, so the presets
import without "unknown action" gaps:
  * Apple's gallery shortcuts on macOS (WorkflowKit.framework/.../Gallery.bundle):
    MorningReport (filter.calendarevents / filter.reminders), ActionItems
    (repeat.each, addnewreminder), DocumentReview (showresult).
  * Parameter names in ActionKit's Localizable.loctable (WFCalendarItem*, WFSendMessage*).
  * Cherri's action definitions (github.com/electrikmilk/cherri): sendemail, sendmessage,
    detect.dictionary, getvalueforkey, getclipboard.
  * Smart Inbox's own App Intents, in the AppIntentDescriptor format Shortcuts writes.

Signing uses macOS's `shortcuts sign --mode anyone` (needs an Apple Account signed in).
"""

from __future__ import annotations

import plistlib
import shutil
import subprocess
import sys
import tempfile
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "SmartInbox" / "Resources" / "Shortcuts"

BUNDLE_ID = "smartinbox"
TEAM_ID = "6K96F5BYTN"
APP_NAME = "Smart Notification Center"

OBJ = "￼"  # Shortcuts' placeholder character for an inline variable


# --- Serialization helpers -------------------------------------------------

def new_uuid() -> str:
    return str(uuid.uuid4()).upper()


SHORTCUT_INPUT = {"Type": "ExtensionInput"}
REPEAT_ITEM = {"Type": "Variable", "VariableName": "Repeat Item"}


def output(uid: str, name: str) -> dict:
    return {"Type": "ActionOutput", "OutputUUID": uid, "OutputName": name}


def attachment(var: dict) -> dict:
    """A variable used as a whole parameter value."""
    return {"Value": var, "WFSerializationType": "WFTextTokenAttachment"}


def text(*parts) -> dict:
    """Text mixing literal strings and variables (dicts)."""
    s, ranges = "", {}
    for p in parts:
        if isinstance(p, str):
            s += p
        else:
            ranges[f"{{{len(s)}, 1}}"] = p
            s += OBJ
    return {"Value": {"string": s, "attachmentsByRange": ranges}, "WFSerializationType": "WFTextTokenString"}


def action(identifier: str, params: dict | None = None, uid: str | None = None) -> dict:
    p = {"UUID": uid or new_uuid()}
    p.update(params or {})
    return {"WFWorkflowActionIdentifier": f"is.workflow.actions.{identifier}", "WFWorkflowActionParameters": p}


def app_intent(intent: str, params: dict, uid: str | None = None) -> dict:
    p = {
        "UUID": uid or new_uuid(),
        "AppIntentDescriptor": {
            "TeamIdentifier": TEAM_ID,
            "BundleIdentifier": BUNDLE_ID,
            "Name": APP_NAME,
            "AppIntentIdentifier": intent,
            "ActionRequiresAppInstallation": True,
        },
    }
    p.update(params)
    return {"WFWorkflowActionIdentifier": f"{BUNDLE_ID}.{intent}", "WFWorkflowActionParameters": p}


def comment(t: str) -> dict:
    return action("comment", {"WFCommentActionText": t})


def repeat_each(over: dict, body: list) -> list:
    group = new_uuid()
    return [
        action("repeat.each", {"WFInput": attachment(over), "GroupingIdentifier": group, "WFControlFlowMode": 0}),
        *body,
        action("repeat.each", {"GroupingIdentifier": group, "WFControlFlowMode": 2}),
    ]


def add_item(source: str, title, body=None, **extra) -> dict:
    """Smart Inbox's "Add Inbox Item" action."""
    params = {"title": title, "source": source}
    if body is not None:
        params["body"] = body
    params.update(extra)
    return app_intent("AddInboxItemIntent", params)


# Input types, as Apple's MorningReport gallery shortcut lists them (accepts nearly anything).
ANY_INPUT = [
    "WFAppContentItem", "WFArticleContentItem", "WFContactContentItem", "WFDateContentItem",
    "WFEmailAddressContentItem", "WFGenericFileContentItem", "WFImageContentItem", "WFLocationContentItem",
    "WFDCMapsLinkContentItem", "WFPDFContentItem", "WFPhoneNumberContentItem", "WFRichTextContentItem",
    "WFSafariWebPageContentItem", "WFStringContentItem", "WFURLContentItem",
]
EMAIL_INPUT = ["WFEmailContentItem", "WFRichTextContentItem", "WFStringContentItem", "WFGenericFileContentItem"]
TEXT_INPUT = ["WFStringContentItem"]


def workflow(actions: list, *, glyph: int, color: int, inputs: list[str] | None = None,
             types: list[str] | None = None) -> dict:
    return {
        "WFWorkflowClientVersion": "4018.0.4",
        "WFWorkflowMinimumClientVersion": 900,
        "WFWorkflowMinimumClientVersionString": "900",
        "WFWorkflowIcon": {"WFWorkflowIconStartColor": color, "WFWorkflowIconGlyphNumber": glyph},
        "WFWorkflowImportQuestions": [],
        "WFWorkflowInputContentItemClasses": inputs or [],
        "WFWorkflowOutputContentItemClasses": [],
        "WFWorkflowHasOutputFallback": False,
        "WFWorkflowHasShortcutInputVariables": bool(inputs),
        "WFWorkflowTypes": types or [],
        "WFQuickActionSurfaces": [],
        "WFWorkflowActions": actions,
    }


RED, BLUE, TEAL, GREEN, YELLOW, ORANGE, PURPLE, GRAY = (
    4282601983, 463140863, 1440408063, 4292093695, 4274264319, 4251333119, 2071128575, 255)
GLYPH_ENVELOPE, GLYPH_MESSAGE, GLYPH_CHECK, GLYPH_CALENDAR, GLYPH_TRAY, GLYPH_CLIPBOARD, GLYPH_SUN = (
    59511, 59446, 61704, 59797, 59781, 59817, 59845)


# --- Inbound: get things into Smart Inbox ---------------------------------

def send_to_inbox() -> dict:
    """Share sheet: whatever you share (a link, text, a note) becomes an item."""
    return workflow([
        add_item("shortcut", text(SHORTCUT_INPUT), text(SHORTCUT_INPUT)),
    ], glyph=GLYPH_TRAY, color=BLUE, inputs=ANY_INPUT, types=["ActionExtension"])


def clipboard_to_inbox() -> dict:
    clip = new_uuid()
    return workflow([
        action("getclipboard", {}, clip),
        add_item("shortcut", text(output(clip, "Clipboard")), text(output(clip, "Clipboard"))),
    ], glyph=GLYPH_CLIPBOARD, color=TEAL)


def sync_day() -> dict:
    """Today's events and due reminders, one item each (filters copied from Apple's Morning Report)."""
    events, open_rem, due_rem = new_uuid(), new_uuid(), new_uuid()
    return workflow([
        comment("Pulls today's calendar events and due reminders into Smart Inbox. "
                "Run it from a Time of Day automation (e.g. 7:00 AM, Run Immediately) for a morning queue."),
        action("filter.calendarevents", {"WFContentItemFilter": {
            "Value": {"WFActionParameterFilterPrefix": 1, "WFContentPredicateBoundedDate": False,
                      "WFActionParameterFilterTemplates": [{
                          "Property": "Start Date", "Operator": 1002, "Values": {"Unit": 16, "Number": "1"},
                          "Removable": False, "Bounded": True}]},
            "WFSerializationType": "WFContentPredicateTableTemplate"}}, events),
        *repeat_each(output(events, "Calendar Events"), [
            add_item("calendar", text(REPEAT_ITEM), text(REPEAT_ITEM)),
        ]),
        action("filter.reminders", {"WFContentItemFilter": {
            "Value": {"WFActionParameterFilterPrefix": 1, "WFContentPredicateBoundedDate": False,
                      "WFActionParameterFilterTemplates": [{
                          "Operator": 4, "Values": {"Bool": False}, "Removable": True, "Property": "Is Completed"}]},
            "WFSerializationType": "WFContentPredicateTableTemplate"}}, open_rem),
        action("filter.reminders", {
            "WFContentItemFilter": {
                "Value": {"WFActionParameterFilterPrefix": 0, "WFContentPredicateBoundedDate": False,
                          "WFActionParameterFilterTemplates": [
                              {"Operator": 1002, "Values": {}, "Removable": True, "Property": "Due Date"},
                              {"Operator": 0, "Values": {"Date": attachment({"Type": "CurrentDate"})},
                               "Removable": True, "Property": "Due Date"}]},
                "WFSerializationType": "WFContentPredicateTableTemplate"},
            "WFContentItemInputParameter": attachment(output(open_rem, "Reminders")),
        }, due_rem),
        *repeat_each(output(due_rem, "Reminders"), [
            add_item("reminders", text(REPEAT_ITEM), text(REPEAT_ITEM)),
        ]),
    ], glyph=GLYPH_SUN, color=YELLOW)


def capture_email() -> dict:
    """For an Email automation: hands the whole email to the app, which reads subject/sender/date."""
    return workflow([
        comment("Run this from an Email automation (Shortcuts › Automation › + › Email › Run Immediately). "
                "Smart Inbox reads the subject, sender and date from the email itself."),
        app_intent("CaptureEmailIntent", {
            "email": attachment(SHORTCUT_INPUT),
            "text": text(SHORTCUT_INPUT),
            "source": "mail",
        }),
    ], glyph=GLYPH_ENVELOPE, color=RED, inputs=EMAIL_INPUT)


# --- Outbound: run by Smart Inbox with its JSON payload as input ----------

def parse_payload(*keys: str) -> tuple[list, dict]:
    """Get Dictionary from Input, then one Get Dictionary Value per key."""
    dict_uid = new_uuid()
    acts = [action("detect.dictionary", {"WFInput": attachment(SHORTCUT_INPUT)}, dict_uid)]
    outs = {}
    for k in keys:
        uid = new_uuid()
        acts.append(action("getvalueforkey", {
            "WFGetDictionaryValueType": "Value",
            "WFDictionaryKey": k,
            "WFInput": attachment(output(dict_uid, "Dictionary")),
        }, uid))
        outs[k] = output(uid, "Dictionary Value")
    return acts, outs


def reply_via_mail() -> dict:
    acts, v = parse_payload("to", "subject", "quoted_body")
    acts.append(action("sendemail", {
        "WFSendEmailActionToRecipients": attachment(v["to"]),
        "WFSendEmailActionSubject": text(v["subject"]),
        "WFSendEmailActionInputAttachments": text(v["quoted_body"]),
        "WFSendEmailActionShowComposeSheet": False,
    }))
    return workflow(acts, glyph=GLYPH_ENVELOPE, color=BLUE, inputs=TEXT_INPUT)


def reply_via_messages() -> dict:
    acts, v = parse_payload("to", "text")
    acts.append(action("sendmessage", {
        "WFSendMessageActionRecipients": attachment(v["to"]),
        "WFSendMessageContent": text(v["text"]),
        "ShowWhenRun": False,
    }))
    return workflow(acts, glyph=GLYPH_MESSAGE, color=GREEN, inputs=TEXT_INPUT)


def remind_me() -> dict:
    acts, v = parse_payload("title", "item_id")
    acts.append(action("addnewreminder", {
        "WFCalendarItemTitle": text(v["title"]),
        "WFCalendarItemNotes": text("smartinbox://item/", v["item_id"]),
    }))
    return workflow(acts, glyph=GLYPH_CHECK, color=ORANGE, inputs=TEXT_INPUT)


def block_time() -> dict:
    acts, v = parse_payload("title", "item_id")
    acts.append(action("addnewevent", {
        "WFCalendarItemTitle": text("Handle: ", v["title"]),
        "WFCalendarItemStartDate": "in 1 hour",
        "WFCalendarItemEndDate": "in 90 minutes",
        "WFCalendarItemNotes": text("smartinbox://item/", v["item_id"]),
    }))
    return workflow(acts, glyph=GLYPH_CALENDAR, color=PURPLE, inputs=TEXT_INPUT)


# File slug → (name shown in Shortcuts, builder). Outbound names must match SourceCatalog in the app.
SHORTCUTS = {
    "send-to-inbox": ("Send to Smart Inbox", send_to_inbox),
    "clipboard-to-inbox": ("Clipboard to Smart Inbox", clipboard_to_inbox),
    "sync-day": ("SI · Sync My Day", sync_day),
    "capture-email": ("SI · Capture Email", capture_email),
    "reply-mail": ("SI · Reply via Mail", reply_via_mail),
    "reply-messages": ("SI · Reply via Messages", reply_via_messages),
    "remind-me": ("SI · Add to Reminders", remind_me),
    "block-time": ("SI · Block Time", block_time),
}


def main() -> int:
    if not shutil.which("shortcuts"):
        print("error: the `shortcuts` CLI (macOS) is required to sign", file=sys.stderr)
        return 1
    if OUT.exists():
        for old in OUT.glob("*.shortcut"):
            old.unlink()
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        for slug, (name, build) in SHORTCUTS.items():
            unsigned = Path(tmp) / f"{name}.shortcut"  # the file name becomes the imported shortcut's name
            unsigned.write_bytes(plistlib.dumps(build(), fmt=plistlib.FMT_BINARY))
            signed = OUT / f"{slug}.shortcut"
            result = subprocess.run(
                ["shortcuts", "sign", "--mode", "anyone", "--input", str(unsigned), "--output", str(signed)],
                capture_output=True, text=True,
            )
            if result.returncode:
                print(result.stdout, file=sys.stderr)
                print(result.stderr, file=sys.stderr)
                print("error: Generate presets on a Mac signed into an Apple Account, then commit the signed files in SmartInbox/Resources/Shortcuts/.", file=sys.stderr)
                return result.returncode
            print(f"signed {signed.relative_to(ROOT)}  ({name}, {signed.stat().st_size} bytes)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
