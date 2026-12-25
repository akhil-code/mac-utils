import Foundation
import Observation

/// How long the screen stays awake once switched on.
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
    private(set) var limit = AwakeLimit.always
    /// When it will switch off, or `nil` if it is off or has no limit.
    private(set) var endDate: Date?
    private(set) var errorMessage: String?

    private let service: any AwakeService
    private let sleep: @Sendable (Duration) async throws -> Void
    @ObservationIgnored private var countdown: Task<Void, Never>?

    /// The default sleep uses the continuous clock, so time spent asleep (lid closed) counts.
    init(
        service: any AwakeService,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0, clock: .continuous) }
    ) {
        self.service = service
        self.sleep = sleep
        isEnabled = service.isKeepingAwake
    }

    func setEnabled(_ enabled: Bool) {
        errorMessage = nil
        do {
            if enabled { try service.start() } else { try service.stop() }
        } catch {
            errorMessage = "Couldn't change keep screen awake. \(error.localizedDescription)"
        }
        isEnabled = service.isKeepingAwake
        restartCountdown()
    }

    /// Changing the limit while on starts the new limit from now.
    func setLimit(_ limit: AwakeLimit) {
        self.limit = limit
        restartCountdown()
    }

    private func restartCountdown() {
        countdown?.cancel()
        countdown = nil
        endDate = nil
        guard isEnabled, let seconds = limit.seconds else { return }

        endDate = Date(timeIntervalSinceNow: TimeInterval(seconds))
        countdown = Task { [weak self, sleep] in
            try? await sleep(.seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.setEnabled(false)
        }
    }
}
