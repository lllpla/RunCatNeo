import AppKit
import DataSource
import SwiftUI
import SystemInfoKit
import Testing

@testable import UserInterface

struct DashboardMetricLayoutTests {
    @MainActor @Test
    func menuBarSnapshotAndFullSnapshotHaveSameDashboardHeight() {
        var configuration = SystemMetricsConfiguration(
            monitorsMemory: true, monitorsStorage: true, monitorsBattery: true, monitorsNetwork: true
        )
        var menuBarSnapshot = SystemInfoBundle()
        menuBarSnapshot.cpuInfo = .zero
        menuBarSnapshot.networkInfo = .zero
        var fullSnapshot = menuBarSnapshot
        fullSnapshot.memoryInfo = .zero
        fullSnapshot.storageInfo = .zero
        fullSnapshot.batteryInfo = BatteryInfo.zero.simulated(true)
        let target = height(with: fullSnapshot, configuration: configuration)
        #expect(target > 360)
        #expect(abs(height(with: menuBarSnapshot, configuration: configuration) - target) < 1)
        #expect(abs(height(with: .init(), configuration: configuration) - target) < 1)
        configuration.monitorsMemory = false
        configuration.monitorsStorage = false
        configuration.monitorsBattery = false
        #expect(height(with: fullSnapshot, configuration: configuration) < target - 150)
    }

    @MainActor private func height(with bundle: SystemInfoBundle, configuration: SystemMetricsConfiguration) -> CGFloat {
        let hostingView = NSHostingView(rootView: SystemInfoStackView(
            systemInfoBundle: bundle, configuration: configuration,
            trend: MetricTrend(cpuRingBuffer: .init(), memoryRingBuffer: .init(),
                               storageRingBuffer: .init(), networkRingBuffer: .init(), isPreview: false),
            topCPUProcesses: [], topMemoryProcesses: [], isPreview: false
        ).frame(width: 412))
        return hostingView.fittingSize.height
    }
}
