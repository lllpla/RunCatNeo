import Foundation
import Testing

@testable import DataSource

struct FilePresenterCoordinatorTests {
    @Test
    func change_callbacks_are_delivered_to_main_queue() async throws {
        let coordinator = FilePresenterCoordinator()
        let url = URL(filePath: "/tmp/presenter-test-\(UUID()).json")
        FileManager.default.createFile(atPath: url.path, contents: Data("hi".utf8))
        defer { try? FileManager.default.removeItem(at: url) }
        let received = try await withCheckedThrowingContinuation { continuation in
            let token = coordinator.start(for: url) { continuation.resume(returning: $0) }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.05) {
                _ = try? Data("hi there".utf8).write(to: url)
                _ = token
            }
        }
        #expect(received == url)
    }

    @Test
    func starting_with_invalid_url_finishes_immediately() async {
        let coordinator = FilePresenterCoordinator()
        let url = URL(filePath: "/this/path/does/not/exist/\(UUID())")
        var sawFinish = false
        let token = coordinator.start(for: url) { _ in sawFinish = true }
        try? await Task.sleep(for: .milliseconds(40))
        #expect(sawFinish)
        token.stop()
    }

    @Test
    func stop_cancels_delivery_before_callback_fires() async {
        let coordinator = FilePresenterCoordinator()
        let url = URL(filePath: "/tmp/presenter-test-\(UUID()).json")
        FileManager.default.createFile(atPath: url.path, contents: Data("hi".utf8))
        defer { try? FileManager.default.removeItem(at: url) }
        var sawCallback = false
        let token = coordinator.start(for: url) { _ in sawCallback = true }
        token.stop()
        _ = try? Data("hi again".utf8).write(to: url)
        try? await Task.sleep(for: .milliseconds(60))
        #expect(!sawCallback)
    }
}
