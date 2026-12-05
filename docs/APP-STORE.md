# Submit MaintenanceFile 1.0 to the App Store

**Release status** — Hold submission until the Release archive builds and passes the tests below, the public links work, and App Store Connect accepts the upload. No Apple submission has been made. This repository has no paid features, login, ads, tracking, or first-party data collection.

Use the latest public Xcode release Apple accepts for uploads. The iOS 26 SDK requirement took effect in April 2026. Confirm the current minimum on Apple’s requirements page before archiving. The upload SDK and the app’s minimum supported iOS version are independent. Keep the deployment target at iOS 16.0 unless testing establishes a reason to change it. [Apple upload requirements](https://developer.apple.com/news/upcoming-requirements/)

## 1. Publish the privacy and support pages

1. On GitHub, open **Louis2495/MaintenanceFile → Settings → Pages**.
2. Under **Build and deployment**, select **Deploy from a branch**, choose **main** and **/docs**, then **Save**. If the repository’s plan or visibility prevents Pages, publish the contents of **docs** on a public HTTPS host and substitute your own URLs throughout this guide.
3. If you publish the supplied support page, confirm that **Settings → General → Features → Issues** is enabled and that you can monitor incoming issues. Add a monitored business support email to the page if you want to accept private requests. Keep personal information out of public issue reports.
4. Open both destinations in a signed-out browser. Check that the support contact works and the privacy policy can be read without a sign-in. Use the canonical Pages URL GitHub reports. The expected URLs are shown below.

| Field | Enter |
| --- | --- |
| Support URL | `https://louis2495.github.io/MaintenanceFile/support/` |
| Privacy Policy URL | `https://louis2495.github.io/MaintenanceFile/privacy/` |
| Marketing URL | Leave blank, or use `https://louis2495.github.io/MaintenanceFile/` once published |
| Privacy Choices URL | Leave blank |

## 2. Sign, test, and archive on your Mac

1. Pull the latest `main` and open `MaintenanceFile.xcodeproj`. In **Xcode → Settings → Accounts**, check that your Apple Developer team is present.
2. Select the **MaintenanceFile** app target. Under **Signing & Capabilities**, turn on **Automatically manage signing**, choose your team, and set **Bundle Identifier** to `com.louisanderson.MaintenanceFile` if you own it and it is available. Otherwise choose a unique reverse-DNS identifier. Use that exact value in the next section. There are no additional capabilities to enable. In **General**, use version `1.0` and build `1` if build 1 has never been uploaded for this version. Increase the build number on every replacement upload.
3. In your Apple Developer account, under **Certificates, Identifiers & Profiles → Identifiers**, confirm the explicit app identifier exists. If Xcode hasn’t created it, register an **App ID → App** with description `MaintenanceFile`, bundle ID type **Explicit**, and the exact identifier above. Leave additional capabilities off.
4. With the shared **MaintenanceFile** scheme, run **Product → Test** on an installed iPhone simulator. Verify the suite executes and passes. Repeat on an iPad simulator. If an iOS 16 simulator is unavailable in current Xcode, verify the deployment floor on an iOS 16 device or a compatible Xcode installation.
5. On a physical iPhone, verify camera permission granted and denied, original photo and PDF import and opening, local notification delivery and denial, data persistence after relaunch, exports and restore on a clean install, and offline use. Test iPad layout, rotation and split view. Check large Dynamic Type, dark mode, VoiceOver, empty screens and forms. Use fictional records and keep a test backup before deleting anything. [Functional test steps](SETUP.md)
6. Select **Any iOS Device (arm64)** in Xcode and choose **Product → Archive**. In Organizer, verify the version and build number. The archive’s `Products/Applications/MaintenanceFile.app` should contain `PrivacyInfo.xcprivacy`. Check code signing and resolve relevant warnings. Choose **Validate App** if Organizer offers it. Create the App Store Connect record before uploading.
7. In Organizer, choose **Distribute App → App Store Connect → Upload**. Use your distribution team, automatic signing and the standard App Store upload options. Include symbols if offered. After processing, use internal TestFlight to install this exact build and repeat the essential smoke checks. Hold submission if the build crashes, reports missing compliance, or loses imported data.

## 3. Create the App Store Connect record

In [App Store Connect](https://appstoreconnect.apple.com/), go to **Apps → + → New App**.

| Field | Enter |
| --- | --- |
| Platforms | iOS |
| Name | MaintenanceFile. If taken, confirm the new name is yours to use and update the app and support site to match. |
| Primary Language | English (U.S.) |
| Bundle ID | Select the exact explicit identifier used in Xcode |
| SKU | `maintenancefile-ios` if available in your account |
| User Access | Full Access if your App Store Connect team should all see it. Choose Limited Access and the intended team members if the account is shared and access should be restricted. |

Under **App Information** use these entries. Some fields repeat the values above or are generated by Apple.

| Field | Enter |
| --- | --- |
| Name | MaintenanceFile |
| Subtitle | Home upkeep and records |
| Primary Category | Lifestyle |
| Secondary Category | Productivity |
| Primary language, Bundle ID, SKU | Keep the values from New App |
| Apple ID | Generated automatically |
| Content Rights | Choose the answer for an app that does not provide or display third-party content as part of its offering. Users import their own private files. Use this answer only with the supplied app and store materials you have rights to publish. |
| License Agreement | Apple’s Standard License Agreement |
| Age Rating | Answer the questionnaire below. Use the calculated rating without an override if it reflects the shipping app. |
| App Store Server Notifications URLs | Blank. This app uses no in-app purchases or subscriptions. |
| Accessibility Nutrition Labels | Select only features verified on the archived build for each device family. Leave claims unselected until verified. |
| Routing App Coverage File | Blank if shown. The app has no routing feature. |

### Age rating questionnaire

For the supplied build, answer **None** for any frequency questions about profanity/crude humor, horror/fear, alcohol/tobacco/drugs, medical or treatment information, sexual content or nudity, violence, weapons, gambling or contests. Answer **No** for gambling and simulated gambling, loot boxes, advertising, unrestricted web access, public user-generated content, messaging/chat, parental controls, and age assurance. Local private records are not a community content feed. For any newly worded question, answer based on the actual submitted binary. Let Apple calculate the region-specific ratings. [Age ratings](https://developer.apple.com/help/app-store-connect/manage-app-information/set-an-app-age-rating/)

## 4. Fill out iOS App Version 1.0

| Field | Enter |
| --- | --- |
| Version | `1.0`, matching the archive |
| Promotional Text | Keep maintenance, appliance details, warranties, and home documents together, even offline. |
| Description | Paste the text below |
| Keywords | `home,maintenance,appliances,warranty,repair,reminders,property,inventory,receipts,expenses` |
| Support URL | The verified support URL from step 1 |
| Marketing URL | Blank, or the verified optional URL from step 1 |
| Copyright | `2026 [your legal rights-holder name]`. Use `2026 Louis Anderson` only if that is the name of the rights holder. |
| What’s New in This Version | Usually absent for the initial release. If required, enter `Initial release of MaintenanceFile.` |
| App Previews | Leave blank for 1.0 unless you have reviewed videos of the actual build |
| Screenshots | Upload the device screenshots described below |
| Build | Select processed build `1.0 (1)`, or the later build number you tested |
| Game Center, in-app purchases, subscriptions | Leave disabled or empty |
| Sign-in Required | No |
| Demo Username, Demo Password | Blank |
| Review Contact First Name and Last Name | Your real reviewer contact name |
| Review Contact Phone | Your monitored phone with country code |
| Review Contact Email | Your monitored email |
| Review Notes | Paste the reviewer notes below |
| Review Attachment | Optional. Leave blank unless you want to provide a fictional test PDF for import. |
| Version Release | **Manually release this version** so you can choose when it goes live |
| Phased Release | Leave off. The initial release does not need a phased rollout. |
| Reset Summary Rating | Leave off if shown |
| Additional localizations | Leave blank unless you have reviewed translations and localized screenshots |

**Description**

```text
Keep a maintenance record for every property. MaintenanceFile helps you track appliances, systems, warranties, service history, and the documents that go with them.

• Organize properties, rooms, and equipment.
• Plan recurring maintenance and set optional local reminders.
• Track warranty expiration, repairs, contractors, and spending.
• Keep photos, receipts, manuals, and other documents with related records.
• Estimate future replacement costs and review spending in charts.
• Export reports and save a ZIP backup to a location you choose.

Records are available offline. No account is required. Replacement dates are planning estimates based on the information you enter.
```

**Review Notes**

```text
MaintenanceFile works offline and does not require an account. On Home, tap Add a property and enter an example property name. Open Property records, choose Assets, and tap + to add an appliance. Open the asset and use Add related record to create a warranty or attach a photo or document.

To test recurring maintenance, go to Maintenance → Schedules, create a schedule with a next due date and interval, then open it and choose Mark completed. The app records the completion and advances the due date.

Camera and notification permissions are optional. Files and photo library imports work without opening the camera. In More → Backup, prepare a backup and use the share sheet to save it. To test restoration, import the exported ZIP on a clean installation. No server or test credentials are needed.
```

### Screenshots

Use the tested iPhone and iPad builds with fictional records. Show the Home dashboard, an asset detail with linked records, maintenance schedules, warranties, and analytics or documents. Take three to five genuine screenshots per device family. Keep private records, test alerts, and real addresses out of them. No separate listing icon upload is needed for the standard app listing because it comes from the build.

Upload at least one screenshot for each device family App Store Connect marks required. A portrait iPhone 16 Pro Max capture is 1320 × 2868 pixels for the 6.9-inch slot. A portrait 13-inch iPad Pro capture is 2064 × 2752 pixels for the 13-inch slot. Check the accepted dimensions in your live upload UI before capturing. [Apple screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)

## 5. Complete privacy, compliance, and availability

| Section or field | Enter |
| --- | --- |
| App Privacy → Privacy Policy URL | Verified public policy URL |
| App Privacy → Do you or your third-party partners collect data from this app? | **No**, for this build. The app keeps user data on-device and lets users initiate exports. Reassess if you add telemetry, accounts, sync, or a third-party SDK. Publish the answers. |
| Tracking / advertising identifier | No |
| Export compliance | The archive declares `ITSAppUsesNonExemptEncryption = NO`. If asked about proprietary or non-exempt encryption, answer none for this build. ZIP exports are unencrypted. If asked about Apple-provided encryption specifically, answer according to the prompt’s wording. |
| Price | Free for this release, which has no monetization. If you intend to charge upfront, choose your price tier and complete Apple’s applicable agreements, banking and tax requirements. |
| Base Country or Region | Use the country or region appropriate to your business and pricing. If you operate in the U.S. and choose it as your base, select United States. |
| App Availability | Choose the territories where you intend to distribute. United States only is a workable initial selection if it matches your plans. |
| Distribution Method | Public App Store |
| Pre-order | Off unless you have planned a pre-order |
| Mac availability for iPhone/iPad apps | Deselect until tested on Apple silicon Mac |
| Apple Vision Pro availability for iPhone/iPad apps | Deselect until tested on Apple Vision Pro |
| EU Digital Services Act trader status | If distributing in the EU, answer for your actual business activity. If you are a trader, supply the verified public address, phone, and email Apple requests. If you are genuinely a non-trader, select non-trader. Choosing territories outside the EU for the initial release is an option if EU obligations are unresolved. |
| Other regional compliance or permits | Enter actual values only when they apply. Resolve any required fields in the portal before adding that territory. |

Use your legal account information for agreements, tax, and banking. Enter personal contact details directly in Apple’s portal. Field visibility varies by territory, team role, and account setup. Leave account-specific values blank until you can verify them. [App privacy details](https://developer.apple.com/app-store/app-privacy-details/) · [Export compliance](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance/)

## 6. Submit and release

1. Open the version page, confirm the build and public links, and **Save**. Resolve any blocking messages on the version, privacy, age rating, pricing, and availability pages.
2. Select **Add for Review**, then open the pending submission under **App Review**. Confirm the correct app version and choose **Submit to App Review**. [Apple review submission steps](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-an-app/)
3. Monitor **App Review** and your contact email. If a new build is needed, increment its build number, archive and validate it, then select it for the resubmission.
4. After approval, use **Release This Version** when you are ready. Wait for propagation and verify the live listing, support link, privacy link, and an App Store install.
