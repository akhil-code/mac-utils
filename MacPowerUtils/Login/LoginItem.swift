import Foundation
import Observation
import ServiceManagement

@MainActor
protocol LoginItemService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

struct SystemLoginItemService: LoginItemService {
    var status: SMAppService.Status { SMAppService.mainApp.status }
    func register() throws { try SMAppService.mainApp.register() }
    func unregister() throws { try SMAppService.mainApp.unregister() }
}

@MainActor
@Observable
final class LoginItemModel {
    private(set) var isEnabled = false
    private(set) var errorMessage: String?

    private let service: any LoginItemService

    init(service: any LoginItemService) {
        self.service = service
        refresh()
    }

    func refresh() {
        isEnabled = service.status == .enabled
        if isEnabled { errorMessage = nil }
    }

    func setEnabled(_ enabled: Bool) {
        errorMessage = nil
        do {
            if enabled { try service.register() } else { try service.unregister() }
        } catch {
            errorMessage = "Couldn't change launch at login. \(error.localizedDescription)"
        }
        refresh()
        if enabled, service.status == .requiresApproval {
            errorMessage = "Allow this app in System Settings > General > Login Items."
        }
    }
}
