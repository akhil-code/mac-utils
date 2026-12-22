import CoreAudio
import Foundation
import ServiceManagement
import Testing
@testable import MacPowerUtils

@MainActor
struct DockModelTests {
    @Test func startsWithSystemValue() {
        #expect(DockModel(service: FakeDock(enabled: true)).isAutoHideEnabled)
        #expect(!DockModel(service: FakeDock(enabled: false)).isAutoHideEnabled)
    }

    @Test func togglesBothWays() {
        let dock = FakeDock(enabled: false)
        let model = DockModel(service: dock)
        model.setAutoHide(true)
        #expect(dock.isAutoHideEnabled && model.isAutoHideEnabled)
        model.setAutoHide(false)
        #expect(!dock.isAutoHideEnabled && !model.isAutoHideEnabled)
    }

    @Test func refreshPicksUpOutsideChange() {
        let dock = FakeDock(enabled: false)
        let model = DockModel(service: dock)
        dock.isAutoHideEnabled = true
        model.refresh()
        #expect(model.isAutoHideEnabled)
    }

    @Test func doesNothingWhenUnavailable() {
        let dock = FakeDock(enabled: false, isAvailable: false)
        let model = DockModel(service: dock)
        model.setAutoHide(true)
        #expect(!dock.isAutoHideEnabled && !model.isAutoHideEnabled)
    }
}

@MainActor
struct AwakeModelTests {
    @Test func startsOffAndTogglesBothWays() {
        let awake = FakeAwake()
        let model = AwakeModel(service: awake)
        #expect(!model.isEnabled)
        model.setEnabled(true)
        #expect(awake.isKeepingAwake && model.isEnabled)
        model.setEnabled(false)
        #expect(!awake.isKeepingAwake && !model.isEnabled)
    }

    @Test func failureLeavesSwitchOffAndReportsThenClears() {
        let awake = FakeAwake()
        let model = AwakeModel(service: awake)
        awake.failure = PowerAssertionError(status: -50)
        model.setEnabled(true)
        #expect(!model.isEnabled)
        #expect(model.errorMessage?.contains("-50") == true)
        awake.failure = nil
        model.setEnabled(true)
        #expect(model.isEnabled && model.errorMessage == nil)
    }

    @Test func limitsMatchTheirTitles() {
        #expect(AwakeLimit.allCases.map(\.title) == ["1 hour", "3 hours", "6 hours", "Always"])
        #expect(AwakeLimit.allCases.map(\.seconds) == [3600, 10800, 21600, nil])
    }

    @Test func switchesOffWhenTheLimitEnds() async throws {
        let awake = FakeAwake()
        let model = AwakeModel(service: awake, sleep: { _ in })
        model.setLimit(.oneHour)
        #expect(!model.isEnabled && model.endDate == nil)
        model.setEnabled(true)
        #expect(model.isEnabled && model.endDate != nil)
        for _ in 0..<100 where model.isEnabled { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!awake.isKeepingAwake && !model.isEnabled && model.endDate == nil)
    }

    @Test func alwaysHasNoEnd() async throws {
        let model = AwakeModel(service: FakeAwake(), sleep: { _ in })
        model.setEnabled(true)
        try await Task.sleep(for: .milliseconds(50))
        #expect(model.isEnabled && model.endDate == nil)
    }

    @Test func changingTheLimitCancelsTheOldOne() async throws {
        // Only the 1 hour limit ends (soon); the others wait until cancelled.
        let model = AwakeModel(service: FakeAwake(), sleep: { duration in
            try await Task.sleep(for: duration == .seconds(3600) ? .milliseconds(50) : .seconds(60))
        })
        model.setLimit(.oneHour)
        model.setEnabled(true)
        model.setLimit(.threeHours)
        let end = try #require(model.endDate)
        #expect(abs(end.timeIntervalSinceNow - 10800) < 5)
        try await Task.sleep(for: .milliseconds(200))
        #expect(model.isEnabled)
        model.setEnabled(false)
        #expect(model.endDate == nil)
    }
}

@MainActor
struct SoundModelTests {
    @Test func listsDevicesAndDefaultsPerDirection() {
        let model = SoundModel(service: FakeAudio())
        #expect(model.output.devices.map(\.name) == ["Speakers", "Headphones"])
        #expect(model.output.selectedID == 1)
        #expect(model.input.devices.map(\.name) == ["Microphone", "Headset"])
        #expect(model.input.selectedID == 3)
    }

