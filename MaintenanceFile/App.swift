import SwiftUI
import UIKit
import UserNotifications

@main
@MainActor
struct MaintenanceFileApp: App {
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .tint(Color("AccentColor"))
                .alert("MaintenanceFile", isPresented: Binding(
                    get: { store.message != nil },
                    set: { if !$0 { store.message = nil } }
                )) {
                    Button("OK") { store.message = nil }
                } message: { Text(store.message ?? "") }
                .task { if store.ready { store.reconcileNotifications() } }
                .onChange(of: scenePhase) { phase in
                    if phase == .active, store.ready { store.reconcileNotifications() }
                }
        }
    }
}

@MainActor
struct RootView: View {
    @EnvironmentObject private var store: Store
    @AppStorage("selectedProperty") private var selected = ""
    @AppStorage("defaultProperty") private var preferred = ""
    @State private var draft: Entry?
    @State private var tab = 0

    private var properties: [Entry] { store.records.filter { $0.kind == .property && !$0.archived } }
    private var property: Entry? {
        properties.first { $0.id.uuidString == selected }
            ?? properties.first { $0.id.uuidString == preferred }
            ?? properties.first
    }

    var body: some View {
        Group {
            if store.ready {
                TabView(selection: $tab) {
                    NavigationStack { dashboard }.tabItem { Label("Home", systemImage: "house") }.tag(0)
                    NavigationStack { propertyList }.tabItem { Label("Properties", systemImage: "building.2") }.tag(1)
                    NavigationStack {
                        if let property = property { SectionsView(property: property.id, kinds: [.schedule, .maintenance, .reminder, .safety, .repair, .contractor], title: "Maintenance") }
                        else { EmptyViewCard(title: "No active property", message: "Add a property to create a maintenance schedule.", icon: "wrench.and.screwdriver") }
                    }.tabItem { Label("Maintenance", systemImage: "wrench.and.screwdriver") }.tag(2)
                    NavigationStack { SearchView() }.tabItem { Label("Records", systemImage: "tray.full") }.tag(3)
                    NavigationStack { SettingsView(property: property?.id) }.tabItem { Label("More", systemImage: "ellipsis") }.tag(4)
                }
                .sheet(item: $draft) { entry in Editor(entry: entry) }
            } else {
                EmptyViewCard(title: "Storage unavailable", message: "MaintenanceFile couldn't open the database. Reopen the app to try again.", icon: "externaldrive.badge.exclamationmark")
            }
        }
    }

    private var propertyList: some View {
        List {
            Section("Active") {
                ForEach(properties) { item in
                    NavigationLink {
                        SectionsView(property: item.id, kinds: Kind.sections, title: item.title)
                    } label: {
                        Label(item.title, systemImage: "house")
                    }
                    .swipeActions {
                        Button("Select") { selected = item.id.uuidString; tab = 0 }.tint(.teal)
                    }
                }
                if properties.isEmpty { Text("Add a property to start keeping records.").foregroundStyle(.secondary) }
            }
            let archived = store.records.filter { $0.kind == .property && $0.archived }
            if !archived.isEmpty {
                Section("Archived") {
                    ForEach(archived) { item in
                        NavigationLink(item.title) { RecordDetail(id: item.id) }
                    }
                }
            }
        }
        .navigationTitle("Properties")
        .toolbar {
            Button { draft = Entry(kind: .property) } label: { Label("Add property", systemImage: "plus") }
        }
    }

    @ViewBuilder private var dashboard: some View {
        if let property = property {
            Dashboard(property: property, properties: properties, select: { selected = $0.uuidString })
        } else {
            VStack(spacing: 16) {
                EmptyViewCard(title: "A record for every home", message: "Keep maintenance, warranties, and documents together, even offline.", icon: "house")
                Button("Add a property") { draft = Entry(kind: .property) }.buttonStyle(.borderedProminent)
            }
            .navigationTitle("MaintenanceFile")
        }
    }
}

@MainActor
struct EmptyViewCard: View {
    let title: String
    let message: String
    let icon: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.largeTitle).foregroundStyle(.tint).accessibilityHidden(true)
            Text(title).font(.headline)
            Text(message).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity).padding(24)
    }
}

