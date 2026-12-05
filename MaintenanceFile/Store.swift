import CoreData
import Foundation
import UserNotifications
import SwiftUI

@MainActor
final class Store: ObservableObject {
    @Published private(set) var records: [Entry] = []
    @Published var message: String?
    @Published private(set) var ready = false
    let media: URL
    private let container: NSPersistentContainer
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private var notificationTask: Task<Void, Never>?

    init(inMemory: Bool = false, directory: URL? = nil) {
        let applicationSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let root = directory ?? applicationSupport.appendingPathComponent("MaintenanceFile", isDirectory: true)
        media = root.appendingPathComponent("Media", isDirectory: true)
        container = NSPersistentContainer(name: "MaintenanceFile")
        let description = NSPersistentStoreDescription(url: root.appendingPathComponent("Records.sqlite"))
        if inMemory { description.type = NSInMemoryStoreType }
        description.shouldAddStoreAsynchronously = false
        description.shouldMigrateStoreAutomatically = true
        description.shouldInferMappingModelAutomatically = true
        container.persistentStoreDescriptions = [description]
        do {
            try FileManager.default.createDirectory(at: media, withIntermediateDirectories: true)
            try container.persistentStoreCoordinator.addPersistentStore(ofType: inMemory ? NSInMemoryStoreType : NSSQLiteStoreType,
                configurationName: nil, at: inMemory ? nil : description.url, options: [
                    NSMigratePersistentStoresAutomaticallyOption: true,
                    NSInferMappingModelAutomaticallyOption: true
                ])
            try reload()
            ready = true
        } catch { message = "Could not open the records database. \(error.localizedDescription)" }
    }

    private var context: NSManagedObjectContext { container.viewContext }
    private func objects() throws -> [NSManagedObject] {
        try context.fetch(NSFetchRequest<NSManagedObject>(entityName: "Record"))
    }
    private func reload() throws {
        records = try objects().map { object in
            guard let data = object.value(forKey: "payload") as? Data else {
                throw StoreError.invalid("A record is missing its data.")
            }
            return try decoder.decode(Entry.self, from: data)
        }.sorted { $0.created > $1.created }
    }

    func entry(_ id: UUID?) -> Entry? { records.first { $0.id == id } }

    func save(_ entry: Entry, mediaData: Data? = nil) throws {
        var entry = entry
        entry.title = entry.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if entry.kind == .asset, !entry["Serial number"].isEmpty,
           records.contains(where: { $0.kind == .asset && $0.id != entry.id && $0.propertyID == entry.propertyID
               && $0["Serial number"].caseInsensitiveCompare(entry["Serial number"]) == .orderedSame
               && $0["Manufacturer"].caseInsensitiveCompare(entry["Manufacturer"]) == .orderedSame }) {
            throw StoreError.invalid("Another asset at this property has the same manufacturer and serial number.")
        }
        let propertyPath = (entry.propertyID ?? entry.id).uuidString
        if mediaData != nil { entry.file = propertyPath + "/" + entry.id.uuidString }
        if Kind.attachable.contains(entry.kind), entry.file == nil {
            throw StoreError.invalid("Choose a photo or document first.")
        }
        var changes = [entry]
        if let property = entry.propertyID, entry.kind != .history {
            var event = Entry(kind: .history, title: (self.entry(entry.id) == nil ? "Added " : "Updated ") + entry.title)
            event.links = ["Property": property, "Related record": entry.id]
            changes.append(event)
        }
        try apply(changes, files: mediaData.flatMap { data in entry.file.map { [$0: data] } } ?? [:])
    }

    func complete(_ schedule: Entry) throws {
        var updated = schedule
        updated.complete()
        var log = Entry(kind: .maintenance, title: schedule.title, category: schedule.category)
        log.links = schedule.links
        log.notes = schedule.notes
        log.setDate(Date(), "Date performed")
        log.setDate(updated.due, "Next due")
        try apply([updated, log], files: [:])
    }

