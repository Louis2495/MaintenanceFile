import SwiftUI
import Charts
import UserNotifications
import UniformTypeIdentifiers
import UIKit

@MainActor
struct MoneyText: View {
    @AppStorage("currency") private var currency = Locale.current.currency?.identifier ?? "USD"
    let value: Decimal
    let title: String
    var body: some View { LabeledContent(title, value: value.formatted(.currency(code: currency))) }
}

@MainActor
struct SearchView: View {
    @EnvironmentObject private var store: Store
    @State private var query = ""
    @State private var property: UUID?
    @State private var room: UUID?
    @State private var asset: UUID?
    @State private var kind: Kind?
    @State private var category = ""
    @State private var status = ""
    @State private var dateFilter = false
    @State private var since = Date()
    @State private var until = Date()

    private var matches: [Entry] {
        store.records.filter { entry in
            if let property = property, entry.propertyID != property { return false }
            if let room = room, entry.links["Room"] != room, entry.id != room { return false }
            if let asset = asset, entry.links["Asset"] != asset, entry.id != asset { return false }
            if let kind = kind, entry.kind != kind { return false }
            if !category.isEmpty, !entry.category.localizedCaseInsensitiveContains(category) { return false }
            if !status.isEmpty {
                let state = entry.kind == .warranty ? entry.warrantyStatus() :
                    entry["Completed"] == "true" ? "Completed" : entry.usageDue ? "Overdue" :
                    entry.due.map { $0 < Calendar.current.startOfDay(for: Date()) ? "Overdue" : "Upcoming" } ?? ""
                if ![entry["Status"], state].contains(where: { $0.localizedCaseInsensitiveContains(status) }) { return false }
            }
            if dateFilter, Calendar.current.startOfDay(for: entry.spendingDate) < Calendar.current.startOfDay(for: since)
                || Calendar.current.startOfDay(for: entry.spendingDate) > Calendar.current.startOfDay(for: until) { return false }
            let terms = query.split(whereSeparator: \.isWhitespace)
            if terms.isEmpty, kind == nil, entry.kind == .history { return false }
            let fields = [entry.title, entry.notes, entry.category, entry.tags, entry.kind.label] + Array(entry.fields.values)
            return terms.allSatisfy { term in fields.contains { $0.localizedCaseInsensitiveContains(String(term)) } }
        }
    }

    var body: some View {
        List {
            DisclosureGroup("Filters") {
                Picker("Record type", selection: $kind) {
                    Text("All records").tag(Kind?.none)
                    ForEach([.property] + Kind.sections) { Text($0.label).tag(Optional($0)) }
                }
                filterPicker("Property", selection: $property, kinds: [.property], scoped: false)
                filterPicker("Room", selection: $room, kinds: [.room], scoped: true)
                filterPicker("Asset", selection: $asset, kinds: [.asset, .inventory], scoped: true)
                TextField("Category", text: $category)
                TextField("Status", text: $status)
                Toggle("Filter dates", isOn: $dateFilter)
                if dateFilter {
                    DatePicker("From", selection: $since, displayedComponents: .date)
                        .onChange(of: since) { if $0 > until { until = $0 } }
                    DatePicker("Through", selection: $until, in: since..., displayedComponents: .date)
                }
            }
            if matches.isEmpty { EmptyViewCard(title: "No records found", message: "Try a different search or clear filters.", icon: "magnifyingglass") }
            ForEach(matches) { RecordLink(entry: $0, showProperty: true) }
        }
        .navigationTitle("Records")
        .searchable(text: $query, prompt: "Search names, tags, and details")
        .onChange(of: property) { _ in room = nil; asset = nil }
    }

    private func filterPicker(_ title: String, selection: Binding<UUID?>, kinds: [Kind], scoped: Bool) -> some View {
        Picker(title, selection: selection) {
            Text("All").tag(UUID?.none)
            ForEach(store.records.filter { kinds.contains($0.kind) && (!scoped || property == nil || $0.propertyID == property) }) {
                Text($0.title).tag(Optional($0.id))
            }
        }
    }
}

