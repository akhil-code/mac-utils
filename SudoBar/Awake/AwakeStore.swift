import Foundation

/// What is remembered between launches.
struct AwakeSetting: Equatable {
    var isEnabled = false
    var limit = AwakeLimit.always
    /// When it switches off, or `nil` if it is off or has no limit.
    var endDate: Date?
}

@MainActor
protocol AwakeStore {
    func load() -> AwakeSetting
    func save(_ setting: AwakeSetting)
}

/// Keeps the setting in the app's preferences on this Mac.
struct SystemAwakeStore: AwakeStore {
    private let enabledKey = "awakeEnabled"
    private let limitKey = "awakeLimitHours"
    private let endDateKey = "awakeEndDate"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func load() -> AwakeSetting {
        AwakeSetting(
            isEnabled: defaults.bool(forKey: enabledKey),
            limit: AwakeLimit(rawValue: defaults.integer(forKey: limitKey)) ?? .always,
            endDate: defaults.object(forKey: endDateKey) as? Date
        )
    }

    func save(_ setting: AwakeSetting) {
        defaults.set(setting.isEnabled, forKey: enabledKey)
        defaults.set(setting.limit.rawValue, forKey: limitKey)
        defaults.set(setting.endDate, forKey: endDateKey)
    }
}
