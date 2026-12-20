import AppKit
import Darwin
import Foundation

public struct NetworkUsageEntry: Identifiable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let bytesPerSecond: Int64

    public init(id: String, name: String, bytesPerSecond: Int64) {
        self.id = id
        self.name = name
        self.bytesPerSecond = bytesPerSecond
    }
}

public struct NetworkUsageSnapshot: Sendable, Equatable {
    public let download: [NetworkUsageEntry]
    public let upload: [NetworkUsageEntry]

    public init(download: [NetworkUsageEntry], upload: [NetworkUsageEntry]) {
        self.download = download
        self.upload = upload
    }
}

public enum NetworkUsageSampler {
    @concurrent
    public static func monitor(
        receive: @MainActor @Sendable (NetworkUsageSnapshot) -> Void
    ) async throws {
        let process = Process()
        // nettop block-buffers stdout on a pipe. A terminal delivers each CSV line immediately.
        var master: Int32 = -1
        var slave: Int32 = -1
        let reader: FileHandle
        let writer: FileHandle
        let streaming = openpty(&master, &slave, nil, nil, nil) == 0
        if streaming {
            reader = FileHandle(fileDescriptor: master, closeOnDealloc: true)
            writer = FileHandle(fileDescriptor: slave, closeOnDealloc: true)
        } else {
            // Sandboxed hosts may disallow terminals. Flush a bounded batch on process exit.
            let pipe = Pipe()
            reader = pipe.fileHandleForReading
            writer = pipe.fileHandleForWriting
        }
        process.executableURL = URL(fileURLWithPath: "/usr/bin/nettop")
        process.arguments = ["-n", "-P", "-L", streaming ? "0" : "2", "-d", "-t", "external", "-J", "bytes_in,bytes_out"]
        process.standardOutput = writer
        process.standardError = FileHandle.nullDevice
        try Task.checkCancellation()
        try process.run()
        try? writer.close()
        defer {
            if process.isRunning { process.terminate() }
        }
        try await withTaskCancellationHandler {
            var parser = StreamParser()
            for try await line in reader.bytes.lines {
                try Task.checkCancellation()
                if let sample = try parser.consume(line) {
                    await receive(sample)
                }
            }
            try Task.checkCancellation()
            if !streaming, let last = try parser.finishBatch() {
                await receive(last)
                return
            }
            throw SamplerError.invalidOutput
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
    }

    struct StreamParser {
        private var headers = 0
        private var rows: [Substring] = []

        func finishBatch() throws -> NetworkUsageSnapshot? {
            guard headers == 2 else { return nil }
            return try NetworkUsageSampler.snapshot(rows: rows, identify: applicationIdentity)
        }

        mutating func consume(_ line: String) throws -> NetworkUsageSnapshot? {
            guard line == ",bytes_in,bytes_out," else {
                if headers >= 2 { rows.append(line[...]) }
                return nil
            }
            // The first block is cumulative. Each subsequent header closes a delta block.
            headers += 1
            guard headers >= 3 else { return nil }
            defer { rows.removeAll(keepingCapacity: true) }
            return try NetworkUsageSampler.snapshot(rows: rows, identify: applicationIdentity)
        }
    }

    static func snapshot(
        from output: String,
        identify: (Int32, String) -> (id: String, name: String) = applicationIdentity
    ) throws -> NetworkUsageSnapshot {
        let lines = output.split(whereSeparator: \.isNewline)
        let headers = lines.indices.filter { lines[$0] == ",bytes_in,bytes_out," }
        guard headers.count == 2 else { throw SamplerError.invalidOutput }
        return try snapshot(rows: Array(lines.dropFirst(headers[1] + 1)), identify: identify)
    }

    private static func snapshot(
        rows: [Substring],
        identify: (Int32, String) -> (id: String, name: String)
    ) throws -> NetworkUsageSnapshot {
        let rates = rows.compactMap(parseRateRow)
        guard rows.isEmpty || !rates.isEmpty else { throw SamplerError.invalidOutput }
        var totals = [String: (name: String, download: Int64, upload: Int64)]()
        for rate in rates where rate.download > 0 || rate.upload > 0 {
            let identity = identify(rate.pid, rate.processName)
            let previous = totals[identity.id] ?? (identity.name, 0, 0)
            totals[identity.id] = (
                previous.name,
                previous.download + max(0, rate.download),
                previous.upload + max(0, rate.upload)
            )
        }
        let entries = totals.map { id, value in
            (id, value.name, value.download, value.upload)
        }
        return NetworkUsageSnapshot(
            download: ranked(entries.map { NetworkUsageEntry(id: $0.0, name: $0.1, bytesPerSecond: $0.2) }),
            upload: ranked(entries.map { NetworkUsageEntry(id: $0.0, name: $0.1, bytesPerSecond: $0.3) })
        )
    }

    private static func parseRateRow(_ row: Substring) -> (pid: Int32, processName: String, download: Int64, upload: Int64)? {
        let line = row.last == "," ? row.dropLast() : row
        guard let lastComma = line.lastIndex(of: ",") else { return nil }
        let beforeUpload = line[..<lastComma]
        guard let secondComma = beforeUpload.lastIndex(of: ","),
              let upload = Int64(line[line.index(after: lastComma)...]),
              let download = Int64(beforeUpload[beforeUpload.index(after: secondComma)...]) else { return nil }
        let processField = beforeUpload[..<secondComma]
        guard let separator = processField.lastIndex(of: "."),
              let pid = Int32(processField[processField.index(after: separator)...]) else { return nil }
        return (pid, String(processField[..<separator]), download, upload)
    }

    static func applicationIdentity(pid: Int32, processName: String) -> (id: String, name: String) {
        let path = executablePath(pid: pid) ?? NSRunningApplication(processIdentifier: pid)?.bundleURL?.path
        if let path, let range = (path + "/").range(of: ".app/") {
            let bundlePath = String((path + "/")[..<range.upperBound].dropLast())
            let name = URL(fileURLWithPath: bundlePath).deletingPathExtension().lastPathComponent
            return (bundlePath, name)
        }
        return ("process:\(processName)", processName)
    }

    private static func executablePath(pid: Int32) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        return String(decoding: buffer.prefix(while: { $0 != 0 }).map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    static func ranked(_ entries: [NetworkUsageEntry]) -> [NetworkUsageEntry] {
        ProcessUsageRanking.topFive(from: entries.lazy.filter { $0.bytesPerSecond > 0 }) {
            if $0.bytesPerSecond == $1.bytesPerSecond { return $0.id < $1.id }
            return $0.bytesPerSecond > $1.bytesPerSecond
        }
    }

    enum SamplerError: Error {
        case invalidOutput
    }
}
