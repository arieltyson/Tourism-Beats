import SwiftUI

// MARK: - WalkabilityViewModel

@MainActor
@Observable
final class WalkabilityViewModel {
    private(set) var walkability: WalkabilityModel?
    private(set) var isLoading = true
    private(set) var errorMessage: String?
    /// A short walk through the core, for cities whose Walk Score makes the
    /// core easy to see on foot.
    private(set) var walkingRoute: WalkingRoute?

    @ObservationIgnored let city: CityModel
    @ObservationIgnored private let service: WalkabilityProtocol
    @ObservationIgnored private let routes: WalkingRouteProviding

    init(
        city: CityModel,
        service: WalkabilityProtocol = WalkabilityService(),
        routes: WalkingRouteProviding = WalkingRouteDirectory.bundled
    ) {
        self.city = city
        self.service = service
        self.routes = routes
    }

    /// Loads the scores once, when the view appears; creating the model
    /// does no work, so rebuilding the view never starts another request.
    func load() async {
        guard self.walkability == nil else { return }
        self.isLoading = true
        self.errorMessage = nil
        do {
            let walkability = try await self.service.fetchWalkability(
                city: self.city.name,
                administrativeArea: self.city.administrativeArea,
                countryCode: self.city.country.code
            )
            if walkability.walkScore >= WalkingRouteDirectory.minimumWalkScore {
                self.walkingRoute = await self.routes.route(
                    city: self.city.name,
                    administrativeArea: self.city.administrativeArea,
                    countryCode: self.city.country.code
                )
            }
            // Set last, so the scores and the way into the route appear together.
            self.walkability = walkability
        } catch is CancellationError {
            // The page went away mid-load; the next appearance tries again.
        } catch {
            self.errorMessage = "Walkability data unavailable."
        }
        self.isLoading = false
    }

    // MARK: - Score Colors

    func walkScoreColor(_ score: Int) -> Color {
        switch score {
        case 90...:
            .green
        case 70 ..< 90:
            AppColors.safe
        case 50 ..< 70:
            .yellow
        case 25 ..< 50:
            .orange
        default:
            .red
        }
    }

    func transitScoreColor(_ score: Int) -> Color {
        switch score {
        case 90...:
            .green
        case 70 ..< 90:
            AppColors.safe
        case 50 ..< 70:
            .yellow
        case 25 ..< 50:
            .orange
        default:
            .red
        }
    }
}
