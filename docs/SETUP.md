# Setup and verification

Use macOS with Xcode 14.2 or newer and an installed iOS 16 or newer simulator. No dependency installation is required.

From the repository root, list available destinations and then run:

```sh
xcodebuild -project MaintenanceFile.xcodeproj -scheme MaintenanceFile -showdestinations
xcodebuild -project MaintenanceFile.xcodeproj -scheme MaintenanceFile \
  -destination 'platform=iOS Simulator,name=iPhone 14' test
```

Substitute an installed simulator from the first command when needed. For release distribution, configure signing, provisioning, and App Store metadata in your Apple developer account.

## On-device verification

1. Create two properties, a room, an asset, and a schedule. Switch between the properties and verify that the records stay scoped.
2. Link a brief maintenance history and warranty to the asset. Complete a recurring task and confirm the next due date advances and a maintenance record appears.
3. Import a photo and PDF. Reopen the app with networking disabled and open both originals. Use a physical iPhone to test camera capture and denial.
4. Enable notifications, create a dated reminder, and verify delivery. Deny permission and confirm the reminder remains visible inside the app.
5. Export a ZIP to Files and restore it on a clean simulator or device. Confirm a second import rejects duplicates. Verify that a PDF and CSV open in their intended apps.

The Linux cloud can parse the Swift source and run the Foundation-only tests. Apple SDK compilation, XCUITest or simulator navigation, Core Data persistence tests, camera behavior, and notification delivery require macOS or a physical iPhone.
