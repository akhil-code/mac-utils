import CoreAudio

enum AudioDirection: CaseIterable, Sendable {
    case input, output
}

struct AudioDevice: Identifiable, Hashable, Sendable {
    let id: AudioObjectID
    let name: String
}
