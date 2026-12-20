/*
 ProcessUsageSampler.swift
 Model

 Created by Index-Librorum-Prohibitorum on 2026/10/14.
 Copyright 2026 Kyome22 (Takuto Nakamura)

 Licensed under the Apache License, Version 2.0 (the "License");
 you may not use this file except in compliance with the License.
 You may obtain a copy of the License at

 http://www.apache.org/licenses/LICENSE-2.0

 Unless required by applicable law or agreed to in writing, software
 distributed under the License is distributed on an "AS IS" BASIS,
 WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 See the License for the specific language governing permissions and
 limitations under the License.
 */

import DataSource
import Darwin
import Foundation

struct ProcessUsageRanking {
    static func topFive<Element>(
        from values: some Sequence<Element>,
        by precedes: (Element, Element) -> Bool
    ) -> [Element] {
        var result: [Element] = []
        result.reserveCapacity(5)
        for value in values {
            let insertionIndex = result.firstIndex { precedes(value, $0) } ?? result.endIndex
            guard insertionIndex < 5 else { continue }
            if result.count == 5 { result.removeLast() }
            result.insert(value, at: insertionIndex)
        }
        return result
    }

    static func topCPU(from processes: some Sequence<ProcessUsage>) -> [ProcessUsage] {
        topFive(from: processes.lazy.filter { $0.cpuPercentage.isFinite && $0.cpuPercentage >= .zero }) {
            if $0.cpuPercentage == $1.cpuPercentage {
                return $0.pid < $1.pid
            }
            return $0.cpuPercentage > $1.cpuPercentage
        }
    }

    static func topMemory(from processes: some Sequence<ProcessUsage>) -> [ProcessUsage] {
        topFive(from: processes) {
            if $0.memoryBytes == $1.memoryBytes {
                return $0.pid < $1.pid
            }
            return $0.memoryBytes > $1.memoryBytes
        }
    }
}

final class ProcessUsageSampler: @unchecked Sendable {
    struct Sample {
        var name: String
        var startTime: UInt64
        var cpuTimeMachTicks: UInt64
        var memoryBytes: UInt64
    }

    private let lock = NSLock()
    private var previousSamples = [Int32: Sample]()
    private var previousMachTime: UInt64?
    private var throttle = ProcessSampleThrottle()
    private var lastResult: (cpu: [ProcessUsage], memory: [ProcessUsage]) = ([], [])

    static func cpuPercentage(cpuTicks: UInt64, elapsedTicks: UInt64) -> Double {
        guard elapsedTicks > .zero else { return .zero }
        return Double(cpuTicks) / Double(elapsedTicks) * 100
    }

    func reset() {
        lock.lock()
        defer { lock.unlock() }
        previousSamples.removeAll(keepingCapacity: false)
        previousMachTime = nil
        throttle = ProcessSampleThrottle()
        lastResult = ([], [])
    }

    func sample() -> (cpu: [ProcessUsage], memory: [ProcessUsage]) {
        lock.lock()
        defer { lock.unlock() }

        // proc_taskinfo counters and mach_absolute_time share Mach absolute-time ticks.
        let now = mach_absolute_time()
        guard throttle.shouldSample(at: now) else { return lastResult }
        let currentSamples = readProcessSamples()
        let elapsedTicks = previousMachTime.map { now - $0 }
        let result = Self.rank(currentSamples, previousSamples: previousSamples, elapsedTicks: elapsedTicks)
        previousSamples = currentSamples
        previousMachTime = now
        lastResult = result
        return result
    }

    static func rank(
        _ currentSamples: [Int32: Sample],
        previousSamples: [Int32: Sample],
        elapsedTicks: UInt64?
    ) -> (cpu: [ProcessUsage], memory: [ProcessUsage]) {
        let cpu = currentSamples.lazy.compactMap { pid, current -> ProcessUsage? in
            guard let previous = previousSamples[pid], previous.startTime == current.startTime,
                  let elapsedTicks,
                  elapsedTicks > .zero else { return nil }
            let currentCPUTime = current.cpuTimeMachTicks
            guard currentCPUTime >= previous.cpuTimeMachTicks else { return nil }
            let cpuPercentage = Self.cpuPercentage(
                cpuTicks: currentCPUTime - previous.cpuTimeMachTicks,
                elapsedTicks: elapsedTicks
            )
            return ProcessUsage(
                pid: pid,
                name: current.name,
                cpuPercentage: cpuPercentage,
                memoryBytes: current.memoryBytes
            )
        }
        let memory = currentSamples.lazy.map { pid, value in
            ProcessUsage(pid: pid, name: value.name, cpuPercentage: .zero, memoryBytes: value.memoryBytes)
        }
        return (
            ProcessUsageRanking.topCPU(from: cpu),
            ProcessUsageRanking.topMemory(from: memory)
        )
    }

    private static func processName<T>(_ buffer: T) -> String {
        withUnsafeBytes(of: buffer) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    private func readProcessSamples() -> [Int32: Sample] {
        let requiredBytes = max(proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0), 0)
        let processCount = Int(requiredBytes) / MemoryLayout<Int32>.size + 64
        guard processCount > 0 else { return [:] }
        var processIDs = [Int32](repeating: 0, count: processCount)
        let bytesWritten = processIDs.withUnsafeMutableBufferPointer { buffer in
            proc_listpids(
                UInt32(PROC_ALL_PIDS),
                0,
                buffer.baseAddress,
                Int32(buffer.count * MemoryLayout<Int32>.size)
            )
        }
        let count = min(max(Int(bytesWritten), 0) / MemoryLayout<Int32>.size, processIDs.count)
        var samples = [Int32: Sample]()
        for pid in processIDs.prefix(count) where pid > 0 {
            if Task.isCancelled { break }
            var info = proc_taskallinfo()
            let infoBytes = proc_pidinfo(
                pid,
                PROC_PIDTASKALLINFO,
                0,
                &info,
                Int32(MemoryLayout<proc_taskallinfo>.size)
            )
            guard infoBytes == MemoryLayout<proc_taskallinfo>.size else { continue }
            let name = info.pbsd.pbi_name.0 == 0
                ? Self.processName(info.pbsd.pbi_comm)
                : Self.processName(info.pbsd.pbi_name)
            guard !name.isEmpty else { continue }
            samples[pid] = Sample(
                name: name,
                startTime: info.pbsd.pbi_start_tvsec * 1_000_000 + info.pbsd.pbi_start_tvusec,
                cpuTimeMachTicks: info.ptinfo.pti_total_user + info.ptinfo.pti_total_system,
                memoryBytes: info.ptinfo.pti_resident_size
            )
        }
        return samples
    }
}
