import Observation

@MainActor
@Observable
final class DockModel {
    private(set) var isAutoHideEnabled: Bool
    let isAvailable: Bool

    private let service: any DockService

    init(service: any DockService) {
        self.service = service
        isAvailable = service.isAvailable
        isAutoHideEnabled = service.isAutoHideEnabled
    }

    func refresh() {
        isAutoHideEnabled = service.isAutoHideEnabled
    }

    func setAutoHide(_ enabled: Bool) {
        guard isAvailable else { return }
        service.setAutoHide(enabled)
        refresh()
    }
}
