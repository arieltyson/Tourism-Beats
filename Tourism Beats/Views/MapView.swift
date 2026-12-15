import MapKit
import SwiftUI

// MARK: - MapView

struct MapView: UIViewControllerRepresentable {
    @Binding var selectedCity: CityModel?
    @Binding var showAlert: Bool
    @Binding var camera: MapCamera
    @Binding var lastRegion: MKCoordinateRegion?
    let cities: [CityModel]
    /// Height of controls floating over the bottom of the map. It extends
    /// the map's safe area, so MapKit keeps its logo and legal link above them.
    let bottomOverlayHeight: CGFloat
    let onCitySelected: (CityModel) -> Void

    // Build a name → city dictionary once for fast selection.
    private let cityByName: [String: CityModel]

    init(
        selectedCity: Binding<CityModel?>,
        showAlert: Binding<Bool>,
        camera: Binding<MapCamera>,
        lastRegion: Binding<MKCoordinateRegion?>,
        cities: [CityModel],
        bottomOverlayHeight: CGFloat = 0,
        onCitySelected: @escaping (CityModel) -> Void
    ) {
        _selectedCity = selectedCity
        _showAlert = showAlert
        _camera = camera
        _lastRegion = lastRegion
        self.cities = cities
        self.bottomOverlayHeight = bottomOverlayHeight
        self.onCitySelected = onCitySelected
        self.cityByName = cities.reduce(into: [:]) { partialResult, city in
            partialResult[Self.annotationTitle(for: city)] = city
        }
    }

    func makeUIViewController(context: Context) -> MapContainerViewController {
        let controller = MapContainerViewController()
        let mapView = controller.mapView
        mapView.delegate = context.coordinator
        mapView.preferredConfiguration = MKStandardMapConfiguration(emphasisStyle: .muted)
        mapView.overrideUserInterfaceStyle = .dark
        mapView.setRegion(self.camera.region, animated: false)
        mapView.accessibilityLabel = "Map of destinations"
        mapView.accessibilityHint = "Select a city pin to open destination details"
        mapView.register(
            CityMarkerAnnotationView.self,
            forAnnotationViewWithReuseIdentifier: MKMapViewDefaultAnnotationViewReuseIdentifier
        )
        mapView.register(
            MKMarkerAnnotationView.self,
            forAnnotationViewWithReuseIdentifier: MKMapViewDefaultClusterAnnotationViewReuseIdentifier
        )

        // Add all pins
        for city in self.cities {
            let pin = MKPointAnnotation()
            pin.title = Self.annotationTitle(for: city)
            pin.coordinate = city.coordinate
            mapView.addAnnotation(pin)
        }
        return controller
    }

    func updateUIViewController(_ controller: MapContainerViewController, context _: Context) {
        if controller.additionalSafeAreaInsets.bottom != self.bottomOverlayHeight {
            controller.additionalSafeAreaInsets.bottom = self.bottomOverlayHeight
        }

        let uiView = controller.mapView

        if !uiView.region.isApproximatelyEqual(to: self.camera.region) {
            uiView.setRegion(self.camera.region, animated: self.camera.animated)
        }

        if self.selectedCity == nil, !self.showAlert,
           !uiView.selectedAnnotations.isEmpty
        {
            for selectedAnnotation in uiView.selectedAnnotations {
                uiView.deselectAnnotation(selectedAnnotation, animated: true)
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    private static func annotationTitle(for city: CityModel) -> String {
        city.displayName
    }

    @MainActor
    class Coordinator: NSObject, MKMapViewDelegate {
        var parent: MapView
        init(_ parent: MapView) { self.parent = parent }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            // Every city shares one reusable, clustering marker, so zooming
            // out groups hundreds of pins instead of building a view for each.
            guard !(annotation is MKUserLocation) else { return nil }
            let identifier = annotation is MKClusterAnnotation
                ? MKMapViewDefaultClusterAnnotationViewReuseIdentifier
                : MKMapViewDefaultAnnotationViewReuseIdentifier
            return mapView.dequeueReusableAnnotationView(withIdentifier: identifier, for: annotation)
        }

        func mapView(
            _: MKMapView,
            clusterAnnotationForMemberAnnotations memberAnnotations: [MKAnnotation]
        ) -> MKClusterAnnotation {
            let cluster = MKClusterAnnotation(memberAnnotations: memberAnnotations)
            cluster.title = String(
                localized: "\(memberAnnotations.count) cities",
                comment: "Spoken and shown for a group of city pins on the map"
            )
            return cluster
        }

        func mapView(_ mapView: MKMapView, didSelect annotation: MKAnnotation) {
            if let cluster = annotation as? MKClusterAnnotation {
                // A group opens out into its cities rather than being chosen.
                mapView.deselectAnnotation(cluster, animated: false)
                mapView.showAnnotations(cluster.memberAnnotations, animated: !UIAccessibility.isReduceMotionEnabled)
                return
            }
            guard
                let name = annotation.title ?? nil,
                let city = parent.cityByName[name]
            else { return }

            self.parent.lastRegion = mapView.region
            self.parent.camera = .tappingPin(
                at: city.coordinate,
                from: mapView.region,
                reduceMotion: UIAccessibility.isReduceMotionEnabled
            )
            self.parent.selectedCity = city
            self.parent.showAlert = true
        }

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated _: Bool) {
            Task { @MainActor in
                guard self.parent.lastRegion == nil else { return }
                guard !self.parent.showAlert else { return }
                await Task.yield()
                self.parent.camera = MapCamera(region: mapView.region, animated: false)
            }
        }
    }
}

extension MKCoordinateRegion {
    func isApproximatelyEqual(
        to other: MKCoordinateRegion,
        tolerance: Double = 0.000_1
    ) -> Bool {
        abs(center.latitude - other.center.latitude) < tolerance
            && abs(center.longitude - other.center.longitude) < tolerance
            && abs(span.latitudeDelta - other.span.latitudeDelta) < tolerance
            && abs(span.longitudeDelta - other.span.longitudeDelta) < tolerance
    }
}
