import Testing

@testable import DataSource
@testable import Model

struct ProcessUsageRankingTests {
    @Test
    func cpuPercentage_comparesMachTicksInTheSameTimebase() {
        #expect(ProcessUsageSampler.cpuPercentage(cpuTicks: 25, elapsedTicks: 100) == 25.0)
    }

    @Test
    func topCPU_returns_five_processes_in_descending_usage_order() {
        let processes = (1 ... 8).map { index in
            ProcessUsage(
                pid: Int32(index),
                name: "Process \(index)",
                cpuPercentage: Double(index * 10),
                memoryBytes: UInt64(index)
            )
        }

        #expect(ProcessUsageRanking.topCPU(from: processes).map(\.pid) == [8, 7, 6, 5, 4])
    }

    @Test
    func topMemory_returns_five_processes_in_descending_memory_order() {
        let processes = (1 ... 8).map { index in
            ProcessUsage(
                pid: Int32(index),
                name: "Process \(index)",
                cpuPercentage: Double(index),
                memoryBytes: UInt64(index * 1024)
            )
        }

        #expect(ProcessUsageRanking.topMemory(from: processes).map(\.pid) == [8, 7, 6, 5, 4])
    }

    @Test
    func topCPU_ignores_invalid_usage_and_uses_pid_for_ties() {
        let processes = [
            ProcessUsage(pid: 3, name: "Third", cpuPercentage: 12, memoryBytes: 0),
            ProcessUsage(pid: 2, name: "Second", cpuPercentage: 12, memoryBytes: 0),
            ProcessUsage(pid: 1, name: "Invalid", cpuPercentage: .nan, memoryBytes: 0),
            ProcessUsage(pid: 4, name: "Negative", cpuPercentage: -1, memoryBytes: 0),
        ]

        #expect(ProcessUsageRanking.topCPU(from: processes).map(\.pid) == [2, 3])
    }

    @Test
    func reusedPIDDoesNotInheritCPUTimeButStillReportsMemory() {
        let old = ProcessUsageSampler.Sample(name: "A", startTime: 1, cpuTimeMachTicks: 20, memoryBytes: 10)
        let new = ProcessUsageSampler.Sample(name: "A", startTime: 2, cpuTimeMachTicks: 50, memoryBytes: 80)
        let result = ProcessUsageSampler.rank([1: new, 2: new], previousSamples: [1: old, 2: new], elapsedTicks: 100)
        #expect(result.cpu.map(\.pid) == [2])
        #expect(result.memory.map(\.pid) == [1, 2])
    }
}
