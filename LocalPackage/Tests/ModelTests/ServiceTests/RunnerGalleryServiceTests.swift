import AllocatedUnfairLock
import Foundation
import Testing

@testable import Model

private final class GalleryURLProtocol: URLProtocol, @unchecked Sendable {
    static let responses = AllocatedUnfairLock<[String: (Int, Data)]>(initialState: [:])

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url,
              let (status, data) = Self.responses.withLock({ $0[url.path] }),
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.resourceUnavailable))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@Suite(.serialized)
struct RunnerGalleryServiceTests {
    private func service(responses: [String: (Int, String)]) -> RunnerGalleryService {
        GalleryURLProtocol.responses.withLock {
            $0 = responses.mapValues { ($0.0, Data($0.1.utf8)) }
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [GalleryURLProtocol.self]
        return RunnerGalleryService(session: URLSession(configuration: config))
    }

    @Test
    func catalog_uses_manifest_order_and_rendering_metadata() async throws {
        let service = service(responses: [
            "/RunnerGallery/runners/manifest.json": (200, #"{"runners":["second","first"]}"#),
            "/RunnerGallery/runners/second/metadata.json": (200, #"{"displayName":"Second","author":"B","type":"color","tags":[]}"#),
            "/RunnerGallery/runners/first/metadata.json": (200, #"{"displayName":"First","author":"A","type":"monochrome","tags":["animal"]}"#)
        ])
        let runners = try await service.runners()
        #expect(runners.map(\.id) == ["second", "first"])
        #expect(runners.map(\.isTemplate) == [false, true])
        #expect(runners.last?.tags == ["animal"])
    }

    @Test
    func catalog_reads_current_manifest_and_localized_names_despite_one_failed_entry() async throws {
        let service = service(responses: [
            "/RunnerGallery/runners/manifest.json": (200, #"{"runners":[{"id":"alien-wave","releasedDate":"2026-11-18T15:44:22Z"},{"id":"unavailable"}]}"#),
            "/RunnerGallery/runners/alien-wave/metadata.json": (200, #"{"displayName":{"en":"Alien Wave","zh-Hans":"外星人来袭"},"author":"Oren","type":"monochrome","tags":[]}"#),
            "/RunnerGallery/runners/unavailable/metadata.json": (404, "{}"),
        ])
        let runners = try await service.runners()
        #expect(runners.map(\.id) == ["alien-wave"])
        #expect(runners.first?.displayName == "Alien Wave")
        #expect(runners.first?.localizedNames["zh-Hans"] == "外星人来袭")
    }

    @Test
    func failed_http_response_is_not_treated_as_empty_catalog() async {
        let service = service(responses: ["/RunnerGallery/runners/manifest.json": (503, "{}")])
        await #expect(throws: (any Error).self) { try await service.runners() }
    }

    @Test(arguments: [#"{"runners":["../escape"]}"#, #"{"runners":["cat","cat"]}"#])
    func malformed_manifest_is_rejected(json: String) async {
        let service = service(responses: ["/RunnerGallery/runners/manifest.json": (200, json)])
        await #expect(throws: URLError.self) { try await service.runners() }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["RUNCAT_GALLERY_LIVE_TEST"] == "1"))
    func live_gallery_download_decodes_real_frames() async throws {
        let service = RunnerGalleryService()
        let runners = try await service.runners()
        let beagle = try #require(runners.first { $0.id == "beagle" })
        let frames = try await service.frames(for: beagle)
        #expect(!frames.isEmpty)
        #expect(frames.allSatisfy { $0.cgImage.height == 36 })
    }
}
