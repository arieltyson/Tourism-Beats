import Foundation

// MARK: - LoadingTokens

/// When a wait gets a progress indicator.
enum LoadingTokens {
    /// Data that usually arrives within a second, such as a city's weather,
    /// shows progress only past this. Below a second people's flow of thought
    /// stays uninterrupted, and an indicator that flashes up and away only
    /// draws attention to a wait they wouldn't have noticed (see
    /// `docs/engineering/weather-latency-research.md`).
    static let progressDelay: Duration = .seconds(1)
}
