import SwiftUI

// MARK: - CityRestaurantDetailView

struct CityRestaurantDetailView: View {
    let city: CityModel
    let restaurant: CityRestaurant

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SpacingTokens.large) {
                Self.Hero(restaurant: self.restaurant, city: self.city)
                // Only what sets this place apart; a restaurant with nothing
                // specific known shows neither card rather than filler.
                if let summary = self.restaurant.summary {
                    Self.RecommendationCard(
                        summary: summary,
                        wikipediaURL: self.restaurant.wikipediaURL,
                        guideURL: self.restaurant.guideURL
                    )
                }
                if let bestDish = self.restaurant.bestDish {
                    Self.BestDishCard(dish: bestDish)
                }
                Self.LinkCard(restaurant: self.restaurant, city: self.city)
            }
            .padding(.horizontal, SpacingTokens.medium)
            .padding(.vertical, SpacingTokens.medium)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .background(Color.clear.ignoresSafeArea())
        .navigationTitle(self.restaurant.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension CityRestaurantDetailView {
    struct Hero: View {
        let restaurant: CityRestaurant
        let city: CityModel

        @Environment(\.colorScheme) private var scheme

        var body: some View {
            VStack(alignment: .leading, spacing: SpacingTokens.medium) {
                Self.HeroArtwork(restaurant: self.restaurant)

                VStack(alignment: .leading, spacing: SpacingTokens.xSmall) {
                    Text(self.restaurant.name)
                        .font(.largeTitle)
                        .bold()
                        .foregroundStyle(AppColors.label)
                        .multilineTextAlignment(.leading)

                    Text("\(self.restaurant.displayCuisine) • \(self.city.displayName)")
                        .font(TypographyTokens.cardLabel)
                        .foregroundStyle(AppColors.secondaryLabel)
                }
            }
            .padding(SpacingTokens.medium)
            .background {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .strokeBorder(
                                AppColors.glassBorder(for: self.scheme),
                                lineWidth: 1
                            )
                    }
                    .shadow(
                        color: AppColors.glassShadow(for: self.scheme),
                        radius: 18,
                        y: 12
                    )
            }
        }
    }

    private struct RecommendationCard: View {
        let summary: String
        let wikipediaURL: URL?
        let guideURL: URL?

        var body: some View {
            VStack(alignment: .leading, spacing: SpacingTokens.small) {
                Text("Why It's Recommended")
                    .font(TypographyTokens.sectionHeader)
                    .bold()
                    .foregroundStyle(AppColors.label)

                Text(self.summary)
                    .font(TypographyTokens.body)
                    .foregroundStyle(AppColors.label)

                // Wikipedia's and Wikivoyage's words are shared under CC BY-SA,
                // which asks for credit and a link back to each.
                if let credit = self.credit {
                    Text(credit)
                        .font(TypographyTokens.footnote)
                        .foregroundStyle(AppColors.secondaryLabel)
                        .tint(AppColors.secondaryLabel)
                }
            }
            .detailCard()
        }

        /// "From Wikipedia and Wikivoyage", each name a link to its page.
        private var credit: AttributedString? {
            let links = [("Wikipedia", self.wikipediaURL), ("Wikivoyage", self.guideURL)]
                .compactMap { name, url in url.map { "[\(name)](\($0.absoluteString))" } }
            guard !links.isEmpty else { return nil }
            return try? AttributedString(markdown: "From " + links.joined(separator: " and "))
        }
    }

    /// The one dish the guide singles out, on a single line.
    private struct BestDishCard: View {
        let dish: String

        var body: some View {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: SpacingTokens.small) {
                    self.title
                    Spacer(minLength: SpacingTokens.small)
                    self.name
                        .multilineTextAlignment(.trailing)
                }
                VStack(alignment: .leading, spacing: SpacingTokens.xxSmall) {
                    self.title
                    self.name
                }
            }
            .detailCard()
            .accessibilityElement(children: .combine)
        }

        private var title: some View {
            Text("Best Dish")
                .font(TypographyTokens.sectionHeader)
                .bold()
                .foregroundStyle(AppColors.label)
        }

        private var name: some View {
            Text(self.dish)
                .font(TypographyTokens.body.weight(.semibold))
                .foregroundStyle(AppColors.accent)
        }
    }

    struct LinkCard: View {
        let restaurant: CityRestaurant
        let city: CityModel

        var body: some View {
            if self.restaurant.websiteURL != nil
                || self.restaurant.mapsURL(in: self.city) != nil
                || self.restaurant.sourceURL != nil
            {
                VStack(alignment: .leading, spacing: SpacingTokens.small) {
                    Text("Links")
                        .font(TypographyTokens.sectionHeader)
                        .bold()
                        .foregroundStyle(AppColors.label)

                    // Directions are what most people come for, so they lead.
                    if let mapsURL = self.restaurant.mapsURL(in: self.city) {
                        Link(destination: mapsURL) {
                            Self.LinkLabel(
                                title: "Open in Google Maps",
                                subtitle: self.restaurant.address ?? self.restaurant.name,
                                systemImage: "map.fill"
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    if let websiteURL = self.restaurant.websiteURL {
                        Link(destination: websiteURL) {
                            Self.LinkLabel(
                                title: "Website",
                                subtitle: websiteURL.host ?? websiteURL.absoluteString,
                                systemImage: "safari"
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    if let sourceURL = self.restaurant.sourceURL {
                        Link(destination: sourceURL) {
                            Self.LinkLabel(
                                title: "Map Source",
                                subtitle: self.restaurant.sourceName,
                                systemImage: "globe.europe.africa.fill"
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .detailCard()
            }
        }
    }
}

extension CityRestaurantDetailView.Hero {
    private struct HeroArtwork: View {
        let restaurant: CityRestaurant

        var body: some View {
            ZStack {
                if self.restaurant.latitude != nil, self.restaurant.longitude != nil {
                    RestaurantPreviewImage(
                        restaurant: self.restaurant,
                        snapshotSize: CGSize(width: 360, height: 270)
                    )
                } else {
                    LinearGradient(
                        colors: [
                            AppColors.coral.opacity(0.78),
                            AppColors.gold.opacity(0.74),
                            AppColors.magenta.opacity(0.66)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
            .overlay(alignment: .topLeading) {
                if let cuisine = self.restaurant.cuisine {
                    Text(cuisine)
                        .font(TypographyTokens.footnote)
                        .bold()
                        .textCase(.uppercase)
                        .foregroundStyle(AppColors.onImagePrimary)
                        .padding(.horizontal, SpacingTokens.small)
                        .padding(.vertical, SpacingTokens.xxSmall)
                        .background(AppColors.imageBadgeFill, in: Capsule())
                        .padding(SpacingTokens.medium)
                }
            }
            .clipShape(.rect(cornerRadius: 20, style: .continuous))
            .aspectRatio(4 / 3, contentMode: .fit)
        }
    }
}

extension CityRestaurantDetailView.LinkCard {
    private struct LinkLabel: View {
        let title: String
        let subtitle: String
        let systemImage: String

        var body: some View {
            HStack(spacing: SpacingTokens.small) {
                Image(systemName: self.systemImage)
                    .foregroundStyle(AppColors.coral)

                VStack(alignment: .leading, spacing: SpacingTokens.xxSmall) {
                    Text(self.title)
                        .font(TypographyTokens.cardLabel)
                        .bold()
                        .foregroundStyle(AppColors.label)

                    Text(self.subtitle)
                        .font(TypographyTokens.footnote)
                        .foregroundStyle(AppColors.secondaryLabel)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)

                Image(systemName: "arrow.up.right")
                    .foregroundStyle(AppColors.secondaryLabel)
            }
            .padding(.horizontal, SpacingTokens.xSmall)
            .padding(.vertical, SpacingTokens.small)
            .background(
                AppColors.surfaceSecondary.opacity(0.92),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
        }
    }
}

// MARK: - Detail card

private extension View {
    /// The glass panel each section of the page sits on.
    func detailCard() -> some View {
        self.modifier(DetailCardStyle())
    }
}

private struct DetailCardStyle: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .padding(SpacingTokens.medium)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .strokeBorder(AppColors.glassBorder(for: self.scheme), lineWidth: 1)
                    }
                    .shadow(color: AppColors.glassShadow(for: self.scheme), radius: 16, y: 10)
            }
    }
}
