import Foundation
import IOKit.pwr_mgt

@MainActor
protocol AwakeService {
    var isKeepingAwake: Bool { get }
    func start() throws
    func stop() throws
}

struct PowerAssertionError: LocalizedError {
    let status: IOReturn
    var errorDescription: String? { "Power management error \(status)." }
}

/// Holds the same power assertion as `caffeinate -d`: the display, and so the Mac, doesn't
/// sleep when idle. macOS releases it by itself if the app quits or crashes.
@MainActor
final class SystemAwakeService: AwakeService {
    private var assertionID: IOPMAssertionID?

    var isKeepingAwake: Bool { assertionID != nil }

    func start() throws {
        guard assertionID == nil else { return }
        var id = IOPMAssertionID(kIOPMNullAssertionID)
        let status = IOPMAssertionCreateWithName(
            kIOPMAssertPreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "Keep screen awake" as CFString,
            &id
        )
        guard status == kIOReturnSuccess else { throw PowerAssertionError(status: status) }
        assertionID = id
    }

    func stop() throws {
        guard let id = assertionID else { return }
        let status = IOPMAssertionRelease(id)
        guard status == kIOReturnSuccess else { throw PowerAssertionError(status: status) }
        assertionID = nil
    }
}
