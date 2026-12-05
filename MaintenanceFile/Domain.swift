import Foundation

enum Kind: String, CaseIterable, Codable, Identifiable {
    case property = "Property", room = "Room", asset = "Asset", assetCategory = "AssetCategory"
    case specification = "AssetSpecification", purchase = "PurchaseRecord", warranty = "Warranty", claim = "WarrantyClaim"
    case maintenance = "MaintenanceRecord", schedule = "MaintenanceSchedule", reminder = "Reminder", repair = "Repair"
    case contractor = "Contractor", expense = "Expense", document = "Document", photo = "Photograph"
    case improvement = "HomeImprovement", safety = "SafetyRecord", inventory = "InventoryItem"
    case customField = "CustomField", customFieldValue = "CustomFieldValue", category = "CustomCategory"
    case tag = "Tag", note = "Note", history = "PropertyHistoryEvent"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .property: return "Properties"
        case .maintenance: return "Maintenance"
        case .schedule: return "Schedules"
        case .inventory: return "Household inventory"
        case .safety: return "Safety"
        case .history: return "History"
        case .photo: return "Photos"
        case .purchase: return "Purchases"
        case .improvement: return "Improvements"
        case .claim: return "Warranty claims"
        case .specification: return "Specifications"
        case .customField: return "Custom fields"
        case .customFieldValue: return "Custom field values"
        case .category, .assetCategory: return "Categories"
        case .warranty: return "Warranties"
        default: return rawValue + "s"
        }
    }

    static let sections: [Kind] = [.room, .asset, .purchase, .warranty, .claim, .maintenance, .schedule, .reminder, .repair,
                                    .contractor, .expense, .document, .photo, .improvement, .safety, .inventory, .note, .history]
    static let attachable: Set<Kind> = [.document, .photo]
    static let scheduled: Set<Kind> = [.schedule, .reminder, .warranty, .repair, .safety]
}

extension Kind {
    struct Field: Identifiable {
        enum Input { case text, date, number, money, choice([String]), toggle }
        let name: String
        let input: Input
        var id: String { name }
        init(_ name: String, _ input: Input = .text) {
            self.name = name
            self.input = input
        }
    }