@MainActor
struct ReplacementView: View {
    @EnvironmentObject private var store: Store
    let property: UUID
    private var assets: [Entry] {
        store.records.filter { $0.propertyID == property && [.asset, .inventory].contains($0.kind) }
            .sorted { ($0.replacementDate ?? .distantFuture) < ($1.replacementDate ?? .distantFuture) }
    }

    var body: some View {
        List {
            Text("Replacement dates are estimates. Use inspection findings, condition, and manufacturer or professional guidance when making decisions.")
                .foregroundStyle(.secondary)
            if assets.isEmpty { EmptyViewCard(title: "No assets", message: "Add assets to plan future replacements.", icon: "calendar") }
            ForEach(assets) { item in
                NavigationLink {
                    RecordDetail(id: item.id)
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.title).font(.headline)
                        if let install = item.installed {
                            let age = Calendar.current.dateComponents([.year], from: install, to: Date()).year ?? 0
                            Text("Installed or purchased \(install.formatted(date: .abbreviated, time: .omitted)) · \(max(0, age)) yr old")
                        }
                        if let estimate = item.replacementDate {
                            let years = Calendar.current.dateComponents([.year, .month], from: Date(), to: estimate)
                            let status = estimate < Date() ? "Past estimate" : (years.year ?? 0) == 0 ? "Approaching estimate" : "Planned"
                            Text("\(status) · \(estimate.formatted(date: .abbreviated, time: .omitted))")
                        } else { Text("Set a lifespan or replacement date in the asset record.") }
                        if !item["Condition"].isEmpty { Text(item["Condition"]) }
                        if !item["Replacement estimate"].isEmpty { MoneyText(value: item.amount("Replacement estimate"), title: "Estimated cost") }
                    }.font(.subheadline)
                }
            }
        }
        .navigationTitle("Replacement planning")
    }
}

struct Recommendation: Identifiable {
    let record: Entry
    let type: String
    let reason: String
    let interval: Int?
    var id: String { record.id.uuidString + "." + type }
}

@MainActor
struct RecommendationsView: View {
    @EnvironmentObject private var store: Store
    @AppStorage("recommendationDismissed") private var dismissed = ""
    @AppStorage("recommendationSnoozed") private var snoozed = Data()
    @AppStorage("recommendationDisabled") private var disabled = ""
    let property: UUID
    @State private var draft: Entry?

