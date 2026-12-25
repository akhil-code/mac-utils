import AVFoundation
import Observation

@MainActor
@Observable
final class MicMeterModel {
    enum State {
        case idle, needsPermission, requestingPermission, denied, starting, unavailable
        case level(Double)
    }

    private(set) var state: State

    private let service = MicMeterService()
    @ObservationIgnored private var deviceID: AudioDevice.ID?
    @ObservationIgnored private var isRequestingPermission = false
    @ObservationIgnored private var monitoring: Task<Void, Never>?

    /// The README screenshot passes a state to show without opening a microphone.
    init(state: State = .idle) {
        self.state = state
    }

    func setInput(_ id: AudioDevice.ID?) {
        guard deviceID != id else { return }
        deviceID = id
        updateMonitoring()
    }

    func requestPermission() async {
        guard deviceID != nil, !isRequestingPermission else { return }
        isRequestingPermission = true
        updateMonitoring()
        await AVCaptureDevice.requestAccess(for: .audio)
        isRequestingPermission = false
        updateMonitoring()
    }

    private func updateMonitoring() {
        monitoring?.cancel()
        guard let deviceID else {
            state = .idle
            return
        }
        if isRequestingPermission {
            state = .requestingPermission
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .notDetermined:
            state = .needsPermission
        case .denied, .restricted:
            state = .denied
        case .authorized:
            startMonitoring(deviceID)
        @unknown default:
            state = .unavailable
        }
    }

    private func startMonitoring(_ deviceID: AudioDevice.ID) {
        state = .starting
        let previous = monitoring
        monitoring = Task { [weak self, service] in
            // Release the previous input before opening another, even on a quick reopen.
            await previous?.value
            guard !Task.isCancelled else { return }
            do {
                try await service.monitor(deviceID: deviceID) { [weak self] decibels in
                    guard !Task.isCancelled else { return }
                    self?.state = .level(decibels)
                }
            } catch {
                guard !Task.isCancelled else { return }
                self?.state = .unavailable
            }
        }
    }
}
