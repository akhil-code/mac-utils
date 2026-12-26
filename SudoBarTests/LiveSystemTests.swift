import Foundation
import IOKit.pwr_mgt
import Testing
@testable import SudoBar

/// These change real settings on this Mac for a moment and then restore them, so they
/// only run when asked: `TEST_RUNNER_LIVE_TESTS=1 xcodebuild test ...`
@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["LIVE_TESTS"] == "1"))
struct LiveSystemTests {
    @Test func dockAutoHideTogglesAndRestores() async throws {
        let dock = SystemDockService()
        try #require(dock.isAvailable)
        let original = dock.isAutoHideEnabled
        defer { dock.setAutoHide(original) }

        let model = DockModel(service: dock)
        model.setAutoHide(!original)
        #expect(model.isAutoHideEnabled == !original)
        try await Task.sleep(for: .seconds(1))
        #expect(savedAutoHide() == !original)

        model.setAutoHide(original)
        try await Task.sleep(for: .seconds(1))
        #expect(savedAutoHide() == original)
    }

    @Test func keepAwakeHoldsAndReleasesDisplayAssertion() {
        // The app hosting the tests may hold one of its own, if the setting is saved as on.
        let before = displayAssertionCount()
        let model = AwakeModel(service: SystemAwakeService(), store: UnsavedAwakeStore())
        #expect(displayAssertionCount() == before)
        model.setEnabled(true)
        #expect(model.isEnabled && displayAssertionCount() == before + 1)
        model.setEnabled(false)
        #expect(!model.isEnabled && displayAssertionCount() == before)
    }

    @Test(arguments: AudioDirection.allCases)
    func switchesToEveryDeviceAndRestores(direction: AudioDirection) async throws {
        let audio = CoreAudioService()
        let model = SoundModel(service: audio)
        let original = try #require(audio.defaultDevice(for: direction))
        defer { try? audio.setDefaultDevice(original, for: direction) }

        let devices = model.state(for: direction).devices
        #expect(devices.contains { $0.id == original })
        for device in devices {
            print("LIVE \(direction): \(device.name)")
            model.select(device.id, for: direction)
            try await Task.sleep(for: .milliseconds(500))
            #expect(model.errorMessage == nil)
            #expect(audio.defaultDevice(for: direction) == device.id, "\(device.name)")
            // Updated by the change listener, not by a manual refresh.
            #expect(model.state(for: direction).selectedID == device.id, "\(device.name)")
        }
    }

    @Test func readsStorageAndStats() async throws {
        let disk = try #require(SystemStorageService().diskSpace())
        #expect(disk.free > 0 && disk.free < disk.total)

        let service = SystemStatsService()
        let first = service.read()
        try await Task.sleep(for: .seconds(2))
        let stats = Stats(from: first, to: service.read())
        print("LIVE storage: \(disk), \(Format.percent(disk.usedFraction)); \(stats)")
        for fraction in [stats.cpu, stats.memory, stats.gpu] {
            #expect((0...1).contains(try #require(fraction)))
        }
        #expect(try #require(stats.download) >= 0)
        #expect(try #require(stats.upload) >= 0)
    }

    /// How many display-sleep assertions macOS lists for this process.
    private func displayAssertionCount() -> Int {
        var result: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&result) == kIOReturnSuccess,
              let all = result?.takeRetainedValue() as? [Int: [[String: Any]]] else { return 0 }
        let own = all[Int(ProcessInfo.processInfo.processIdentifier)] ?? []
        return own.filter { $0[kIOPMAssertionTypeKey] as? String == kIOPMAssertPreventUserIdleDisplaySleep }.count
    }

    /// The value the Dock itself saved, read independently of the CoreDock call.
    private func savedAutoHide() -> Bool {
        let domain = "com.apple.dock" as CFString
        CFPreferencesAppSynchronize(domain)
        return CFPreferencesGetAppBooleanValue("autohide" as CFString, domain, nil)
    }
}

/// Keeps the live test away from the setting saved on this Mac.
private struct UnsavedAwakeStore: AwakeStore {
    func load() -> AwakeSetting { AwakeSetting() }
    func save(_ setting: AwakeSetting) {}
}
