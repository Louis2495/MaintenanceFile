# Architecture

The SwiftUI views consume `Store`, a main-actor observable view model that owns a Core Data container and publishes record snapshots. `Entry` is a Codable value model. Domain calculations such as warranty status, recurrence, replacement estimates, notification offsets, and expense deduplication run on those snapshots. Swift Charts renders grouped expense totals.

## Persistence

The versioned Core Data model defines an abstract `Record` with a UUID, versioned JSON-compatible payload, a property relationship, and inverse references. Concrete entities cover Property, Room, Asset, AssetCategory, AssetSpecification, PurchaseRecord, Warranty, WarrantyClaim, MaintenanceRecord, MaintenanceSchedule, Reminder, Repair, Contractor, Expense, Document, Photograph, HomeImprovement, SafetyRecord, InventoryItem, CustomField, CustomFieldValue, CustomCategory, Tag, Note, and PropertyHistoryEvent.

The current editors store asset specifications, inline custom values, and tags in record payloads. Typed custom field definitions are records in their own right. Role names in the payload identify linked records, while Core Data relationships provide inverse references. Before saving, the store validates IDs, record ownership, relationship targets, and original file references. All record relationships are property-scoped. Archiving preserves records, and deleting a property requires confirmation.

A SQLite database and a media directory live in Application Support. Media uses property and record UUIDs for paths. The database describes each original and preserves its display filename. Writes create files before committing the database and roll back newly written files on reported save failures. Unexpected termination can leave unreferenced originals, which the app preserves. If a user deletes property records, their original file bytes remain in storage. They are no longer exported or listed. The app reports total bytes on disk, including those originals.

## Limits and behavior

- Link an expense to the maintenance, repair, purchase, or asset record it pays for to avoid counting both. A separate purchase record linked to an asset replaces the asset-level purchase amount in reports. Unlinked records are independent.
- Recurring schedules advance from the recorded completion. Usage-based schedules need manually entered readings. Notification reconciliation schedules the nearest 60 future alerts and runs on launch or when records change. Alerts use 9 a.m. local time on the relevant date. The app reschedules recurring dates after a completion.
- All records are searchable offline. Warranty and replacement guidance comes from user-entered dates, and suggested maintenance intervals are labeled general guidelines.
- Reports and backups use the system share sheet. The currency setting is a display choice and does not convert historic amounts.
- The initial model enables inferred migration for future compatible changes. No previous model version exists to exercise migration.

Photo library and Files imports retain the returned bytes. Camera captures are saved as full-resolution JPEGs produced from the camera picker image. There is no iCloud synchronization, external product lookup, or user-authored recommendation rule editor.
