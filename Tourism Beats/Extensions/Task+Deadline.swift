import Foundation
import Synchronization

extension Task where Failure == Never {
    /// The task's value if it finishes within `timeout`. Otherwise the task is
    /// cancelled and `nil` is returned at the deadline, so a slow optional
    /// source can't hold up a result that's already good enough to show.
    ///
    /// The answer doesn't wait for the task to wind down, because some work,
    /// such as a translation, only notices cancellation when it's done. A task
    /// group can't do this, since it always waits for every child.
    func value(within timeout: Duration) async -> Success? {
        let outcome = Mutex<CheckedContinuation<Success?, Never>?>(nil)
        let finish: @Sendable (Success?) -> Void = { value in
            outcome.withLock { continuation in
                continuation?.resume(returning: value)
                continuation = nil
            }
        }

        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                outcome.withLock { $0 = continuation }
                Task<Void, Never> { await finish(self.value) }
                Task<Void, Never> {
                    try? await ContinuousClock().sleep(for: timeout)
                    self.cancel()
                    finish(nil)
                }
            }
        } onCancel: {
            // Someone waiting gave up, so the work isn't needed either.
            self.cancel()
            finish(nil)
        }
    }
}
