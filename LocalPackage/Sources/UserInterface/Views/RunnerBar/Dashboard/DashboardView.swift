/*
 DashboardView.swift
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

import AppKit
import DataSource
import Model
import SwiftUI

struct DashboardView: View {
    @Environment(\.appDependencies) private var appDependencies
    @AppStorage(DashboardTheme.storageKey) private var theme: DashboardTheme = .original
    @StateObject var store: Dashboard
    @State private var pinnedWindow: NSWindow?
    @State private var layoutCache = CustomMetricsCardLayoutCache()
    @State private var dashboardContentHeight: CGFloat?

    private var isPinned: Bool {
        pinnedWindow != nil
    }

    var body: some View {
        ScrollView(.vertical) {
            VStack(spacing: 8) {
                header
                SystemInfoStackView(
                    systemInfoBundle: store.systemInfoBundle,
                    configuration: store.systemMetricsConfiguration,
                    trend: trend,
                    topCPUProcesses: store.topCPUProcesses,
                    topMemoryProcesses: store.topMemoryProcesses,
                    isPreview: store.isPreview
                )
                VStack(spacing: 8) {
                    ForEach(Array(customMetricsRows.enumerated()), id: \.offset) { rowIndex, row in
                        HStack(alignment: .top, spacing: 8) {
                            ForEach(Array(row.enumerated()), id: \.element.id) { column, customMetricsBundle in
                                CustomMetricsCardView(
                                    customMetricsBundle: customMetricsBundle,
                                    displayedDate: store.displayedDate,
                                    accent: theme.accent(index: rowIndex * 2 + column),
                                    minimumHeight: layoutCache.resolvedHeight(
                                        minimum: row.count == 2 ? 172 : 158,
                                        for: customMetricsBundle.id
                                    ),
                                    onSizeChange: { size in
                                        layoutCache.recordSize(size, for: customMetricsBundle.id)
                                    }
                                )
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(width: 440)
            .onGeometryChange(for: CGFloat.self) { geometry in
                geometry.size.height
            } action: { height in
                dashboardContentHeight = height
            }
        }
        .frame(width: 440, height: dashboardViewportHeight)
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .dashboardPopoverSurface()
        .environment(\.dashboardTheme, theme)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { notification in
            guard let pinnedWindow, notification.object as? NSWindow === pinnedWindow else { return }
            pinnedWindow.orderFrontRegardless()
        }
        .task {
            await store.send(.viewAppeared(String(describing: Self.self)))
        }
        .onDisappear {
            Task {
                await store.send(.viewDisappeared)
            }
        }
    }

    private var trend: MetricTrend {
        MetricTrend(
            cpuRingBuffer: store.cpuRingBuffer,
            memoryRingBuffer: store.memoryRingBuffer,
            storageRingBuffer: store.storageRingBuffer,
            networkRingBuffer: store.networkRingBuffer,
            isPreview: store.isPreview
        )
    }

    private var dashboardViewportHeight: CGFloat {
        let availableHeight = NSScreen.main?.visibleFrame.height ?? 784
        let maximumHeight = min(760, max(360, availableHeight - 24))
        return min(dashboardContentHeight ?? maximumHeight, maximumHeight)
    }

    private var customMetricsRows: [[CustomMetricsBundle]] {
        let bundles = store.customMetricsBundles
        return stride(from: 0, to: bundles.count, by: 2).map { start in
            Array(bundles[start ..< min(start + 2, bundles.count)])
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: store.appName)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                Text("tagline", bundle: .module)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            CatTrailDecoration()
                .frame(maxWidth: .infinity)
                .frame(height: 44)
            pinButton
            MenuView(store: store.dashboardMenu)
        }
        .padding(.horizontal, 4)
    }

    private var pinButton: some View {
        Button {
            togglePin()
        } label: {
            Label {
                Text("pinDashboard", bundle: .module)
            } icon: {
                Image(systemName: isPinned ? "pin.fill" : "pin")
            }
            .labelStyle(.iconOnly)
            .frame(width: 34, height: 34)
            .background(theme.card, in: Circle())
            .overlay {
                Circle().stroke(theme.border, lineWidth: 0.8)
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(isPinned ? theme.highlight : theme.ink.opacity(0.48))
        .help(Text("pinDashboard", bundle: .module))
    }

    // SwiftUI does not hand out the window owned by MenuBarExtra, but the dashboard is the key
    // window while the user is clicking in it.
    private func togglePin() {
        if let pinnedWindow {
            pinnedWindow.hidesOnDeactivate = true
            pinnedWindow.isReleasedWhenClosed = true
            self.pinnedWindow = nil
            return
        }
        guard let window = NSApp.keyWindow else { return }
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        pinnedWindow = window
    }
}

extension Dashboard: ObservableObject {}

private struct CatTrailDecoration: View {
    @Environment(\.dashboardTheme) private var theme
    private let pawPositions: [(CGFloat, CGFloat, Double)] = [
        (0.16, 0.58, -18),
        (0.42, 0.30, 12),
        (0.68, 0.66, -12),
        (0.91, 0.36, 18),
    ]

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Path { path in
                    path.move(to: CGPoint(x: 0, y: geometry.size.height * 0.68))
                    path.addCurve(
                        to: CGPoint(x: geometry.size.width, y: geometry.size.height * 0.48),
                        control1: CGPoint(x: geometry.size.width * 0.34, y: geometry.size.height * 0.05),
                        control2: CGPoint(x: geometry.size.width * 0.67, y: geometry.size.height * 1.02)
                    )
                }
                .stroke(
                    theme.highlight.opacity(0.42),
                    style: StrokeStyle(lineWidth: 2, lineCap: .round)
                )

                ForEach(Array(pawPositions.enumerated()), id: \.offset) { _, position in
                    Image(systemName: "pawprint.fill")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(theme.highlight.opacity(0.82))
                        .rotationEffect(.degrees(position.2))
                        .position(
                            x: geometry.size.width * position.0,
                            y: geometry.size.height * position.1
                        )
                }
            }
        }
        .accessibilityHidden(true)
    }
}