    var fields: [Field] {
        func text(_ names: String...) -> [Field] { names.map { Field($0) } }
        func dates(_ names: String...) -> [Field] { names.map { Field($0, .date) } }
        func amounts(_ names: String...) -> [Field] { names.map { Field($0, .money) } }
        func numbers(_ names: String...) -> [Field] { names.map { Field($0, .number) } }
        switch self {
        case .property:
            return text("Street address", "City", "State", "ZIP code", "Country") + dates("Purchase date")
                + amounts("Purchase price", "Estimated value") + numbers("Square footage", "Bedrooms", "Bathrooms", "Floors", "Lot size", "Year built")
                + text("Construction type", "Roof type", "Foundation type", "Heating type", "Cooling type", "Water source", "Sewer or septic", "Electrical service", "Garage", "Pool", "Landscaping", "Climate", "Usage")
        case .asset, .inventory:
            return text("Asset type", "Brand", "Manufacturer", "Model", "Model number", "Serial number", "Asset ID", "Location", "Condition", "Operational status")
                + dates("Purchase date", "Delivery date", "Installation date", "Last inspection", "Replacement override")
                + amounts("Purchase price", "Installation cost", "Replacement estimate", "Estimated value")
                + numbers("Lifespan years") + text("Retailer", "Supplier", "Purchase location", "Installation company", "Installer contact", "Purchase notes", "Replacement priority", "Replacement notes", "Lifespan source")
        case .purchase: return dates("Purchase date", "Delivery date", "Installation date") + amounts("Purchase price", "Installation cost") + text("Vendor", "Installer", "Installer contact")
        case .warranty:
            return dates("Start date", "Expiration date") + numbers("Duration months") + text("Provider", "Parts coverage", "Labor coverage", "Registration number", "Contact", "Terms", "Reminder days")
        case .claim: return dates("Claim date") + text("Claim number", "Reason", "Company contacted", "Status", "Outcome", "Repair or replacement")
        case .maintenance:
            return dates("Date performed", "Next due") + amounts("Labor", "Parts", "Tax", "Total")
                + numbers("Interval days", "Usage interval") + text("Technician", "Service contact", "Parts used", "Part numbers", "Work performed", "Condition before", "Condition after", "Work warranty")
        case .schedule, .reminder, .safety:
            return dates("Next due", "Last completed", "Installation date") + numbers("Interval days", "Current usage", "Next usage", "Usage interval")
                + amounts("Estimated cost") + text("Priority", "Instructions", "Reminder days", "Guidance source")
                + [Field("Completed", .toggle)]
        case .repair:
            return [Field("Status", .choice(["Reported", "Needs inspection", "Awaiting estimate", "Scheduled", "In progress", "Waiting for parts", "Completed", "Cancelled"]))]
                + dates("Date reported", "Appointment", "Completion date") + amounts("Estimated cost", "Actual cost") + text("Priority", "Work warranty", "Reminder days")
        case .contractor: return text("Contact name", "Phone", "Email", "Website", "Address", "Services", "License")
        case .expense: return dates("Expense date") + amounts("Amount", "Tax") + text("Vendor", "Payment method")
        case .improvement: return [Field("Status", .choice(["Planned", "In progress", "Completed"]))] + dates("Start date", "Completion date") + amounts("Materials", "Labor", "Total") + text("Permits", "Warranties")
        case .document, .photo: return text("Caption", "Original filename") + dates("Document date")
        case .customField: return [Field("Input", .choice(["Text", "Number", "Currency", "Date", "Boolean", "Dropdown", "Multi-select"])), Field("Choices"), Field("Asset type")]
        case .customFieldValue: return text("Value")
        case .category, .assetCategory: return [Field("Record type", .choice(Kind.sections.map { $0.rawValue })), Field("Hidden", .toggle), Field("Order", .number)]
        default: return []
        }
    }

    var categories: [String] {
        switch self {
        case .property: return ["Primary residence", "Vacation home", "Rental", "Apartment", "Commercial", "Other"]
        case .asset: return Array(Self.assetTypes.keys).sorted()
        case .room: return ["Kitchen", "Living room", "Dining room", "Primary bedroom", "Bedroom", "Bathroom", "Laundry", "Garage", "Basement", "Attic", "Utility room", "Office", "Hallway", "Backyard", "Front yard", "Roof", "Exterior", "Other"]
        case .document, .photo: return ["Purchase receipts", "User manuals", "Warranty documents", "Installation documents", "Repair invoices", "Maintenance reports", "Inspection reports", "Permits", "Contractor agreements", "Insurance documents", "Photographs", "Product specifications", "Other"]
        case .warranty: return ["Manufacturer", "Retailer", "Installation", "Extended"]
        case .maintenance, .schedule:
            return ["HVAC maintenance", "Air filter replacement", "Plumbing maintenance", "Water heater flushing", "Water filter replacement", "Refrigerator maintenance", "Dishwasher maintenance", "Dryer vent cleaning", "Washing machine maintenance", "Roof inspection", "Gutter cleaning", "Pest control", "Electrical inspection", "Smoke detector testing", "Carbon monoxide detector testing", "Garage door maintenance", "Window maintenance", "Exterior painting", "Interior painting", "Pool maintenance", "Irrigation maintenance", "Landscaping", "Chimney cleaning", "Septic maintenance", "Foundation inspection", "General repairs", "Other"]
        case .expense: return ["Appliance purchases", "Maintenance", "Repairs", "Contractors", "Plumbing", "Electrical", "HVAC", "Roofing", "Landscaping", "Pest control", "Cleaning", "Renovations", "Improvements", "Materials", "Tools", "Insurance", "Utilities", "Property taxes", "Other"]
        case .inventory: return ["Furniture", "Electronics", "Tools", "Smart home", "Appliances", "Other"]
        case .reminder: return ["One-time", "Recurring", "Maintenance", "Warranty", "Replacement", "Inspection", "Appointment", "Payment", "Custom"]
        case .safety: return ["Smoke detector", "Carbon monoxide detector", "Fire extinguisher", "Fire alarm", "Electrical inspection", "Gas appliance inspection", "Chimney inspection", "Pool safety", "Emergency equipment", "Other"]
        default: return []
        }
    }

