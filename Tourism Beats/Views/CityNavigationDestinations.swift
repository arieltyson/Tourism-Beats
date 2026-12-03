import SwiftUI

// MARK: - CityNavigationDestinations

/// Lets a navigation stack open a city's pages.
///
/// Each tab that shows cities pushes them onto its own stack, so opening a
/// city never switches tabs, and Back returns to where the city was chosen.
struct CityNavigationDestinations: ViewModifier {
    func body(content: Content) -> some View {
        content
            .navigationDestination(for: CityModel.self) { city in
                CityContainerView(city: city)
            }
            .navigationDestination(for: MusicRoute.self) { route in
                MusicView(city: route.city)
            }
    }
}

extension View {
    /// Lets this navigation stack open a city's pages.
    func cityNavigationDestinations() -> some View {
        self.modifier(CityNavigationDestinations())
    }
}
