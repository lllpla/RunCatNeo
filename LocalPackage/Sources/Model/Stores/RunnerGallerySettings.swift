import DataSource
import Foundation
import Observation

@MainActor @Observable
public final class RunnerGallerySettings {
    public private(set) var runners: [GalleryRunner] = []
    public private(set) var isLoading = false
    public private(set) var downloadingID: String?
    public var error: (any Error)?
    private let service: RunnerGalleryService
    private let customRunnerSettings: CustomRunnerSettings

    public init(customRunnerSettings: CustomRunnerSettings, service: RunnerGalleryService = .init()) {
        self.customRunnerSettings = customRunnerSettings
        self.service = service
    }

    public func isImported(_ runner: GalleryRunner) -> Bool {
        customRunnerSettings.customRunnerBundleList.contains {
            if case let .custom(name) = $0.runner.source {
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
            runners = try await service.runners()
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
