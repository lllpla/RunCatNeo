/*
 MetricsSettings.swift
 Model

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
import Observation
import SystemInfoKit

@MainActor @Observable
public final class MetricsSettings: Composable {
    private let appStateClient: AppStateClient
    private let userDefaultsRepository: UserDefaultsRepository
    private let logService: LogService
    private let systemMetricsService: SystemMetricsService

    @ObservationIgnored private var task: Task<Void, Never>?

    public var showsMetricsBar: Bool
    public var showingMetricsBarNotesSheet: Bool
    public var metricsBarConfiguration: MetricsBarConfiguration
    public var systemMetricsConfiguration: SystemMetricsConfiguration
    public let customMetricsSettings: CustomMetricsSettings
    public let action: (Action) async -> Void

    public init(
        _ appDependencies: AppDependencies,
        showsMetricsBar: Bool? = nil,
        showingMetricsBarNotesSheet: Bool = false,
        systemMetricsConfiguration: SystemMetricsConfiguration? = nil,
        customMetricsSettings: CustomMetricsSettings? = nil,
        action: @escaping (Action) async -> Void = { _ in }
    ) {
        self.appStateClient = appDependencies.appStateClient
        self.userDefaultsRepository = .init(appDependencies.userDefaultsClient)
        self.logService = .init(appDependencies)
        self.systemMetricsService = .init(appDependencies)
        self.showsMetricsBar = showsMetricsBar ?? userDefaultsRepository.showsMetricsBar
        self.showingMetricsBarNotesSheet = showingMetricsBarNotesSheet
        self.metricsBarConfiguration = userDefaultsRepository.metricsBarConfiguration
        self.systemMetricsConfiguration = systemMetricsConfiguration ?? userDefaultsRepository.systemMetricsConfiguration
        weak var weakSelf: MetricsSettings? = nil
        self.customMetricsSettings = customMetricsSettings ??
            .init(appDependencies, action: { await weakSelf?.send(.customMetricsSettings($0)) })
        self.action = action
        weakSelf = self
    }

    public func reduce(_ action: Action) async {
        switch action {
        case let .viewAppeared(screenName):
            logService.notice(.screenView(name: screenName))
            refreshSystemMetricsConfiguration()
            task?.cancel()
            task = Task.immediate { [weak self, appStateClient] in
                let stream = appStateClient.withLock(\.systemMetricsConfigurationChanges.stream)
                for await _ in stream {
                    self?.refreshSystemMetricsConfiguration()
                }
            }

        case .viewDisappeared:
            task?.cancel()
            task = nil

        case let .showMetricsBarToggleSwitched(isOn):
            if isOn {
                showingMetricsBarNotesSheet = true
            } else {
                setBarVisible(false)
            }

        case .changedMyMindButtonTapped:
            showingMetricsBarNotesSheet = false

        case .showButtonTapped:
            showingMetricsBarNotesSheet = false
            setBarVisible(true)

        case let .monitorSystemMetricsToggleSwitched(type, isOn):
            var configuration = userDefaultsRepository.systemMetricsConfiguration
            switch type {
            case .cpu: configuration.showsCPU = isOn
            case .memory: configuration.monitorsMemory = isOn
            case .storage: configuration.monitorsStorage = isOn
            case .battery: configuration.monitorsBattery = isOn
            case .network: configuration.monitorsNetwork = isOn
            }
            systemMetricsConfiguration = configuration
            userDefaultsRepository.systemMetricsConfiguration = configuration
            systemMetricsService.refreshActivation()
            systemMetricsService.emitConfigurationChange()

        case let .cpuMenuBarStyleSelected(style):
            updateBar { $0.showsCPU = style != nil; if let style { $0.cpuStyle = style } }

        case let .memoryMenuBarStyleSelected(style):
            updateBar { $0.showsMemory = style != nil; if let style { $0.memoryStyle = style } }

        case let .storageMenuBarStyleSelected(style):
            updateBar { $0.showsStorage = style != nil; if let style { $0.storageStyle = style } }

        case let .batteryMenuBarStyleSelected(style):
            updateBar { $0.showsBattery = style != nil; if let style { $0.batteryStyle = style } }

        case let .networkMenuBarVisibilityChanged(isOn):
            updateBar { $0.showsNetwork = isOn }

        case let .customMenuBarVisibilityChanged(id, isOn):
            updateBar {
                if isOn {
                    $0.visibleCustomMetricsSourceIDs.insert(id)
                } else {
                    $0.visibleCustomMetricsSourceIDs.remove(id)
                }
            }

        case .runnerOnlyPresetSelected:
            setBarVisible(false)

        case .cpuAndMemoryPresetSelected:
            showsMetricsBar = true
            userDefaultsRepository.showsMetricsBar = true
            updateBar {
                $0.showsCPU = true
                $0.showsMemory = true
                $0.showsStorage = false
                $0.showsBattery = false
                $0.showsNetwork = false
            }

        case .customMetricsSettings:
            return
        }
    }

    private func setBarVisible(_ isVisible: Bool) {
        showsMetricsBar = isVisible
        userDefaultsRepository.showsMetricsBar = isVisible
        systemMetricsService.refreshActivation()
        systemMetricsService.emitConfigurationChange()
    }

    private func updateBar(_ update: (inout MetricsBarConfiguration) -> Void) {
        var configuration = userDefaultsRepository.metricsBarConfiguration
        update(&configuration)
        metricsBarConfiguration = configuration
        userDefaultsRepository.metricsBarConfiguration = configuration
        systemMetricsService.refreshActivation()
        systemMetricsService.emitConfigurationChange()
    }

    private func refreshSystemMetricsConfiguration() {
        showsMetricsBar = userDefaultsRepository.showsMetricsBar
        metricsBarConfiguration = userDefaultsRepository.metricsBarConfiguration
        systemMetricsConfiguration = userDefaultsRepository.systemMetricsConfiguration
    }

    public enum Action: Sendable {
        case viewAppeared(String)
        case viewDisappeared
        case showMetricsBarToggleSwitched(Bool)
        case changedMyMindButtonTapped
        case showButtonTapped
        case monitorSystemMetricsToggleSwitched(SystemInfoType, Bool)
        case cpuMenuBarStyleSelected(MetricsBarUsageStyle?)
        case memoryMenuBarStyleSelected(MetricsBarUsageStyle?)
        case storageMenuBarStyleSelected(MetricsBarStorageStyle?)
        case batteryMenuBarStyleSelected(MetricsBarBatteryStyle?)
        case networkMenuBarVisibilityChanged(Bool)
        case customMenuBarVisibilityChanged(UUID, Bool)
        case runnerOnlyPresetSelected
        case cpuAndMemoryPresetSelected
        case customMetricsSettings(CustomMetricsSettings.Action)
    }
}
