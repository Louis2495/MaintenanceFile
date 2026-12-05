import SwiftUI
import UIKit
import PhotosUI
import AVFoundation
import ImageIO
import UniformTypeIdentifiers
import QuickLook

@MainActor
struct Editor: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State var entry: Entry
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var mediaData: Data?
    @State private var importing = false
    @State private var camera = false
    @State private var loading = false
    @State private var showLinks = false
    @State private var customName = ""
    @State private var error: String?

    private var sameProperty: [Entry] { store.records.filter { $0.propertyID == entry.propertyID && $0.id != entry.id } }
    private var categoryChoices: [String] {
        let managed = sameProperty.filter {
            [.category, .assetCategory].contains($0.kind) && $0["Record type"] == entry.kind.rawValue
        }.sorted { ($0.number("Order") ?? Int.max) < ($1.number("Order") ?? Int.max) }
        let hidden = Set(managed.filter { $0["Hidden"] == "true" }.map(\.title))
        var choices = managed.filter { $0["Hidden"] != "true" }.map(\.title)
        for name in entry.kind.categories where !hidden.contains(name) && !choices.contains(name) { choices.append(name) }
        var seen = Set<String>()
        return choices.filter { seen.insert($0).inserted }
    }

    var body: some View {
        NavigationStack {
            Form {
                if Kind.attachable.contains(entry.kind), entry.file == nil { mediaSection }
                Section("Basics") {
                    TextField("Name", text: $entry.title)
                    HStack {
                        TextField("Category", text: $entry.category)
                        if !categoryChoices.isEmpty {
                            Menu {
                                ForEach(categoryChoices, id: \.self) { name in Button(name) { entry.category = name } }
                            } label: {
                                Image(systemName: "list.bullet.circle")
                            }
                            .accessibilityLabel("Suggested categories")
                        }
                    }
                    if entry.kind == .asset, let types = Kind.assetTypes[entry.category] {
                        Menu("Suggested equipment types") {
                            ForEach(types, id: \.self) { type in Button(type) { entry["Asset type"] = type } }
                        }
                    }
                    ForEach(basicFields) { field in fieldControl(field) }
                    TextField("Notes", text: $entry.notes, axis: .vertical).lineLimit(2...6)
                }
                if !otherFields.isEmpty {
                    Section {
                        DisclosureGroup("More details") {
                            ForEach(otherFields) { field in fieldControl(field) }
                            if [.asset, .inventory].contains(entry.kind) {
                                Text("Lifespan is a planning estimate. Record the source of your estimate.")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                if !linkOptions.isEmpty {
                    Section {
                        DisclosureGroup("Linked records", isExpanded: $showLinks) {
                            ForEach(linkOptions, id: \.role) { option in
                                link(option.role, choices: option.choices)
                            }
                        }
                    }
                }
                Section {
                    DisclosureGroup("Tags and custom fields") {
                        TextField("Tags, separated by commas", text: $entry.tags)
                        customFields
                    }
                }
            }
            .navigationTitle(store.entry(entry.id) == nil ? "New record" : "Edit record")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(loading || entry.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                showLinks = entry.links.keys.contains { $0 != "Property" }
            }
            .interactiveDismissDisabled()
            .alert("Couldn’t save or import", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: { Text(error ?? "") }
            .fileImporter(isPresented: $importing, allowedContentTypes: entry.kind == .photo ? [.image] : [.item]) { result in
                do {
                    let url = try result.get()
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
                    guard values.isRegularFile == true, let bytes = values.fileSize, bytes <= 64 * 1024 * 1024 else {
                        throw StoreError.invalid("Choose a file up to 64 MB.")
                    }
                    setMedia(try Data(contentsOf: url), name: url.lastPathComponent)
                } catch { self.error = error.localizedDescription }
            }
            .sheet(isPresented: $camera) {
                CameraView(onCapture: { data in
                    if let data = data { setMedia(data, name: "Capture.jpg") }
                    else { error = "The camera did not return a photo." }
                })
                .ignoresSafeArea()
            }
            .onChange(of: selectedPhoto) { item in
                guard let item = item else { return }
                loading = true
                Task { @MainActor in
                    do {
                        guard let data = try await item.loadTransferable(type: Data.self), data.count <= 64 * 1024 * 1024 else {
                            throw StoreError.invalid("Choose an available photo up to 64 MB.")
                        }
                        if item == selectedPhoto {
                            guard let image = CGImageSourceCreateWithData(data as CFData, nil),
                                  let type = CGImageSourceGetType(image),
                                  let suffix = UTType(type as String)?.preferredFilenameExtension else {
                                throw StoreError.invalid("The selected item did not contain a supported image.")
                            }
                            setMedia(data, name: "Photo." + suffix)
                        }
                    } catch { if item == selectedPhoto { self.error = error.localizedDescription } }
                    if item == selectedPhoto { loading = false }
                }
            }
        }
    }

    private var mediaSection: some View {
        Section("Original file") {
            if !entry["Original filename"].isEmpty { Text(entry["Original filename"]) }
            if loading { ProgressView("Importing photo") }
            PhotosPicker(selection: $selectedPhoto, matching: .images, preferredItemEncoding: .current) {
                Label("Photo library", systemImage: "photo.on.rectangle")
            }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button(action: openCamera) { Label("Camera", systemImage: "camera") }
            }
            Button { importing = true } label: { Label("Import from Files", systemImage: "folder") }
        }
    }

    private func openCamera() {
        Task { @MainActor in
            if AVCaptureDevice.authorizationStatus(for: .video) == .authorized {
                camera = true
            } else if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined,
                      await AVCaptureDevice.requestAccess(for: .video) {
                camera = true
            } else {
                error = "Enable camera access in Settings, or choose a photo from your library."
            }
        }
    }

    private func setMedia(_ data: Data, name: String) {
        mediaData = data
        entry["Original filename"] = name
        if entry.title.isEmpty { entry.title = (name as NSString).deletingPathExtension }
    }

    private var basicFields: [Kind.Field] {
        let names: Set<String>
        switch entry.kind {
        case .property: names = ["Street address", "City", "State"]
        case .asset, .inventory: names = ["Asset type", "Brand", "Model"]
        case .schedule, .reminder, .safety: names = ["Next due", "Interval days"]
        case .maintenance: names = ["Date performed", "Next due", "Total"]
        case .warranty: names = ["Start date", "Expiration date", "Provider"]
        case .expense: names = ["Expense date", "Amount", "Tax"]
        case .repair: names = ["Status", "Appointment"]
        case .purchase: names = ["Purchase date", "Purchase price"]
        case .improvement: names = ["Status", "Completion date", "Total"]
        case .contractor: names = ["Contact name", "Phone", "Email"]
        case .claim: names = ["Claim date", "Claim number", "Status"]
        case .category, .assetCategory, .customField: return entry.kind.fields
        default: names = []
        }
        return entry.kind.fields.filter { names.contains($0.name) }
    }

    private var otherFields: [Kind.Field] {
        let names = Set(basicFields.map(\.name))
        return entry.kind.fields.filter { $0.name != "Original filename" && !names.contains($0.name) }
    }

    private struct LinkOption {
        let role: String
        let choices: [Entry]
    }

    private var linkOptions: [LinkOption] {
        let kind = entry.kind
        guard kind != .property else { return [] }
        var roles: [(String, [Kind])] = []
        if ![.room, .category, .assetCategory, .customField, .contractor].contains(kind) {
            roles.append(("Room", [.room]))
        }
        if ![.asset, .inventory, .room, .contractor, .category, .assetCategory, .customField].contains(kind) {
            roles.append(("Asset", [.asset, .inventory]))
        }
        if [.maintenance, .repair, .improvement, .asset, .purchase].contains(kind) {
            roles.append(("Contractor", [.contractor]))
        }
        if kind == .claim { roles.append(("Warranty", [.warranty])) }
        if kind == .expense { roles.append(("Cost source", [.asset, .inventory, .purchase, .maintenance, .repair, .improvement])) }
        if Kind.attachable.contains(kind) || kind == .note {
            let targets = Kind.sections.filter { !Kind.attachable.contains($0) && $0 != .history }
            roles.append(("Parent", targets + [.property]))
        }
        return roles.compactMap { role, kinds in
            let choices = sameProperty.filter { kinds.contains($0.kind) }
            return choices.isEmpty ? nil : LinkOption(role: role, choices: choices)
        }
    }

    private func link(_ role: String, choices: [Entry]) -> some View {
        Picker(role, selection: Binding<UUID?>(get: { entry.links[role] }, set: { entry.links[role] = $0 })) {
            Text("None").tag(UUID?.none)
            ForEach(choices) { item in Text(item.title).tag(Optional(item.id)) }
        }
    }

    @ViewBuilder private func fieldControl(_ field: Kind.Field, key: String? = nil) -> some View {
        let name = key ?? field.name
        let binding = Binding(get: { entry[name] }, set: { entry[name] = $0 })
        switch field.input {
        case .date:
            if entry.date(name) != nil {
                DatePicker(field.name, selection: Binding(get: { entry.date(name) ?? Date() }, set: { entry.setDate($0, name) }), displayedComponents: .date)
                Button("Clear " + field.name.lowercased()) { entry.setDate(nil, name) }
                    .font(.footnote)
            } else {
                Button {
                    entry.setDate(Date(), name)
                } label: {
                    Label("Set " + field.name.lowercased(), systemImage: "calendar.badge.plus")
                }
            }
        case .choice(let choices):
            Picker(field.name, selection: binding) {
                Text("Unspecified").tag("")
                ForEach(choices, id: \.self) { Text($0).tag($0) }
            }
        case .toggle:
            Toggle(field.name, isOn: Binding(get: { entry[name] == "true" }, set: { entry[name] = $0 ? "true" : "false" }))
        case .number, .money:
            TextField(field.name, text: binding).keyboardType(.decimalPad)
        case .text:
            TextField(field.name, text: binding)
        }
    }

    @ViewBuilder private var customFields: some View {
        let definitions = sameProperty.filter { $0.kind == .customField && ($0["Asset type"].isEmpty || $0["Asset type"] == entry["Asset type"]) }
        ForEach(definitions) { definition in
            let key = "Custom: " + definition.title
            let options = definition["Choices"].split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            if definition["Input"] == "Multi-select" {
                DisclosureGroup(definition.title) {
                    ForEach(Array(Set(options)).sorted(), id: \.self) { option in
                        Toggle(option, isOn: Binding(get: { entry[key].components(separatedBy: ", ").contains(option) }, set: { selected in
                            var values = Set(entry[key].components(separatedBy: ", ").filter { !$0.isEmpty })
                            if selected { values.insert(option) } else { values.remove(option) }
                            entry[key] = values.sorted().joined(separator: ", ")
                        }))
                    }
                }
            } else {
                let input: Kind.Field.Input = customInput(definition["Input"], options: Array(Set(options)).sorted())
                fieldControl(.init(definition.title, input), key: key)
            }
        }
        let keys = entry.fields.keys.filter { $0.hasPrefix("Custom: ") && !definitions.map { "Custom: " + $0.title }.contains($0) }.sorted()
        ForEach(keys, id: \.self) { key in fieldControl(.init(String(key.dropFirst(8))), key: key) }
        HStack {
            TextField("New field name", text: $customName)
            Button("Add") {
                let key = "Custom: " + customName.trimmingCharacters(in: .whitespacesAndNewlines)
                if entry.fields[key] == nil { entry.fields[key] = "" }
                customName = ""
            }.buttonStyle(.borderless).disabled(customName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func customInput(_ type: String, options: [String]) -> Kind.Field.Input {
        switch type {
        case "Date": return .date
        case "Number": return .number
        case "Currency": return .money
        case "Boolean": return .toggle
        case "Dropdown": return .choice(options)
        default: return .text
        }
    }

    private func save() {
        do {
            var draft = entry
            for field in draft.kind.fields {
                let value = draft[field.name].trimmingCharacters(in: .whitespacesAndNewlines)
                guard !value.isEmpty else { continue }
                switch field.input {
                case .money, .number:
                    let source = Locale.current.decimalSeparator ?? "."
                    let normalized = value.replacingOccurrences(of: source, with: ".")
                    guard normalized.range(of: #"^-?[0-9]+(\.[0-9]{1,8})?$"#, options: .regularExpression) != nil,
                          normalized.count <= 20 else { throw StoreError.invalid("Enter a valid number for \(field.name).") }
                    draft[field.name] = normalized
                default: break
                }
            }
            if let start = draft.date("Start date"), let end = draft.date("Expiration date"), end < start {
                throw StoreError.invalid("Expiration must be on or after the start date.")
            }
            try store.save(draft, mediaData: mediaData)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

@MainActor
struct RecordDetail: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("defaultProperty") private var preferred = ""
    @State private var draft: Entry?
    @State private var preview: URL?
    @State private var export: URL?
    @State private var confirmDeletion = false
    let id: UUID

    var body: some View {
        Group {
            if let entry = store.entry(id) {
                List {
                    if entry.kind == .property { propertyActions(entry) }
                    if !entry.category.isEmpty || !entry.notes.isEmpty || !entry.tags.isEmpty {
                        Section("Overview") {
                            if !entry.category.isEmpty { Text(entry.category).font(.headline) }
                            if !entry.notes.isEmpty { Text(entry.notes) }
                            if !entry.tags.isEmpty { LabeledContent("Tags", value: entry.tags) }
                        }
                    }
                    if entry.kind == .warranty { warranty(entry) }
                    let links = entry.links.keys.filter { $0 != "Property" }.sorted()
                    if !links.isEmpty {
                        Section("Linked records") {
                            ForEach(links, id: \.self) { role in
                                if let linked = store.entry(entry.links[role]) {
                                    NavigationLink { RecordDetail(id: linked.id) } label: {
                                        LabeledContent(role, value: linked.title)
                                    }
                                }
                            }
                        }
                    }
                    if !entry.fields.isEmpty {
                        Section("Details") {
                            ForEach(entry.fields.keys.sorted(), id: \.self) { key in
                                if !entry[key].isEmpty {
                                    LabeledContent(key, value: entry.date(key)?.formatted(date: .abbreviated, time: .omitted) ?? entry[key])
                                }
                            }
                        }
                    }
                    let related = store.records.filter {
                        $0.id != entry.id && $0.kind != .history &&
                        ($0.links["Parent"] == id || $0.links["Asset"] == id || $0.links["Room"] == id || $0.links["Contractor"] == id || $0.links["Warranty"] == id)
                    }
                    if !related.isEmpty { Section("Related records") { ForEach(related) { RecordLink(entry: $0) } } }
                    Section("Actions") {
                        if Kind.attachable.contains(entry.kind) {
                            Button("View original") { run { preview = try store.sharedMedia(entry) } }
                            if let export = export { ShareLink(item: export, preview: SharePreview(entry.title)) }
                            else { Button("Prepare original for sharing") { run { export = try store.sharedMedia(entry) } } }
                        } else if entry.kind != .history {
                            Menu("Add related record") {
                                ForEach(relatedKinds(entry), id: \.self) { kind in
                                    Button(kind.label) { draft = relatedDraft(kind, entry) }
                                }
                            }
                        }
                        if [.schedule, .reminder, .safety].contains(entry.kind), entry["Completed"] != "true" {
                            Button("Mark completed") { run { try store.complete(entry) } }
                            Button("Snooze one week") {
                                var updated = entry
                                updated.setDate(Calendar.current.date(byAdding: .day, value: 7, to: Date()), "Next due")
                                run { try store.save(updated) }
                            }
                        }
                        if entry.kind == .asset {
                            Button("Mark inspected today") {
                                var item = entry
                                item.setDate(Date(), "Last inspection")
                                run { try store.save(item) }
                            }
                            if let export = export { ShareLink(item: export) }
                            else if let property = entry.propertyID {
                                Button("Prepare asset export") { run { export = try store.archive(property: property, asset: entry.id) } }
                            }
                        }
                    }
                }
                .navigationTitle(entry.title)
                .toolbar {
                    if entry.kind != .history { Button("Edit") { draft = entry } }
                }
                .confirmationDialog("Delete this property and its records?", isPresented: $confirmDeletion, titleVisibility: .visible) {
                    Button("Delete property", role: .destructive) {
                        run { try store.removeProperty(entry); dismiss() }
                    }
                } message: { Text("Export a backup first if you might need to restore these records.") }
            } else {
                EmptyViewCard(title: "Record unavailable", message: "This record is no longer in the database.", icon: "tray")
            }
        }
        .sheet(item: $draft) { Editor(entry: $0) }
        .quickLookPreview($preview)
    }

    private func propertyActions(_ entry: Entry) -> some View {
        Section("Property") {
            if !entry.archived {
                Button(preferred == id.uuidString ? "Default property ✓" : "Set as default property") { preferred = id.uuidString }
            }
            Button(entry.archived ? "Restore property" : "Archive property") {
                var item = entry
                item.archived.toggle()
                run { try store.save(item) }
            }
            Button("Delete property", role: .destructive) { confirmDeletion = true }
        }
    }

    private func warranty(_ entry: Entry) -> some View {
        Section("Coverage") {
            LabeledContent("Status", value: entry.warrantyStatus())
            if let end = entry.warrantyEnd {
                let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: Calendar.current.startOfDay(for: end)).day ?? 0
                LabeledContent("Expires", value: end.formatted(date: .abbreviated, time: .omitted))
                LabeledContent("Remaining", value: "\(max(0, days)) days")
            }
        }
    }

    private func relatedKinds(_ entry: Entry) -> [Kind] {
        let shared: [Kind] = [.photo, .document, .note]
        switch entry.kind {
        case .asset, .inventory: return [.purchase, .warranty, .maintenance, .schedule, .repair, .expense] + shared
        case .warranty: return [.claim] + shared
        case .room: return [.asset, .maintenance, .schedule] + shared
        case .contractor: return [.repair, .maintenance, .improvement] + shared
        default: return shared
        }
    }

    private func relatedDraft(_ kind: Kind, _ entry: Entry) -> Entry {
        var item = Entry(kind: kind)
        item.links["Property"] = entry.propertyID
        if Kind.attachable.contains(kind) || kind == .note { item.links["Parent"] = entry.id }
        else if [.asset, .inventory].contains(entry.kind) { item.links["Asset"] = entry.id }
        else if entry.kind == .room { item.links["Room"] = entry.id }
        else if entry.kind == .contractor { item.links["Contractor"] = entry.id }
        else if entry.kind == .warranty { item.links["Warranty"] = entry.id }
        return item
    }

    private func run(_ operation: () throws -> Void) {
        do { try operation() } catch { store.message = error.localizedDescription }
    }
}

@MainActor
struct CameraView: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let onCapture: (Data?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraView
        init(parent: CameraView) { self.parent = parent }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            parent.dismiss()
            parent.onCapture((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 1))
        }
    }
}
