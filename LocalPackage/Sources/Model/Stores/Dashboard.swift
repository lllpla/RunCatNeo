/*
 Dashboard.swift
 Model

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
import Observation
import SystemInfoKit

@MainActor @Observable
public final class Dashboard: Composable {
    private let appStateClient: AppStateClient
    private let dateClient: DateClient
    private let nsWorkspaceClient: NSWorkspaceClient
    private let logService: LogService
    private let systemMetricsService: SystemMetricsService
    private let userDefaultsRepository: UserDefaultsRepository

    @ObservationIgnored private var task: Task<Void, Never>?

    public private(set) var systemMetricsConfiguration: SystemMetricsConfiguration
    public var appName: String
    public var systemInfoBundle: SystemInfoBundle
    public var cpuRingBuffer: RingBuffer
    public var memoryRingBuffer: RingBuffer
    public var storageRingBuffer: RingBuffer
    public var networkRingBuffer: RingBuffer
    public var topCPUProcesses: [ProcessUsage]
    public var topMemoryProcesses: [ProcessUsage]
    public var customMetricsBundles: [CustomMetricsBundle]
    public var displayedDate: Date
    public let isPreview: Bool
    public let dashboardMenu: DashboardMenu
    public let action: (Action) async -> Void

    public init(
        _ appDependencies: AppDependencies,
        appName: String? = nil,
        systemInfoBundle: SystemInfoBundle = .init(),
        cpuRingBuffer: RingBuffer = .init(),
        memoryRingBuffer: RingBuffer = .init(),
        storageRingBuffer: RingBuffer = .init(),
        networkRingBuffer: RingBuffer = .init(),
        topCPUProcesses: [ProcessUsage] = [],
        topMemoryProcesses: [ProcessUsage] = [],
        customMetricsBundles: [CustomMetricsBundle] = [],
        displayedDate: Date? = nil,
        isPreview: Bool? = nil,
        dashboardMenu: DashboardMenu? = nil,
        action: @escaping (Action) async -> Void =  { _ in }
    ) {
        self.appStateClient = appDependencies.appStateClient
        self.dateClient = appDependencies.dateClient
        self.nsWorkspaceClient = appDependencies.nsWorkspaceClient
        self.logService = .init(appDependencies)
        self.systemMetricsService = .init(appDependencies)
        self.userDefaultsRepository = .init(appDependencies.userDefaultsClient)
        self.systemMetricsConfiguration = userDefaultsRepository.systemMetricsConfiguration
        self.appName = appName ?? appStateClient.withLock(\.name)
        self.systemInfoBundle = systemInfoBundle
        self.cpuRingBuffer = cpuRingBuffer
        self.memoryRingBuffer = memoryRingBuffer
        self.storageRingBuffer = storageRingBuffer
        self.networkRingBuffer = networkRingBuffer
        self.topCPUProcesses = topCPUProcesses
        self.topMemoryProcesses = topMemoryProcesses
        self.customMetricsBundles = customMetricsBundles
        self.displayedDate = displayedDate ?? dateClient.now()
        self.isPreview = isPreview ?? ProcessInfo.isPreview
        weak var weakSelf: Dashboard?
        self.dashboardMenu = dashboardMenu ??
            .init(appDependencies, appName: appName, isPreview: isPreview, action: { await weakSelf?.send(.dashboardMenu($0)) })
        self.action = action
        weakSelf = self
    }

    public func reduce(_ action: Action) async {
        switch action {
        case let .viewAppeared(screenName):
            logService.notice(.screenView(name: screenName))
            if !isPreview { systemMetricsService.setDashboardVisible(true) }
            systemMetricsConfiguration = userDefaultsRepository.systemMetricsConfiguration
            displayedDate = dateClient.now()
            if var metrics = appStateClient.withLock(\.metrics.latestValue) {
                // The preceding panel session may still be cached in AppState.
                if !isPreview { metrics.systemInfoBundle = systemMetricsService.currentSystemInfoBundle }
                updateMetrics(metrics)
            }
            task?.cancel()
            let sampler = isPreview ? nil : ProcessUsageSampler()
            task = Task.immediate { [weak self, appStateClient, nsWorkspaceClient] in
                await withTaskGroup { group in
                    if let sampler {
                        group.addTask { [weak self] in
                            while !Task.isCancelled {
                                let result = sampler.sample()
                                await self?.updateProcesses(result)
                                do {
                                    try await Task.sleep(for: .seconds(2), clock: .suspending)
                                } catch { return }
                            }
                        }
                        group.addTask {
                            let notifications = nsWorkspaceClient.publisher(NSWorkspace.willSleepNotification)
                            for await _ in notifications.values {
                                sampler.reset()
                            }
                        }
                    }
                    group.addImmediateTask {
                        let stream = appStateClient.withLock(\.metrics.stream)
                        for await value in stream {
                            self?.updateMetrics(value)
                        }
                    }
                }
            }

        case .viewDisappeared:
            task?.cancel()
            task = nil
            topCPUProcesses = []
            topMemoryProcesses = []
            customMetricsBundles = []
            systemInfoBundle = .init()
            if !isPreview { systemMetricsService.setDashboardVisible(false) }

        case .dashboardMenu:
            return
        }
    }

    private func updateProcesses(_ result: (cpu: [ProcessUsage], memory: [ProcessUsage])) {
        guard !Task.isCancelled else { return }
        topCPUProcesses = result.cpu
        topMemoryProcesses = result.memory
    }

    private func updateMetrics(_ metrics: Metrics) {
        guard !Task.isCancelled else { return }
        var visibleInfo = metrics.systemInfoBundle
        let configuration = userDefaultsRepository.systemMetricsConfiguration
        if systemMetricsConfiguration != configuration { systemMetricsConfiguration = configuration }
        if !configuration.showsCPU { visibleInfo.cpuInfo = nil }
        if !configuration.monitorsMemory { visibleInfo.memoryInfo = nil }
        if !configuration.monitorsStorage { visibleInfo.storageInfo = nil }
        if !configuration.monitorsBattery { visibleInfo.batteryInfo = nil }
        if !configuration.monitorsNetwork { visibleInfo.networkInfo = nil }
        systemInfoBundle = visibleInfo
        cpuRingBuffer = metrics.cpuRingBuffer
        memoryRingBuffer = metrics.memoryRingBuffer
        storageRingBuffer = metrics.storageRingBuffer
        networkRingBuffer = metrics.networkRingBuffer
        customMetricsBundles = metrics.customMetricsBundles
    }

    public enum Action: Sendable {
        case viewAppeared(String)
        case viewDisappeared
        case dashboardMenu(DashboardMenu.Action)
    }
}
