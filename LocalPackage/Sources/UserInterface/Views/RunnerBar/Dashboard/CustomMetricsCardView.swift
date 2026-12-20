/*
 CustomMetricsCardView.swift
 UserInterface

 Created by Takuto Nakamura on 2026/06/06.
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

// Custom metrics cards share the dashboard with the system metric cards, so they are filled with
// their own accent tint instead of the glass material to keep the two groups visually distinct.
struct CustomMetricsCardView: View {
    @Environment(\.dashboardTheme) private var theme
    var symbolNSImage: NSImage?
    var snapshot: CustomMetricsSnapshot
    var isFailed: Bool
    var displayedDate: Date
    var accent: MetricAccent
    var minimumHeight: CGFloat
    var onSizeChange: (CGSize) -> Void

    init(
        customMetricsBundle: CustomMetricsBundle,
        displayedDate: Date,
        accent: MetricAccent,
        minimumHeight: CGFloat,
        onSizeChange: @escaping (CGSize) -> Void = { _ in }
    ) {
        self.symbolNSImage = customMetricsBundle.symbolNSImage
        self.snapshot = customMetricsBundle.snapshot
        self.isFailed = customMetricsBundle.isFailed
        self.displayedDate = displayedDate
        self.accent = accent
        self.minimumHeight = minimumHeight
        self.onSizeChange = onSizeChange
    }

    private var lastUpdatedDetail: String {
        if isFailed {
            String(localized: "failed", bundle: .module)
        } else {
            Date.AnchoredRelativeFormatStyle(anchor: snapshot.lastUpdatedDate, presentation: .named)
                .format(displayedDate)
        }
    }

    private var featuredMetric: CustomMetric? {
        snapshot.metrics.count == 1 ? snapshot.metrics.first : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if let featuredMetric {
                featuredValue(featuredMetric)
            } else {
                metricRows
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, minHeight: minimumHeight, alignment: .topLeading)
        .background {
            GeometryReader { geometry in
                Color.clear
                    .onAppear { onSizeChange(geometry.size) }
                    .onChange(of: geometry.size) { _, newSize in
                        onSizeChange(newSize)
                    }
            }
        }
        .dashboardCardSurface()
    }

    private var header: some View {
        HStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(accent.tint)
                Group {
                    if let symbolNSImage {
                        Image(nsImage: symbolNSImage)
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 22, height: 22)
                    } else {
                        Image(systemName: snapshot.displaySymbol)
                            .font(.system(size: 18, weight: .semibold))
                    }
                }
                .foregroundStyle(accent.color)
            }
            .frame(width: 40, height: 40)
            Text(verbatim: snapshot.title)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder private var metricRows: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(snapshot.metrics.enumerated(), id: \.offset) { _, metric in
                VStack(alignment: .leading, spacing: 3) {
                    // A value may carry a second, tab-separated column for a reset time.
                    let columns = metric.formattedValue.components(separatedBy: "\t")
                    HStack(spacing: 6) {
                        Text(verbatim: metric.title)
                            .frame(minWidth: 40, alignment: .leading)
                        metric.valueText(columns[0])
                            .fontWeight(.semibold)
                            .monospacedDigit()
                        Spacer(minLength: 3)
                        if columns.count > 1 {
                            metric.valueText(columns[1])
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    graph(metric)
                }
            }
            lastUpdatedLabel
        }
    }

    private func featuredValue(_ metric: CustomMetric) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: metric.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
            metric.valueText(metric.formattedValue)
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            graph(metric)
            Rectangle()
                .fill(theme.border.opacity(0.7))
                .frame(height: 1)
            lastUpdatedLabel
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.accent(for: .cpu).tint, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder private func graph(_ metric: CustomMetric) -> some View {
        if let value = metric.barGraphValue {
            BarGraphView(value: value, accent: accent.color, height: 5)
        } else if let values = metric.lineGraphValues {
            LineGraphView(values: values, accent: accent.color, width: nil)
        }
    }

    private var lastUpdatedLabel: some View {
        Text("lastUpdated:\(lastUpdatedDetail)", bundle: .module)
            .font(.system(size: 10, weight: .medium))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .foregroundStyle(isFailed ? Color.red : Color.secondary)
    }
}
