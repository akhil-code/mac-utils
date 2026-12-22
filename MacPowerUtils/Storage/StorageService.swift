import Foundation

struct DiskSpace: Equatable {
    let total: Int64
    let free: Int64

    var used: Int64 { max(total - free, 0) }
    /// From 0 to 1.
    var usedFraction: Double { total > 0 ? min(Double(used) / Double(total), 1) : 0 }
}

@MainActor
protocol StorageService {
    /// `nil` if macOS doesn't report it.
    func diskSpace() -> DiskSpace?
}

/// Reads the startup disk. Free space counts files macOS can clear when space is needed,
/// such as caches, so it matches Finder and can be higher than what `df` prints.
struct SystemStorageService: StorageService {
    func diskSpace() -> DiskSpace? {
        // A new URL each time, because URLs cache the values they have read.
        let values = try? URL(filePath: NSHomeDirectory()).resourceValues(forKeys: [
            .volumeTotalCapacityKey, .volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
        ])
        guard let values, let total = values.volumeTotalCapacity, total > 0 else { return nil }
        let free: Int64
        if let important = values.volumeAvailableCapacityForImportantUsage, important > 0 {
            free = important
        } else if let available = values.volumeAvailableCapacity {
            free = Int64(available)
        } else {
            return nil
        }
        return DiskSpace(total: Int64(total), free: free)
    }
}
