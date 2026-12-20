/*
 MetricsSettingsView.swift
 UserInterface

 Created by Takuto Nakamura on 2026/05/23.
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
import Foundation
import Model
import SwiftUI
import SystemInfoKit

struct MetricsSettingsView: View {
    @StateObject var store: MetricsSettings

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding<Bool>(
                    get: { store.showsMetricsBar },
                    asyncSet: { await store.send(.showMetricsBarToggleSwitched($0)) }
                )) {
                    Text("showMetricsBar", bundle: .module)
                }
                .sheet(isPresented: $store.showingMetricsBarNotesSheet) {
                    MetricsBarNotesView(store: store)
                }

                HStack {
                    Button {
                        Task { await store.send(.runnerOnlyPresetSelected) }
                    } label: {
                        Text("metricsPresetRunnerOnly", bundle: .module)
                    }
                    Button {
                        Task { await store.send(.cpuAndMemoryPresetSelected) }
                    } label: {
                        Text("metricsPresetCPUAndMemory", bundle: .module)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("metricsMenuBarPreview", bundle: .module)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            Image(.runcat)
                                .renderingMode(.template)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 20, height: 16)
                            if store.showsMetricsBar {
                                MetricsBarLabel(
                                    configuration: store.metricsBarConfiguration,
                                    systemInfoBundle: Self.sampleSystemInfo,
                                    customMetricsBundles: sampleCustomMetrics,
                                    isPreview: true
                                )
                            }
                        }
                        .frame(minHeight: 22)
                        .padding(.horizontal, 8)
                    }
                    .scrollIndicators(.hidden)
                    .padding(.vertical, 3)
                    .background(.quaternary, in: .rect(cornerRadius: 7))
                    .accessibilityHidden(true)
                }
            } header: {
                Text("metricsBar", bundle: .module)
            }

            Section {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 9) {
                    GridRow {
                        Text("systemMetrics", bundle: .module)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("metricsDashboardColumn", bundle: .module)
                            .frame(width: 86)
                        Text("metricsMenuBarColumn", bundle: .module)
                            .frame(width: 144)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                    metricRow("cpuUsage", type: .cpu, inDashboard: { store.systemMetricsConfiguration.showsCPU }) {
                        stylePicker("cpuUsage", styles: MetricsBarUsageStyle.allCases,
                            selection: { store.metricsBarConfiguration.showsCPU ? store.metricsBarConfiguration.cpuStyle : nil },
                            label: \.label, action: MetricsSettings.Action.cpuMenuBarStyleSelected)
                    }
                    metricRow("memoryUsage", type: .memory, inDashboard: { store.systemMetricsConfiguration.monitorsMemory }) {
                        stylePicker("memoryUsage", styles: MetricsBarUsageStyle.allCases,
                            selection: { store.metricsBarConfiguration.showsMemory ? store.metricsBarConfiguration.memoryStyle : nil },
                            label: \.label, action: MetricsSettings.Action.memoryMenuBarStyleSelected)
                    }
                    metricRow("storageCapacity", type: .storage, inDashboard: { store.systemMetricsConfiguration.monitorsStorage }) {
                        stylePicker("storageCapacity", styles: MetricsBarStorageStyle.allCases,
                            selection: { store.metricsBarConfiguration.showsStorage ? store.metricsBarConfiguration.storageStyle : nil },
                            label: \.label, action: MetricsSettings.Action.storageMenuBarStyleSelected)
                    }
                    metricRow("batteryStatus", type: .battery, inDashboard: { store.systemMetricsConfiguration.monitorsBattery }) {
                        stylePicker("batteryStatus", styles: MetricsBarBatteryStyle.allCases,
                            selection: { store.metricsBarConfiguration.showsBattery ? store.metricsBarConfiguration.batteryStyle : nil },
                            label: \.label, action: MetricsSettings.Action.batteryMenuBarStyleSelected)
                    }
                    metricRow("showNetworkConnectivity", type: .network, inDashboard: { store.systemMetricsConfiguration.monitorsNetwork }) {
                        Picker(selection: Binding<Bool>(
                            get: { store.metricsBarConfiguration.showsNetwork },
                            asyncSet: { await store.send(.networkMenuBarVisibilityChanged($0)) }
                        )) {
                            Text("hidden", bundle: .module).tag(false)
                            Text("metricsVisible", bundle: .module).tag(true)
                        } label: {
                            Text("showNetworkConnectivity", bundle: .module)
                        }
                        .labelsHidden()
                    }
                }
                .padding(.vertical, 4)
            }

            if !store.customMetricsSettings.customMetricsSources.isEmpty {
                Section {
                    ForEach(store.customMetricsSettings.customMetricsSources) { source in
                        Toggle(isOn: Binding<Bool>(
                            get: { store.metricsBarConfiguration.showsCustomMetrics(of: source.id) },
                            asyncSet: { await store.send(.customMenuBarVisibilityChanged(source.id, $0)) }
                        )) {
                            Text(source.displayName)
                        }
                    }
                } header: {
                    Text("metricsCustomMenuBar", bundle: .module)
                }
            }
            CustomMetricsSettingsSectionView(store: store.customMetricsSettings)
        }
        .formStyle(.grouped)
        .frame(width: 500)
        .task {
            await store.send(.viewAppeared(String(describing: Self.self)))
        }
        .onDisappear {
            Task { await store.send(.viewDisappeared) }
        }
    }

    private func metricRow<Control: View>(
        _ title: LocalizedStringKey,
        type: SystemInfoType,
        inDashboard: @escaping () -> Bool,
        @ViewBuilder control: () -> Control
    ) -> some View {
        GridRow {
            Text(title, bundle: .module)
            Toggle(isOn: Binding<Bool>(
                get: inDashboard,
                asyncSet: { await store.send(.monitorSystemMetricsToggleSwitched(type, $0)) }
            )) {
                Text(title, bundle: .module)
            }
            .labelsHidden()
            .toggleStyle(.checkbox)
            .frame(width: 86)
            control().frame(width: 144)
        }
    }

    private func stylePicker<Style: Identifiable & Hashable & Sendable>(
        _ title: LocalizedStringKey,
        styles: [Style],
        selection: @escaping () -> Style?,
        label: @escaping (Style) -> String,
        action: @escaping (Style?) -> MetricsSettings.Action
    ) -> some View {
        Picker(selection: Binding<Style?>(
            get: selection,
            asyncSet: { await store.send(action($0)) }
        )) {
            Text("hidden", bundle: .module).tag(Style?.none)
            Divider()
            ForEach(styles) { style in
                Text(verbatim: label(style)).tag(Style?.some(style))
            }
        } label: {
            Text(title, bundle: .module)
        }
        .labelsHidden()
    }

    // Preview reuses the real renderer with fixture values; it never starts a sampler.
    private static let sampleSystemInfo: SystemInfoBundle = {
        var bundle = SystemInfoBundle()
        bundle.cpuInfo = CPUInfo(percentage: .init(rawValue: 0.28), system: .zero, user: .zero, idle: .zero)
        bundle.memoryInfo = MemoryInfo(percentage: .init(rawValue: 0.62), pressure: .zero, app: .zero, wired: .zero, compressed: .zero)
        bundle.storageInfo = StorageInfo(
            percentage: .init(rawValue: 0.48),
            total: .init(byteCount: 500_000_000_000),
            available: .init(byteCount: 260_000_000_000),
            used: .init(byteCount: 240_000_000_000)
        )
        bundle.batteryInfo = .zero
        bundle.networkInfo = .zero
        return bundle
    }()

    private var sampleCustomMetrics: [CustomMetricsBundle] {
        store.customMetricsSettings.customMetricsSources.map {
            CustomMetricsBundle(
                id: $0.id,
                snapshot: .init(title: $0.displayName, symbol: $0.symbol, metricsBarValue: "42", lastUpdatedDate: .distantPast)
            )
        }
    }
}

extension MetricsSettings: ObservableObject {}
