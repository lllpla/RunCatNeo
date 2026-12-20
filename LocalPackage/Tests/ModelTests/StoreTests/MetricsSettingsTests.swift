import AllocatedUnfairLock
import Foundation
import SystemInfoKit
import Testing

@testable import DataSource
@testable import Model

struct MetricsSettingsTests {
    @MainActor @Test
    func send_viewAppeared_refreshes_configuration_when_change_event_is_emitted() async throws {
        let appState = AllocatedUnfairLock<AppState>(initialState: .init())
        let storage = UserDefaultsClient.storage()
        let sut = MetricsSettings(.testDependencies(
            appStateClient: .testDependency(appState),
            userDefaultsClient: storage.client
        ))
        await sut.send(.viewAppeared("MetricsSettingsTests"))
        #expect(sut.systemMetricsConfiguration == .default)
        let updatedConfiguration = SystemMetricsConfiguration(
            monitorsMemory: false,
            monitorsStorage: false,
            monitorsBattery: false,
            monitorsNetwork: false
        )
        let encodedConfiguration = try JSONEncoder().encode(updatedConfiguration)
        storage.lock.withLock { $0[.systemMetricsConfiguration] = encodedConfiguration }
        appState.withLock { $0.systemMetricsConfigurationChanges.send() }
        await waitUntil { sut.systemMetricsConfiguration == updatedConfiguration }
        #expect(sut.systemMetricsConfiguration == updatedConfiguration)
        await sut.send(.viewDisappeared)
    }

    @MainActor @Test
    func send_viewAppeared_preserves_monitoring_changes_made_while_hidden() async {
        let storage = UserDefaultsClient.storage()
        let repository = UserDefaultsRepository(storage.client)
        var configuration = SystemMetricsConfiguration.default
        configuration.monitorsMemory = false
        configuration.monitorsStorage = false
        repository.systemMetricsConfiguration = configuration
        let sut = MetricsSettings(.testDependencies(
            appStateClient: .testDependency(.init(initialState: .init())),
            userDefaultsClient: storage.client
        ))
        await sut.send(.viewAppeared("MetricsSettingsTests"))
        await sut.send(.viewDisappeared)
        configuration.monitorsMemory = true
        repository.systemMetricsConfiguration = configuration
        await sut.send(.viewAppeared("MetricsSettingsTests"))
        #expect(sut.systemMetricsConfiguration == configuration)
        await sut.send(.monitorSystemMetricsToggleSwitched(.network, false))
        configuration.monitorsNetwork = false
        #expect(repository.systemMetricsConfiguration == configuration)
        await sut.send(.viewDisappeared)
    }

    @MainActor @Test
    func send_viewDisappeared_stops_observing_configuration_changes() async throws {
        let appState = AllocatedUnfairLock<AppState>(initialState: .init())
        let storage = UserDefaultsClient.storage()
        let sut = MetricsSettings(.testDependencies(
            appStateClient: .testDependency(appState),
            userDefaultsClient: storage.client
        ))
        await sut.send(.viewAppeared("MetricsSettingsTests"))
        await sut.send(.viewDisappeared)
        let updatedConfiguration = SystemMetricsConfiguration(
            monitorsMemory: false,
            monitorsStorage: false,
            monitorsBattery: false,
            monitorsNetwork: false
        )
        let encodedConfiguration = try JSONEncoder().encode(updatedConfiguration)
        storage.lock.withLock { $0[.systemMetricsConfiguration] = encodedConfiguration }
        appState.withLock { $0.systemMetricsConfigurationChanges.send() }
        try? await Task.sleep(for: .milliseconds(50))
        #expect(sut.systemMetricsConfiguration == .default)
    }

    @MainActor @Test
    func send_showMetricsBarToggleSwitched_on_shows_notes_sheet_without_persisting() async {
        let setCallStack = AllocatedUnfairLock<[String]>(initialState: [])
        let sut = MetricsSettings(.testDependencies(
            userDefaultsClient: testDependency(of: UserDefaultsClient.self) {
                $0.set = { value, key in
                    let entry = "set: \(key) = \(value ?? "nil")"
                    setCallStack.withLock { $0.append(entry) }
                }
            }
        ))
        await sut.send(.showMetricsBarToggleSwitched(true))
        #expect(sut.showingMetricsBarNotesSheet)
        #expect(!sut.showsMetricsBar)
        #expect(setCallStack.withLock(\.self).isEmpty)
    }

