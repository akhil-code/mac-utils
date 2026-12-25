import Foundation

@MainActor
protocol ScratchpadService {
    func load() -> String
    func save(_ text: String)
}

/// Keeps the text in the app's preferences on this Mac.
struct SystemScratchpadService: ScratchpadService {
    private let key = "scratchpad"

    func load() -> String { UserDefaults.standard.string(forKey: key) ?? "" }
    func save(_ text: String) { UserDefaults.standard.set(text, forKey: key) }
}
