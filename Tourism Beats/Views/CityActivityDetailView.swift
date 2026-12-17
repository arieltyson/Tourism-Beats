import SwiftUI

// MARK: - CityActivityDetailView

struct CityActivityDetailView: View {
    let city: CityModel
    let activity: CityActivity

    @State private var viewModel: CityActivityDetailViewModel

    init(city: CityModel, activity: CityActivity) {
        self.city = city
        self.activity = activity
        _viewModel = State(
            initialValue: CityActivityDetailViewModel(activity: activity, city: city)
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SpacingTokens.large) {
                Self.Hero(
                    activity: self.activity,
                    city: self.city,
                    enrichedImageURL: self.viewModel.displayImageURL,
                    photoCredit: self.viewModel.photoCredit
                )
                Self.PracticalInfoCard(activity: self.activity)
                Self.DescriptionCard(
                    activity: self.activity,
                    enrichedSummary: self.viewModel.enrichedSummary,
                    enrichedDescription: self.viewModel.enrichedDescription,
                    isLoading: self.viewModel.isLoading
                )
                Self.LinkCard(
                    activity: self.activity,
                    city: self.city,
                    articleURL: self.viewModel.articleURL
                )
            }
            .padding(.horizontal, SpacingTokens.medium)
            .padding(.vertical, SpacingTokens.medium)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .background(Color.clear.ignoresSafeArea())
        .navigationTitle(self.activity.name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await self.viewModel.loadIfNeeded()
        }
    }
}

// MARK: - Hero

extension CityActivityDetailView {
    struct Hero: View {
        let activity: CityActivity
        let city: CityModel
        let enrichedImageURL: URL?
        let photoCredit: PhotoCredit?

        @Environment(\.colorScheme) private var scheme

