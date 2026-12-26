import AppKit
import CoreAudio
import Foundation
import ServiceManagement
import SwiftUI
import Testing
@testable import SudoBar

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
        let model = AwakeModel(service: awake, store: FakeAwakeStore())
        #expect(!model.isEnabled)
        model.setEnabled(true)
        #expect(awake.isKeepingAwake && model.isEnabled)
        model.setEnabled(false)
        #expect(!awake.isKeepingAwake && !model.isEnabled)
    }

    @Test func failureLeavesSwitchOffAndReportsThenClears() {
        let awake = FakeAwake()
        let model = AwakeModel(service: awake, store: FakeAwakeStore())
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
        let model = AwakeModel(service: awake, store: FakeAwakeStore(), sleep: { _ in })
        model.setLimit(.oneHour)
        #expect(!model.isEnabled && model.endDate == nil)
        model.setEnabled(true)
        #expect(model.isEnabled && model.endDate != nil)
        for _ in 0..<100 where model.isEnabled { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!awake.isKeepingAwake && !model.isEnabled && model.endDate == nil)
    }

    @Test func alwaysHasNoEnd() async throws {
        let model = AwakeModel(service: FakeAwake(), store: FakeAwakeStore(), sleep: { _ in })
        model.setEnabled(true)
        try await Task.sleep(for: .milliseconds(50))
        #expect(model.isEnabled && model.endDate == nil)
    }

    @Test func changingTheLimitCancelsTheOldOne() async throws {
        // Only the 1 hour limit ends (soon); the others wait until cancelled.
        let model = AwakeModel(service: FakeAwake(), store: FakeAwakeStore(), sleep: { duration in
            try await Task.sleep(for: duration <= .seconds(3600) ? .milliseconds(50) : .seconds(60))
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

    @Test func savesEveryChange() throws {
        let store = FakeAwakeStore()
        let model = AwakeModel(service: FakeAwake(), store: store)
        model.setEnabled(true)
        #expect(store.setting == AwakeSetting(isEnabled: true, limit: .always, endDate: nil))
        model.setLimit(.threeHours)
        let end = try #require(model.endDate)
        #expect(store.setting == AwakeSetting(isEnabled: true, limit: .threeHours, endDate: end))
        model.setEnabled(false)
        #expect(store.setting == AwakeSetting(isEnabled: false, limit: .threeHours, endDate: nil))
    }

    @Test func resumesAlwaysAfterRelaunch() {
        let awake = FakeAwake()
        let store = FakeAwakeStore(AwakeSetting(isEnabled: true))
        let model = AwakeModel(service: awake, store: store)
        #expect(awake.isKeepingAwake && model.isEnabled && model.limit == .always && model.endDate == nil)
    }

    @Test func staysOffAfterRelaunchIfItWasOff() {
        let awake = FakeAwake()
        let model = AwakeModel(service: awake, store: FakeAwakeStore(AwakeSetting(limit: .sixHours)))
        #expect(!awake.isKeepingAwake && !model.isEnabled && model.limit == .sixHours && model.endDate == nil)
    }

    @Test func resumesWithTheOriginalEndAndOnlyTheTimeLeft() async throws {
        let awake = FakeAwake()
        let end = Date(timeIntervalSinceNow: 7200)
        let store = FakeAwakeStore(AwakeSetting(isEnabled: true, limit: .threeHours, endDate: end))
        // Ends soon only if asked to wait for the 2 hours left, not the full 3.
        let model = AwakeModel(service: awake, store: store, sleep: { duration in
            let isTimeLeft = duration > .seconds(7190) && duration <= .seconds(7200)
            try await Task.sleep(for: isTimeLeft ? .milliseconds(50) : .seconds(60))
        })
        #expect(awake.isKeepingAwake && model.isEnabled && model.limit == .threeHours && model.endDate == end)
        for _ in 0..<100 where model.isEnabled { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!awake.isKeepingAwake && !model.isEnabled)
        #expect(store.setting == AwakeSetting(isEnabled: false, limit: .threeHours, endDate: nil))
    }

    @Test(arguments: [Date(timeIntervalSinceNow: -60), nil])
    func staysOffIfTheLimitEndedWhileClosed(end: Date?) {
        let awake = FakeAwake()
        let store = FakeAwakeStore(AwakeSetting(isEnabled: true, limit: .oneHour, endDate: end))
        let model = AwakeModel(service: awake, store: store)
        #expect(!awake.isKeepingAwake && !model.isEnabled && model.limit == .oneHour && model.endDate == nil)
        #expect(store.setting == AwakeSetting(isEnabled: false, limit: .oneHour, endDate: nil))
    }

    @Test func failedResumeReportsAndKeepsTheSavedSetting() {
        let awake = FakeAwake()
        awake.failure = PowerAssertionError(status: -50)
        let store = FakeAwakeStore(AwakeSetting(isEnabled: true))
        let model = AwakeModel(service: awake, store: store)
        #expect(!model.isEnabled && model.errorMessage?.contains("-50") == true)
        #expect(store.setting.isEnabled)
    }

    @Test func preferencesKeepTheSetting() throws {
        let suite = "SudoBarTests.awake"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = SystemAwakeStore(defaults: defaults)
        #expect(store.load() == AwakeSetting())
        let timed = AwakeSetting(isEnabled: true, limit: .sixHours, endDate: Date(timeIntervalSince1970: 1_800_000_000))
        store.save(timed)
        #expect(store.load() == timed)
        store.save(AwakeSetting(isEnabled: true))
        #expect(store.load() == AwakeSetting(isEnabled: true))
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

@MainActor
struct StorageModelTests {
    @Test func reportsUsedShareAndRefreshes() {
        let storage = FakeStorage()
        let model = StorageModel(service: storage)
        #expect(model.disk?.used == 400 && model.disk?.usedFraction == 0.4)
        storage.space = DiskSpace(total: 1000, free: 250)
        model.refresh()
        #expect(model.disk?.usedFraction == 0.75)
        storage.space = nil
        model.refresh()
        #expect(model.disk == nil)
    }

    @Test func oddSizesStayInRange() {
        #expect(DiskSpace(total: 0, free: 0).usedFraction == 0)
        #expect(DiskSpace(total: 100, free: 150).usedFraction == 0)
    }
}

@MainActor
struct StatsModelTests {
    private let start = ContinuousClock.now

    private func reading(
        after seconds: Int, cpu: CPUTicks? = nil, network: [String: NetworkBytes] = [:],
        memory: Double? = nil, gpu: Double? = nil
    ) -> StatsReading {
        StatsReading(time: start + .seconds(seconds), cpu: cpu, network: network, memory: memory, gpu: gpu)
    }

    @Test func computesRatesBetweenReadings() {
        let stats = Stats(
            from: reading(
                after: 0, cpu: CPUTicks(busy: 100, idle: 100),
                network: ["en0": NetworkBytes(received: 1000, sent: 500), "en1": NetworkBytes(received: 0, sent: 0)],
                memory: 0.1, gpu: 0.1
            ),
            to: reading(
                after: 2, cpu: CPUTicks(busy: 125, idle: 175),
                network: ["en0": NetworkBytes(received: 5000, sent: 700), "en1": NetworkBytes(received: 2000, sent: 0)],
                memory: 0.5, gpu: 0.3
            )
        )
        #expect(stats.cpu == 0.25 && stats.memory == 0.5 && stats.gpu == 0.3)
        #expect(stats.download == 3000 && stats.upload == 100)
    }

    @Test func handlesCountersThatWrapOrRestart() {
        let stats = Stats(
            from: reading(
                after: 0, cpu: CPUTicks(busy: .max - 9, idle: 0),
                network: ["en0": NetworkBytes(received: 9000, sent: 9000)]
            ),
            to: reading(
                after: 1, cpu: CPUTicks(busy: 40, idle: 50),
                network: ["en0": NetworkBytes(received: 10, sent: 10), "en7": NetworkBytes(received: 8000, sent: 8000)]
            )
        )
        #expect(stats.cpu == 0.5)
        #expect(stats.download == 0 && stats.upload == 0)
    }

    @Test func missingValuesStayMissing() {
        #expect(Stats(from: reading(after: 0), to: reading(after: 1)) == Stats())
    }

    @Test func measuresOnlyWhileAsked() async throws {
        let service = FakeStats()
        let model = StatsModel(service: service, sleep: { _ in try await Task.sleep(for: .milliseconds(5)) })
        try await Task.sleep(for: .milliseconds(30))
        #expect(service.count == 0 && !model.isMeasuring)

        model.setMeasuring(true)
        for _ in 0..<200 where model.stats.memory == nil { try await Task.sleep(for: .milliseconds(10)) }
        #expect(model.stats.memory == 0.5 && model.isMeasuring)

        model.setMeasuring(false)
        let count = service.count
        try await Task.sleep(for: .milliseconds(50))
        #expect(service.count == count && !model.isMeasuring)
    }

    @Test func formatsValues() {
        let english = Locale(identifier: "en_US")
        #expect(Format.percent(0.404, locale: english) == "40%")
        #expect(Format.size(994_662_584_320, locale: english) == "994.66 GB")
        #expect(Format.speed(0, locale: english) == "0 bytes/s")
        #expect(Format.speed(4081, locale: english) == "4 kB/s")
        #expect(Format.speed(1_500_000, locale: english) == "1.5 MB/s")
    }
}

@MainActor
struct ScratchpadTests {
    @Test func startsWithSavedTextAndSavesChanges() {
        let service = FakeScratchpad(text: "old")
        let model = ScratchpadModel(service: service)
        #expect(model.text == "old")
        model.setText("new")
        #expect(model.text == "new" && service.text == "new")
        model.setText("")
        #expect(ScratchpadModel(service: service).text.isEmpty)
    }

    @Test func editorKeepsCodeAsTypedAndHandlesShortcuts() throws {
        let service = FakeScratchpad(text: "")
        let model = ScratchpadModel(service: service)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 100), styleMask: .titled, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: PlainTextEditor(
            text: Binding(get: { model.text }, set: { model.setText($0) }), label: "Scratch pad"
        ))
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let editor = try #require(textView(in: host))
        #expect(window.makeFirstResponder(editor))

        let code = "let a = \"b\" -- 'c'"
        for character in code { editor.insertText(String(character), replacementRange: NSRange(location: NSNotFound, length: 0)) }
        editor.insertTab(nil)
        #expect(service.text == code + "\t")

        // The app has no visible menu bar, so check its hidden Edit menu still offers these.
        let shortcuts = NSApp.mainMenu.map(keyEquivalents) ?? []
        #expect(shortcuts.isSuperset(of: ["x", "c", "v", "a", "z"]))
    }

    private func textView(in view: NSView) -> NSTextView? {
        view as? NSTextView ?? view.subviews.lazy.compactMap { textView(in: $0) }.first
    }

    private func keyEquivalents(in menu: NSMenu) -> Set<String> {
        menu.items.reduce(into: []) { keys, item in
            keys.insert(item.keyEquivalent)
            if let submenu = item.submenu { keys.formUnion(keyEquivalents(in: submenu)) }
        }
    }
}

// MARK: - Fakes

@MainActor
private final class FakeScratchpad: ScratchpadService {
    var text: String
    init(text: String) { self.text = text }
    func load() -> String { text }
    func save(_ text: String) { self.text = text }
}

@MainActor
private final class FakeStorage: StorageService {
    var space: DiskSpace? = DiskSpace(total: 1000, free: 600)
    func diskSpace() -> DiskSpace? { space }
}

@MainActor
private final class FakeStats: StatsService {
    var count = 0
    func read() -> StatsReading {
        count += 1
        return StatsReading(time: .now, cpu: nil, network: [:], memory: 0.5, gpu: nil)
    }
}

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
private final class FakeAwakeStore: AwakeStore {
    var setting: AwakeSetting
    init(_ setting: AwakeSetting = AwakeSetting()) { self.setting = setting }
    func load() -> AwakeSetting { setting }
    func save(_ setting: AwakeSetting) { self.setting = setting }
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
