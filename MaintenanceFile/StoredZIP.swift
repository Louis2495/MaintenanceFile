import Foundation

// ZIP32 with stored entries. Restoration accepts the exact format emitted by this app.
enum StoredZIP {
    static let limit = 256 * 1024 * 1024
    private static let malformed = StoreError.invalid("The ZIP is damaged or uses an unsupported format.")
    private static let crcTable: [UInt32] = (0..<256).map { value in
        (0..<8).reduce(UInt32(value)) { crc, _ in (crc >> 1) ^ (crc & 1 == 1 ? 0xedb88320 : 0) }
    }
    private static func checksum(_ data: Data) -> UInt32 {
        ~data.reduce(UInt32.max) { crc, byte in (crc >> 8) ^ crcTable[Int((crc ^ UInt32(byte)) & 255)] }
    }

    static func encode(_ entries: [String: Data]) throws -> Data {
        guard entries.count <= Int(UInt16.max) else { throw malformed }
        var body = Data()
        var directory = Data()
        for (name, data) in entries.sorted(by: { $0.key < $1.key }) {
            let filename = Data(name.utf8)
            guard filename.count <= Int(UInt16.max), data.count <= limit - body.count else { throw malformed }
            let offset = UInt32(body.count)
            let size = UInt32(data.count)
            let crc = checksum(data)
            let length = UInt16(filename.count)
            body.put(UInt32(0x04034b50))
            for value: UInt16 in [20, 0x0800, 0, 0, 33] { body.put(value) }
            for value in [crc, size, size] { body.put(value) }
            body.put(length)
            body.put(UInt16(0))
            body.append(filename)
            body.append(data)

            directory.put(UInt32(0x02014b50))
            for value: UInt16 in [20, 20, 0x0800, 0, 0, 33] { directory.put(value) }
            for value in [crc, size, size] { directory.put(value) }
            for value in [length, 0, 0, 0, 0] { directory.put(value) }
            directory.put(UInt32(0))
            directory.put(offset)
            directory.append(filename)
        }
        let offset = UInt32(body.count)
        guard body.count + directory.count + 22 <= limit else { throw malformed }
        body.append(directory)
        body.put(UInt32(0x06054b50))
        for value in [UInt16(0), 0, UInt16(entries.count), UInt16(entries.count)] { body.put(value) }
        body.put(UInt32(directory.count))
        body.put(offset)
        body.put(UInt16(0))
        return body
    }

    static func decode(_ archive: Data) throws -> [String: Data] {
        guard (22...limit).contains(archive.count) else { throw malformed }
        var position = 0
        var files: [String: Data] = [:]
        let directoryOffset = Int(try archive.word(at: archive.count - 6, bytes: 4))
        guard directoryOffset <= archive.count - 22 else { throw malformed }
        while position < directoryOffset {
            guard try archive.word(at: position, bytes: 4) == 0x04034b50,
                  try archive.word(at: position + 8, bytes: 2) == 0 else { throw malformed }
            let crc = try archive.word(at: position + 14, bytes: 4)
            let size = Int(try archive.word(at: position + 18, bytes: 4))
            let length = Int(try archive.word(at: position + 26, bytes: 2))
            guard try archive.word(at: position + 28, bytes: 2) == 0 else { throw malformed }
            let begin = position + 30
            let end = begin + length + size
            guard end <= directoryOffset, let name = String(data: archive.subdata(in: begin..<(begin + length)), encoding: .utf8),
                  !name.isEmpty, files[name] == nil, files.count < Int(UInt16.max) else { throw malformed }
            let contents = archive.subdata(in: (begin + length)..<end)
            guard checksum(contents) == crc else { throw malformed }
            files[name] = contents
            position = end
        }
        // Rebuilding the deterministic directory also verifies its sizes, offsets and member names.
        guard try encode(files) == archive else { throw malformed }
        return files
    }
}

private extension Data {
    mutating func put<T: FixedWidthInteger>(_ value: T) {
        var littleEndian = value.littleEndian
        Swift.withUnsafeBytes(of: &littleEndian) { append(contentsOf: $0) }
    }
    func word(at index: Int, bytes: Int) throws -> UInt32 {
        guard index >= 0, index <= count - bytes else { throw StoreError.invalid("Truncated ZIP header.") }
        return (0..<bytes).reduce(UInt32(0)) { value, byte in value | (UInt32(self[startIndex + index + byte]) << (byte * 8)) }
    }
}