    static let assetTypes: [String: [String]] = [
        "Kitchen": ["Refrigerator", "Freezer", "Dishwasher", "Oven", "Range", "Cooktop", "Microwave", "Range hood", "Garbage disposal", "Wine refrigerator", "Ice maker", "Water filtration system"],
        "Laundry": ["Washing machine", "Clothes dryer", "Laundry ventilation", "Utility sink"],
        "HVAC and climate": ["Air conditioner", "Heat pump", "Furnace", "Air handler", "Thermostat", "Mini-split system", "Ductwork", "Humidifier", "Dehumidifier", "Air purifier", "Ventilation system", "Exhaust fans"],
        "Plumbing": ["Water heater", "Tankless water heater", "Water softener", "Water filtration system", "Sump pump", "Well pump", "Pressure regulator", "Toilets", "Faucets", "Showers", "Bathtubs", "Pipes", "Drainage systems"],
        "Electrical": ["Electrical panel", "Circuit breakers", "Main service equipment", "Generator", "Solar panels", "Battery storage", "EV charger", "Smoke detectors", "Carbon monoxide detectors", "Doorbell", "Smart switches"],
        "Exterior": ["Roof", "Gutters", "Downspouts", "Siding", "Exterior paint", "Windows", "Exterior doors", "Garage door", "Garage door opener", "Fence", "Deck", "Patio", "Driveway", "Foundation", "Exterior lighting"],
        "Interior": ["Flooring", "Carpet", "Tile", "Hardwood", "Interior paint", "Cabinets", "Countertops", "Doors", "Windows", "Lighting fixtures", "Ceiling fans", "Staircases", "Railings"],
        "Safety and security": ["Security cameras", "Alarm systems", "Door locks", "Smart locks", "Fire extinguishers", "Smoke detectors", "Carbon monoxide detectors", "Fire sprinkler systems", "Security systems"],
        "Outdoor and landscaping": ["Irrigation system", "Sprinklers", "Lawn equipment", "Trees", "Landscaping", "Pool", "Pool pump", "Pool filter", "Pool heater", "Hot tub", "Outdoor kitchen"],
        "Structural and other": ["Foundation", "Insulation", "Attic", "Crawlspace", "Retaining walls", "Chimney", "Fireplace", "Water drainage", "Pest control systems"]
    ]
}

struct Entry: Identifiable, Codable, Equatable {
    var id = UUID()
    var kind: Kind
    var title = ""
    var category = ""
    var notes = ""
    var tags = ""
    var created = Date()
    var archived = false
    var fields: [String: String] = [:]
    var links: [String: UUID] = [:]
    var file: String?

