import CoreLocation
import SwiftUI
@preconcurrency import WeatherKit

struct WeatherView: View {
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.locale) private var locale
    @State private var viewModel: WeatherViewModel

    @State private var attribution: WeatherAttribution?

    private var prefersMetric: Bool {
        self.locale.prefersCelsius
    }

    init(city: CityModel, store: CityWeatherStore = .shared) {
        _viewModel = State(initialValue: WeatherViewModel(city: city, store: store))
        _attribution = State(initialValue: store.knownAttribution)
    }

    /// Stands in for the weather while it loads, in the same shape, so the
    /// card doesn't move when the real reading arrives.
    private static let placeholder = WeatherDisplayInfo(
        condition: "Partly Cloudy",
        iconName: "cloud.sun.fill",
        temperatureCelsius: "20 °C",
        temperatureFahrenheit: "68 °F"
    )

    var body: some View {
        Group {
            switch self.viewModel.state {
            case .loading:
                self.reading(Self.placeholder)
                    .redacted(reason: .placeholder)
                    .overlay {
                        DelayedReveal(after: LoadingTokens.progressDelay) {
                            ProgressView()
                                .tint(AppColors.label)
                                .progressViewStyle(.circular)
                        }
                    }
            case let .loaded(info):
                self.reading(info)
            case let .failed(error):
                self.failure(error)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(
                    self.reduceTransparency
                        ? AnyShapeStyle(AppColors.surfaceSecondary)
                        : AnyShapeStyle(.ultraThinMaterial)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    .white.opacity(self.reduceTransparency ? 0.06 : 0.10),
                                    AppColors.info.opacity(self.reduceTransparency ? 0.06 : 0.10)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
                // Cast by the glass, not the whole card, so it needs no offscreen pass.
                .shadow(
                    color: AppColors.glassShadow(for: self.colorScheme),
                    radius: 12,
                    y: 6
                )
        }
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(
                    AppColors.glassBorder(for: self.colorScheme),
                    lineWidth: 0.8
                )
        }
        // A failed card keeps its Try Again button reachable; otherwise the
        // card reads as one element.
        .accessibilityElement(children: self.isFailed ? .contain : .ignore)
        .accessibilityLabel("Weather")
        .accessibilityValue(self.accessibilityDescription)
        .task {
            async let weather: Void = self.viewModel.load()
            async let attribution = CityWeatherStore.shared.attribution()
            self.attribution = await attribution
            await weather
        }
        .motionSensitiveAnimation(
            .easeInOut,
            reduced: .linear(duration: 0.01),
            value: self.viewModel.state
        )
    }

    private var isFailed: Bool {
        if case .failed = self.viewModel.state { return true }
        return false
    }

    private func reading(_ info: WeatherDisplayInfo) -> some View {
        VStack(spacing: 6) {
            Text(info.condition)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppColors.label)
                .lineLimit(self.dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                .minimumScaleFactor(self.dynamicTypeSize.isAccessibilitySize ? 1 : 0.5)
                .multilineTextAlignment(.center)
                .fixedSize(
                    horizontal: false,
                    vertical: self.dynamicTypeSize.isAccessibilitySize
                )

            Image(systemName: info.iconName)
                .resizable()
                .scaledToFit()
                .frame(width: 32, height: 32)
                .foregroundStyle(AppColors.label)

            VStack(spacing: 2) {
                Text(info.temperatureCelsius)
                    .font(.subheadline)
                    .fontWeight(self.prefersMetric ? .semibold : .regular)
                    .opacity(self.prefersMetric ? 1.0 : 0.6)

                Text(info.temperatureFahrenheit)
                    .font(.caption)
                    .fontWeight(self.prefersMetric ? .regular : .semibold)
                    .opacity(self.prefersMetric ? 0.6 : 1.0)
            }
            .foregroundStyle(AppColors.label)

            self.credit
        }
    }

    /// The Apple Weather mark and legal link, which Apple asks every weather
    /// display to carry. The mark's space is kept while it loads, so the card
    /// doesn't shift, and it shows no spinner of its own.
    private var credit: some View {
        HStack(spacing: 4) {
            AsyncImage(url: self.logoURL(for: self.colorScheme)) { image in
                image
                    .resizable()
                    .scaledToFit()
            } placeholder: {
                Color.clear
            }
            .frame(width: 44, height: 8)

            if let attribution {
                Link("Legal", destination: attribution.legalPageURL)
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryLabel)
            }
        }
        .padding(.top, 2)
    }

    private func failure(_ error: WeatherLoadError) -> some View {
        VStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.title3)
                .foregroundStyle(AppColors.caution)
                .accessibilityHidden(true)
            Text(Self.message(for: error))
                .font(.caption)
                .foregroundStyle(AppColors.label)
                .multilineTextAlignment(.center)
            Button("Try Again") {
                Task { await self.viewModel.retry() }
            }
            .font(.caption.weight(.semibold))
            .buttonStyle(.bordered)
            .buttonBorderShape(.roundedRectangle)
            .tint(AppColors.label)
        }
    }

    private static func message(for error: WeatherLoadError) -> String {
        switch error {
        case .timedOut: "The weather is taking too long."
        case .unavailable: "Couldn't load the weather."
        }
    }

    private func logoURL(for colorScheme: ColorScheme) -> URL? {
        guard let attribution else { return nil }

        return colorScheme == .dark
            ? attribution.combinedMarkDarkURL : attribution.combinedMarkLightURL
    }

    private var accessibilityDescription: String {
        switch self.viewModel.state {
        case .loading:
            "Loading weather"
        case let .loaded(info):
            "\(info.condition), \(self.prefersMetric ? info.temperatureCelsius : info.temperatureFahrenheit)"
        case let .failed(error):
            Self.message(for: error)
        }
    }
}
