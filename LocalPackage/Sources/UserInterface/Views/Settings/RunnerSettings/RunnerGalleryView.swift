import Model
import SwiftUI

struct RunnerGalleryView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var store: RunnerGallerySettings
    @State private var searchText = ""
    @State private var selectedType = "all"
    @State private var downloadTask: Task<Void, Never>?

    init(customRunnerSettings: CustomRunnerSettings) {
        _store = State(initialValue: RunnerGallerySettings(customRunnerSettings: customRunnerSettings))
    }

    private var filteredRunners: [GalleryRunner] {
        store.runners.filter {
            (selectedType == "all" || $0.type == selectedType) &&
            (searchText.isEmpty || $0.localizedDisplayName.localizedCaseInsensitiveContains(searchText) ||
             $0.displayName.localizedCaseInsensitiveContains(searchText) ||
             $0.author.localizedCaseInsensitiveContains(searchText) ||
             $0.tags.contains { $0.localizedCaseInsensitiveContains(searchText) })
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text("runnerGalleryTitle", bundle: .module).font(.title2.bold())
                Spacer()
                Button { dismiss() } label: {
                    Text("galleryDone", bundle: .module)
                }
                .keyboardShortcut(.cancelAction)
            }
            HStack {
                TextField(text: $searchText) {
                    Text("gallerySearch", bundle: .module)
                }
                Picker(selection: $selectedType) {
                    Text("galleryAll", bundle: .module).tag("all")
                    Text("galleryMonochrome", bundle: .module).tag("monochrome")
                    Text("galleryColor", bundle: .module).tag("color")
                } label: { EmptyView() }
                .frame(width: 180)
                Button { Task { await store.load() } } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help(Text("galleryReload", bundle: .module))
                .disabled(store.isLoading)
            }
            if store.isLoading {
                Spacer()
                ProgressView { Text("galleryLoading", bundle: .module) }
                Spacer()
            } else if store.runners.isEmpty, store.error == nil {
                ContentUnavailableView {
                    Label { Text("galleryEmpty", bundle: .module) } icon: { Image(systemName: "square.grid.2x2") }
                }
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 180))], spacing: 12) {
                        ForEach(filteredRunners) { runner in
                            runnerCard(runner)
                        }
                    }
                    .padding(4)
                }
                if filteredRunners.isEmpty, !store.runners.isEmpty {
                    Text("galleryNoMatches", bundle: .module).foregroundStyle(.secondary)
                }
            }
            if let error = store.error {
                VStack(alignment: .leading, spacing: 4) {
                    Text("galleryFailed", bundle: .module).font(.headline)
                    Text(error.localizedDescription).font(.caption).textSelection(.enabled)
                }
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Link(destination: URL(string: "https://runcat-dev.github.io/RunnerGallery/")!) {
                    Text("viewRunnerGallery", bundle: .module)
                }
                Spacer()
                Text("galleryImportHint", bundle: .module).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .frame(width: 680, height: 560)
        .task { await store.load() }
        .onDisappear { downloadTask?.cancel() }
    }

    private func runnerCard(_ runner: GalleryRunner) -> some View {
        VStack(spacing: 10) {
            AsyncImage(url: runner.previewURL) { image in
                image.resizable().interpolation(.none).scaledToFit()
            } placeholder: {
                Image(systemName: "photo").foregroundStyle(.secondary)
            }
            .frame(width: 100, height: 36)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            HStack(spacing: 6) {
                Text(runner.localizedDisplayName).font(.headline).lineLimit(1).help(runner.localizedDisplayName)
                if store.isNew(runner) {
                    Text("galleryNew", bundle: .module)
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.tint.opacity(0.16), in: Capsule())
                        .foregroundStyle(.tint)
                }
            }
            Text(runner.author).font(.caption).foregroundStyle(.secondary).lineLimit(1).help(runner.author)
            Button {
                downloadTask = Task { await store.download(runner) }
            } label: {
                HStack {
                    if store.downloadingID == runner.id {
                        ProgressView().controlSize(.small)
                        Text("galleryDownloading", bundle: .module)
                    } else if store.isImported(runner) {
                        Image(systemName: "checkmark.circle.fill")
                        Text("galleryImported", bundle: .module)
                    } else {
                        Image(systemName: "arrow.down.circle")
                        Text("galleryDownloadImport", bundle: .module)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .disabled(store.downloadingID != nil || store.isImported(runner))
        }
        .padding(12)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
    }
}
