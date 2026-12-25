import Foundation

/// Text for the numbers in the panel.
enum Format {
    static func percent(_ fraction: Double, locale: Locale = .current) -> String {
        fraction.formatted(.percent.precision(.fractionLength(0)).locale(locale))
    }

    /// Decimal units, as in Finder.
    static func size(_ bytes: Int64, locale: Locale = .current) -> String {
        bytes.formatted(.byteCount(style: .file).locale(locale))
    }

    static func speed(_ bytesPerSecond: Double, locale: Locale = .current) -> String {
        let bytes = Int64(bytesPerSecond.rounded())
        return bytes.formatted(.byteCount(style: .file, spellsOutZero: false).locale(locale)) + "/s"
    }
}
