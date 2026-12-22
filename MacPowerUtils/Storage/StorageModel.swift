import Observation

@MainActor
@Observable
final class StorageModel {
    private(set) var disk: DiskSpace?

    private let service: any StorageService

    init(service: any StorageService) {
        self.service = service
        refresh()
    }

    func refresh() {
        disk = service.diskSpace()
    }
}
