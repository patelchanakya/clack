import Foundation

private final class ClackKitMarker {}

public extension Bundle {
    /// The framework bundle that holds every theme image and sound.
    static let clackKit = Bundle(for: ClackKitMarker.self)
}
