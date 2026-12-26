import SwiftUI

@main
struct SudoBarApp: App {
    @State private var dock = DockModel(service: SystemDockService())
    @State private var awake = AwakeModel(service: SystemAwakeService(), store: SystemAwakeStore())
    @State private var sound = SoundModel(service: CoreAudioService())
    @State private var micMeter = MicMeterModel()
    @State private var storage = StorageModel(service: SystemStorageService())
    @State private var stats = StatsModel(service: SystemStatsService())
    @State private var login = LoginItemModel(service: SystemLoginItemService())
    @State private var scratchpad = ScratchpadModel(service: SystemScratchpadService())

    var body: some Scene {
        MenuBarExtra(AppInfo.name, systemImage: "switch.2") {
            PanelView(
                dock: dock, awake: awake, sound: sound, micMeter: micMeter,
                storage: storage, stats: stats, login: login, scratchpad: scratchpad
            )
        }
        .menuBarExtraStyle(.window)
    }
}

enum AppInfo {
    /// Read from the bundle so renaming the product renames the UI too.
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "SudoBar"
}
