import Foundation
import Testing
@testable import Tourism_Beats

struct GuideFreshnessTests {
    private static let day: TimeInterval = 60 * 60 * 24
    private static let now = Date(timeIntervalSince1970: 2_000_000_000)

    private static func freshness(ageInDays age: Double, lifetimeInDays lifetime: Double = 3) -> GuideFreshness {
        GuideFreshness(
            fetchedAt: self.now.addingTimeInterval(-age * self.day),
            lifetime: lifetime * self.day,
            now: self.now
        )
    }

    @Test func aGuideWithinItsLifetimeIsShownAsItIs() {
        #expect(Self.freshness(ageInDays: 2) == .fresh)
    }

    @Test func anOutOfDateGuideIsShownWhileAFreshOneLoads() {
        #expect(Self.freshness(ageInDays: 4) == .stale)
        #expect(Self.freshness(ageInDays: 29) == .stale)
    }

    @Test func aGuideOlderThanAMonthIsNotShown() {
        #expect(Self.freshness(ageInDays: 31) == .expired)
    }
}