        var body: some View {
            VStack(alignment: .leading, spacing: SpacingTokens.medium) {
                // The same artwork as the card, so the place looks the same
                // on both screens, with a photo the screen found once open.
                Color.clear
                    .aspectRatio(4 / 3, contentMode: .fit)
                    .overlay {
                        ActivityArtworkView(activity: self.activity.with(imageURL: self.enrichedImageURL))
                    }
                    .clipShape(.rect(cornerRadius: 20, style: .continuous))
                    .overlay(alignment: .bottomTrailing) {
                        if let photoCredit {
                            // The author and licence, as the photo's Creative
                            // Commons licence asks, linked to its Commons page.
                            Link(destination: photoCredit.filePage) {
                                Text(photoCredit.text)
                                    .font(TypographyTokens.footnote)
                                    .foregroundStyle(AppColors.onImagePrimary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.trailing)
                                    .padding(.horizontal, SpacingTokens.xSmall)
                                    .padding(.vertical, SpacingTokens.xxSmall)
                                    .background(
                                        AppColors.imageBadgeFill,
                                        in: .rect(cornerRadius: SpacingTokens.xSmall, style: .continuous)
                                    )
                            }
                            .padding(SpacingTokens.small)
                            .accessibilityHint("Opens the photo's page on Wikimedia Commons")
                        }
                    }

                VStack(alignment: .leading, spacing: SpacingTokens.xSmall) {
                    Text(self.activity.name)
                        .font(.largeTitle)
                        .bold()
                        .foregroundStyle(AppColors.label)
                        .multilineTextAlignment(.leading)

                    Text("\(self.activity.category) • \(self.city.displayName)")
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

    // MARK: - PracticalInfoCard

    private struct PracticalInfoCard: View {
        let activity: CityActivity

        @Environment(\.colorScheme) private var scheme

        private var rows: [(label: String, value: String)] {
            var result: [(String, String)] = []
            if let price = self.activity.price { result.append(("Cost", price)) }
            if let hours = self.activity.hours { result.append(("Hours", hours)) }
            if let tip = self.activity.timingTip { result.append(("Timing", tip)) }
            if let location = self.activity.locationSummary { result.append(("Location", location)) }
            return result
        }

        var body: some View {
            if !self.rows.isEmpty {
                VStack(alignment: .leading, spacing: SpacingTokens.small) {
                    Text("Plan Your Visit")
                        .font(TypographyTokens.sectionHeader)
                        .bold()
                        .foregroundStyle(AppColors.label)

                    ForEach(Array(self.rows.enumerated()), id: \.offset) { index, row in
                        if index > 0 { Divider() }

                        LabeledContent(row.label) {
                            Text(row.value)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                }
                .font(TypographyTokens.body)
                .foregroundStyle(AppColors.label)
                .padding(SpacingTokens.medium)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .overlay {
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .strokeBorder(
                                    AppColors.glassBorder(for: self.scheme),
                                    lineWidth: 1
                                )
                        }
                        .shadow(
                            color: AppColors.glassShadow(for: self.scheme),
                            radius: 16,
                            y: 10
                        )
                }
            }
        }
    }

    // MARK: - DescriptionCard

    private struct DescriptionCard: View {
        let activity: CityActivity
        let enrichedSummary: String?
        let enrichedDescription: String?
        let isLoading: Bool

        @Environment(\.colorScheme) private var scheme

        private var displaySummary: String {
            self.enrichedSummary ?? self.activity.summary
        }

        var body: some View {
            VStack(alignment: .leading, spacing: SpacingTokens.small) {
                Text("About")
                    .font(TypographyTokens.sectionHeader)
                    .bold()
                    .foregroundStyle(AppColors.label)

                if let description = self.enrichedDescription {
                    Text(description)
                        .font(TypographyTokens.cardLabel)
                        .foregroundStyle(AppColors.secondaryLabel)
                        .italic()
                }

                if self.isLoading {
                    HStack(spacing: SpacingTokens.xSmall) {
                        ProgressView()
                        Text("Loading details…")
                            .font(TypographyTokens.cardLabel)
                            .foregroundStyle(AppColors.secondaryLabel)
                    }
                } else {
                    Text(self.displaySummary)
                        .font(TypographyTokens.body)
                        .foregroundStyle(AppColors.label)
                }

                if let directions = self.activity.directions {
                    Label(directions, systemImage: "location.fill")
                        .font(TypographyTokens.cardLabel)
                        .foregroundStyle(AppColors.secondaryLabel)
                }
            }
            .padding(SpacingTokens.medium)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .strokeBorder(
                                AppColors.glassBorder(for: self.scheme),
                                lineWidth: 1
                            )
                    }
                    .shadow(
                        color: AppColors.glassShadow(for: self.scheme),
                        radius: 16,
                        y: 10
                    )
            }
        }
    }

    // MARK: - LinkCard

    struct LinkCard: View {
        let activity: CityActivity
        let city: CityModel
        var articleURL: URL?

        @Environment(\.colorScheme) private var scheme

        private var hasLinks: Bool {
            self.activity.mapsURL(in: self.city) != nil
                || self.activity.officialURL != nil
                || self.articleURL != nil
        }

        var body: some View {
            if self.hasLinks {
                VStack(alignment: .leading, spacing: SpacingTokens.small) {
                    Text("Links")
                        .font(TypographyTokens.sectionHeader)
                        .bold()
                        .foregroundStyle(AppColors.label)

                    // Getting there is what most people come for, so it leads.
                    if let mapsURL = self.activity.mapsURL(in: self.city) {
                        Link(destination: mapsURL) {
                            Self.LinkLabel(
                                title: "Open in Google Maps",
                                subtitle: self.activity.address ?? self.activity.name,
                                systemImage: "map.fill"
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens in Google Maps")
                    }

                    if let officialURL = self.activity.officialURL {
                        Link(destination: officialURL) {
                            Self.LinkLabel(
                                title: "Official Site",
                                subtitle: officialURL.host ?? officialURL.absoluteString,
                                systemImage: "safari"
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    if let articleURL {
                        Link(destination: articleURL) {
                            Self.LinkLabel(
                                title: "Wikipedia",
                                subtitle: self.activity.name,
                                systemImage: "book.pages.fill"
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(SpacingTokens.medium)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .overlay {
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .strokeBorder(
                                    AppColors.glassBorder(for: self.scheme),
                                    lineWidth: 1
                                )
                        }
                        .shadow(
                            color: AppColors.glassShadow(for: self.scheme),
                            radius: 16,
                            y: 10
                        )
                }
            }
        }
    }
}

// MARK: - LinkLabel

extension CityActivityDetailView.LinkCard {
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
                        .lineLimit(1)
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
