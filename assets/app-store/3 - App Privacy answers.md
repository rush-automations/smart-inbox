# App Privacy (App Store Connect › App Privacy)

**Privacy Policy URL:** required. Host `Privacy Policy.md` (in this folder) on any public page and paste the link.

**Data collection:** choose **"No, we do not collect data from this app."**

Why that's accurate:
- Inbox items, replies and settings are stored only on the device (SwiftData and UserDefaults).
- Apple Intelligence (Ask) runs on-device through Apple's Foundation Models framework.
- The app makes no network requests, and has no analytics, ads, accounts or third-party SDKs.
- Shortcuts and Mail/Messages are Apple's own apps, which the user directs.

Result on the product page: **"Data Not Collected."**

# Export compliance
The app uses no non-exempt encryption. `ITSAppUsesNonExemptEncryption = NO` is set in Info.plist, so App Store Connect won't ask about it for each build.

# China mainland notices
The Security Assessment / AIGC notices only apply if you distribute in China mainland. The simplest path for 1.0: **Pricing and Availability › deselect China mainland.** Ask uses on-device generative AI, which is what triggers the AIGC declaration there.