    private var suggestions: [Recommendation] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let future = calendar.date(byAdding: .day, value: 60, to: today) ?? today
        let entries = store.records.filter { $0.propertyID == property }
        let recorded = Set(entries.filter { [.maintenance, .schedule].contains($0.kind) }.compactMap { $0.links["Asset"] })
        let snooze = (try? JSONDecoder().decode([String: Date].self, from: snoozed)) ?? [:]
        let hidden = Set(dismissed.split(separator: ",").map(String.init))
        return entries.flatMap { entry -> [Recommendation] in
            var results: [Recommendation] = []
            if entry.kind == .warranty, let end = entry.warrantyEnd, end >= today, end < future {
                results.append(.init(record: entry, type: "Coverage", reason: "The recorded warranty expires \(end.formatted(date: .abbreviated, time: .omitted)).", interval: nil))
            }
            if Kind.scheduled.contains(entry.kind), entry.kind != .warranty,
               entry.usageDue || (entry.due ?? .distantFuture) < today {
                results.append(.init(record: entry, type: "Due", reason: "The date or usage threshold entered in this record has passed.", interval: nil))
            }
            if let date = entry.replacementDate, date < future {
                results.append(.init(record: entry, type: "Replacement", reason: "Your recorded replacement estimate is \(date.formatted(date: .abbreviated, time: .omitted)). Review condition and inspection history.", interval: nil))
            }
            if entry.kind == .asset, !recorded.contains(entry.id) {
                let intervals = ["Roof": 365, "Furnace": 90, "Air conditioner": 90, "Clothes dryer": 180, "Smoke detectors": 30, "Refrigerator": 180, "Water heater": 365]
                if let interval = intervals[entry["Asset type"]] {
                    results.append(.init(record: entry, type: "Maintenance", reason: "No maintenance or schedule has been recorded for this asset. Review the manufacturer's guidance, climate, and usage before choosing an interval.", interval: interval))
                }
            }
            return results
        }.filter { !hidden.contains($0.id) && (snooze[$0.id] ?? .distantPast) <= Date() && !disabled.split(separator: ",").contains(Substring($0.type)) }
    }

    var body: some View {
        List {
            if suggestions.isEmpty {
                EmptyViewCard(title: "No suggestions", message: "Recommendations appear as records approach their dates or maintenance thresholds.", icon: "lightbulb")
            }
            ForEach(suggestions) { suggestion in
                Section(suggestion.type) {
                    RecordLink(entry: suggestion.record)
                    Text(suggestion.reason)
                    if let interval = suggestion.interval {
                        Button("Review suggested schedule") {
                            var entry = Entry(kind: .schedule, title: "Review " + suggestion.record.title)
                            entry.links = ["Property": property, "Asset": suggestion.record.id]
                            entry["Guidance source"] = "General guideline"
                            entry["Interval days"] = String(interval)
                            entry.setDate(Calendar.current.date(byAdding: .day, value: interval, to: Date()), "Next due")
                            draft = entry
                        }
                    }
                    Menu("Manage suggestion") {
                        Button("Snooze for seven days") {
                            var values = (try? JSONDecoder().decode([String: Date].self, from: snoozed)) ?? [:]
                            values[suggestion.id] = Date().addingTimeInterval(7 * 86400)
                            if let data = try? JSONEncoder().encode(values) { snoozed = data }
                        }
                        Button("Dismiss") { dismissed += "," + suggestion.id }
                        Button("Pause " + suggestion.type.lowercased() + " suggestions") { disabled += "," + suggestion.type }
                    }
                }
            }
            if !disabled.isEmpty || !dismissed.isEmpty || !snoozed.isEmpty {
                Button("Reset suggestion preferences") { disabled = ""; dismissed = ""; snoozed = Data() }
            }
        }
        .navigationTitle("Recommendations")
        .sheet(item: $draft) { Editor(entry: $0) }
    }
}

@MainActor
struct SettingsView: View {
    @EnvironmentObject private var store: Store
    @AppStorage("dashboardOrder") private var order = "Attention,Recent"
    @AppStorage("currency") private var currency = Locale.current.currency?.identifier ?? "USD"
    @AppStorage("lastBackup") private var lastBackup = 0.0
    let property: UUID?
    @State private var export: URL?
    @State private var importing = false
    @State private var permission = "Check permission"

    var body: some View {
        List {
            Section("Across properties") {
                NavigationLink("Warranties") { RecordList(kind: .warranty, property: nil) }
                NavigationLink("Analytics and history report") { ReportsView(property: nil) }
            }
            Section("Customize") {
                TextField("ISO currency code", text: $currency).textInputAutocapitalization(.characters)
                Picker("First dashboard card", selection: $order) {
                    Text("Attention").tag("Attention,Recent")
                    Text("Recent").tag("Recent,Attention")
                }
                if let id = property {
                    NavigationLink("Categories") { RecordList(kind: .category, property: id) }
                    NavigationLink("Custom field definitions") { RecordList(kind: .customField, property: id) }
                }
            }
            Section("Reminders") {
                Button(permission) {
                    Task { @MainActor in
                        let center = UNUserNotificationCenter.current()
                        do {
                            let granted = try await center.requestAuthorization(options: [.alert, .badge, .sound])
                            permission = granted ? "Notifications enabled" : "Notifications off in Settings"
                            if granted { store.reconcileNotifications() }
                        } catch { store.message = error.localizedDescription }
                    }
                }
                Text("Scheduled items stay visible here when system notifications are off.").foregroundStyle(.secondary)
            }
            Section("Privacy") {
                NavigationLink("Privacy and data storage") {
                    List {
                        Section("On this device") {
                            Text("MaintenanceFile keeps property records, photos, documents, and settings in the app’s storage. No account is required, and the app has no tracking, advertising, or analytics services.")
                            Text("Your iOS backup settings may include app data. MaintenanceFile does not sync records across devices.")
                        }
                        Section("Permissions") {
                            Text("The camera is optional. The photo and file pickers give the app access to items you select. Notification permission is used for reminders on this device.")
                        }
                        Section("Exports and removal") {
                            Text("You choose where to save or share an export. Backup ZIPs may contain private documents and are readable by anyone with the file.")
                            Text("Deleting a property removes its records from the app. Original files can remain in app storage until the app is deleted. Deleting the app removes local app data. Copies you exported must be managed separately.")
                        }
                    }
                    .navigationTitle("Privacy")
                }
            }
            Section("Backup") {
                LabeledContent("Media used", value: ByteCountFormatter.string(fromByteCount: store.storageBytes, countStyle: .file))
                if lastBackup > 0 {
                    LabeledContent("Last archive prepared", value: Date(timeIntervalSince1970: lastBackup).formatted(date: .abbreviated, time: .shortened))
                }
                Button("Prepare full backup") { prepare(nil) }
                if let property = property { Button("Prepare selected property export") { prepare(property) } }
                if let export = export { ShareLink(item: export) { Label("Save or share prepared archive", systemImage: "square.and.arrow.up") } }
                Button("Import property or restore backup") { importing = true }
                Text("Save your archive in Files or another location you control. Local device storage alone cannot guarantee preservation. Imports preserve existing records and reject duplicate record IDs.").foregroundStyle(.secondary)
            }
        }
        .navigationTitle("More")
        .fileImporter(isPresented: $importing, allowedContentTypes: [.zip]) { result in
            do {
                try store.restore(result.get())
                store.message = "Import complete."
            } catch { store.message = error.localizedDescription }
        }
    }

