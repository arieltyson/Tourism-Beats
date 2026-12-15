import SwiftUI
import Testing
@testable import Tourism_Beats
import UIKit

// MARK: - PickerSearchCancelTests

/// Cancelling a search leaves the list where it was.
///
/// The cuisine list used to slide under the title while searching and back
/// out when search was cancelled, which on a phone showed as a jump. The test
/// opens the real picker in a sheet, as the restaurant form does, starts and
/// cancels a search, and follows the first row as it is drawn on every frame.
@MainActor
@Suite(.serialized)
struct PickerSearchCancelTests {
    @Test func cancellingSearchKeepsTheCuisineListStill() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        let form = NavigationStack(path: .constant([0])) {
            Text("Form").navigationDestination(for: Int.self) { _ in
                RestaurantCuisinePickerView(cuisine: .constant(nil))
            }
        }
        let sheet = UIHostingController(rootView: form)
        sheet.modalPresentationStyle = .pageSheet
        root.present(sheet, animated: false)
        defer { root.dismiss(animated: false) }
        try await Task.sleep(for: .seconds(1))

        let navigation = try #require(Self.first(UINavigationController.self, in: sheet))
        let search = try #require(navigation.topViewController?.navigationItem.searchController)
        let list = try #require(Self.first(UICollectionView.self, in: sheet.view))
        let resting = Self.firstRowTop(of: list, in: window)

        search.isActive = true
        try await Task.sleep(for: .seconds(1))
        search.isActive = false

        var drawn: [CGFloat] = []
        let clock = ContinuousClock()
        let end = clock.now + .seconds(1)
        while clock.now < end {
            drawn.append(Self.firstRowTop(of: list, in: window))
            try await Task.sleep(for: .milliseconds(8))
        }

        let movement = (drawn.max() ?? resting) - (drawn.min() ?? resting)
        #expect(movement < 1, "The list moved \(movement) points as search was cancelled")
    }

    /// Where the first row's top is drawn, read from the layers as they are
    /// mid-animation rather than where they will end up.
    private static func firstRowTop(of list: UICollectionView, in window: UIWindow) -> CGFloat {
        let row = list.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))?.frame.minY ?? 0
        let layer = list.layer.presentation() ?? list.layer
        return layer.convert(CGPoint(x: 0, y: row), to: window.layer.presentation() ?? window.layer).y
    }

    private static func first<T: UIViewController>(_ type: T.Type, in controller: UIViewController) -> T? {
        if let match = controller as? T { return match }
        for child in controller.children {
            if let match = Self.first(type, in: child) { return match }
        }
        return nil
    }

    private static func first<T: UIView>(_ type: T.Type, in view: UIView) -> T? {
        if let match = view as? T { return match }
        for subview in view.subviews {
            if let match = Self.first(type, in: subview) { return match }
        }
        return nil
    }
}
