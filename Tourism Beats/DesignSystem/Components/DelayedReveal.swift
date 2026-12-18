import SwiftUI

/// Shows its content only once a wait is long enough to notice, so quick
/// loads never flash a loading indicator.
struct DelayedReveal<Content: View>: View {
    private let delay: Duration
    private let content: Content
    @State private var isVisible = false

    /// Images use a short delay because most are cached, and data that
    /// usually arrives within a second uses ``LoadingTokens/progressDelay``.
    init(after delay: Duration = ImageLoadingTokens.spinnerDelay, @ViewBuilder content: () -> Content) {
        self.delay = delay
        self.content = content()
    }

    var body: some View {
        content
            .opacity(isVisible ? 1 : 0)
            .task {
                do {
                    try await Task.sleep(for: self.delay)
                    isVisible = true
                } catch {
                    // The wait ended first; nothing to show.
                }
            }
    }
}
