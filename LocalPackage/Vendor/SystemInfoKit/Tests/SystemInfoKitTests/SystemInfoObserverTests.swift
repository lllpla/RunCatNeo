import Foundation
import Network
import os
import Testing

@testable import SystemInfoKit

struct SystemInfoObserverTests {
    @Test
    func observation() async {
        let observer = SystemInfoObserver(dependencies: .testDependencies(), language: .english)
        let task = Task {
            var count = 0
            for await systemInfoBundle in observer.systemInfoStream() {
                Swift.print(systemInfoBundle, "\n")
                count += 1
                if count == 2 {
                    break
                }
            }
        }
        observer.startMonitoring(monitorInterval: 3.0)
        await task.value
        observer.stopMonitoring()
    }

    @Test
    func restartMonitoring_starts_fresh_path_monitor() {
        let state = OSAllocatedUnfairLock<State>(initialState: .init())
        let startedPathMonitors = OSAllocatedUnfairLock<[NWPathMonitor]>(initialState: [])
        let cancelledPathMonitors = OSAllocatedUnfairLock<[NWPathMonitor]>(initialState: [])
        let observer = SystemInfoObserver(
            dependencies: .testDependencies(
                nwPathMonitorClient: testDependency(of: NWPathMonitorClient.self) {
                    $0.start = { pathMonitor, _ in
                        startedPathMonitors.withLock { $0.append(pathMonitor) }
                    }
                    $0.cancel = { pathMonitor in
                        cancelledPathMonitors.withLock { $0.append(pathMonitor) }
                    }
                },
                stateClient: .testDependency(state)
            ),
            language: .english
        )
        observer.startMonitoring()
        observer.stopMonitoring()
        #expect(state.withLock { $0.pathMonitor == nil })
        observer.startMonitoring()
        observer.stopMonitoring()
        let started = startedPathMonitors.withLock(\.self)
        let cancelled = cancelledPathMonitors.withLock(\.self)
        #expect(started.count == 2)
        #expect(started.first !== started.last)
        #expect(cancelled.count == 2)
        #expect(zip(started, cancelled).allSatisfy { $0 === $1 })
    }

    @Test
    func concurrent_startMonitoring_starts_one_path_monitor() {
        let state = OSAllocatedUnfairLock<State>(initialState: .init())
        let startedPathMonitors = OSAllocatedUnfairLock<[NWPathMonitor]>(initialState: [])
        let cancelledPathMonitors = OSAllocatedUnfairLock<[NWPathMonitor]>(initialState: [])
        let observer = SystemInfoObserver(
            dependencies: .testDependencies(
                nwPathMonitorClient: testDependency(of: NWPathMonitorClient.self) {
                    $0.start = { pathMonitor, _ in
                        startedPathMonitors.withLock { $0.append(pathMonitor) }
                    }
                    $0.cancel = { pathMonitor in
                        cancelledPathMonitors.withLock { $0.append(pathMonitor) }
                    }
                },
                stateClient: .testDependency(state)
            ),
            language: .english
        )
        DispatchQueue.concurrentPerform(iterations: 100) { _ in
            observer.startMonitoring()
        }
        observer.stopMonitoring()
        let started = startedPathMonitors.withLock(\.self)
        let cancelled = cancelledPathMonitors.withLock(\.self)
        #expect(started.count == 1)
        #expect(cancelled.count == 1)
        #expect(zip(started, cancelled).allSatisfy { $0 === $1 })
        #expect(state.withLock { $0.pathMonitor == nil })
    }

    @Test
    func toggleActivation() {
        let state = OSAllocatedUnfairLock<State>(initialState: .init())
        state.withLock {
            $0.activationState = [.cpu: true, .memory: false, .storage: true, .battery: false, .network: true]
            $0.bundle.cpuInfo = .zero
            $0.bundle.storageInfo = .zero
        }
        let observer = SystemInfoObserver(
            dependencies: .testDependencies(stateClient: .testDependency(state)),
            language: .english
        )
        observer.toggleActivation(requests: [.cpu: false, .memory: true, .storage: true])
        let actualActivation = state.withLock(\.activationState)
        #expect(actualActivation == [.cpu: false, .memory: true, .storage: true, .battery: false, .network: true])
        #expect(observer.currentSystemInfo.cpuInfo == nil)
        #expect(observer.currentSystemInfo.memoryInfo == nil)
        #expect(observer.currentSystemInfo.storageInfo == nil)
        #expect(observer.currentSystemInfo.batteryInfo == nil)
        #expect(observer.currentSystemInfo.networkInfo == nil)
    }

    @Test
    func dashboardDemandSamplesOnlyNewMetricsBeforeNextTick() async throws {
        let state = OSAllocatedUnfairLock<State>(initialState: .init())
        let observer = SystemInfoObserver(
            dependencies: .testDependencies(stateClient: .testDependency(state)), language: .english
        )
        observer.toggleActivation(requests: [.memory: false, .storage: false, .network: false, .battery: false])
        observer.startMonitoring(monitorInterval: 30)
        defer { observer.stopMonitoring() }
        let clock = ContinuousClock()
        var deadline = clock.now + .seconds(2)
        while observer.currentSystemInfo.cpuInfo == nil, clock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(observer.currentSystemInfo.cpuInfo != nil)
        #expect(observer.currentSystemInfo.memoryInfo == nil)
        let start = clock.now
        observer.toggleActivation(requests: [.memory: true])
        deadline = start + .seconds(2)
        while observer.currentSystemInfo.memoryInfo == nil, clock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(observer.currentSystemInfo.memoryInfo != nil)
        #expect(start.duration(to: clock.now) < .seconds(2))
        #expect(observer.currentSystemInfo.storageInfo == nil)
        #expect(observer.currentSystemInfo.batteryInfo == nil)
        #expect(observer.currentSystemInfo.networkInfo == nil)
        observer.toggleActivation(requests: [.memory: false])
        #expect(observer.currentSystemInfo.memoryInfo == nil)
        observer.toggleActivation(requests: [.memory: true])
        deadline = clock.now + .seconds(2)
        while observer.currentSystemInfo.memoryInfo == nil, clock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(observer.currentSystemInfo.memoryInfo != nil)
    }

}
