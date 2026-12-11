# Physical-device QA and resubmission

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
