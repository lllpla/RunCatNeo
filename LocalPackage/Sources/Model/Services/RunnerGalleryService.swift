import DataSource
import Foundation
import ImageIO

public struct GalleryRunner: Identifiable, Sendable, Hashable {
    public let id: String
    public let displayName: String
    public let author: String
    public let type: String
    public let tags: [String]
    var localizedNames: [String: String] = [:]

    public var localizedDisplayName: String {
        let languages = Bundle.preferredLocalizations(from: localizedNames.keys.sorted())
        return languages.first.flatMap { localizedNames[$0] } ?? displayName
    }

    public var isTemplate: Bool { type == "monochrome" }
    public var previewURL: URL {
        RunnerGalleryService.baseURL.appending(path: "runners/\(id)/preview.png")
    }
}

public actor RunnerGalleryService {
    static let baseURL = URL(string: "https://runcat-dev.github.io/RunnerGallery/")!
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    private struct RunnerID: Decodable {
        let value: String

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let legacyID = try? container.decode(String.self) {
                value = legacyID
            } else {
                struct Entry: Decodable { let id: String }
                value = try container.decode(Entry.self).id
            }
        }
    }

    private struct RunnerNames: Decodable {
        let values: [String: String]

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let legacyName = try? container.decode(String.self) {
                values = ["en": legacyName]
            } else {
                values = try container.decode([String: String].self)
            }
        }
    }

    private struct HTTPError: LocalizedError {
        let status: Int
        var errorDescription: String? { "HTTP \(status)" }
    }

    public func runners() async throws -> [GalleryRunner] {
        struct Manifest: Decodable { let runners: [RunnerID] }
        struct Metadata: Decodable {
            let displayName: RunnerNames
            let author: String
            let type: String
            let tags: [String]
        }
        let data = try await fetch(Self.baseURL.appending(path: "runners/manifest.json"))
        let ids = try JSONDecoder().decode(Manifest.self, from: data).runners.map(\.value)
        guard ids.count <= 1000,
              ids.allSatisfy(Self.validID),
              Set(ids).count == ids.count else {
            throw URLError(.cannotParseResponse)
        }
        // Limit parallel requests while preserving the gallery's manifest order.
        var result: [GalleryRunner] = []
        var metadataError: (any Error)?
        for start in stride(from: 0, to: ids.count, by: 8) {
            try Task.checkCancellation()
            let names = Array(ids[start..<min(start + 8, ids.count)])
            let batch = await withTaskGroup(of: Result<GalleryRunner, any Error>.self) { group in
                for name in names {
                    group.addTask {
                        do {
                            let url = Self.baseURL.appending(path: "runners/\(name)/metadata.json")
                            let data = try await self.fetch(url)
                            let metadata = try JSONDecoder().decode(Metadata.self, from: data)
                            let names = metadata.displayName.values.filter { !$0.value.isEmpty }
                            guard let displayName = names["en"] ?? names.keys.sorted().first.flatMap({ names[$0] }),
                                  ["monochrome", "color"].contains(metadata.type) else {
                                throw URLError(.cannotParseResponse)
                            }
                            return .success(GalleryRunner(
                                id: name, displayName: displayName, author: metadata.author,
                                type: metadata.type, tags: metadata.tags, localizedNames: names
                            ))
                        } catch {
                            return .failure(error)
                        }
                    }
                }
                var entries: [GalleryRunner] = []
                for await response in group {
                    switch response {
                    case .success(let runner): entries.append(runner)
                    case .failure(let error): metadataError = error
                    }
                }
                return entries
            }
            result += names.compactMap { name in batch.first { $0.id == name } }
        }
        try Task.checkCancellation()
        if result.isEmpty, let metadataError { throw metadataError }
        return result
    }

    public func frames(for runner: GalleryRunner) async throws -> [FrameImage] {
        guard Self.validID(runner.id) else { throw URLError(.badURL) }
        let folder = Self.baseURL.appending(path: "runners/\(runner.id)")
        let data: Data
        do {
            data = try await fetch(folder.appending(path: "\(runner.id).zip"))
        } catch let error as HTTPError where error.status == 404 {
            data = try await fetch(folder.appending(path: "\(runner.id)-frames.zip"))
        }
        let frames = try RunnerGalleryArchive.frames(from: data, runnerName: runner.id)
        var size: (width: Int, height: Int)?
        return try frames.map { data in
            try Task.checkCancellation()
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  CGImageSourceGetType(source) as String? == "public.png",
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
                  image.height == 36, (10...100).contains(image.width) else {
                throw URLError(.cannotDecodeContentData)
            }
            if let size, size.width != image.width || size.height != image.height {
                throw URLError(.cannotDecodeContentData)
            }
            size = (image.width, image.height)
            return FrameImage(id: UUID(), cgImage: image)
        }
    }

    private func fetch(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        let (data, response) = try await session.data(for: request)
        try Task.checkCancellation()
        guard let response = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        guard (200..<300).contains(response.statusCode) else {
            throw HTTPError(status: response.statusCode)
        }
        guard data.count <= 20 * 1024 * 1024 else { throw URLError(.dataLengthExceedsMaximum) }
        return data
    }

    private static func validID(_ id: String) -> Bool {
        !id.isEmpty && id.utf8.count <= 100 && id.utf8.allSatisfy {
            (97...122).contains($0) || (48...57).contains($0) || $0 == 45
        }
    }
}
