import Model
import SwiftUI

struct NetworkUsagePopoverView: View {
    @Environment(\.dashboardTheme) private var theme
    var isPreview: Bool

    @State private var snapshot: NetworkUsageSnapshot?
    @State private var failed = false

    private var accent: MetricAccent { theme.accent(for: .network) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let snapshot {
                UsageRankingView(title: "topDownloadApps", symbol: "arrow.down", entries: snapshot.download, accent: accent)
                UsageRankingView(title: "topUploadApps", symbol: "arrow.up", entries: snapshot.upload, accent: accent)
            } else {
                Text(failed || isPreview ? "networkUsageUnavailable" : "processUsageUnavailable", bundle: .module)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(width: 292, alignment: .leading)
        .dashboardCardSurface(cornerRadius: 18)
        .task {
            guard !isPreview else { return }
            while !Task.isCancelled {
                do {
                    try await NetworkUsageSampler.monitor { result in
                        guard !Task.isCancelled else { return }
                        snapshot = result
                        failed = false
                    }
                } catch {
                    guard !Task.isCancelled else { return }
                    snapshot = nil
                    failed = true
                    do {
                        try await Task.sleep(for: .seconds(2))
                    } catch {
                        return
                    }
                }
            }
        }
    }
}

struct UsageRankingView: View {
    @Environment(\.dashboardTheme) private var theme
    var title: LocalizedStringKey
    var symbol: String
    var entries: [NetworkUsageEntry]
    var accent: MetricAccent
    var emptyText: LocalizedStringKey = "noNetworkTraffic"

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label {
                Text(title, bundle: .module)
                    .foregroundStyle(theme.ink)
            } icon: {
                Image(systemName: symbol)
                    .foregroundStyle(accent.color)
            }
            .font(.system(size: 13, weight: .semibold))
            .padding(.bottom, 3)

            if entries.isEmpty {
                Text(emptyText, bundle: .module)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 5)
            }
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                usageRankRow(name: entry.name, value: Self.speed(entry.bytesPerSecond), rank: index + 1, accent: accent, theme: theme)
            }
        }
    }

    static func speed(_ bytesPerSecond: Int64) -> String {
        let bytes = ByteCountFormatter.string(fromByteCount: bytesPerSecond, countStyle: .decimal)
        return "\(bytes)/s"
    }
}
