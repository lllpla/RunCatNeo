/*
 SystemMetricsService.swift
 Model

 Created by Takuto Nakamura on 2026/05/07.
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
import SystemInfoKit

struct SystemMetricsService {
    private let appStateClient: AppStateClient
    private let systemInfoObserverClient: SystemInfoObserverClient
    private let userDefaultsRepository: UserDefaultsRepository

    var currentSystemInfoBundle: SystemInfoBundle {
        systemInfoObserverClient.currentSystemInfo()
    }

    init(_ appDependencies: AppDependencies) {
        self.appStateClient = appDependencies.appStateClient
        self.systemInfoObserverClient = appDependencies.systemInfoObserverClient
        self.userDefaultsRepository = .init(appDependencies.userDefaultsClient)
    }

    func stopMonitoring() {
        systemInfoObserverClient.stopMonitoring()
    }

    func startMonitoring() {
        refreshActivation()
        systemInfoObserverClient.startMonitoring(Double(userDefaultsRepository.updateInterval.seconds))
    }

    func setDashboardVisible(_ isVisible: Bool) {
        let changed = appStateClient.withLock { state in
            guard state.isDashboardVisible != isVisible else { return false }
            state.isDashboardVisible = isVisible
            return true
        }
        if changed {
            refreshActivation()
        }
    }

    func refreshActivation() {
        let dashboard = appStateClient.withLock(\.isDashboardVisible)
        let configuration = userDefaultsRepository.systemMetricsConfiguration
        let barVisible = userDefaultsRepository.showsMetricsBar
        let bar = userDefaultsRepository.metricsBarConfiguration
        // CPU drives the runner and load alerts even when neither surface needs metrics.
        systemInfoObserverClient.toggleActivation([
            .cpu: true,
            .memory: (dashboard && configuration.monitorsMemory) || (barVisible && bar.showsMemory),
            .storage: (dashboard && configuration.monitorsStorage) || (barVisible && bar.showsStorage),
            .battery: (dashboard && configuration.monitorsBattery) || (barVisible && bar.showsBattery),
            .network: (dashboard && configuration.monitorsNetwork) || (barVisible && bar.showsNetwork),
        ])
    }

    func updateMetrics(from systemInfoBundle: SystemInfoBundle) {
        appStateClient.send(\.metrics, default: .init()) { metrics in
            metrics.systemInfoBundle = systemInfoBundle
            if systemInfoBundle.sampledMetrics?.contains(.cpu) != false,
               let value = systemInfoBundle.cpuInfo?.percentage.value {
                metrics.cpuRingBuffer.append(value)
            }
            if systemInfoBundle.sampledMetrics?.contains(.memory) != false,
               let value = systemInfoBundle.memoryInfo?.percentage.value {
                metrics.memoryRingBuffer.append(value)
            }
            if systemInfoBundle.sampledMetrics?.contains(.storage) != false,
               let value = systemInfoBundle.storageInfo?.percentage.value {
                metrics.storageRingBuffer.append(value)
            }
            if systemInfoBundle.sampledMetrics?.contains(.network) != false,
               let networkInfo = systemInfoBundle.networkInfo {
                metrics.networkRingBuffer.append(networkInfo.upload.byteCount + networkInfo.download.byteCount)
            }
        }
    }

    func emitConfigurationChange() {
        appStateClient.send(\.systemMetricsConfigurationChanges, ())
    }
}
