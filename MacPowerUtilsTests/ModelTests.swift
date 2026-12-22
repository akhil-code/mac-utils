import CoreAudio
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
