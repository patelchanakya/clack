import Foundation

enum KeyKind: Equatable {
    case char(String)
    case shift
    case delete
    case space
    case ret
    case page(KeyboardPage)
    case globe
}

enum KeyboardPage: Equatable {
    case letters, numbers, symbols
}

enum KeyShape { case round, pill }

struct KeySpec {
    let kind: KeyKind
    /// Width in grid cells (a letter key is 1).
    let width: CGFloat
    var shape: KeyShape { width > 1.05 ? .pill : .round }
    var isRed: Bool { kind == .delete }

    static func c(_ s: String) -> KeySpec { KeySpec(kind: .char(s), width: 1) }
}

enum KeyboardLayout {
    static let columns: CGFloat = 10

    static func rows(for page: KeyboardPage, showGlobe: Bool) -> [[KeySpec]] {
        let bottom: [KeySpec] = {
            let toggle: KeySpec = page == .letters
                ? KeySpec(kind: .page(.numbers), width: showGlobe ? 1.5 : 2.25)
                : KeySpec(kind: .page(.letters), width: showGlobe ? 1.5 : 2.25)
            var row = [toggle]
            if showGlobe { row.append(KeySpec(kind: .globe, width: 1)) }
            row.append(KeySpec(kind: .space, width: showGlobe ? 5.0 : 5.25))
            row.append(KeySpec(kind: .ret, width: 2.5))
            return row
        }()

        switch page {
        case .letters:
            return [
                "qwertyuiop".map { .c(String($0)) },
                "asdfghjkl".map { .c(String($0)) },
                [KeySpec(kind: .shift, width: 1.5)] + "zxcvbnm".map { .c(String($0)) } + [KeySpec(kind: .delete, width: 1.5)],
                bottom,
            ]
        case .numbers:
            return [
                "1234567890".map { .c(String($0)) },
                ["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""].map { .c($0) },
                [KeySpec(kind: .page(.symbols), width: 1.5)] + [".", ",", "?", "!", "'"].map { .c($0) } + [KeySpec(kind: .delete, width: 1.5)],
                bottom,
            ]
        case .symbols:
            return [
                ["[", "]", "{", "}", "#", "%", "^", "*", "+", "="].map { .c($0) },
                ["_", "\\", "|", "~", "<", ">", "€", "£", "¥", "•"].map { .c($0) },
                [KeySpec(kind: .page(.numbers), width: 1.5)] + [".", ",", "?", "!", "'"].map { .c($0) } + [KeySpec(kind: .delete, width: 1.5)],
                bottom,
            ]
        }
    }
}
