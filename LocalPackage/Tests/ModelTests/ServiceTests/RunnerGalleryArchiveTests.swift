import Foundation
import Testing

@testable import Model

struct RunnerGalleryArchiveTests {
    private let deflatedFixture = "UEsDBBQAAAAIAC6JaF1YKWPKCwAAAAkAAAAgAAAAcnVubmVyLWZyYW1lcy9ydW5uZXItZnJhbWUtMS5wbmdLK0rMTVXIz0sFAFBLAwQUAAAACAAuiWhdceVkBAwAAAAKAAAAIAAAAHJ1bm5lci1mcmFtZXMvcnVubmVyLWZyYW1lLTAucG5nSytKzE1VqEotygcAUEsBAhQDFAAAAAgALoloXVgpY8oLAAAACQAAACAAAAAAAAAAAAAAAIABAAAAAHJ1bm5lci1mcmFtZXMvcnVubmVyLWZyYW1lLTEucG5nUEsBAhQDFAAAAAgALoloXXHlZAQMAAAACgAAACAAAAAAAAAAAAAAAIABSQAAAHJ1bm5lci1mcmFtZXMvcnVubmVyLWZyYW1lLTAucG5nUEsFBgAAAAACAAIAnAAAAJMAAAAAAA=="

    @Test
    func frames_decodesDeflateAndReturnsFramesInNumberOrder() throws {
        let archive = try #require(Data(base64Encoded: deflatedFixture))
        #expect(try RunnerGalleryArchive.frames(from: archive, runnerName: "runner") == [Data("frame zero".utf8), Data("frame one".utf8)])
    }

    @Test
    func frames_supportsStoredEntries() throws {
        let archive = makeZip([("runner-frames/runner-frame-0.png", Data("frame".utf8), UInt16(0))])
        #expect(try RunnerGalleryArchive.frames(from: archive, runnerName: "runner") == [Data("frame".utf8)])
    }

    @Test
    func frames_supportsCurrentGalleryLayoutWithMetadata() throws {
        let archive = makeZip([
            ("metadata.json", Data(#"{"displayName":"Runner"}"#.utf8), UInt16(0)),
            ("frames/runner-frame-1.png", Data("frame one".utf8), UInt16(0)),
            ("frames/runner-frame-0.png", Data("frame zero".utf8), UInt16(0))
        ])
        #expect(try RunnerGalleryArchive.frames(from: archive, runnerName: "runner") == [
            Data("frame zero".utf8), Data("frame one".utf8)
        ])
    }

    @Test
    func frames_rejectsUnknownFilesAndMixedLayouts() {
        let unknown = makeZip([
            ("metadata.json", Data("{}".utf8), UInt16(0)),
            ("preview.png", Data("image".utf8), UInt16(0)),
            ("frames/runner-frame-0.png", Data("frame".utf8), UInt16(0))
        ])
        #expect(throws: (any Error).self) {
            try RunnerGalleryArchive.frames(from: unknown, runnerName: "runner")
        }
        let mixed = makeZip([
            ("runner-frames/runner-frame-0.png", Data("legacy".utf8), UInt16(0)),
            ("frames/runner-frame-1.png", Data("current".utf8), UInt16(0))
        ])
        #expect(throws: (any Error).self) {
            try RunnerGalleryArchive.frames(from: mixed, runnerName: "runner")
        }
    }

    @Test
    func frames_rejectsCorruptAndEmptyArchives() {
        #expect(throws: (any Error).self) { try RunnerGalleryArchive.frames(from: Data("bad".utf8), runnerName: "runner") }
        let archive = makeZip([("runner-frames/runner-frame-0.png", Data("frame".utf8), UInt16(0))])
        #expect(throws: (any Error).self) { try RunnerGalleryArchive.frames(from: Data(archive.dropLast()), runnerName: "runner") }
        #expect(throws: (any Error).self) { try RunnerGalleryArchive.frames(from: makeZip([]), runnerName: "runner") }
    }

    @Test
    func frames_rejectsNonconsecutiveAndUnsafeNames() {
        let gap = makeZip([("runner-frames/runner-frame-1.png", Data("a".utf8), UInt16(0))])
        #expect(throws: (any Error).self) { try RunnerGalleryArchive.frames(from: gap, runnerName: "runner") }
        let unsafe = makeZip([("runner-frames/../runner-frame-0.png", Data("a".utf8), UInt16(0))])
        #expect(throws: (any Error).self) { try RunnerGalleryArchive.frames(from: unsafe, runnerName: "runner") }
    }

    @Test
    func galleryAcceptsThirtyFramesAndRejectsThirtyOne() throws {
        let files = (0...30).map { ("frames/runner-frame-\($0).png", Data([1]), UInt16(0)) }
        let valid = try RunnerGalleryArchive.frames(from: makeZip(Array(files.prefix(30))), runnerName: "runner")
        #expect(valid.count == 30)
        #expect(throws: (any Error).self) {
            try RunnerGalleryArchive.frames(from: makeZip(files), runnerName: "runner")
        }
    }

    private func makeZip(_ files: [(String, Data, UInt16)]) -> Data {
        var local = Data()
        var central = Data()
        for (name, payload, method) in files {
            let nameData = Data(name.utf8)
            let stored = method == 0 ? payload : payload
            let crc = crc32(payload)
            let localOffset = UInt32(local.count)
            local.appendLE(UInt32(0x04034b50)); local.appendLE(UInt16(20)); local.appendLE(UInt16(0)); local.appendLE(method)
            local.appendLE(UInt16(0)); local.appendLE(UInt16(0)); local.appendLE(crc)
            local.appendLE(UInt32(stored.count)); local.appendLE(UInt32(payload.count))
            local.appendLE(UInt16(nameData.count)); local.appendLE(UInt16(0)); local.append(nameData); local.append(stored)
            central.appendLE(UInt32(0x02014b50)); central.appendLE(UInt16(20)); central.appendLE(UInt16(20)); central.appendLE(UInt16(0)); central.appendLE(method)
            central.appendLE(UInt16(0)); central.appendLE(UInt16(0)); central.appendLE(crc)
            central.appendLE(UInt32(stored.count)); central.appendLE(UInt32(payload.count))
            central.appendLE(UInt16(nameData.count)); central.appendLE(UInt16(0)); central.appendLE(UInt16(0))
            central.appendLE(UInt16(0)); central.appendLE(UInt16(0)); central.appendLE(UInt32(0)); central.appendLE(localOffset); central.append(nameData)
        }
        var result = local
        let centralOffset = UInt32(result.count)
        result.append(central)
        result.appendLE(UInt32(0x06054b50)); result.appendLE(UInt16(0)); result.appendLE(UInt16(0))
        result.appendLE(UInt16(files.count)); result.appendLE(UInt16(files.count))
        result.appendLE(UInt32(central.count)); result.appendLE(centralOffset); result.appendLE(UInt16(0))
        return result
    }

    private func crc32(_ data: Data) -> UInt32 {
        var crc = UInt32.max
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 { crc = crc & 1 == 1 ? (crc >> 1) ^ 0xedb88320 : crc >> 1 }
        }
        return crc ^ UInt32.max
    }
}

private extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        var littleEndian = value.littleEndian
        Swift.withUnsafeBytes(of: &littleEndian) { append(contentsOf: $0) }
    }
}