@MainActor
struct Dashboard: View {
    @EnvironmentObject private var store: Store
    @AppStorage("dashboardOrder") private var order = "Attention,Recent"
    let property: Entry
    let properties: [Entry]
    let select: (UUID) -> Void
    @State private var draft: Entry?
    private var scoped: [Entry] { store.records.filter { $0.propertyID == property.id && $0.kind != .history } }
    private var attention: [Entry] {
        let horizon = Date().addingTimeInterval(60 * 86400)
        return scoped.filter { entry in
            if entry.usageDue { return true }
            if entry.kind == .warranty && entry.warrantyStatus() == "Expired" { return false }
            if entry.kind == .repair && !["Completed", "Cancelled"].contains(entry["Status"]) { return true }
            return (entry.due ?? Date.distantFuture) <= horizon || (entry.replacementDate ?? Date.distantFuture) <= horizon
        }.sorted { ($0.due ?? $0.replacementDate ?? .distantFuture) < ($1.due ?? $1.replacementDate ?? .distantFuture) }
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    if let photo = scoped.first(where: { $0.kind == .photo && $0.links["Parent"] == property.id }),
                       let path = photo.file, let image = UIImage(contentsOfFile: store.media.appendingPathComponent(path).path) {
                        Image(uiImage: image).resizable().scaledToFill().frame(height: 145).clipped()
                    } else {
                        Image(systemName: "house.lodge").font(.system(size: 36, weight: .light)).accessibilityHidden(true)
                    }
                    Text(property.title).font(.largeTitle.bold())
                    if !property["Street address"].isEmpty { Text(property["Street address"]) }
                    MoneyText(value: Entry.spending(scoped).reduce(0) { $0 + $1.cost }, title: "Recorded spending")
                }.foregroundStyle(.white).frame(maxWidth: .infinity, alignment: .leading).padding(16)
                    .listRowInsets(EdgeInsets()).listRowBackground(Color(red: 0.071, green: 0.373, blue: 0.345))
            }
            Section("Quick add") {
                Menu {
                    ForEach([Kind.asset, .maintenance, .repair, .expense, .photo, .document, .reminder, .contractor, .property]) { kind in
                        Button(kind.label) {
                            var item = Entry(kind: kind)
                            if kind != .property { item.links["Property"] = property.id }
                            if Kind.attachable.contains(kind) { item.links["Parent"] = property.id }
                            draft = item
                        }
                    }
                } label: { Label("Add a record", systemImage: "plus.circle.fill") }
                NavigationLink("Property records") { SectionsView(property: property.id, kinds: Kind.sections, title: property.title) }
            }
            ForEach(order.split(separator: ",").map(String.init), id: \.self) { section in
                Section(section) {
                    let items = section == "Attention" ? attention : scoped.filter { [.expense, .maintenance, .repair, .document].contains($0.kind) }
                    if items.isEmpty { Text(section == "Attention" ? "Nothing due soon." : "No recent activity.").foregroundStyle(.secondary) }
                    ForEach(Array(items.prefix(6))) { entry in RecordLink(entry: entry) }
                }
            }
        }
        .navigationTitle("MaintenanceFile")
        .toolbar {
            Menu {
                ForEach(properties) { item in Button(item.title) { select(item.id) } }
            } label: { Label("Switch property", systemImage: "arrow.left.arrow.right") }
        }
        .sheet(item: $draft) { Editor(entry: $0) }
    }
}

@MainActor
struct SectionsView: View {
    @EnvironmentObject private var store: Store
    let property: UUID
    let kinds: [Kind]
    let title: String
    var body: some View {
        List {
            if let item = store.entry(property) {
                Section { NavigationLink("Property profile") { RecordDetail(id: property) } }
                Section("Records") {
                    ForEach(kinds) { kind in
                        NavigationLink {
                            RecordList(kind: kind, property: property)
                        } label: {
                            HStack {
                                Text(kind.label)
                                Spacer()
                                Text(store.records.filter { $0.propertyID == property && $0.kind == kind }.count.formatted()).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section("Planning") {
                    NavigationLink("Replacement planning") { ReplacementView(property: property) }
                    NavigationLink("Recommendations") { RecommendationsView(property: property) }
                    NavigationLink("Analytics and reports") { ReportsView(property: property) }
                }
                .disabled(item.archived)
            }
        }
        .navigationTitle(title)
    }
}

@MainActor
struct RecordList: View {
    @EnvironmentObject private var store: Store
    let kind: Kind
    let property: UUID?
    @State private var draft: Entry?
    private var entries: [Entry] { store.records.filter { $0.kind == kind && (property == nil || $0.propertyID == property) } }

    var body: some View {
        List {
            if entries.isEmpty { EmptyViewCard(title: "No \(kind.label.lowercased())", message: kind == .history ? "Changes to property records appear here." : "Use Add to create a record.", icon: "tray") }
            ForEach(entries) { RecordLink(entry: $0, showProperty: property == nil) }
        }
        .navigationTitle(kind.label)
        .toolbar {
            if let property = property, kind != .history {
                Button {
                    var entry = Entry(kind: kind)
                    entry.links["Property"] = property
                    draft = entry
                } label: { Label("Add", systemImage: "plus") }
            }
        }
        .sheet(item: $draft) { Editor(entry: $0) }
    }
}

@MainActor
struct RecordLink: View {
    @EnvironmentObject private var store: Store
    let entry: Entry
    var showProperty = false
    var body: some View {
        NavigationLink {
            RecordDetail(id: entry.id)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.title).font(.headline)
                let property = showProperty && entry.kind != .property ? store.entry(entry.propertyID)?.title : nil
                let calendar = Calendar.current
                let date = entry.due
                let status = entry.kind == .warranty ? entry.warrantyStatus()
                    : entry.usageDue ? "Usage limit reached"
                    : date.map { (calendar.startOfDay(for: $0) < calendar.startOfDay(for: Date()) ? "Overdue · " : "") + $0.formatted(date: .abbreviated, time: .omitted) }
                let parts = [property, entry.category.isEmpty ? nil : entry.category, status].compactMap { $0 }
                if !parts.isEmpty { Text(parts.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary) }
            }.padding(.vertical, 4)
        }
    }
}
