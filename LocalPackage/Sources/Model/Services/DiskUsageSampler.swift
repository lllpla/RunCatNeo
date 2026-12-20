import Darwin
import Foundation

public struct DiskUsageSnapshot: Sendable, Equatable {
    public let read: [NetworkUsageEntry]
    public let write: [NetworkUsageEntry]
    public let readBytesPerSecond: Int64
    public let writeBytesPerSecond: Int64

    public init(
        read: [NetworkUsageEntry],
        write: [NetworkUsageEntry],
        readBytesPerSecond: Int64,
        writeBytesPerSecond: Int64
    ) {
        self.read = read
        self.write = write
        self.readBytesPerSecond = readBytesPerSecond
        self.writeBytesPerSecond = writeBytesPerSecond
    }
}

public enum DiskUsageSampler {
    struct Sample: Sendable {
        let pid: Int32
        let processName: String
        let startTime: UInt64
        let bytesRead: UInt64
        let bytesWritten: UInt64
    }

    public actor Session {
        private var previous: [Sample]?
        private var previousTime: UInt64 = 0

        public init() {}

        public func next() async throws -> DiskUsageSnapshot {
            try Task.checkCancellation()
            if previous == nil {
                _ = record(try readSamples(), at: DispatchTime.now().uptimeNanoseconds)
            }
            try await Task.sleep(for: .seconds(1))
            let current = try readSamples()
            guard let result = record(current, at: DispatchTime.now().uptimeNanoseconds) else {
                throw SampleError.unavailable
            }
            return result
        }

        func record(_ samples: [Sample], at time: UInt64) -> DiskUsageSnapshot? {
            defer {
                previous = samples
                previousTime = time
            }
            guard let previous, time > previousTime else { return nil }
            return snapshot(from: previous, to: samples, elapsedSeconds: Double(time - previousTime) / 1_000_000_000)
        }
    }

    static func snapshot(
        from initial: [Sample],
        to current: [Sample],
        elapsedSeconds: Double = 1,
        identify: (Int32, String) -> (id: String, name: String) = NetworkUsageSampler.applicationIdentity
    ) -> DiskUsageSnapshot {
        let previous = Dictionary(uniqueKeysWithValues: initial.map { ($0.pid, $0) })
        var totals = [String: (name: String, read: Int64, write: Int64)]()
        for sample in current {
            guard let old = previous[sample.pid],
                  old.startTime == sample.startTime else { continue }
            let read = sample.bytesRead >= old.bytesRead ? sample.bytesRead - old.bytesRead : 0
            let written = sample.bytesWritten >= old.bytesWritten ? sample.bytesWritten - old.bytesWritten : 0
            guard read > 0 || written > 0 else { continue }

            let identity = identify(sample.pid, sample.processName)
            let total = totals[identity.id] ?? (identity.name, 0, 0)
            totals[identity.id] = (
                total.name,
                total.read + Int64(clamping: read),
                total.write + Int64(clamping: written)
            )
        }

        let seconds = elapsedSeconds.isFinite && elapsedSeconds > 0 ? elapsedSeconds : 1
        let entries = totals.map { id, value in
            (
                id,
                value.name,
                Int64(Double(value.read) / seconds),
                Int64(Double(value.write) / seconds)
            )
        }
        let readTotal = entries.reduce(Int64.zero) { $0 + $1.2 }
        let writeTotal = entries.reduce(Int64.zero) { $0 + $1.3 }
        return DiskUsageSnapshot(
            read: NetworkUsageSampler.ranked(entries.map { NetworkUsageEntry(id: $0.0, name: $0.1, bytesPerSecond: $0.2) }),
            write: NetworkUsageSampler.ranked(entries.map { NetworkUsageEntry(id: $0.0, name: $0.1, bytesPerSecond: $0.3) }),
            readBytesPerSecond: readTotal,
            writeBytesPerSecond: writeTotal
        )
    }

    private enum SampleError: Error {
        case unavailable
    }

    private static func readSamples() throws -> [Sample] {
        let requiredBytes = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)
        guard requiredBytes > 0 else { throw SampleError.unavailable }
        let processCount = Int(requiredBytes) / MemoryLayout<Int32>.size + 64

        var pids = [Int32](repeating: 0, count: processCount)
        let bytesWritten = pids.withUnsafeMutableBufferPointer { buffer in
            proc_listpids(
                UInt32(PROC_ALL_PIDS),
                0,
                buffer.baseAddress,
                Int32(buffer.count * MemoryLayout<Int32>.size)
            )
        }
        let count = min(max(Int(bytesWritten), 0) / MemoryLayout<Int32>.size, pids.count)
        var samples: [Sample] = []
        for pid in pids.prefix(count) where pid > 0 {
            try Task.checkCancellation()
            var usage = rusage_info_v3()
            // libproc expects the address of the struct despite the imported pointer-to-pointer signature.
            let status = withUnsafeMutablePointer(to: &usage) { pointer in
                pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, Int32(RUSAGE_INFO_V3), $0)
                }
            }
            guard status == 0, let name = processName(pid) else { continue }
            samples.append(Sample(
                pid: pid,
                processName: name,
                startTime: usage.ri_proc_start_abstime,
                bytesRead: usage.ri_diskio_bytesread,
                bytesWritten: usage.ri_diskio_byteswritten
            ))
        }
        guard !samples.isEmpty else { throw SampleError.unavailable }
        return samples
    }

    private static func processName(_ pid: Int32) -> String? {
        var buffer = [CChar](repeating: 0, count: 4096)
        guard proc_name(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        let name = String(decoding: buffer.prefix(while: { $0 != 0 }).map { UInt8(bitPattern: $0) }, as: UTF8.self)
        return name.isEmpty ? nil : name
    }
}