    func removeProperty(_ property: Entry) throws {
        guard ready, property.kind == .property else { return }
        let removing = Set(records.filter { $0.propertyID == property.id }.map(\.id))
        let survivors = records.filter { !removing.contains($0.id) }.map { entry -> Entry in
            var entry = entry
            entry.links = entry.links.filter { !removing.contains($0.value) }
            return entry
        }
        do {
            let indexed = try index()
            for entry in survivors where entry != self.entry(entry.id) {
                if let object = indexed[entry.id] { try write(entry, to: object, index: indexed) }
            }
            for id in removing { if let object = indexed[id] { context.delete(object) } }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        try reload()
        reconcileNotifications()
    }

    private func index() throws -> [UUID: NSManagedObject] {
        var result: [UUID: NSManagedObject] = [:]
        for object in try objects() {
            guard let id = object.value(forKey: "uuid") as? UUID, result[id] == nil else {
                throw StoreError.invalid("Invalid record identifier in the database.")
            }
            result[id] = object
        }
        return result
    }

    private func write(_ entry: Entry, to object: NSManagedObject, index: [UUID: NSManagedObject]) throws {
        object.setValue(entry.id, forKey: "uuid")
        object.setValue(try encoder.encode(entry), forKey: "payload")
        object.setValue(NSSet(array: Set(entry.links.values).compactMap { index[$0] }), forKey: "references")
        object.setValue(entry.kind == .property ? nil : entry.propertyID.flatMap { index[$0] }, forKey: "property")
    }

    func apply(_ changes: [Entry], files: [String: Data], importing: Bool = false) throws {
        guard ready else { throw StoreError.invalid("The database is unavailable.") }
        guard Set(changes.map(\.id)).count == changes.count else { throw StoreError.invalid("Duplicate record IDs.") }
        var indexed = try index()
        var available = Dictionary(uniqueKeysWithValues: records.map { ($0.id, $0) })
        for entry in changes {
            if let old = available[entry.id], importing || old.kind != entry.kind {
                throw StoreError.invalid("A record with this identifier already exists.")
            }
            available[entry.id] = entry
        }
        for entry in changes {
            guard !entry.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw StoreError.invalid("Enter a name.") }
            if entry.kind != .property {
                guard let id = entry.propertyID, available[id]?.kind == .property else { throw StoreError.invalid("Select a valid property.") }
            }
            for (role, id) in entry.links {
                guard let linked = available[id], id != entry.id,
                      linked.propertyID == entry.propertyID,
                      Store.validLink(role, from: entry.kind, to: linked.kind) else {
                    throw StoreError.invalid("A record link is invalid or belongs to another property.")
                }
            }
            if let path = entry.file {
                let expected = (entry.propertyID ?? entry.id).uuidString + "/" + entry.id.uuidString
                guard Kind.attachable.contains(entry.kind), path == expected,
                      files[path] != nil || (!importing && FileManager.default.fileExists(atPath: media.appendingPathComponent(path).path)) else {
                    throw StoreError.invalid("A media file is missing or invalid.")
                }
            } else if Kind.attachable.contains(entry.kind) {
                throw StoreError.invalid("A media record is missing its original file.")
            }
        }
        for name in files.keys {
            guard changes.contains(where: { $0.file == name }) else { throw StoreError.invalid("The backup contains unreferenced media.") }
        }
        var written: [URL] = []
        do {
            for (path, data) in files {
                let url = media.appendingPathComponent(path)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                if FileManager.default.fileExists(atPath: url.path) {
                    guard try Data(contentsOf: url) == data else { throw StoreError.invalid("A different original already exists at this location.") }
                } else {
                    try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                    written.append(url)
                }
            }
            for entry in changes where indexed[entry.id] == nil {
                indexed[entry.id] = NSEntityDescription.insertNewObject(forEntityName: entry.kind.rawValue, into: context)
            }
            for entry in changes {
                if let object = indexed[entry.id] { try write(entry, to: object, index: indexed) }
            }
            try context.save()
        } catch {
            context.rollback()
            for file in written { try? FileManager.default.removeItem(at: file) }
            throw error
        }
        try reload()
        if !container.persistentStoreDescriptions.contains(where: { $0.type == NSInMemoryStoreType }) {
            reconcileNotifications()
        }
    }

    static func validLink(_ role: String, from: Kind, to: Kind) -> Bool {
        switch role {
        case "Property": return from != .property && to == .property
        case "Asset": return [.asset, .inventory].contains(to)
        case "Room": return to == .room
        case "Contractor": return to == .contractor
        case "Parent": return !Kind.attachable.contains(to)
        case "Warranty": return to == .warranty
        case "Cost source": return from == .expense && [.asset, .inventory, .purchase, .maintenance, .repair, .improvement].contains(to)
        case "Related record": return from == .history && to != .history
        default: return false
        }
    }

    func reconcileNotifications() {
        notificationTask?.cancel()
        let snapshot = records
        notificationTask = Task {
            let center = UNUserNotificationCenter.current()
            let existing = await center.pendingNotificationRequests()
            guard !Task.isCancelled else { return }
            center.removePendingNotificationRequests(withIdentifiers: existing.map(\.identifier).filter { $0.hasPrefix("maintenancefile.") })
            let archived = Set(snapshot.filter { $0.kind == .property && $0.archived }.map(\.id))
            let requests = snapshot.filter { !archived.contains($0.propertyID ?? $0.id) }
                .flatMap { ReminderPlanner.events(for: $0) }.sorted { $0.date < $1.date }
            for event in requests.prefix(60) {
                guard !Task.isCancelled else { return }
                let content = UNMutableNotificationContent()
                content.title = event.title
                content.body = event.body
                content.sound = .default
                let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: event.date)
                let request = UNNotificationRequest(identifier: event.id, content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
                do { try await center.add(request) }
                catch {
                    if (await center.notificationSettings()).authorizationStatus == .authorized {
                        message = "Could not schedule notification: \(error.localizedDescription)"
                    }
                    return
                }
            }
        }
    }
}
