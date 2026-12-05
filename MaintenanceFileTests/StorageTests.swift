import Foundation
import XCTest
@testable import MaintenanceFile

final class StorageTests: XCTestCase {
    @MainActor
    func testPropertyAssetRelationshipAndPersistentReopen() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let home = Entry(kind: .property, title: "Cedar House")
        var asset = Entry(kind: .asset, title: "Air handler")
        asset.links["Property"] = home.id
        do {
            let store = Store(directory: root)
            XCTAssertTrue(store.ready)
            try store.save(home)
            try store.save(asset)
        }
        let restored = Store(directory: root)
        XCTAssertEqual(restored.entry(home.id)?.title, home.title)
        XCTAssertEqual(restored.entry(asset.id)?.propertyID, home.id)
    }

    @MainActor
    func testDocumentBackupRestorationDuplicateAndInvalidImport() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = Store(inMemory: true, directory: root.appendingPathComponent("source"))
        let target = Store(inMemory: true, directory: root.appendingPathComponent("target"))
        let property = Entry(kind: .property, title: "Cedar House")
        var asset = Entry(kind: .asset, title: "Air handler")
        asset.links["Property"] = property.id
        var manual = Entry(kind: .document, title: "Manual")
        manual.links = ["Property": property.id, "Parent": asset.id]
        manual["Original filename"] = "Manual.pdf"
        let bytes = Data("%PDF-1.4 original test bytes".utf8)
        try source.save(property)
        try source.save(asset)
        try source.save(manual, mediaData: bytes)

        let backup = try source.archive(property: property.id)
        try target.restore(backup)
        let imported = try XCTUnwrap(target.entry(manual.id))
        XCTAssertEqual(imported.links["Parent"], asset.id)
        XCTAssertEqual(try Data(contentsOf: target.sharedMedia(imported)), bytes)
        XCTAssertThrowsError(try target.restore(backup))
        let invalid = root.appendingPathComponent("invalid.zip")
        try Data([1, 2, 3]).write(to: invalid)
        let entries = target.records
        XCTAssertThrowsError(try target.restore(invalid))
        XCTAssertEqual(target.records, entries)
    }

    @MainActor
    func testCrossPropertyLinkRejected() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = Store(inMemory: true, directory: root)
        let first = Entry(kind: .property, title: "First")
        let second = Entry(kind: .property, title: "Second")
        try store.save(first)
        try store.save(second)
        var asset = Entry(kind: .asset, title: "Fridge")
        asset.links["Property"] = first.id
        try store.save(asset)
        var warranty = Entry(kind: .warranty, title: "Coverage")
        warranty.links = ["Property": second.id, "Asset": asset.id]
        XCTAssertThrowsError(try store.save(warranty))
        XCTAssertNil(store.entry(warranty.id))
    }
}
