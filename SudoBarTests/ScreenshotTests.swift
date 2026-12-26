import AppKit
import ServiceManagement
import SwiftUI
import Testing
@testable import SudoBar

/// Draws the README screenshot from the real panel with sample data, so it never shows
/// anything from this Mac. Run it with `scripts/screenshot.sh`.
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["SCREENSHOT"] == "1"))
struct ScreenshotTests {
    @Test func drawsReadmeScreenshot() async throws {
        let awake = AwakeModel(service: SampleAwake(), store: SampleAwakeStore())
        awake.setEnabled(true)

        let stats = StatsModel(service: SampleStats(), sleep: { duration in
            // Only the short first wait ends, so the numbers are measured once.
            if duration > .seconds(1) { try await Task.sleep(for: .seconds(60)) }
        })
        stats.setMeasuring(true)
        for _ in 0..<200 where stats.stats.cpu == nil { try await Task.sleep(for: .milliseconds(10)) }
        try #require(stats.stats.cpu != nil)

        let panel = PanelView(
            dock: DockModel(service: SampleDock()),
            awake: awake,
            sound: SoundModel(service: SampleAudio()),
            micMeter: MicMeterModel(state: .level(-18)),
            storage: StorageModel(service: SampleStorage()),
            stats: stats,
            login: LoginItemModel(service: SampleLogin()),
            scratchpad: ScratchpadModel(service: SampleScratchpad())
        )
        let host = NSHostingView(rootView:
            MenuBarScene(panel: panel)
                .environment(\.locale, Locale(identifier: "en_US"))
                .environment(\.controlActiveState, .key)
        )
        host.frame = NSRect(origin: .zero, size: host.fittingSize)

        // Never put on screen: that keeps the sample data, and doesn't disturb whoever is at the Mac.
        let window = ActiveWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        // AppKit's own signal to draw controls in their active colors. It isn't documented, so
        // check it exists. Without it the switches turn gray.
        let activate = NSSelectorFromString("acquireKeyAppearance")
        try #require(window.responds(to: activate))
        window.perform(activate)
        try await Task.sleep(for: .seconds(1))

        let scale = 2
        let image = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(host.bounds.width) * scale, pixelsHigh: Int(host.bounds.height) * scale,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        image.size = host.bounds.size
        host.cacheDisplay(in: host.bounds, to: image)

        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../docs/screenshot.png").standardized
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try #require(image.representation(using: .png, properties: [:])).write(to: file)
    }
}

/// Controls use their active colors only in a key window.
private final class ActiveWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
}

/// The panel below a piece of menu bar, as it looks when the icon is clicked.
private struct MenuBarScene: View {
    let panel: PanelView

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            HStack(spacing: 14) {
                Spacer()
                Image(systemName: "switch.2")
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.white.opacity(0.3), in: .capsule)
                Image(systemName: "wifi")
                Image(systemName: "battery.100percent")
                Text(verbatim: "9:41 AM")
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: 30)
            .background(.black.opacity(0.18))

            panel
                .background {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color(nsColor: .windowBackgroundColor))
                        .shadow(color: .black.opacity(0.3), radius: 14, y: 6)
                }
                .padding(.horizontal, 60)
                .padding(.bottom, 36)
        }
        .fixedSize()
        .background(LinearGradient(
            colors: [Color(red: 0.20, green: 0.36, blue: 0.78), Color(red: 0.50, green: 0.33, blue: 0.75)],
            startPoint: .topLeading, endPoint: .bottomTrailing
        ))
    }
}

// MARK: - Sample data

private struct SampleDock: DockService {
    let isAvailable = true
    let isAutoHideEnabled = true
    func setAutoHide(_ enabled: Bool) {}
}

@MainActor
private final class SampleAwake: AwakeService {
    var isKeepingAwake = false
    func start() { isKeepingAwake = true }
    func stop() { isKeepingAwake = false }
}

private struct SampleAwakeStore: AwakeStore {
    func load() -> AwakeSetting { AwakeSetting() }
    func save(_ setting: AwakeSetting) {}
}

private struct SampleAudio: AudioService {
    func devices(for direction: AudioDirection) -> [AudioDevice] {
        [AudioDevice(id: 1, name: direction == .output ? "MacBook Pro Speakers" : "MacBook Pro Microphone")]
    }
    func defaultDevice(for direction: AudioDirection) -> AudioDevice.ID? { 1 }
    func setDefaultDevice(_ id: AudioDevice.ID, for direction: AudioDirection) {}
    func observeChanges(_ handler: @escaping @MainActor () -> Void) {}
}

private struct SampleStorage: StorageService {
    func diskSpace() -> DiskSpace? { DiskSpace(total: 1_000_000_000_000, free: 580_000_000_000) }
}

/// Two readings, one second apart.
@MainActor
private final class SampleStats: StatsService {
    private let start = ContinuousClock.now
    private var count: UInt32 = 0

    func read() -> StatsReading {
        defer { count += 1 }
        return StatsReading(
            time: start + .seconds(Int(count)),
            cpu: CPUTicks(busy: 24 * count, idle: 76 * count),
            network: ["en0": NetworkBytes(received: 12_400_000 * UInt64(count), sent: 1_800_000 * UInt64(count))],
            memory: 0.58,
            gpu: 0.12
        )
    }
}

private struct SampleScratchpad: ScratchpadService {
    func load() -> String {
        #"""
        Book the dentist for Tuesday

        for name in ["Ada", "Alan"] {
            print("Hello, \(name)")
        }
        """#
    }
    func save(_ text: String) {}
}

private struct SampleLogin: LoginItemService {
    let status = SMAppService.Status.enabled
    func register() {}
    func unregister() {}
}
