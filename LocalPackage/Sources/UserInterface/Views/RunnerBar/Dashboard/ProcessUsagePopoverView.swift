/*
 ProcessUsagePopoverView.swift
 UserInterface

 Created by Takuto Nakamura on 2026/10/14.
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

struct ProcessUsagePopoverView: View {
    @Environment(\.dashboardTheme) private var theme
    var type: SystemInfoType
    var processes: [ProcessUsage]

    private var title: LocalizedStringKey? {
        switch type {
        case .cpu: "topCPUProcesses"
        case .memory: "topMemoryProcesses"
        case .storage, .battery, .network: nil
        }
    }

    private var accent: MetricAccent {
        theme.accent(for: type)
    }

    private var symbol: String {
        switch type {
        case .cpu: "cpu"
        case .memory: "memorychip"
        case .storage, .battery, .network: "cpu"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            header
            if processes.isEmpty {
                Text("processUsageUnavailable", bundle: .module)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.canvas, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                VStack(spacing: 4) {
                    ForEach(Array(processes.prefix(5).enumerated()), id: \.element.id) { index, process in
                        processRow(process, rank: index + 1)
                    }
                }
            }
        }
        .padding(12)
        .frame(width: 292, alignment: .leading)
        .dashboardCardSurface(cornerRadius: 18)
    }

    private var header: some View {
        HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(accent.tint)
                .frame(width: 32, height: 32)
                .overlay {
                    Image(systemName: symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(accent.color)
                }
            if let title {
                Text(title, bundle: .module)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.ink)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }

    private func processRow(_ process: ProcessUsage, rank: Int) -> some View {
        usageRankRow(name: process.name, value: processValue(process), rank: rank, accent: accent, theme: theme)
    }

    private func processValue(_ process: ProcessUsage) -> String {
        switch type {
        case .cpu: String(format: "%.1f%%", process.cpuPercentage)
        case .memory: ByteCountFormatter.string(fromByteCount: Int64(clamping: process.memoryBytes), countStyle: .memory)
        case .storage, .battery, .network: ""
        }
    }
}


func usageRankRow(name: String, value: String, rank: Int, accent: MetricAccent, theme: DashboardTheme) -> some View {
    HStack(spacing: 8) {
        Text(verbatim: "\(rank)")
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .foregroundStyle(accent.color)
            .frame(width: 20, height: 20)
            .background(accent.tint, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        Text(verbatim: name)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(theme.ink)
            .lineLimit(1)
            .truncationMode(.middle)
        Spacer(minLength: 4)
        Text(verbatim: value)
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(accent.color)
            .lineLimit(1)
            .fixedSize()
    }
    .padding(.horizontal, 7)
    .padding(.vertical, 3)
    .background(theme.canvas.opacity(0.56), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
}
