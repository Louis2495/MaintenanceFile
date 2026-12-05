import SwiftUI
import UIKit
import ImageIO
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
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(item.title).font(.headline)
                                if item.id == property?.id {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(Color.accentColor)
                                        .accessibilityLabel("Selected property")
                                }
                            }
                            if !item["Street address"].isEmpty {
                                Text(item["Street address"]).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }.padding(.vertical, 5)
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
                EmptyViewCard(title: "Start with a property", message: "Give it a name, then add equipment, jobs, and documents as you need them.", icon: "house.fill")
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
            Image(systemName: icon)
                .font(.title2.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 56, height: 56)
                .background(Color.accentColor.opacity(0.13), in: RoundedRectangle(cornerRadius: 18))
                .accessibilityHidden(true)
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

    private var recent: [Entry] {
        scoped.filter { [.expense, .maintenance, .repair, .document].contains($0.kind) }
    }

    var body: some View {
        List {
            Section {
                hero
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            Section("Quick actions") {
                Button { add(.asset) } label: {
                    HomeRow(title: "Add equipment", icon: "plus", color: .teal)
                }
                Button { add(.maintenance) } label: {
                    HomeRow(title: "Log maintenance", icon: "wrench", color: .indigo)
                }
                NavigationLink {
                    SectionsView(property: property.id, kinds: Kind.sections, title: property.title)
                } label: {
                    HomeRow(title: "Browse property records", icon: "folder", color: .accentColor)
                }
            }
            ForEach(order == "Recent,Attention" ? ["Recent", "Attention"] : ["Attention", "Recent"], id: \.self) { section in
                if section == "Attention" {
                    Section("Needs attention") {
                        if attention.isEmpty {
                            Label("Nothing due soon", systemImage: "checkmark.circle")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(Array(attention.prefix(5))) { entry in RecordLink(entry: entry) }
                        if attention.count > 5 {
                            NavigationLink("See all \(attention.count) items") {
                                List(attention) { RecordLink(entry: $0) }
                                    .navigationTitle("Needs attention")
                            }
                        }
                    }
                } else if !recent.isEmpty {
                    Section("Recent records") {
                        ForEach(Array(recent.prefix(4))) { entry in RecordLink(entry: entry) }
                    }
                }
            }
        }
        .navigationTitle("Home")
        .toolbar {
            if properties.count > 1 {
                ToolbarItem(placement: .navigationBarLeading) {
                    Menu {
                        ForEach(properties) { item in
                            Button { select(item.id) } label: {
                                if item.id == property.id { Label(item.title, systemImage: "checkmark") }
                                else { Text(item.title) }
                            }
                        }
                    } label: { Label("Switch property", systemImage: "arrow.left.arrow.right") }
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Equipment") { add(.asset) }
                    Button("Maintenance record") { add(.maintenance) }
                    Button("Repair") { add(.repair) }
                    Button("Expense") { add(.expense) }
                    Button("Photo") { add(.photo) }
                    Button("Document") { add(.document) }
                    Button("Reminder") { add(.reminder) }
                    Button("Contractor") { add(.contractor) }
                    Button("Property") { add(.property) }
                } label: { Label("Add record", systemImage: "plus.circle") }
            }
        }
        .sheet(item: $draft) { Editor(entry: $0) }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let image = propertyThumbnail {
                Color.clear
                    .frame(height: 140)
                    .overlay { Image(uiImage: image).resizable().scaledToFill().accessibilityHidden(true) }
                    .clipped()
            }
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: "house.fill")
                    .font(.title3)
                    .padding(11)
                    .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 13))
                    .accessibilityHidden(true)
                Text(property.title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                if !property["Street address"].isEmpty {
                    Text(property["Street address"]).font(.subheadline)
                }
            }
            .foregroundStyle(.white)
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background {
            LinearGradient(colors: [Color(red: 0.06, green: 0.37, blue: 0.32),
                                    Color(red: 0.12, green: 0.25, blue: 0.37)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22))
    }

    private var propertyThumbnail: UIImage? {
        guard let photo = scoped.first(where: { $0.kind == .photo && $0.links["Parent"] == property.id }),
              let path = photo.file,
              let source = CGImageSourceCreateWithURL(store.media.appendingPathComponent(path) as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1200
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
    }

    private func add(_ kind: Kind) {
        var item = Entry(kind: kind)
        if kind != .property { item.links["Property"] = property.id }
        if Kind.attachable.contains(kind) { item.links["Parent"] = property.id }
        draft = item
    }
}

