import Observation

@MainActor
@Observable
final class ScratchpadModel {
    private(set) var text: String

    private let service: any ScratchpadService

    init(service: any ScratchpadService) {
        self.service = service
        text = service.load()
    }

    /// Saves on every change, so nothing is lost however the app ends.
    func setText(_ newText: String) {
        guard newText != text else { return }
        text = newText
        service.save(newText)
    }
}
