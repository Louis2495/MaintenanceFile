# MaintenanceFile

MaintenanceFile is an offline iOS record book for homes and other properties. Keep equipment, rooms, tasks, spending, warranties, repairs, contractors, and original documents together across multiple properties.

## Run on a Mac

1. Open `MaintenanceFile.xcodeproj` in Xcode 14.2 or newer. The app targets iOS 16.0 and uses Swift 5.7-compatible source.
2. Choose the shared **MaintenanceFile** scheme and an iOS simulator. Press **Run**.
3. For a physical device, select your signing team in the app target. If your team cannot use the supplied bundle identifier, choose a unique one and update the test target identifier as well.
4. Use **Product → Test** to run the XCTest suite. You can also use the command in [Setup and verification](docs/SETUP.md).

There are no external libraries, accounts, API keys, or network services. Camera access is requested only when using the device camera. The system photo picker grants access to the selected item. Enable local notifications in **More → Reminders**. Reminder dates remain available without notification permission.

## First property

- Add a property on **Home**, then open **Property records** to add rooms and assets.
- Open an asset to add linked purchases, warranties, maintenance, documents, and photos.
- Use **Maintenance** for recurring schedules, service history, repairs, and contractors.
- Use **Records** for cross-property search. **More** contains the cross-property warranty list, analytics, custom fields, category management, and backup.

Before changing devices or reinstalling the app, prepare a full backup in **More**, save the archive somewhere you control, and confirm the saved ZIP is accessible. After installation on the new device, choose **Import property or restore backup**. See [Backup format](docs/BACKUP.md) for limits and behavior.

## Development notes

- [Setup and verification](docs/SETUP.md)
- [Architecture and data model](docs/ARCHITECTURE.md)
- [Backup format and recovery](docs/BACKUP.md)
- [App Store release and listing walkthrough](docs/APP-STORE.md)
