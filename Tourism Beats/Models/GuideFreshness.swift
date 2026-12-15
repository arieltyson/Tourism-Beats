import Foundation

/// How a saved city guide may be used, from its age.
///
/// A guide that is out of date but not old is shown straight away while a
/// fresh one loads in the background. A response within a second keeps a
/// person's flow of thought, and the guides take 3 to 19 seconds to build on
/// a first visit (Nielsen, "Response Times: The 3 Important Limits"), while
/// restaurants and sights change slowly enough that a few weeks' delay is
/// rarely wrong.
enum GuideFreshness: Equatable {
    /// Recent enough to show with no refresh.
    case fresh
    /// Show it now, and refresh it in the background.
    case stale
    /// Too old to show, so wait for a fresh guide.
    case expired

    /// How long a saved guide may still be shown while it is refreshed.
    static let showableAge: TimeInterval = 60 * 60 * 24 * 30

    init(fetchedAt: Date, lifetime: TimeInterval, now: Date = .now) {
        let age = now.timeIntervalSince(fetchedAt)
        if age < lifetime {
            self = .fresh
        } else if age < Self.showableAge {
            self = .stale
        } else {
            self = .expired
        }
    }
}
