import Foundation
import Observation

@MainActor
@Observable
final class SoundModel {
    struct State: Equatable {
        var devices: [AudioDevice] = []
        var selectedID: AudioDevice.ID?
    }

    private(set) var input = State()
    private(set) var output = State()
    private(set) var errorMessage: String?

    private let service: any AudioService

    init(service: any AudioService) {
        self.service = service
        refresh()
        service.observeChanges { [weak self] in self?.refresh() }
    }

    func state(for direction: AudioDirection) -> State {
        direction == .input ? input : output
    }

    func refresh() {
        input = currentState(for: .input)
        output = currentState(for: .output)
    }

    func select(_ id: AudioDevice.ID, for direction: AudioDirection) {
        do {
            try service.setDefaultDevice(id, for: direction)
            errorMessage = nil
        } catch {
            errorMessage = "Couldn't switch device. \(error.localizedDescription)"
        }
        refresh()
    }

    private func currentState(for direction: AudioDirection) -> State {
        let devices = service.devices(for: direction)
        let selected = service.defaultDevice(for: direction)
        // Only report a selection the picker can show.
        return State(devices: devices, selectedID: devices.contains { $0.id == selected } ? selected : nil)
    }
}
