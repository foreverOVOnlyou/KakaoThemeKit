import Foundation
import Compression

enum ZipArchiveError: LocalizedError {
    case empty
    case invalidArchive
    case unsupported(String)
    case unsafePath(String)
    case tooLarge(String)
    case corrupt(String)

    var errorDescription: String? {
        switch self {
        case .empty: "美化包里没有文件。"
        case .invalidArchive: "不是有效的 zip 美化包。"
        case .unsupported(let detail): "美化包使用了不支持的格式：\(detail)"
        case .unsafePath(let path): "美化包含有不安全的路径：\(path)"
        case .tooLarge(let detail): "美化包过大：\(detail)"
        case .corrupt(let detail): "美化包损坏：\(detail)"
        }
    }
}

enum ZipCRC32 {
    static let table: [UInt32] = (0..<256).map { index -> UInt32 in
        var value = UInt32(index)
        for _ in 0..<8 {
            value = (value & 1) != 0 ? (0xEDB8_8320 ^ (value >> 1)) : (value >> 1)
        }
        return value
    }

    static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        data.withUnsafeBytes { buffer in
            for byte in buffer.bindMemory(to: UInt8.self) {
                crc = (crc >> 8) ^ table[Int((crc ^ UInt32(byte)) & 0xFF)]
            }
        }
        return crc ^ 0xFFFF_FFFF
    }
}

enum ZipArchiveReader {
    static let maximumEntries = 200
    static let maximumTotalBytes = 50 * 1024 * 1024
    static let maximumEntryBytes = 20 * 1024 * 1024

    static func entries(
        from data: Data,
        entryLimit: Int = maximumEntries,
        including: (String) -> Bool = { _ in true }
    ) throws -> [String: Data] {
        guard data.count >= 22 else { throw ZipArchiveError.invalidArchive }
        guard let eocd = findEndOfCentralDirectory(data) else { throw ZipArchiveError.invalidArchive }
        guard let count = u16(data, eocd + 10),
              let centralSize = u32(data, eocd + 12),
              let centralOffset = u32(data, eocd + 16) else {
            throw ZipArchiveError.invalidArchive
        }
        guard count > 0, count != 0xFFFF else { throw ZipArchiveError.unsupported("ZIP64 或空包") }
        guard centralOffset != 0xFFFF_FFFF, centralSize != 0xFFFF_FFFF else {
            throw ZipArchiveError.unsupported("ZIP64")
        }
        guard Int(centralOffset) + Int(centralSize) <= data.count else {
            throw ZipArchiveError.invalidArchive
        }
        guard Int(count) <= entryLimit else { throw ZipArchiveError.tooLarge("文件数量") }

        var result: [String: Data] = [:]
        var cursor = Int(centralOffset)
        var totalBytes = 0

        for _ in 0..<Int(count) {
            guard u32(data, cursor) == 0x0201_4B50,
                  let flags = u16(data, cursor + 8),
                  let method = u16(data, cursor + 10),
                  let crc = u32(data, cursor + 16),
                  let compressedSize = u32(data, cursor + 20),
                  let uncompressedSize = u32(data, cursor + 24),
                  let nameLength = u16(data, cursor + 28),
                  let extraLength = u16(data, cursor + 30),
                  let commentLength = u16(data, cursor + 32),
                  let localOffset = u32(data, cursor + 42) else {
                throw ZipArchiveError.invalidArchive
            }
            if flags & 0x0001 != 0 { throw ZipArchiveError.unsupported("加密条目") }
            if compressedSize == 0xFFFF_FFFF || uncompressedSize == 0xFFFF_FFFF {
                throw ZipArchiveError.unsupported("ZIP64")
            }

            let nameStart = cursor + 46
            guard nameStart + Int(nameLength) <= data.count else { throw ZipArchiveError.invalidArchive }
            let nameData = data.subdata(in: nameStart..<(nameStart + Int(nameLength)))
            guard let name = String(data: nameData, encoding: .utf8) ?? String(data: nameData, encoding: .isoLatin1) else {
                throw ZipArchiveError.corrupt("文件名编码")
            }
            cursor = nameStart + Int(nameLength) + Int(extraLength) + Int(commentLength)

            if name.hasSuffix("/") { continue }
            try validate(path: name)
            guard including(name) else { continue }

            guard Int(localOffset) + 30 <= data.count,
                  u32(data, Int(localOffset)) == 0x0403_4B50,
                  let localNameLength = u16(data, Int(localOffset) + 26),
                  let localExtraLength = u16(data, Int(localOffset) + 28) else {
                throw ZipArchiveError.invalidArchive
            }
            let dataStart = Int(localOffset) + 30 + Int(localNameLength) + Int(localExtraLength)
            guard dataStart + Int(compressedSize) <= data.count else { throw ZipArchiveError.invalidArchive }
            guard uncompressedSize <= UInt32(maximumEntryBytes) else {
                throw ZipArchiveError.tooLarge(name)
            }
            totalBytes += Int(uncompressedSize)
            guard totalBytes <= maximumTotalBytes else { throw ZipArchiveError.tooLarge("解压后大小") }

            let compressed = data.subdata(in: dataStart..<(dataStart + Int(compressedSize)))
            let payload: Data
            switch method {
            case 0:
                guard compressedSize == uncompressedSize else { throw ZipArchiveError.corrupt(name) }
                payload = compressed
            case 8:
                payload = try inflate(compressed, expected: Int(uncompressedSize), name: name)
            default:
                throw ZipArchiveError.unsupported("压缩方法 " + String(method))
            }
            guard payload.count == Int(uncompressedSize) else { throw ZipArchiveError.corrupt(name) }
            if crc != 0, ZipCRC32.checksum(payload) != crc { throw ZipArchiveError.corrupt(name) }
            guard result[name] == nil else { throw ZipArchiveError.corrupt("重复文件名") }
            result[name] = payload
        }
        guard !result.isEmpty else { throw ZipArchiveError.empty }
        return result
    }

