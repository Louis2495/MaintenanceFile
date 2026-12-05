# Backup format and recovery

MaintenanceFile writes a ZIP32 archive using stored entries and UTF-8 paths. Each archive contains `manifest.json` and the original bytes of its media:

```text
manifest.json
media/<property UUID>/<record UUID>
```

The manifest is a JSON object with `version` (currently 1) and an array of records. Each record stores its UUID, kind, fields, links, media reference, and other record metadata. The media entry names are derived from UUIDs. The app checks CRC-32 integrity, verifies the member directory, rejects unrelated media entries, and validates relationship and file references before applying an import. CRC-32 detects accidental corruption and is not an authenticity check.

A full backup includes stored records and referenced media. A property export includes one property. An asset export includes the parent property, the asset, and directly linked records. External references are trimmed from scoped exports. Imports preserve existing data and fail atomically on duplicate UUIDs or missing references. To restore over a previous installation, use a fresh installation or device. Importing a scoped archive containing a property UUID already present also fails.

Archives have a 256 MB limit, and an imported individual file has a 64 MB limit. Large collections can use separate property exports and individual file sharing. Restoration accepts archives written by MaintenanceFile, including its exact ZIP layout. Repacking with another tool can make a backup unreadable by the app.

Preferences such as the selected property, dashboard order, system notification authorization, and dismissed recommendations are device-local. Pending notifications are reconstructed from records after import and permission must be enabled again. Backups are plaintext ZIP files and may contain addresses, receipts, and other private records. Store them in a location you trust. A prepared archive must still be saved from the share sheet to survive reinstalling the app or changing devices.
