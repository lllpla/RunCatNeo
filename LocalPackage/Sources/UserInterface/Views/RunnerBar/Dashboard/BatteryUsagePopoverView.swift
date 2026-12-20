import Model
import SwiftUI

struct BatteryUsagePopoverView: View {
    var health: String
    var isPreview: Bool

    @State private var snapshot: BatteryUsageSnapshot?

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let snapshot {
                if let watts = snapshot.watts {
                    row(powerTitle(watts),
                        value: abs(watts).formatted(.number.precision(.fractionLength(1))) + " W")
                }
                if snapshot.isCharging || !snapshot.isPluggedIn {
                    row(snapshot.isCharging ? "batteryTimeToFull" : "batteryTimeRemaining",
                        value: snapshot.remainingMinutes.map(formatMinutes) ?? "—")
                }
                if let watts = snapshot.adapterWatts {
                    row("batteryAdapterRatedPower", value: "\(watts) W")
                }
            } else {
                Text("batteryUsageUnavailable", bundle: .module)
                    .foregroundStyle(.secondary)
            }
            row("batteryMaximumCapacity", value: health)
        }
        .font(.system(size: 12, weight: .medium))
        .padding(12)
        .frame(width: 292, alignment: .leading)
        .dashboardCardSurface(cornerRadius: 18)
        .task {
            guard !isPreview else { return }
            while !Task.isCancelled {
                snapshot = BatteryUsageReader.read()
                do {
                    try await Task.sleep(for: .seconds(3))
                } catch {
                    return
                }
            }
        }
    }

    private func powerTitle(_ watts: Double) -> LocalizedStringKey {
        if abs(watts) < 0.05 { return "batteryCurrentPower" }
        return watts < 0 ? "batteryDischargePower" : "batteryChargePower"
    }

    private func row(_ title: LocalizedStringKey, value: String) -> some View {
        LabeledContent {
            Text(verbatim: value).monospacedDigit()
        } label: {
            Text(title, bundle: .module)
        }
    }

    private func formatMinutes(_ minutes: Int) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.hour, .minute]
        formatter.unitsStyle = .abbreviated
        return formatter.string(from: Double(minutes) * 60) ?? "—"
    }
}
