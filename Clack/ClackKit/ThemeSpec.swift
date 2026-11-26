import Foundation

/// The product name. Every user-visible mention goes through this, so a rename is one change
/// (plus re-rendered box art).
public enum Brand {
    public static let name = "Clack"
}

public enum ThemeID: String, CaseIterable, Codable, Sendable {
    case typewriter, mechanical
}

/// What stands behind the keys.
public enum Mechanism: Sendable { case typebars, plate }

public enum KeyCapStyle: Sendable { case round, square }

/// Everything that makes one keyboard different from another, as data. A new theme is
/// a new `ThemeSpec` plus its assets.
public struct ThemeSpec: Sendable {
    public struct PlacardRow: Sendable, Equatable {
        public let label: String
        public let value: String
    }

    public let id: ThemeID
    /// Catalogue number on the shelf ("No. 01").
    public let number: Int
    public let name: String
    public let isFree: Bool
    /// Prefix of the theme's sound files ("tw_key_0.wav").
    public let assetPrefix: String
    public let keyShape: KeyCapStyle
    public let mechanism: Mechanism
    /// Font for the theme's own key legends.
    public let legendFontName: String
    /// Font for the theme's sheet of Paper.
    public let paperFontName: String
    public let placard: [PlacardRow]

    /// Margin bell at column 60. Only typewriters have one.
    public var hasBell: Bool { mechanism == .typebars }

    public var catalogueNumber: String { String(format: "No. %02d", number) }

    public static func spec(_ id: ThemeID) -> ThemeSpec {
        switch id {
        case .typewriter:
            return ThemeSpec(id: .typewriter, number: 1, name: "Typewriter", isFree: true, assetPrefix: "tw",
                             keyShape: .round, mechanism: .typebars,
                             legendFontName: "Futura-Medium", paperFontName: "AmericanTypewriter",
                             placard: [PlacardRow(label: "Sound", value: "Recorded, 10 strike variants"),
                                       PlacardRow(label: "Bell", value: "Rings at column 60")])
        case .mechanical:
            return ThemeSpec(id: .mechanical, number: 2, name: "Mechanical", isFree: false, assetPrefix: "mk",
                             keyShape: .square, mechanism: .plate,
                             legendFontName: "Futura-Medium", paperFontName: "Menlo-Regular",
                             placard: [PlacardRow(label: "Sound", value: "Recorded clicky switches"),
                                       PlacardRow(label: "Caps", value: "Cream and grey, c. 1985")])
        }
    }

    public static var all: [ThemeSpec] { ThemeID.allCases.map(spec) }
}
