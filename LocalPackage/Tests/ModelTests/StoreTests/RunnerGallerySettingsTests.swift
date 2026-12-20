import Foundation
import Testing

@testable import Model

@MainActor
struct RunnerGallerySettingsTests {
    @Test
    func newBadgeSurvivesPartialCatalogAndClearsOnNextVisit() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        func visit() -> RunnerGallerySettings {
            RunnerGallerySettings(customRunnerSettings: .init(.testDependencies()), userDefaults: defaults)
        }
        let first = GalleryRunner(id: "first", displayName: "First", author: "A", type: "monochrome", tags: [])
        let added = GalleryRunner(id: "added", displayName: "Added", author: "B", type: "color", tags: [])
        let initial = visit()
        initial.recordCatalog([first])
        #expect(!initial.isNew(first))
        let partial = visit()
        partial.recordCatalog([added])
        #expect(partial.isNew(added))
        let next = visit()
        next.recordCatalog([first, added])
        #expect(next.newRunnerIDs.isEmpty)
    }
}
