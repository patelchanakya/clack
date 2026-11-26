/// The strike counter shown as mechanical number wheels.
public enum Odometer {
    /// `count` wheels, most significant first. Values past the last wheel show all nines,
    /// like a real counter that has run out of digits.
    public static func digits(_ value: Int, count: Int) -> [Int] {
        guard count > 0 else { return [] }
        var limit = 1
        for _ in 0..<count { limit = limit.multipliedReportingOverflow(by: 10).partialValue }
        var v = min(max(value, 0), limit - 1)
        var out = [Int](repeating: 0, count: count)
        for i in stride(from: count - 1, through: 0, by: -1) {
            out[i] = v % 10
            v /= 10
        }
        return out
    }
}
