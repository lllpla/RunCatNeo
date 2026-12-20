import DataSource
import Foundation
import Observation

@MainActor @Observable
public final class RunnerGallerySettings {
    public private(set) var runners: [GalleryRunner] = []
    public private(set) var isLoading = false
    public private(set) var downloadingID: String?
    public private(set) var newRunnerIDs = Set<String>()
    public var error: (any Error)?
    private let service: RunnerGalleryService
    private let customRunnerSettings: CustomRunnerSettings
    private let userDefaults: UserDefaults

    public init(customRunnerSettings: CustomRunnerSettings, service: RunnerGalleryService = .init(), userDefaults: UserDefaults = .standard) {
        self.customRunnerSettings = customRunnerSettings
        self.service = service
        self.userDefaults = userDefaults
    }

    public func isNew(_ runner: GalleryRunner) -> Bool { newRunnerIDs.contains(runner.id) }

    func recordCatalog(_ loaded: [GalleryRunner]) {
        let key = "runnerGallery.seenRunnerIDs"
        let current = Set(loaded.map(\.id))
        let saved = userDefaults.stringArray(forKey: key).map { Set($0) }
        // A partial metadata response must not forget previously seen IDs.
        newRunnerIDs = saved.map { current.subtracting($0) } ?? []
        let seen = (saved ?? []).union(current)
        if saved != seen { userDefaults.set(seen.sorted(), forKey: key) }
        runners = loaded
    }

    public func isImported(_ runner: GalleryRunner) -> Bool {
        customRunnerSettings.customRunnerBundleList.contains {
            if let id = $0.runner.galleryID {
                id == runner.id
            } else if case let .custom(name) = $0.runner.source {
                name == runner.displayName
            } else {
                false
            }
        }
    }

    public func load() async {
        guard !isLoading else { return }
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            let loaded = try await service.runners()
            guard !Task.isCancelled else { return }
            recordCatalog(loaded)
        } catch {
            if !Task.isCancelled { self.error = error }
        }
    }

    public func download(_ runner: GalleryRunner) async {
        guard downloadingID == nil, !isImported(runner) else { return }
        downloadingID = runner.id
        error = nil
        defer { downloadingID = nil }
        do {
            let frames = try await service.frames(for: runner)
            try Task.checkCancellation()
            try customRunnerSettings.importGalleryRunner(runner, frames: frames)
        } catch {
            if !Task.isCancelled { self.error = error }
        }
    }
}