private struct HomeRow: View {
    let title: String
    let icon: String
    let color: Color

    var body: some View {
        Label {
            Text(title).foregroundStyle(.primary)
        } icon: {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 34, height: 34)
                .background(color.opacity(0.13), in: RoundedRectangle(cornerRadius: 10))
        }
        .padding(.vertical, 2)
    }
}

@MainActor
struct SectionsView: View {
    @EnvironmentObject private var store: Store
    let property: UUID
    let kinds: [Kind]
    let title: String
    private let groups: [(String, [Kind])] = [
        ("Home and equipment", [.room, .asset, .warranty, .purchase, .claim, .inventory]),
        ("Maintenance and repairs", [.schedule, .maintenance, .reminder, .repair, .contractor, .safety]),
        ("Costs and projects", [.expense, .improvement]),
        ("Files and history", [.document, .photo, .note, .history])
    ]

    var body: some View {
        List {
            if let item = store.entry(property) {
                let counts = Dictionary(grouping: store.records.filter { $0.propertyID == property }, by: \.kind)
                if kinds.contains(.asset) {
                    Section { NavigationLink("Property profile") { RecordDetail(id: property) } }
                }
                ForEach(groups.indices, id: \.self) { index in
                    let (label, entries) = groups[index]
                    let available = entries.filter(kinds.contains)
                    if !available.isEmpty {
                        Section(available.count == kinds.count ? "Manage upkeep" : label) {
                            ForEach(available) { kind in
                                NavigationLink {
                                    RecordList(kind: kind, property: property)
                                } label: {
                                    HStack {
                                        HomeRow(title: kind.label, icon: kind.symbol, color: kind.color)
                                        Spacer()
                                        if let count = counts[kind]?.count {
                                            Text(count.formatted()).font(.subheadline).foregroundStyle(.secondary)
                                        }
                                    }
                                }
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

private extension Kind {
    var symbol: String {
        switch self {
        case .room: return "door.left.hand.open"
        case .asset, .inventory: return "shippingbox"
        case .warranty, .claim: return "checkmark.shield"
        case .schedule, .reminder: return "calendar"
        case .maintenance, .repair: return "wrench"
        case .contractor: return "person.crop.circle"
        case .safety: return "shield"
        case .expense, .purchase: return "creditcard"
        case .improvement: return "hammer"
        case .photo: return "photo"
        case .document: return "doc"
        case .history: return "clock"
        default: return "list.bullet"
        }
    }

    var color: Color {
        switch self {
        case .schedule, .reminder, .maintenance, .repair: return .indigo
        case .safety, .warranty, .claim: return .purple
        case .expense, .purchase, .improvement: return .brown
        default: return .accentColor
        }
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
            HStack(spacing: 12) {
                Image(systemName: entry.kind.symbol)
                    .foregroundStyle(entry.kind.color)
                    .frame(width: 32, height: 32)
                    .background(entry.kind.color.opacity(0.13), in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityHidden(true)
                recordSummary
            }
            .padding(.vertical, 4)
        }
    }

    private var recordSummary: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.title).font(.headline)
            let property = showProperty && entry.kind != .property ? store.entry(entry.propertyID)?.title : nil
            let category = entry.category.isEmpty ? nil : entry.category
            let context = [property, category].compactMap { $0 }.joined(separator: " · ")
            if !context.isEmpty { Text(context).font(.subheadline).foregroundStyle(.secondary) }
            if let status = status {
                Text(status.text)
                    .font(.subheadline.weight(status.urgent ? .semibold : .regular))
                    .foregroundStyle(status.urgent ? Color(uiColor: .systemRed) : Color(uiColor: .secondaryLabel))
            }
        }
    }

    private var status: (text: String, urgent: Bool)? {
        if entry.kind == .warranty {
            let text = entry.warrantyStatus()
            return (text, text == "Expiring soon")
        }
        if entry.usageDue { return ("Usage limit reached", true) }
        if entry.kind == .repair, !entry["Status"].isEmpty, entry.due == nil { return (entry["Status"], false) }
        guard let date = entry.due else {
            if let estimate = entry.replacementDate {
                return ("Replacement estimate · " + estimate.formatted(date: .abbreviated, time: .omitted), false)
            }
            return nil
        }
        let overdue = date < Calendar.current.startOfDay(for: Date())
        let label = date.formatted(date: .abbreviated, time: .omitted)
        return (overdue ? "Overdue · " + label : label, overdue)
    }
}
