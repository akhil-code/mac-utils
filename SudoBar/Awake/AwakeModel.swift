import Foundation
import Observation

/// How long the screen stays awake once switched on.
/// The raw value, in hours, is saved in the app's preferences.
enum AwakeLimit: Int, CaseIterable, Identifiable {
    case oneHour = 1
    case threeHours = 3
    case sixHours = 6
    case always = 0

    var id: Self { self }

    var title: String {
        switch self {
        case .oneHour: "1 hour"
        case .threeHours: "3 hours"
        case .sixHours: "6 hours"
        case .always: "Always"
        }
    }

    /// `nil` means no limit.
    var seconds: Int? { self == .always ? nil : rawValue * 3600 }
}

@MainActor
@Observable
final class AwakeModel {
    private(set) var isEnabled: Bool
    private(set) var limit: AwakeLimit
    /// When it will switch off, or `nil` if it is off or has no limit.
    private(set) var endDate: Date?
    private(set) var errorMessage: String?

    private let service: any AwakeService
    private let store: any AwakeStore
    private let sleep: @Sendable (Duration) async throws -> Void
    @ObservationIgnored private var countdown: Task<Void, Never>?

    /// Picks up where the last launch left off.
    ///
    /// The default sleep uses the continuous clock, so time spent asleep (lid closed) counts.
    init(
        service: any AwakeService,
        store: any AwakeStore,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0, clock: .continuous) }
    ) {
        self.service = service
        self.store = store
        self.sleep = sleep
        let saved = store.load()
        limit = saved.limit
        isEnabled = service.isKeepingAwake
        if saved.isEnabled { resume(until: saved.endDate) }
    }

    func setEnabled(_ enabled: Bool) {
        errorMessage = nil
        do {
            if enabled { try service.start() } else { try service.stop() }
        } catch {
            errorMessage = "Couldn't change keep screen awake. \(error.localizedDescription)"
        }
        isEnabled = service.isKeepingAwake
        restartLimit()
    }

    /// Changing the limit while on starts the new limit from now.
    func setLimit(_ limit: AwakeLimit) {
        self.limit = limit
        restartLimit()
    }

    /// Switches back on after a relaunch, unless the limit ended in the meantime.
    private func resume(until end: Date?) {
        if limit != .always {
            guard let end, end > .now else { return save() }
        }
        do {
            try service.start()
        } catch {
            // The saved setting stays as it is, so the next launch tries again.
            errorMessage = "Couldn't turn keep screen awake back on. \(error.localizedDescription)"
        }
        isEnabled = service.isKeepingAwake
        if isEnabled { startCountdown(until: limit == .always ? nil : end) }
    }

    /// Starts the full limit from now, if on, and saves the setting.
    private func restartLimit() {
        let seconds = isEnabled ? limit.seconds : nil
        startCountdown(until: seconds.map { Date(timeIntervalSinceNow: TimeInterval($0)) })
        save()
    }

    private func startCountdown(until end: Date?) {
        countdown?.cancel()
        countdown = nil
        endDate = end
        guard let end else { return }

        countdown = Task { [weak self, sleep] in
            try? await sleep(.seconds(end.timeIntervalSinceNow))
            guard !Task.isCancelled else { return }
            self?.setEnabled(false)
        }
    }

    private func save() {
        store.save(AwakeSetting(isEnabled: isEnabled, limit: limit, endDate: endDate))
    }
}
