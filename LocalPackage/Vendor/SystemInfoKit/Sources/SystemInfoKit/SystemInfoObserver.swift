import Foundation
import Network
import os

// Based on SystemInfoKit 8.1.0 (Takuto Nakamura, Apache-2.0).
// RunCat modification: demand changes wake a single collector without restarting its timer.
public final class SystemInfoObserver: Sendable {
    public static let shared = SystemInfoObserver()

    private struct Control: Sendable {
        var worker: Task<Void, Never>?
        var timer: Task<Void, Never>?
        var generation = 0
        var revisions = [SystemInfoType: Int]()
        var pending = Set<SystemInfoType>()
        var needsReset = Set<SystemInfoType>()
        var ready = Set<SystemInfoType>()
    }

    private let dependencies: Dependencies
    private let language: Language
    private let stream: AsyncStream<SystemInfoBundle>
    private let continuation: AsyncStream<SystemInfoBundle>.Continuation
    private let requests = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    private let control = OSAllocatedUnfairLock(initialState: Control())

    public var currentSystemInfo: SystemInfoBundle {
        control.withLock { control in
            var bundle = dependencies.stateClient.withLock(\.bundle)
            if !control.ready.contains(.cpu) { bundle.cpuInfo = nil }
            if !control.ready.contains(.memory) { bundle.memoryInfo = nil }
            if !control.ready.contains(.storage) { bundle.storageInfo = nil }
            if !control.ready.contains(.battery) { bundle.batteryInfo = nil }
            if !control.ready.contains(.network) { bundle.networkInfo = nil }
            return bundle
        }
    }

    init(dependencies: Dependencies, language: Language) {
        self.dependencies = dependencies
        self.language = language
        (stream, continuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
    }

    convenience init() {
        self.init(dependencies: .init(), language: .automatic)
    }

    deinit {
        requests.continuation.finish()
        continuation.finish()
        stopMonitoring()
    }

    public func systemInfoStream() -> AsyncStream<SystemInfoBundle> {
        stream
    }

    public func startMonitoring(monitorInterval: Double = 5.0) {
        let interval = max(monitorInterval, 1.0)
        control.withLock { control in
            guard control.timer == nil else { return }
            let pathMonitor = NWPathMonitor()
            dependencies.stateClient.withLock {
                $0.interval = interval
                $0.pathMonitor = pathMonitor
            }
            dependencies.nwPathMonitorClient.start(
                pathMonitor, DispatchQueue(label: "SystemInfoKit.NWPathMonitor", qos: .utility)
            )
            if control.worker == nil {
                control.worker = Task(priority: .utility) { [weak self, stream = requests.stream] in
                    for await _ in stream {
                        await self?.collectPending()
                    }
                }
            }
            control.generation += 1
            let generation = control.generation
            control.timer = Task(priority: .utility) { [weak self] in
                while !Task.isCancelled {
                    self?.enqueueTick(generation: generation)
                    do { try await Task.sleep(for: .seconds(interval)) } catch { return }
                }
            }
        }
    }

    public func stopMonitoring() {
        control.withLock { control in
            control.timer?.cancel()
            control.timer = nil
            control.generation += 1
            control.pending.removeAll()
            if let pathMonitor = dependencies.stateClient.withLock({ $0.pathMonitor.take() }) {
                dependencies.nwPathMonitorClient.cancel(pathMonitor)
            }
        }
    }

    public func toggleActivation(requests changes: [SystemInfoType: Bool]) {
        control.withLock { control in
            let changed = dependencies.stateClient.withLock { state in
                let changed = changes.keys.filter { state.activationState[$0] != changes[$0] }
                state.activationState.merge(changes) { _, new in new }
                return changed
            }
            for type in changed {
                control.revisions[type, default: 0] += 1
                control.ready.remove(type)
                control.needsReset.insert(type)
                control.pending.insert(type)
            }
            if control.timer != nil && !changed.isEmpty {
                requests.continuation.yield(())
            }
        }
    }

    private func enqueueTick(generation: Int) {
        control.withLock { control in
            guard control.generation == generation, control.timer != nil else { return }
            let active = dependencies.stateClient.withLock { state in
                state.activationState.filter(\.value).keys
            }
            control.pending.formUnion(active)
            control.pending.formUnion(control.needsReset)
            requests.continuation.yield(())
        }
    }

    private func collectPending() async {
        let batch = control.withLock { control -> Set<SystemInfoType> in
            guard control.timer != nil else { return [] }
            let batch = control.pending
            control.pending.removeAll()
            return batch
        }
        guard !batch.isEmpty else { return }
        var sampled = Set<SystemInfoType>()
        for type in SystemInfoType.allCases where batch.contains(type) {
            let ticket = control.withLock { control -> (Int, Int, Bool, Bool)? in
                guard control.timer != nil else { return nil }
                let active = dependencies.stateClient.withLock { $0.activationState[type] == true }
                return (control.generation, control.revisions[type, default: 0],
                        active, control.needsReset.remove(type) != nil)
            }
            guard let (generation, revision, active, reset) = ticket else { continue }
            let repository = type.repositoryType.init(dependencies, language: language)
            if reset { repository.reset() }
            guard active else { continue }
            await repository.update()
            let accepted = control.withLock { control in
                guard control.generation == generation,
                      control.revisions[type, default: 0] == revision else { return false }
                control.ready.insert(type)
                return true
            }
            if accepted { sampled.insert(type) }
        }
        var snapshot = currentSystemInfo
        snapshot.sampledMetrics = sampled
        continuation.yield(snapshot)
    }
}