    @Test func selectingOneDirectionLeavesTheOtherAlone() {
        let audio = FakeAudio()
        let model = SoundModel(service: audio)
        model.select(2, for: .output)
        #expect(audio.defaults == [.output: 2, .input: 3])
        #expect(model.output.selectedID == 2)
        model.select(4, for: .input)
        #expect(audio.defaults == [.output: 2, .input: 4])
        #expect(model.input.selectedID == 4)
    }

    @Test func failedSwitchKeepsSelectionAndReportsThenClears() {
        let audio = FakeAudio()
        let model = SoundModel(service: audio)
        audio.failure = CoreAudioError(status: -50)
        model.select(2, for: .output)
        #expect(model.output.selectedID == 1)
        #expect(model.errorMessage?.contains("-50") == true)
        audio.failure = nil
        model.select(2, for: .output)
        #expect(model.output.selectedID == 2)
        #expect(model.errorMessage == nil)
    }

    @Test func unpluggingUpdatesListAndSelection() {
        let audio = FakeAudio()
        audio.defaults[.output] = 2
        let model = SoundModel(service: audio)
        audio.available[.output]?.removeLast()
        audio.defaults[.output] = 1
        audio.onChange?()
        #expect(model.output.devices.map(\.name) == ["Speakers"])
        #expect(model.output.selectedID == 1)
    }

    @Test func unlistedOrMissingDefaultIsNotSelected() {
        let audio = FakeAudio()
        audio.defaults = [.output: 99]
        let model = SoundModel(service: audio)
        #expect(model.output.selectedID == nil)
        #expect(model.input.selectedID == nil)
    }
}

@MainActor
struct LoginItemModelTests {
    @Test func enablesAndDisables() {
        let login = FakeLogin()
        let model = LoginItemModel(service: login)
        #expect(!model.isEnabled)
        model.setEnabled(true)
        #expect(model.isEnabled && model.errorMessage == nil)
        model.setEnabled(false)
        #expect(!model.isEnabled && model.errorMessage == nil)
    }

    @Test func explainsWhenApprovalIsNeeded() {
        let login = FakeLogin()
        login.statusAfterRegister = .requiresApproval
        let model = LoginItemModel(service: login)
        model.setEnabled(true)
        #expect(!model.isEnabled)
        #expect(model.errorMessage?.contains("Login Items") == true)
    }
}

// MARK: - Fakes

@MainActor
private final class FakeDock: DockService {
    var isAutoHideEnabled: Bool
    let isAvailable: Bool
    init(enabled: Bool, isAvailable: Bool = true) {
        isAutoHideEnabled = enabled
        self.isAvailable = isAvailable
    }
    func setAutoHide(_ enabled: Bool) { isAutoHideEnabled = enabled }
}

@MainActor
private final class FakeAwake: AwakeService {
    var isKeepingAwake = false
    var failure: PowerAssertionError?
    func start() throws {
        if let failure { throw failure }
        isKeepingAwake = true
    }
    func stop() throws {
        if let failure { throw failure }
        isKeepingAwake = false
    }
}

@MainActor
private final class FakeAudio: AudioService {
    var available: [AudioDirection: [AudioDevice]] = [
        .output: [AudioDevice(id: 1, name: "Speakers"), AudioDevice(id: 2, name: "Headphones")],
        .input: [AudioDevice(id: 3, name: "Microphone"), AudioDevice(id: 4, name: "Headset")],
    ]
    var defaults: [AudioDirection: AudioDevice.ID] = [.output: 1, .input: 3]
    var failure: CoreAudioError?
    var onChange: (@MainActor () -> Void)?

    func devices(for direction: AudioDirection) -> [AudioDevice] { available[direction] ?? [] }
    func defaultDevice(for direction: AudioDirection) -> AudioDevice.ID? { defaults[direction] }
    func setDefaultDevice(_ id: AudioDevice.ID, for direction: AudioDirection) throws {
        if let failure { throw failure }
        defaults[direction] = id
    }
    func observeChanges(_ handler: @escaping @MainActor () -> Void) { onChange = handler }
}

@MainActor
private final class FakeLogin: LoginItemService {
    var status: SMAppService.Status = .notRegistered
    var statusAfterRegister: SMAppService.Status = .enabled
    func register() { status = statusAfterRegister }
    func unregister() { status = .notRegistered }
}