    subscript(_ key: String) -> String {
        get { fields[key] ?? "" }
        set { fields[key] = newValue.isEmpty ? nil : newValue }
    }
    func date(_ key: String) -> Date? { ISO8601DateFormatter().date(from: self[key]) }
    mutating func setDate(_ date: Date?, _ key: String) { self[key] = date.map { ISO8601DateFormatter().string(from: $0) } ?? "" }
    func amount(_ key: String) -> Decimal { Decimal(string: self[key], locale: Locale(identifier: "en_US_POSIX")) ?? 0 }
    func number(_ key: String) -> Int? { Int(self[key]) }
    var propertyID: UUID? { kind == .property ? id : links["Property"] }
    var warrantyEnd: Date? {
        if let end = date("Expiration date") { return end }
        guard let start = date("Start date"), let months = number("Duration months"), (1...1200).contains(months) else { return nil }
        return Calendar.current.date(byAdding: .month, value: months, to: start)
    }
    func warrantyStatus(at now: Date = Date()) -> String {
        guard let end = warrantyEnd else { return "Unknown" }
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: now), to: Calendar.current.startOfDay(for: end)).day ?? 0
        if days < 0 { return "Expired" }
        if let start = date("Start date"), !Calendar.current.isDate(start, inSameDayAs: now), start > now { return "Pending" }
        return days <= 60 ? "Expiring soon" : "Active"
    }
    var installed: Date? { date("Installation date") ?? date("Purchase date") }
    var replacementDate: Date? {
        if let override = date("Replacement override") { return override }
        guard let start = installed, let years = number("Lifespan years"), (1...300).contains(years) else { return nil }
        return Calendar.current.date(byAdding: .year, value: years, to: start)
    }
    var due: Date? {
        switch kind {
        case .warranty: return warrantyEnd
        case .repair: return ["Completed", "Cancelled"].contains(self["Status"]) ? nil : date("Appointment")
        default: return self["Completed"] == "true" ? nil : date("Next due")
        }
    }
    var usageDue: Bool {
        guard self["Completed"] != "true", let current = number("Current usage"), let next = number("Next usage") else { return false }
        return current >= next
    }
    mutating func complete(at now: Date = Date()) {
        setDate(now, "Last completed")
        let interval = number("Interval days").flatMap { (1...36500).contains($0) ? $0 : nil }
        let usage = number("Usage interval").flatMap { (1...1_000_000).contains($0) ? $0 : nil }
        setDate(interval.flatMap { Calendar.current.date(byAdding: .day, value: $0, to: now) }, "Next due")
        if let usage = usage, let current = number("Current usage"), current <= Int.max - usage {
            self["Next usage"] = String(current + usage)
        } else {
            self["Next usage"] = ""
        }
        self["Completed"] = interval == nil && self["Next usage"].isEmpty ? "true" : ""
    }
    var cost: Decimal {
        switch kind {
        case .asset, .purchase, .inventory: return amount("Purchase price") + amount("Installation cost")
        case .maintenance: return self["Total"].isEmpty ? amount("Labor") + amount("Parts") + amount("Tax") : amount("Total")
        case .expense: return amount("Amount") + amount("Tax")
        case .repair: return self["Status"] == "Cancelled" ? 0 : amount("Actual cost")
        case .improvement: return self["Total"].isEmpty ? amount("Labor") + amount("Materials") : amount("Total")
        default: return 0
        }
    }
    var spendingDate: Date { ["Expense date", "Date performed", "Purchase date", "Completion date", "Date reported", "Start date"].compactMap(date).first ?? created }
    static func spending(_ records: [Entry]) -> [Entry] {
        let paidSources = Set(records.filter { $0.kind == .expense && $0.cost != 0 }.compactMap { $0.links["Cost source"] })
        let separatePurchases = Set(records.filter { $0.kind == .purchase && ($0.cost != 0 || paidSources.contains($0.id)) }.compactMap { $0.links["Asset"] })
        return records.filter { entry in
            entry.cost != 0 && !paidSources.contains(entry.id) && !(entry.kind == .asset && separatePurchases.contains(entry.id))
        }
    }
}

enum StoreError: LocalizedError {
    case invalid(String)
    var errorDescription: String? {
        switch self { case .invalid(let message): return message }
    }
}

enum ReminderPlanner {
    struct Event { let id: String; let title: String; let body: String; let date: Date }
    static func events(for entry: Entry, now: Date = Date(), calendar: Calendar = .current) -> [Event] {
        let date = Kind.scheduled.contains(entry.kind) ? entry.due : entry.replacementDate
        guard let date = date else { return [] }
        let custom = entry["Reminder days"].split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }.filter { (0...3650).contains($0) }
        let offsets = custom.isEmpty ? (entry.kind == .warranty ? [90, 60, 30, 7, 0] : [0]) : custom
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        return Set(offsets).sorted().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: date),
                  let time = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day), time > now else { return nil }
            return Event(id: "maintenancefile.\(entry.id).\(offset)", title: entry.title,
                         body: "\(entry.kind.label) · \(formatter.string(from: date))", date: time)
        }
    }
}
