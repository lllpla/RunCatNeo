/*
 SystemInfoStackView.swift
 UserInterface

 Created by Takuto Nakamura on 2026/05/08.
 Copyright 2026 Kyome22 (Takuto Nakamura)

 Licensed under the Apache License, Version 2.0 (the "License");
 you may not use this file except in compliance with the License.
 You may obtain a copy of the License at

 http://www.apache.org/licenses/LICENSE-2.0

 Unless required by applicable law or agreed to in writing, software
 distributed under the License is distributed on an "AS IS" BASIS,
 WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 See the License for the specific language governing permissions and
 limitations under the License.
 */

import DataSource
import SwiftUI
import SystemInfoKit

struct SystemInfoStackView: View {
    var systemInfoBundle: SystemInfoBundle
    var configuration: SystemMetricsConfiguration
    var trend: MetricTrend
    var topCPUProcesses: [ProcessUsage]
    var topMemoryProcesses: [ProcessUsage]
    var isPreview: Bool

    @State private var hoveredProcessMetric: SystemInfoType?
    @State private var isHoveringProcessList = false
    @State private var isHoveringProcessCard = false
    @State private var processMetricFrames = [SystemInfoType: CGRect]()
    @State private var processMetricStackSize = CGSize.zero

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if configuration.showsCPU {
                card(info: systemInfoBundle.cpuInfo, placeholder: CPUInfo.zero)
            }
            if configuration.monitorsMemory {
                card(info: systemInfoBundle.memoryInfo, placeholder: MemoryInfo.zero)
            }
            if configuration.monitorsStorage {
                card(info: systemInfoBundle.storageInfo, placeholder: StorageInfo.zero)
            }
            if configuration.monitorsBattery {
                card(info: systemInfoBundle.batteryInfo?.simulated(isPreview), placeholder: BatteryInfo.zero)
            }
            if configuration.monitorsNetwork {
                card(info: systemInfoBundle.networkInfo?.masked(isPreview), placeholder: NetworkInfo.zero)
            }
        }
        .coordinateSpace(name: "systemInfoStack")
        .background {
            GeometryReader { geometry in
                Color.clear
                    .onAppear { processMetricStackSize = geometry.size }
                    .onChange(of: geometry.size) { _, size in processMetricStackSize = size }
            }
        }
        .onPreferenceChange(ProcessMetricFramesPreferenceKey.self) { processMetricFrames = $0 }
        .onContinuousHover(perform: updateHoveredProcessMetric)
        .popover(
            isPresented: processPopoverBinding,
            attachmentAnchor: processPopoverAnchor,
            arrowEdge: .leading
        ) {
            if let hoveredProcessMetric {
                Group {
                    if hoveredProcessMetric == .network {
                        NetworkUsagePopoverView(isPreview: isPreview)
                    } else if hoveredProcessMetric == .storage, let storage = systemInfoBundle.storageInfo {
                        DiskUsagePopoverView(available: String(describing: storage.available), isPreview: isPreview)
                    } else if hoveredProcessMetric == .battery, let battery = systemInfoBundle.batteryInfo {
                        BatteryUsagePopoverView(
                            health: battery.maxCapacity.value > 0 ? String(describing: battery.maxCapacity) : "—",
                            isPreview: isPreview
                        )
                    } else {
                        ProcessUsagePopoverView(
                            type: hoveredProcessMetric,
                            processes: processes(for: hoveredProcessMetric)
                        )
                    }
                }
                .onHover(perform: setProcessListHover)
            }
        }
    }

    private var processPopoverBinding: Binding<Bool> {
        Binding(
            get: { hoveredProcessMetric != nil },
            set: { isPresented in
                if !isPresented && !isHoveringProcessList {
                    hoveredProcessMetric = nil
                }
            }
        )
    }

    private var processPopoverAnchor: PopoverAttachmentAnchor {
        guard let hoveredProcessMetric,
              let frame = processMetricFrames[hoveredProcessMetric],
              processMetricStackSize.height > .zero else { return .rect(.bounds) }
        let verticalPosition = min(max(frame.midY / processMetricStackSize.height, .zero), 1)
        return .point(UnitPoint(x: .zero, y: verticalPosition))
    }

    private func card<Info: SystemInfo>(info: Info?, placeholder: Info) -> some View {
        let type = placeholder.type
        return SystemMetricCardView(
            info: info ?? placeholder,
            trend: info == nil ? [] : trend.values(for: type),
            trendScale: trend.scale(for: type),
            isLoading: info == nil
        )
        .background {
            if info != nil {
                GeometryReader { geometry in
                    Color.clear.preference(
                        key: ProcessMetricFramesPreferenceKey.self,
                        value: [type: geometry.frame(in: .named("systemInfoStack"))]
                    )
                }
            }
        }
    }

    private func updateHoveredProcessMetric(_ phase: HoverPhase) {
        switch phase {
        case let .active(location):
            let metric = [SystemInfoType.cpu, .memory, .storage, .battery, .network].first {
                processMetricFrames[$0]?.contains(location) == true
            }
            isHoveringProcessCard = metric != nil
            if let metric {
                hoveredProcessMetric = metric
            } else if let hoveredProcessMetric {
                schedulePopoverDismissal(for: hoveredProcessMetric)
            }
        case .ended:
            isHoveringProcessCard = false
            if let hoveredProcessMetric {
                schedulePopoverDismissal(for: hoveredProcessMetric)
            }
        }
    }

    private func setProcessListHover(_ isHovering: Bool) {
        isHoveringProcessList = isHovering
        guard !isHovering, let hoveredProcessMetric else { return }
        schedulePopoverDismissal(for: hoveredProcessMetric)
    }

    private func schedulePopoverDismissal(for type: SystemInfoType) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(180))
            guard hoveredProcessMetric == type, !isHoveringProcessList, !isHoveringProcessCard else { return }
            hoveredProcessMetric = nil
        }
    }

    private func processes(for type: SystemInfoType) -> [ProcessUsage] {
        switch type {
        case .cpu: topCPUProcesses
        case .memory: topMemoryProcesses
        case .storage, .battery, .network: []
        }
    }
}

private struct ProcessMetricFramesPreferenceKey: PreferenceKey {
    static let defaultValue = [SystemInfoType: CGRect]()

    static func reduce(value: inout [SystemInfoType: CGRect], nextValue: () -> [SystemInfoType: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, newValue in newValue })
    }
}
