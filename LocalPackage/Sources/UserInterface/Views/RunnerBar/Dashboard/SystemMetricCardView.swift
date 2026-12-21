/*
 SystemMetricCardView.swift
 UserInterface

 Created by Takuto Nakamura on 2026/10/08.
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

struct SystemMetricCardView: View {
    @Environment(\.dashboardTheme) private var theme
    var info: any SystemInfo
    var trend: [Double]
    var trendScale: Double
    var isLoading = false

    private var accent: MetricAccent {
        theme.accent(for: info.type)
    }

    private var label: LocalizedStringKey {
        switch info.type {
        case .cpu: "metricCPU"
        case .memory: "metricMemory"
        case .storage: "metricStorage"
        case .network: "metricNetwork"
        case .battery: "metricBattery"
        }
    }

    private var value: String {
        switch info.type {
        case .battery where info.percentage.value == .zero:
            info.summary
        default:
            info.percentage.menuBarDescription
        }
    }

    private var networkInfo: NetworkInfo? {
        info as? NetworkInfo
    }

    private var networkDownload: String {
        networkInfo?.download.menuBarDescription(type: .network) ?? "0 B/s"
    }

    private var networkUpload: String {
        networkInfo?.upload.menuBarDescription(type: .network) ?? "0 B/s"
    }

    // The details of `SystemInfo` arrive as one entry per value. Rows that carry several short
    // values (CPU, network) read better on a single line, while the byte-based ones stay in pairs.
    private var detailLines: [String] {
        let details = info.details
        return switch info.type {
        case .memory, .battery:
            stride(from: 0, to: details.count, by: 2).map { index in
                details[index ..< min(index + 2, details.count)].joined(separator: " · ")
            }
        case .network:
            details.count > 2
                ? [details[0], details.dropFirst().joined(separator: " · ")]
                : details
        default:
            details.isEmpty ? [] : [details.joined(separator: " · ")]
        }
    }

    private var detailPrefix: LocalizedStringKey? {
        info.type == .storage ? "metricUsed" : nil
    }

    private var barValue: Double? {
        guard info.type != .network, info.percentage.value > .zero else { return nil }
        return info.percentage.value
    }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            iconBadge
            Group {
                if isLoading {
                    // Reserve the live layout, but never show synthetic zero readings.
                    metricContent.hidden().accessibilityHidden(true)
                        .overlay(alignment: .leading) {
                            VStack(alignment: .leading, spacing: 4) {
                                metricLabel
                                Text("metricUpdating", bundle: .module)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                        }
                } else {
                    metricContent
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            LineGraphView(values: trend, accent: accent.color, scale: trendScale)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dashboardCardSurface()
    }

    @ViewBuilder private var metricContent: some View {
        if info.type == .network {
            networkContent
        } else {
            standardContent
        }
    }

    private var metricLabel: some View {
        Text(label, bundle: .module)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(theme.ink.opacity(0.72))
            .lineLimit(1)
    }

    private var standardContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            metricLabel
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Text(verbatim: value)
                    .font(.system(size: 23, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.easeInOut(duration: 0.22), value: value)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(minWidth: 76, alignment: .leading)
                detailView
                Spacer(minLength: 0)
            }
            // Battery details can occupy three lines while charging.
            .frame(height: info.type == .battery ? 44 : 28, alignment: .leading)
            // A zero sample must occupy the same space as a nonzero sample.
            BarGraphView(value: barValue ?? 0, accent: accent.color, height: 6)
                .opacity(barValue == nil ? 0 : 1)
        }
        .frame(minHeight: 52, alignment: .leading)
    }

    private var networkContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 7) {
                Text(label, bundle: .module)
                .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.ink.opacity(0.72))
                Text(verbatim: networkInfo?.summary ?? String(localized: "networkUnknown", bundle: .module))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(theme.ink.opacity(0.78))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 2)
                    .background(theme.canvas, in: Capsule())
                Spacer(minLength: 0)
            }
            HStack(spacing: 9) {
                speedReadout(networkDownload, symbol: "arrow.down", color: theme.accent(for: .battery).color, isPrimary: true)
                speedReadout(networkUpload, symbol: "arrow.up", color: theme.accent(for: .network).color, isPrimary: false)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            if let address = info.details.first {
                Text(verbatim: address)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .frame(minHeight: 52, alignment: .leading)
    }

    private func speedReadout(_ value: String, symbol: String, color: Color, isPrimary: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: isPrimary ? 17 : 15, weight: .bold))
                .foregroundStyle(color)
            Text(verbatim: value)
                .font(.system(size: isPrimary ? 18 : 15, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(isPrimary ? theme.ink : theme.ink.opacity(0.9))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var iconBadge: some View {
        RoundedRectangle(cornerRadius: 13, style: .continuous)
            .fill(accent.tint)
            .frame(width: 44, height: 44)
            .overlay {
                Image(systemName: info.icon)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(accent.color)
            }
    }

    @ViewBuilder private var detailView: some View {
        if !detailLines.isEmpty {
            VStack(alignment: .leading, spacing: 1) {
                ForEach(detailLines.enumerated(), id: \.offset) { offset, line in
                    HStack(spacing: 4) {
                        if offset == .zero, let detailPrefix {
                            Text(detailPrefix, bundle: .module)
                                .foregroundStyle(.tertiary)
                        }
                        Text(verbatim: line)
                    }
                }
            }
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
