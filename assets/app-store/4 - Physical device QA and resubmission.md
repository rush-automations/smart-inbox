# Physical-device QA and resubmission

## Status on December 11, 2026

iOS 1.0 is Rejected with build 1796928289 selected; the review submission has Unresolved Issues. The Notes field was empty and there were no review attachments. The seven-part draft is now saved and read-back verified in App Store Connect; no review conversation reply or resubmission has been sent. Recording/device QA evidence has not been provided.

The updated app compiled and archived successfully with Xcode 27.1 in [the validation run](https://github.com/rush-automations/smart-inbox/actions/runs/48863638032). The workflow then correctly failed its new missing-preset check. Shortcuts signing reported: "In order to do this, you must be signed into iCloud."

On a Mac signed into iCloud, from an up-to-date checkout, run:

```sh
python3 tools/shortcuts/build_shortcuts.py
git add SmartInbox/Resources/Shortcuts
git commit -m "Bundle signed preset Shortcuts"
git push
```

Then run the iOS release workflow, check packaging succeeds, upload the new candidate, and test/record that build. An API key cannot substitute for the iCloud account required to sign these presets. The gallery now displays an error instead of silently ignoring a missing file.

## Required device evidence

Do not resubmit until the recording and physical-device QA are complete. Replace section 1 of review-notes.txt with the actual recording attachment filename, tested app version/build, device model, OS version and test date. Never describe simulator footage as a physical-device recording.

Use the exact candidate build from TestFlight on a physical device running the latest publicly released OS. Test each supported device platform, including iPad. Mac Catalyst requires separate QA if submitting that platform.

Record a continuous typical flow beginning on the Home Screen and launching the app:

1. Launch, add sample items, open/read an item, search and filter.
2. Mark an item done, show Done and reopen it. Snooze another and show Snoozed.
3. Add an item manually, quit/relaunch and verify persistence.
4. Install an inbound preset from the Shortcuts gallery, run it with harmless data and show the new inbox item. Check every Add button opens a valid import.
5. Demonstrate a reply using an account and recipient you control, plus the Shortcuts callback/outbound result. Never send to fictional sample recipients. Verify cancel/failure behavior and the sending account. Do not claim automatic account selection without testing it.
6. Run Remind Me and Block Time and verify the created objects.
7. On an eligible device with Apple Intelligence enabled and downloaded, ask about the test inbox. Check the unavailable explanation when AI is unavailable.
8. Test file imports and actual email automation input; the README identifies the latter as unverified. Check repeated import deduplication.
9. Show Settings > Delete All Items with disposable data. No registration, login, account deletion, public-content reporting/blocking or paid-content flows exist.

Keep personal notifications and account details out of the recording. Save the original recording and results.

The App Review information GitHub workflow inspects versions, builds, attachments and status with existing repository secrets. update_notes=true updates and reads back the iOS Notes field, preserving contact details. It does not submit or send a review conversation reply.

After QA, attach the recording under App Review Information, update section 1, and send the completed seven-point response in the App Review conversation. Apple requested both locations. Then resubmit and verify Waiting for Review. The conversation reply may require browser sign-in.
