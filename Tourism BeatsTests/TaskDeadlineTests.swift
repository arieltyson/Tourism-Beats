import Foundation
import Testing
@testable import Tourism_Beats

// MARK: - TaskDeadlineTests

struct TaskDeadlineTests {
    @Test func returnsTheValueWhenTheTaskFinishesInTime() async {
        let task = Task { 42 }

        #expect(await task.value(within: .seconds(5)) == 42)
    }

    @Test func givesUpAndCancelsASlowTask() async {
        let task = Task<Bool, Never> {
            await (try? Task.sleep(for: .seconds(60))) == nil
        }
        let clock = ContinuousClock()

        let start = clock.now
        let value = await task.value(within: .milliseconds(50))

        #expect(value == nil)
        #expect(clock.now - start < .seconds(5))
        // The sleep was interrupted, so the task saw its cancellation.
        #expect(await task.value)
    }

    @Test func givesUpOnTimeEvenWhenTheTaskIgnoresCancellation() async {
        // Like a translation or a lookup that only notices cancellation when
        // it's done, this task carries on for two seconds whatever happens.
        let task = Task<Int, Never> {
            await withCheckedContinuation { continuation in
                DispatchQueue.global().asyncAfter(deadline: .now() + 2) { continuation.resume(returning: 1) }
            }
        }
        let clock = ContinuousClock()

        let start = clock.now
        let value = await task.value(within: .milliseconds(50))

        #expect(value == nil)
        #expect(clock.now - start < .milliseconds(500))
    }
}
