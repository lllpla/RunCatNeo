import Compression
import DataSource
import Foundation

enum RunnerGalleryArchive {
    private static let endOfCentralDirectorySignature: UInt32 = 0x06054b50
    private static let centralDirectorySignature: UInt32 = 0x02014b50
    private static let localFileHeaderSignature: UInt32 = 0x04034b50
    private static let maximumEntries = FrameImage.maxCount + 3
    private static let maximumFrames = FrameImage.maxCount
    private static let maximumFrameSize = 5 * 1024 * 1024
    private static let maximumTotalSize = 30 * 1024 * 1024

    private struct Entry {
        var name: String
        var compressedSize: Int
        var uncompressedSize: Int
        var compressionMethod: UInt16
        var flags: UInt16
        var crc32: UInt32
        var localHeaderOffset: Int
    }

    static func frames(from data: Data, runnerName: String) throws -> [Data] {
        guard !runnerName.isEmpty,
              runnerName.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" ) }) else {
            throw ArchiveError.invalidArchive
        }
        let bytes = [UInt8](data)
        guard let directory = centralDirectory(in: bytes) else { throw ArchiveError.invalidArchive }
        var entries: [(Int, Entry)] = []
        var metadataEntry: Entry?
        var hasFramesDirectory = false
        var usesLegacyLayout = false
        var usesCurrentLayout = false
        var cursor = directory.offset
        let end = cursor + directory.size
        for _ in 0..<directory.count {
            guard readUInt32(bytes, cursor) == centralDirectorySignature,
                  let flags = readUInt16(bytes, cursor + 8),
                  let method = readUInt16(bytes, cursor + 10),
                  let crc = readUInt32(bytes, cursor + 16),
                  let compressed = readUInt32(bytes, cursor + 20),
                  let uncompressed = readUInt32(bytes, cursor + 24),
                  let nameLength = readUInt16(bytes, cursor + 28),
                  let extraLength = readUInt16(bytes, cursor + 30),
                  let commentLength = readUInt16(bytes, cursor + 32),
                  let localOffset = readUInt32(bytes, cursor + 42) else {
                throw ArchiveError.invalidArchive
            }
            let nameStart = cursor + 46
            let next = nameStart + Int(nameLength) + Int(extraLength) + Int(commentLength)
            guard next <= end, nameStart <= bytes.count,
                  let name = String(bytes: bytes[nameStart..<(nameStart + Int(nameLength))], encoding: .utf8) else {
                throw ArchiveError.invalidArchive
            }
            cursor = next
            if name == "metadata.json" {
                guard metadataEntry == nil,
                      flags & 0x2041 == 0,
                      method == 0 || method == 8,
                      compressed > 0, compressed <= 65_536,
                      uncompressed > 0, uncompressed <= 65_536 else {
                    throw ArchiveError.invalidArchive
                }
                metadataEntry = Entry(
                    name: name,
                    compressedSize: Int(compressed),
                    uncompressedSize: Int(uncompressed),
                    compressionMethod: method,
                    flags: flags,
                    crc32: crc,
                    localHeaderOffset: Int(localOffset)
                )
                continue
            }
            if name.hasSuffix("/") {
                guard name == "\(runnerName)-frames/" || name == "frames/",
                      !hasFramesDirectory else { throw ArchiveError.invalidArchive }
                hasFramesDirectory = true
                continue
            }
            let legacyPrefix = "\(runnerName)-frames/\(runnerName)-frame-"
            let currentPrefix = "frames/\(runnerName)-frame-"
            let prefix: String
            if name.hasPrefix(legacyPrefix) {
                usesLegacyLayout = true
                prefix = legacyPrefix
            } else if name.hasPrefix(currentPrefix) {
                usesCurrentLayout = true
                prefix = currentPrefix
            } else {
                throw ArchiveError.invalidArchive
            }
            guard name.hasSuffix(".png"), !(usesLegacyLayout && usesCurrentLayout) else {
                throw ArchiveError.invalidArchive
            }
            let numberStart = name.index(name.startIndex, offsetBy: prefix.count)
            let numberEnd = name.index(name.endIndex, offsetBy: -4)
            guard entries.count < maximumFrames else {
                throw RCNError.customRunner(.frameLimitExceeded)
            }
            guard numberStart < numberEnd,
                  let frameIndex = Int(name[numberStart..<numberEnd]),
                  frameIndex >= 0,
                  name[numberStart..<numberEnd].allSatisfy(\.isNumber),
                  String(frameIndex) == name[numberStart..<numberEnd],
                  flags & 0x2041 == 0,
                  method == 0 || method == 8,
                  compressed > 0,
                  compressed <= UInt32(maximumFrameSize),
                  uncompressed > 0,
                  uncompressed <= UInt32(maximumFrameSize),
                  Int(uncompressed) <= maximumTotalSize else {
                throw ArchiveError.invalidArchive
            }
            entries.append((frameIndex, Entry(
                name: name,
                compressedSize: Int(compressed),
                uncompressedSize: Int(uncompressed),
                compressionMethod: method,
                flags: flags,
                crc32: crc,
                localHeaderOffset: Int(localOffset)
            )))
        }
        guard cursor == end, !entries.isEmpty, entries.count <= maximumFrames,
              metadataEntry == nil || (usesCurrentLayout && !usesLegacyLayout),
              entries.reduce(0, { $0 + $1.1.uncompressedSize }) <= maximumTotalSize else {
            throw ArchiveError.invalidArchive
        }
        if let metadataEntry {
            let metadata = try extract(metadataEntry, from: bytes)
            guard (try? JSONSerialization.jsonObject(with: metadata)) is [String: Any] else {
                throw ArchiveError.invalidArchive
            }
        }
        entries.sort { $0.0 < $1.0 }
        guard entries.enumerated().allSatisfy({ $0.offset == $0.element.0 }) else { throw ArchiveError.invalidArchive }
        return try entries.map { pair in try extract(pair.1, from: bytes) }
    }

    private static func centralDirectory(in bytes: [UInt8]) -> (offset: Int, size: Int, count: Int)? {
        guard bytes.count >= 22 else { return nil }
        let earliest = max(0, bytes.count - 65_557)
        for offset in stride(from: bytes.count - 22, through: earliest, by: -1) {
            guard readUInt32(bytes, offset) == endOfCentralDirectorySignature,
                  let disk = readUInt16(bytes, offset + 4), disk == 0,
                  let directoryDisk = readUInt16(bytes, offset + 6), directoryDisk == 0,
                  let diskCount = readUInt16(bytes, offset + 8),
                  let totalCount = readUInt16(bytes, offset + 10), diskCount == totalCount,
                  let directorySize = readUInt32(bytes, offset + 12),
                  let directoryOffset = readUInt32(bytes, offset + 16),
                  let commentLength = readUInt16(bytes, offset + 20),
                  offset + 22 + Int(commentLength) == bytes.count,
                  totalCount > 0, totalCount <= maximumEntries,
                  directorySize != UInt32.max, directoryOffset != UInt32.max,
                  Int(directoryOffset) + Int(directorySize) == offset else { continue }
            return (Int(directoryOffset), Int(directorySize), Int(totalCount))
        }
        return nil
    }

    private static func extract(_ entry: Entry, from bytes: [UInt8]) throws -> Data {
        let offset = entry.localHeaderOffset
        guard readUInt32(bytes, offset) == localFileHeaderSignature,
              let localFlags = readUInt16(bytes, offset + 6), localFlags == entry.flags,
              let localMethod = readUInt16(bytes, offset + 8), localMethod == entry.compressionMethod,
              let nameLength = readUInt16(bytes, offset + 26),
              let extraLength = readUInt16(bytes, offset + 28) else { throw ArchiveError.invalidArchive }
        let payloadStart = offset + 30 + Int(nameLength) + Int(extraLength)
        let payloadEnd = payloadStart + entry.compressedSize
        guard payloadEnd >= payloadStart, payloadEnd <= bytes.count,
              offset + 30 + Int(nameLength) <= bytes.count,
              String(bytes: bytes[(offset + 30)..<(offset + 30 + Int(nameLength))], encoding: .utf8) == entry.name else {
            throw ArchiveError.invalidArchive
        }
        let compressed = Data(bytes[payloadStart..<payloadEnd])
        let result: Data
        if entry.compressionMethod == 0 {
            guard entry.compressedSize == entry.uncompressedSize else { throw ArchiveError.invalidArchive }
            result = compressed
        } else {
            var output = [UInt8](repeating: 0, count: entry.uncompressedSize)
            let decoded = compressed.withUnsafeBytes { source in
                output.withUnsafeMutableBufferPointer { destination in
                    compression_decode_buffer(
                        destination.baseAddress!, destination.count,
                        source.bindMemory(to: UInt8.self).baseAddress!, source.count,
                        nil, COMPRESSION_ZLIB
                    )
                }
            }
            guard decoded == entry.uncompressedSize else { throw ArchiveError.invalidArchive }
            result = Data(output)
        }
        guard Self.crc32(result) == entry.crc32 else { throw ArchiveError.invalidArchive }
        return result
    }

    private static func readUInt16(_ bytes: [UInt8], _ offset: Int) -> UInt16? {
        guard offset >= 0, offset <= bytes.count - 2 else { return nil }
        return UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
    }

    private static func readUInt32(_ bytes: [UInt8], _ offset: Int) -> UInt32? {
        guard offset >= 0, offset <= bytes.count - 4 else { return nil }
        return UInt32(bytes[offset]) | (UInt32(bytes[offset + 1]) << 8)
            | (UInt32(bytes[offset + 2]) << 16) | (UInt32(bytes[offset + 3]) << 24)
    }

    private static func crc32(_ data: Data) -> UInt32 {
        var crc = UInt32.max
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 { crc = (crc & 1) == 1 ? (crc >> 1) ^ 0xedb88320 : crc >> 1 }
        }
        return crc ^ UInt32.max
    }

    private enum ArchiveError: Error {
        case invalidArchive
    }
}
