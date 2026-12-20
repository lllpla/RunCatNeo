import Testing

@testable import Model

struct DiskUsageSamplerTests {
    @Test
    func snapshotRanksReadAndWriteSeparatelyAndCombinesAppHelpers() {
        let initial = [
            sample(1, "App", start: 10, read: 100, write: 100),
            sample(2, "App Helper", start: 20, read: 200, write: 200),
            sample(3, "Other", start: 30, read: 0, write: 0),
            sample(4, "Reused", start: 40, read: 0, write: 0),
        ]
        let current = [
            sample(1, "App", start: 10, read: 110, write: 130),
            sample(2, "App Helper", start: 20, read: 230, write: 210),
            sample(3, "Other", start: 30, read: 105, write: 140),
            sample(4, "Reused", start: 41, read: 900, write: 900),
        ]

        let snapshot = DiskUsageSampler.snapshot(from: initial, to: current) { pid, name in
            pid == 1 || pid == 2 ? ("app", "App") : (name, name)
        }

        #expect(snapshot.read.map(\.name) == ["Other", "App"])
        #expect(snapshot.read.map(\.bytesPerSecond) == [105, 40])
        #expect(snapshot.write.map(\.name) == ["Other", "App"])
        #expect(snapshot.write.map(\.bytesPerSecond) == [140, 40])
        #expect(snapshot.readBytesPerSecond == 145)
        #expect(snapshot.writeBytesPerSecond == 180)
    }

    private func sample(_ pid: Int32, _ name: String, start: UInt64, read: UInt64, write: UInt64) -> DiskUsageSampler.Sample {
        .init(pid: pid, processName: name, startTime: start, bytesRead: read, bytesWritten: write)
    }

    @Test
    func sessionAdvancesBaselineAndUsesActualElapsedTime() async {
        let session = DiskUsageSampler.Session()
        let first = await session.record([sample(0, "A", start: 1, read: 10, write: 0)], at: 0)
        let second = await session.record([sample(0, "A", start: 1, read: 30, write: 0)], at: 1_000_000_000)
        let third = await session.record([sample(0, "A", start: 1, read: 40, write: 0)], at: 3_000_000_000)
        #expect(first == nil)
        #expect(second?.readBytesPerSecond == 20)
        #expect(third?.readBytesPerSecond == 5)
    }
}