    @MainActor @Test
    func send_showMetricsBarToggleSwitched_off_persists_flag() async {
        let setCallStack = AllocatedUnfairLock<[String]>(initialState: [])
        let sut = MetricsSettings(.testDependencies(
            userDefaultsClient: testDependency(of: UserDefaultsClient.self) {
                $0.set = { value, key in
                    let entry = "set: \(key) = \(value ?? "nil")"
                    setCallStack.withLock { $0.append(entry) }
                }
            }
        ), showsMetricsBar: true)
        await sut.send(.showMetricsBarToggleSwitched(false))
        #expect(!sut.showingMetricsBarNotesSheet)
        #expect(!sut.showsMetricsBar)
        #expect(setCallStack.withLock(\.self) == ["set: SHOWS_METRICS_BAR = false"])
    }

    @MainActor @Test
    func send_changedMyMindButtonTapped_dismisses_sheet_without_enabling() async {
        let setCallStack = AllocatedUnfairLock<[String]>(initialState: [])
        let sut = MetricsSettings(.testDependencies(
            userDefaultsClient: testDependency(of: UserDefaultsClient.self) {
                $0.set = { value, key in
                    let entry = "set: \(key) = \(value ?? "nil")"
                    setCallStack.withLock { $0.append(entry) }
                }
            }
        ), showingMetricsBarNotesSheet: true)
        await sut.send(.changedMyMindButtonTapped)
        #expect(!sut.showingMetricsBarNotesSheet)
        #expect(!sut.showsMetricsBar)
        #expect(setCallStack.withLock(\.self).isEmpty)
    }

    @MainActor @Test
    func send_showButtonTapped_enables_metrics_bar_and_persists_flag() async {
        let setCallStack = AllocatedUnfairLock<[String]>(initialState: [])
        let sut = MetricsSettings(.testDependencies(
            userDefaultsClient: testDependency(of: UserDefaultsClient.self) {
                $0.set = { value, key in
                    let entry = "set: \(key) = \(value ?? "nil")"
                    setCallStack.withLock { $0.append(entry) }
                }
            }
        ), showingMetricsBarNotesSheet: true)
        await sut.send(.showButtonTapped)
        #expect(!sut.showingMetricsBarNotesSheet)
        #expect(sut.showsMetricsBar)
        #expect(setCallStack.withLock(\.self) == ["set: SHOWS_METRICS_BAR = true"])
    }

    @MainActor @Test
    func send_monitorSystemMetricsToggleSwitched_persists_configurations_and_notifies() async throws {
        let appState = AllocatedUnfairLock<AppState>(initialState: .init())
        let activationRequests = AllocatedUnfairLock<[SystemInfoType: Bool]?>(initialState: nil)
        let storage = UserDefaultsClient.storage()
        let initialBarConfiguration = MetricsBarConfiguration(
            showsCPU: true,
            showsMemory: true,
            showsStorage: false,
            showsBattery: false,
            showsNetwork: false,
            visibleCustomMetricsSourceIDs: []
        )
        let encodedBarConfiguration = try JSONEncoder().encode(initialBarConfiguration)
        storage.lock.withLock { $0[.metricsBarConfiguration] = encodedBarConfiguration }
        let sut = MetricsSettings(.testDependencies(
            appStateClient: .testDependency(appState),
            systemInfoObserverClient: testDependency(of: SystemInfoObserverClient.self) {
                $0.toggleActivation = { requests in
                    activationRequests.withLock { $0 = requests }
                }
            },
            userDefaultsClient: storage.client
        ))
        await sut.send(.monitorSystemMetricsToggleSwitched(.memory, false))
        #expect(!sut.systemMetricsConfiguration.monitorsMemory)
        let storedConfigurationData = storage.lock.withLock { $0[.systemMetricsConfiguration] }
        let storedConfiguration = try JSONDecoder().decode(
            SystemMetricsConfiguration.self,
            from: try #require(storedConfigurationData)
        )
        #expect(!storedConfiguration.monitorsMemory)
        let storedBarConfigurationData = storage.lock.withLock { $0[.metricsBarConfiguration] }
        let storedBarConfiguration = try JSONDecoder().decode(
            MetricsBarConfiguration.self,
            from: try #require(storedBarConfigurationData)
        )
        #expect(storedBarConfiguration.showsMemory)
        #expect(activationRequests.withLock(\.self) == [.cpu: true, .memory: false, .storage: false, .battery: false, .network: false])
        #expect(appState.withLock(\.systemMetricsConfigurationChanges.latestValue) != nil)
    }

