import Foundation
import XCTest
#if canImport(MaintenanceFile)
@testable import MaintenanceFile
#endif

final class DomainTests: XCTestCase {
    private func date(_ value: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: value + "T12:00:00Z"))
    }

    func testWarrantyExpirationRemainingAndStatuses() throws {
        var warranty = Entry(kind: .warranty, title: "Parts")
        XCTAssertEqual(warranty.warrantyStatus(), "Unknown")
        warranty.setDate(try date("2024-01-15"), "Start date")
        warranty["Duration months"] = "12"
        XCTAssertEqual(warranty.warrantyEnd, try date("2025-01-15"))
        XCTAssertEqual(warranty.warrantyStatus(at: try date("2024-01-01")), "Pending")
        XCTAssertEqual(warranty.warrantyStatus(at: try date("2024-05-01")), "Active")
        XCTAssertEqual(warranty.warrantyStatus(at: try date("2025-01-01")), "Expiring soon")
        XCTAssertEqual(warranty.warrantyStatus(at: try date("2025-01-15")), "Expiring soon")
        XCTAssertEqual(warranty.warrantyStatus(at: try date("2025-01-16")), "Expired")
    }

    func testPurchaseAndInstallationDatesAndReplacementOverride() throws {
        var asset = Entry(kind: .asset, title: "Refrigerator")
        asset.setDate(try date("2020-03-02"), "Purchase date")
        asset["Lifespan years"] = "10"
        XCTAssertEqual(asset.replacementDate, try date("2030-03-02"))
        asset.setDate(try date("2020-04-02"), "Installation date")
        XCTAssertEqual(asset.replacementDate, try date("2030-04-02"))
        asset.setDate(try date("2031-04-02"), "Replacement override")
        XCTAssertEqual(asset.replacementDate, try date("2031-04-02"))
    }

    func testRecurringDateAndUsageSchedules() throws {
        var schedule = Entry(kind: .schedule, title: "Filter")
        schedule["Interval days"] = "30"
        schedule["Current usage"] = "100"
        schedule["Next usage"] = "100"
        schedule["Usage interval"] = "20"
        XCTAssertTrue(schedule.usageDue)
        schedule.complete(at: try date("2025-01-01"))
        XCTAssertEqual(schedule.due, try date("2025-01-31"))
        XCTAssertEqual(schedule["Next usage"], "120")
        XCTAssertFalse(schedule.usageDue)

        var once = Entry(kind: .reminder, title: "Call contractor")
        once.setDate(try date("2025-01-01"), "Next due")
        once.complete(at: try date("2025-01-01"))
        XCTAssertNil(once.due)
        XCTAssertEqual(once["Completed"], "true")
    }

    func testReminderOffsetsAreUniqueAndFutureOnly() throws {
        var warranty = Entry(kind: .warranty, title: "Parts")
        warranty.setDate(try date("2025-01-15"), "Expiration date")
        let now = try date("2025-01-01")
        XCTAssertEqual(ReminderPlanner.events(for: warranty, now: now).count, 2)
        warranty["Reminder days"] = "1, 1, 0, -4"
        let events = ReminderPlanner.events(for: warranty, now: now)
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(Set(events.map(\.id)).count, 2)
        XCTAssertTrue(events.allSatisfy { $0.date > now })
    }

    func testExpenseDeduplicationAndDecimalTotals() {
        var asset = Entry(kind: .asset, title: "Fridge")
        asset["Purchase price"] = "349.99"
        var purchase = Entry(kind: .purchase, title: "Receipt")
        purchase.links["Asset"] = asset.id
        purchase["Purchase price"] = "349.99"
        var maintenance = Entry(kind: .maintenance, title: "Filter")
        maintenance["Parts"] = "12.54"
        maintenance["Tax"] = "1.08"
        var expense = Entry(kind: .expense, title: "Paid receipt")
        expense.links["Cost source"] = maintenance.id
        expense["Amount"] = "12.54"
        expense["Tax"] = "1.08"
        let total = Entry.spending([asset, purchase, expense, maintenance]).reduce(Decimal.zero) { $0 + $1.cost }
        XCTAssertEqual(total, Decimal(string: "363.61"))
    }

    func testZIPRoundTripAndDamageRejection() throws {
        let members = ["manifest.json": Data("{}".utf8), "media/original": Data([0, 1, 255])]
        let data = try StoredZIP.encode(members)
        XCTAssertEqual(try StoredZIP.decode(data), members)
        XCTAssertThrowsError(try StoredZIP.decode(data.dropLast()))
        var damaged = data
        damaged[45] ^= 1
        XCTAssertThrowsError(try StoredZIP.decode(damaged))
    }

    func testCustomFieldsPreserveValuesThroughSerialization() throws {
        var asset = Entry(kind: .asset, title: "Air handler")
        asset["Custom: Filter sizes"] = "16×20, 20×20"
        asset["Custom: Heat pump"] = "true"
        let copy = try JSONDecoder().decode(Entry.self, from: JSONEncoder().encode(asset))
        XCTAssertEqual(asset, copy)
    }
}
