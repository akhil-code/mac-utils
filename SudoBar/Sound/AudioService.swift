import CoreAudio
import Foundation

@MainActor
protocol AudioService {
    func devices(for direction: AudioDirection) -> [AudioDevice]
    func defaultDevice(for direction: AudioDirection) -> AudioDevice.ID?
    func setDefaultDevice(_ id: AudioDevice.ID, for direction: AudioDirection) throws
    /// Calls `handler` when devices come or go, or when a default device changes.
    func observeChanges(_ handler: @escaping @MainActor () -> Void)
}

struct CoreAudioError: LocalizedError {
    let status: OSStatus
    var errorDescription: String? { "Core Audio error \(status)" }
}

struct CoreAudioService: AudioService {
    private let system = AudioObjectID(kAudioObjectSystemObject)

    func devices(for direction: AudioDirection) -> [AudioDevice] {
        allDeviceIDs().compactMap { id in
            // Core Audio's own answer to "can this be picked as the default?" It excludes
            // devices without streams in this direction.
            guard flag(kAudioDevicePropertyDeviceCanBeDefaultDevice, of: id, scope: direction.scope),
                  !flag(kAudioDevicePropertyIsHidden, of: id),
                  let name = name(of: id)
            else { return nil }
            return AudioDevice(id: id, name: name)
        }
    }

    func defaultDevice(for direction: AudioDirection) -> AudioDevice.ID? {
        var address = Self.address(direction.defaultDeviceSelector)
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &id) == noErr,
              id != kAudioObjectUnknown
        else { return nil }
        return id
    }

    func setDefaultDevice(_ id: AudioDevice.ID, for direction: AudioDirection) throws {
        var address = Self.address(direction.defaultDeviceSelector)
        var id = id
        let size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectSetPropertyData(system, &address, 0, nil, size, &id)
        guard status == noErr else { throw CoreAudioError(status: status) }
    }

    func observeChanges(_ handler: @escaping @MainActor () -> Void) {
        let selectors = [kAudioHardwarePropertyDevices]
            + AudioDirection.allCases.map(\.defaultDeviceSelector)
        for selector in selectors {
            var address = Self.address(selector)
            AudioObjectAddPropertyListenerBlock(system, &address, .main) { _, _ in
                MainActor.assumeIsolated { handler() }
            }
        }
    }

    // MARK: - Property helpers

    private func allDeviceIDs() -> [AudioObjectID] {
        var address = Self.address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        let stride = MemoryLayout<AudioObjectID>.stride
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / stride)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        // A device may have been unplugged between the two calls.
        return Array(ids.prefix(Int(size) / stride))
    }

    private func name(of id: AudioObjectID) -> String? {
        var address = Self.address(kAudioObjectPropertyName)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    private func flag(
        _ selector: AudioObjectPropertySelector,
        of id: AudioObjectID,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> Bool {
        var address = Self.address(selector, scope: scope)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr && value != 0
    }

    private static func address(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
}

private extension AudioDirection {
    var scope: AudioObjectPropertyScope {
        self == .input ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeOutput
    }

    var defaultDeviceSelector: AudioObjectPropertySelector {
        self == .input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice
    }
}
