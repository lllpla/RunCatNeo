import AllocatedUnfairLock
import Foundation
import Testing

@testable import DataSource
@testable import Model

@MainActor
struct RunnerGalleryImportTests {
    @Test
    func imported_runner_preserves_color_and_frame_order_and_publishes_to_picker() throws {
        let state = AllocatedUnfairLock<AppState>(initialState: .init())
        let written = AllocatedUnfairLock<[String]>(initialState: [])
        let settings = CustomRunnerSettings(.testDependencies(
            appStateClient: .testDependency(state),
            dataClient: testDependency(of: DataClient.self) {
                $0.write = { _, url in written.withLock { $0.append(url.lastPathComponent) } }
            }
        ))
        let runner = GalleryRunner(id: "sample", displayName: "Sample", author: "Author", type: "color", tags: [])
        try settings.importGalleryRunner(runner, frames: [.dummy(), .dummy()])
        let imported = try #require(settings.customRunnerBundleList.first?.runner)
        #expect(!imported.isTemplate)
        let encoded = try JSONEncoder().encode(imported)
        var renamed = try JSONDecoder().decode(Runner.self, from: encoded)
        #expect(renamed.galleryID == runner.id)
        renamed.source = .custom(name: "Renamed")
        settings.customRunnerBundleList = [.init(runner: renamed, frame: .broken)]
        #expect(imported.frameOrder.order == [0, 1])
        #expect(written.withLock(\.self) == ["frame-0.png", "frame-1.png", "CUSTOM_RUNNERS.json"])
        #expect(state.withLock(\.runnerBundleLists.latestValue) != nil)
        #expect(RunnerGallerySettings(customRunnerSettings: settings).isImported(runner))
    }

    @Test
    func empty_or_duplicate_import_does_not_write() throws {
        let writes = AllocatedUnfairLock<Int>(initialState: 0)
        let settings = CustomRunnerSettings(.testDependencies(
            dataClient: testDependency(of: DataClient.self) {
                $0.read = { _ in Data(#"[{"id":"existing","name":"Sample","isTemplate":true,"frameOrder":[0]}]"#.utf8) }
                $0.write = { _, _ in writes.withLock { $0 += 1 } }
            },
            fileManagerClient: testDependency(of: FileManagerClient.self) {
                $0.fileExists = { _ in true }
            }
        ))
        let runner = GalleryRunner(id: "sample", displayName: "Sample", author: "Author", type: "monochrome", tags: [])
        #expect(throws: RCNError.self) { try settings.importGalleryRunner(runner, frames: []) }
        #expect(throws: RCNError.self) { try settings.importGalleryRunner(runner, frames: [.dummy()]) }
        #expect(writes.withLock(\.self) == 0)
        #expect(settings.customRunnerBundleList.isEmpty)
    }
}
