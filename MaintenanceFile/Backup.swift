import Foundation

struct Manifest: Codable {
    let version: Int
    let records: [Entry]
}

@MainActor
extension Store {
    func archive(property: UUID? = nil, asset: UUID? = nil) throws -> URL {
        guard ready else { throw StoreError.invalid("The database is unavailable.") }
        var included = records.filter { property == nil || $0.propertyID == property }
        if let asset = asset {
            included = included.filter { $0.id == asset || $0.id == property || $0.links["Asset"] == asset || $0.links["Parent"] == asset }
        }
        let ids = Set(included.map(\.id))
        included = included.map { entry in
            var entry = entry
            entry.links = entry.links.filter { ids.contains($0.value) }
            return entry
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        var members = ["manifest.json": try encoder.encode(Manifest(version: 1, records: included))]
        var size = members["manifest.json"]?.count ?? 0
        for entry in included {
            if let path = entry.file {
                let url = media.appendingPathComponent(path)
                let bytes = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard bytes <= StoredZIP.limit - size else { throw StoreError.invalid("This export exceeds the 256 MB archive limit.") }
                members["media/" + path] = try Data(contentsOf: url)
                size += bytes
            }
        }
        return try Exports.write(StoredZIP.encode(members), named: "MaintenanceFile.zip")
    }

    func restore(_ url: URL) throws {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= StoredZIP.limit else {
            throw StoreError.invalid("This backup exceeds the 256 MB archive limit.")
        }
        var members = try StoredZIP.decode(Data(contentsOf: url, options: .mappedIfSafe))
        guard let manifestData = members.removeValue(forKey: "manifest.json") else { throw StoreError.invalid("Missing backup manifest.") }
        let manifest = try JSONDecoder().decode(Manifest.self, from: manifestData)
        guard manifest.version == 1 else { throw StoreError.invalid("Unsupported backup version.") }
        let expected = Set(manifest.records.compactMap { $0.file.map { "media/" + $0 } })
        guard expected == Set(members.keys) else { throw StoreError.invalid("The backup media list does not match the manifest.") }
        try apply(manifest.records, files: Dictionary(uniqueKeysWithValues: members.map { (String($0.key.dropFirst(6)), $0.value) }), importing: true)
    }

    func sharedMedia(_ entry: Entry) throws -> URL {
        guard let path = entry.file else { throw StoreError.invalid("No original file is associated with this record.") }
        return try Exports.write(Data(contentsOf: media.appendingPathComponent(path)), named: entry["Original filename"])
    }

    var storageBytes: Int64 {
        let files = FileManager.default.enumerator(at: media, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey])
        var size: Int64 = 0
        while let url = files?.nextObject() as? URL {
            if let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]), values.isRegularFile == true {
                size += Int64(values.fileSize ?? 0)
            }
        }
        return size
    }
}

enum Exports {
    static func write(_ data: Data, named name: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let basename = (name as NSString).lastPathComponent
        let url = folder.appendingPathComponent(["", ".", "..", "/"].contains(basename) ? "Original" : basename)
        try data.write(to: url, options: .completeFileProtectionUntilFirstUserAuthentication)
        return url
    }
}