    private static func findEndOfCentralDirectory(_ data: Data) -> Int? {
        guard data.count >= 22 else { return nil }
        let earliest = max(0, data.count - 65_557)
        var offset = data.count - 22
        while offset >= earliest {
            if u32(data, offset) == 0x0605_4B50 { return offset }
            offset -= 1
        }
        return nil
    }

    private static func validate(path: String) throws {
        let backslash = String(UnicodeScalar(92)!)
        let nul = String(UnicodeScalar(0)!)
        guard !path.isEmpty,
              !path.hasPrefix("/"),
              !path.hasPrefix(backslash),
              !path.contains(backslash),
              !path.contains(nul) else {
            throw ZipArchiveError.unsafePath(path)
        }
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !parts.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }) else {
            throw ZipArchiveError.unsafePath(path)
        }
    }

    private static func inflate(_ data: Data, expected: Int, name: String) throws -> Data {
        guard expected > 0 else { return Data() }
        var output = Data(count: expected)
        let decoded = output.withUnsafeMutableBytes { destination -> Int in
            data.withUnsafeBytes { source -> Int in
                guard let destinationBase = destination.bindMemory(to: UInt8.self).baseAddress,
                      let sourceBase = source.bindMemory(to: UInt8.self).baseAddress else {
                    return 0
                }
                return compression_decode_buffer(
                    destinationBase,
                    expected,
                    sourceBase,
                    data.count,
                    nil,
                    COMPRESSION_ZLIB
                )
            }
        }
        guard decoded == expected else { throw ZipArchiveError.corrupt(name) }
        return output
    }

    private static func u16(_ data: Data, _ offset: Int) -> UInt16? {
        guard offset >= 0, offset + 2 <= data.count else { return nil }
        return data.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) -> UInt16 in
            let low = UInt16(buffer[offset])
            let high = UInt16(buffer[offset + 1]) << 8
            return low | high
        }
    }

    private static func u32(_ data: Data, _ offset: Int) -> UInt32? {
        guard offset >= 0, offset + 4 <= data.count else { return nil }
        return data.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) -> UInt32 in
            let b0 = UInt32(buffer[offset])
            let b1 = UInt32(buffer[offset + 1]) << 8
            let b2 = UInt32(buffer[offset + 2]) << 16
            let b3 = UInt32(buffer[offset + 3]) << 24
            return b0 | b1 | b2 | b3
        }
    }
}
