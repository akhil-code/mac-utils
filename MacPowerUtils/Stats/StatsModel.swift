import Foundation
import Observation

/// What the panel shows. `nil` means not measured yet or not available. Fractions are 0 to 1.
struct Stats: Equatable {
    var cpu: Double?
    var memory: Double?
    var gpu: Double?
    /// Bytes per second.
    var download: Double?
    var upload: Double?

    init() {}

    init(from old: StatsReading, to new: StatsReading) {
        memory = new.memory
        gpu = new.gpu

        if let before = old.cpu, let after = new.cpu {
            // Wrapping subtraction, because the tick counters wrap around.
            let busy = Double(after.busy &- before.busy)
            let total = busy + Double(after.idle &- before.idle)
            if total > 0 { cpu = busy / total }
        }

        let elapsed = (new.time - old.time) / .seconds(1)
        if elapsed > 0, !new.network.isEmpty {
            var received: UInt64 = 0
            var sent: UInt64 = 0
            // Skip interfaces that just appeared, and counters that restarted from zero.
            for (name, after) in new.network {
                guard let before = old.network[name] else { continue }
                if after.received >= before.received { received += after.received - before.received }
                if after.sent >= before.sent { sent += after.sent - before.sent }
            }
            download = Double(received) / elapsed
            upload = Double(sent) / elapsed
        }
    }
}

/// Measures only while the panel is visible, so the app does no work in the background.
@MainActor
@Observable
final class StatsModel {
    private(set) var stats = Stats()

    private let service: any StatsService
    private let sleep: @Sendable (Duration) async throws -> Void
    @ObservationIgnored private var updates: Task<Void, Never>?

    init(
        service: any StatsService,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.service = service
        self.sleep = sleep
    }

    var isMeasuring: Bool { updates != nil }

    func setMeasuring(_ measuring: Bool) {
        guard measuring != isMeasuring else { return }
        guard measuring else {
            updates?.cancel()
            updates = nil
            return
        }
        stats = Stats()
        updates = Task { [weak self, service, sleep] in
            var last = service.read()
            // A short first wait, so numbers appear soon after the panel opens.
            var wait = Duration.milliseconds(500)
            while true {
                do { try await sleep(wait) } catch { return }
                guard let self, !Task.isCancelled else { return }
                let reading = service.read()
                self.stats = Stats(from: last, to: reading)
                last = reading
                wait = .seconds(2)
            }
        }
    }
}
