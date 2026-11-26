import Testing
@testable import ClackKit

struct OdometerTests {
    @Test func digits() {
        #expect(Odometer.digits(12408, count: 5) == [1, 2, 4, 0, 8])
        #expect(Odometer.digits(12408, count: 6) == [0, 1, 2, 4, 0, 8])
        #expect(Odometer.digits(1_234_567, count: 5) == [9, 9, 9, 9, 9])
        #expect(Odometer.digits(0, count: 3) == [0, 0, 0])
        #expect(Odometer.digits(-5, count: 3) == [0, 0, 0])
    }
}
