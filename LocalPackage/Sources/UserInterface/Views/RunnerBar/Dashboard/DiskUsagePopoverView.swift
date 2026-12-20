import Model
import SwiftUI

struct DiskUsagePopoverView: View {
    @Environment(\.dashboardTheme) private var theme
    var available: String
    var isPreview: Bool

    @State private var snapshot: DiskUsageSnapshot?
    @State private var unavailable = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LabeledContent {
                Text(verbatim: available)
            } label: {
                Text("diskAvailableSpace", bundle: .module)
            }
            .font(.system(size: 12, weight: .semibold))

            if let snapshot {
                Text("diskProcessSpeed", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 14) {
                    Label(UsageRankingView.speed(snapshot.readBytesPerSecond), systemImage: "arrow.down")
                    Label(UsageRankingView.speed(snapshot.writeBytesPerSecond), systemImage: "arrow.up")
                }
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()

                UsageRankingView(title: "diskTopRead", symbol: "arrow.down", entries: snapshot.read,
                                 accent: theme.accent(for: .storage), emptyText: "diskNoActivity")
                UsageRankingView(title: "diskTopWrite", symbol: "arrow.up", entries: snapshot.write,
                                 accent: theme.accent(for: .storage), emptyText: "diskNoActivity")
            } else {
                Text(unavailable || isPreview ? "diskUsageUnavailable" : "processUsageUnavailable", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(width: 292, alignment: .leading)
        .dashboardCardSurface(cornerRadius: 18)
        .task {
            guard !isPreview else { return }
            var session = DiskUsageSampler.Session()
            while !Task.isCancelled {
                do {
                    let result = try await session.next()
                    try Task.checkCancellation()
                    snapshot = result
                    unavailable = false
                } catch {
                    guard !Task.isCancelled else { return }
                    session = DiskUsageSampler.Session()
                    snapshot = nil
                    unavailable = true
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