    @MainActor @Test
    func hiding_cpu_on_dashboard_preserves_menu_bar_configuration_and_sampling() async throws {
        let storage = UserDefaultsClient.storage(initialMetricsBarConfiguration: .default, showsMetricsBar: true)
        let requests = AllocatedUnfairLock<[SystemInfoType: Bool]?>(initialState: nil)
        let sut = MetricsSettings(.testDependencies(
            systemInfoObserverClient: testDependency(of: SystemInfoObserverClient.self) {
                $0.toggleActivation = { request in requests.withLock { $0 = request } }
            },
            userDefaultsClient: storage.client
        ))
        await sut.send(.monitorSystemMetricsToggleSwitched(.cpu, false))
        #expect(!sut.systemMetricsConfiguration.showsCPU)
        #expect(sut.metricsBarConfiguration.showsCPU)
        #expect(requests.withLock { $0?[.cpu] } == true)
        let data = try #require(storage.lock.withLock { $0[.systemMetricsConfiguration] })
        #expect(try !JSONDecoder().decode(SystemMetricsConfiguration.self, from: data).showsCPU)
    }

    @MainActor @Test
    func changing_bar_style_keeps_dashboard_preference_independent() async {
        let storage = UserDefaultsClient.storage(initialMetricsBarConfiguration: .default, showsMetricsBar: true)
        let requests = AllocatedUnfairLock<[SystemInfoType: Bool]?>(initialState: nil)
        let sut = MetricsSettings(.testDependencies(
            systemInfoObserverClient: testDependency(of: SystemInfoObserverClient.self) {
                $0.toggleActivation = { request in requests.withLock { $0 = request } }
            },
            userDefaultsClient: storage.client
        ))
        await sut.send(.monitorSystemMetricsToggleSwitched(.memory, false))
        await sut.send(.memoryMenuBarStyleSelected(.linearGauge))
        #expect(!sut.systemMetricsConfiguration.monitorsMemory)
        #expect(sut.metricsBarConfiguration.showsMemory)
        #expect(requests.withLock { $0?[.memory] } == true)
        #expect(storage.currentMetricsBarConfiguration()?.memoryStyle == .linearGauge)
        await sut.send(.memoryMenuBarStyleSelected(nil))
        #expect(!sut.metricsBarConfiguration.showsMemory)
        #expect(requests.withLock { $0?[.memory] } == false)
        #expect(sut.metricsBarConfiguration.memoryStyle == .linearGauge)
    }

    @MainActor @Test
    func presets_keep_dashboard_styles_and_custom_source_preferences() async {
        var initial = MetricsBarConfiguration.default
        initial.memoryStyle = .linearGauge
        initial.showsBattery = true
        let source = UUID()
        initial.visibleCustomMetricsSourceIDs.insert(source)
        let storage = UserDefaultsClient.storage(initialMetricsBarConfiguration: initial, showsMetricsBar: true)
        let sut = MetricsSettings(.testDependencies(userDefaultsClient: storage.client))
        let originalDashboard = sut.systemMetricsConfiguration
        await sut.send(.runnerOnlyPresetSelected)
        #expect(!sut.showsMetricsBar)
        #expect(sut.metricsBarConfiguration == initial)
        await sut.send(.cpuAndMemoryPresetSelected)
        #expect(sut.showsMetricsBar)
        #expect(sut.metricsBarConfiguration.showsCPU && sut.metricsBarConfiguration.showsMemory)
        #expect(!sut.metricsBarConfiguration.showsBattery)
        #expect(sut.metricsBarConfiguration.memoryStyle == .linearGauge)
        #expect(sut.metricsBarConfiguration.visibleCustomMetricsSourceIDs == [source])
        #expect(sut.systemMetricsConfiguration == originalDashboard)
    }
}