    private func prepare(_ property: UUID?) {
        do {
            export = try store.archive(property: property)
            if property == nil { lastBackup = Date().timeIntervalSince1970 }
        } catch { store.message = error.localizedDescription }
    }
}

@MainActor
struct ReportsView: View {
    @EnvironmentObject private var store: Store
    let property: UUID?
    @State private var range = "All time"
    @State private var since = Date()
    @State private var until = Date()
    @State private var export: URL?
    private let ranges = ["Last 30 days", "Last 90 days", "Last 6 months", "Last year", "All time", "Custom"]

    private var scoped: [Entry] { store.records.filter { property == nil || $0.propertyID == property } }
    private var spending: [Entry] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let days = ["Last 30 days": 30, "Last 90 days": 90]
        let months = ["Last 6 months": 6, "Last year": 12]
        let start: Date
        if let day = days[range] { start = calendar.date(byAdding: .day, value: 1 - day, to: today) ?? today }
        else if let month = months[range] { start = calendar.date(byAdding: .month, value: -month, to: today) ?? today }
        else { start = range == "Custom" ? calendar.startOfDay(for: since) : .distantPast }
        let end = range == "Custom" ? calendar.startOfDay(for: until) : .distantFuture
        return Entry.spending(scoped).filter {
            let day = calendar.startOfDay(for: $0.spendingDate)
            return day >= start && day <= end
        }
    }
    private var total: Decimal { spending.reduce(0) { $0 + $1.cost } }
    private var monthly: [(key: String, value: Decimal)] {
        totals { $0.spendingDate.formatted(.iso8601.year().month().dateSeparator(.dash)) }
    }

    var body: some View {
        List {
            Section("Date range") {
                Picker("Period", selection: $range) { ForEach(ranges, id: \.self) { Text($0) } }
                if range == "Custom" {
                    DatePicker("From", selection: $since, displayedComponents: .date)
                        .onChange(of: since) { if $0 > until { until = $0 } }
                    DatePicker("Through", selection: $until, in: since..., displayedComponents: .date)
                }
            }
            Section("Spending") {
                MoneyText(value: total, title: "Total")
                if !monthly.isEmpty {
                    MoneyText(value: total / Decimal(monthly.count), title: "Average per month with activity")
                    Chart(monthly, id: \.key) { month in
                        BarMark(x: .value("Month", month.key), y: .value("Amount", NSDecimalNumber(decimal: month.value).doubleValue))
                            .cornerRadius(4)
                    }.frame(height: 180).accessibilityLabel("Monthly spending")
                }
            }
            Section("By category") { ForEach(totals { $0.category.isEmpty ? $0.kind.label : $0.category }, id: \.key) { MoneyText(value: $0.value, title: $0.key) } }
            Section("By asset") {
                ForEach(totals { entry in
                    store.entry(entry.links["Asset"])?.title ?? (entry.kind == .asset ? entry.title : "Unassigned")
                }, id: \.key) { MoneyText(value: $0.value, title: $0.key) }
            }
            Section("By property") {
                ForEach(totals { store.entry($0.propertyID)?.title ?? "Unknown" }, id: \.key) { MoneyText(value: $0.value, title: $0.key) }
            }
            Section("Planning") {
                let openCoverage = scoped.filter { $0.kind == .warranty && ["Active", "Expiring soon"].contains($0.warrantyStatus()) }.count
                LabeledContent("Current warranties", value: openCoverage.formatted())
                LabeledContent("Maintenance records", value: scoped.filter { $0.kind == .maintenance }.count.formatted())
                MoneyText(value: scoped.filter { $0.replacementDate != nil }.reduce(0) { $0 + $1.amount("Replacement estimate") }, title: "Replacement estimates")
            }
            Section("Export") {
                Button("Prepare spending CSV") { run { try csv() } }
                Button("Prepare history PDF") { run { try pdf() } }
                if let export = export { ShareLink(item: export) { Label("Save or share report", systemImage: "square.and.arrow.up") } }
            }
        }
        .navigationTitle("Analytics")
    }

    private func totals(_ key: (Entry) -> String) -> [(key: String, value: Decimal)] {
        Dictionary(grouping: spending, by: key).mapValues { $0.reduce(0) { $0 + $1.cost } }.sorted { $0.key < $1.key }
    }

    private func csv() throws -> URL {
        func field(_ text: String) -> String {
            let sanitized = text.drop(while: { $0.isWhitespace })
            let safe = ["=", "+", "-", "@"].contains(sanitized.first.map(String.init) ?? "") ? "'" + text : text
            return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        let lines = spending.map { entry in
            [entry.spendingDate.formatted(.iso8601.year().month().day().dateSeparator(.dash)),
             store.entry(entry.propertyID)?.title ?? "", entry.title, entry.category].map(field).joined(separator: ",")
                + "," + NSDecimalNumber(decimal: entry.cost).stringValue
        }
        return try Exports.write(Data((["Date,Property,Description,Category,Amount"] + lines).joined(separator: "\r\n").utf8), named: "Spending.csv")
    }

    private func pdf() throws -> URL {
        let bounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        let renderer = UIGraphicsPDFRenderer(bounds: bounds)
        let data = renderer.pdfData { context in
            let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 11), .foregroundColor: UIColor.black]
            var offset: CGFloat = 0
            func page() {
                context.beginPage()
                ("MaintenanceFile · Property history" as NSString).draw(at: CGPoint(x: 36, y: 32),
                    withAttributes: [.font: UIFont.boldSystemFont(ofSize: 20), .foregroundColor: UIColor.black])
                offset = 70
            }
            page()
            for entry in scoped {
                let lines = ["\(entry.created.formatted(date: .abbreviated, time: .omitted)) · \(entry.kind.label) · \(entry.title)",
                             entry.category, entry.notes, entry.tags] + entry.fields.keys.sorted().map { "\($0): \(entry[$0])" }
                for line in lines where !line.isEmpty {
                    var remaining = line[...]
                    while !remaining.isEmpty {
                        let chunk = remaining.prefix(360)
                        let text = NSAttributedString(string: String(chunk), attributes: attributes)
                        let height = ceil(text.boundingRect(with: CGSize(width: 540, height: 600), options: [.usesLineFragmentOrigin], context: nil).height)
                        if offset + height > 750 { page() }
                        text.draw(with: CGRect(x: 36, y: offset, width: 540, height: height), options: [.usesLineFragmentOrigin], context: nil)
                        offset += height + 3
                        remaining = remaining.dropFirst(chunk.count)
                    }
                }
                offset += 10
            }
        }
        return try Exports.write(data, named: "Property History.pdf")
    }

    private func run(_ operation: () throws -> URL) {
        do { export = try operation() } catch { store.message = error.localizedDescription }
    }
}
