import SwiftUI

// MARK: - CityActivitiesView

struct CityActivitiesView: View {
    let city: CityModel

    @State private var viewModel: CityActivitiesViewModel

    init(city: CityModel) {
        self.city = city
        _viewModel = State(initialValue: CityActivitiesViewModel(city: city))
    }

    var body: some View {
        VStack(spacing: SpacingTokens.medium) {
            Self.HeroCard(city: self.city)

            VStack(spacing: 0) {
                if self.viewModel.isLoading, self.viewModel.activities.isEmpty {
                    CardGridLoadingState()
                } else if self.viewModel.activities.isEmpty {
                    Self.EmptyState(
                        message: self.viewModel.statusMessage
                            ?? "No activity guide is available for \(self.city.name) right now.",
                        refreshAction: {
                            Task {
                                await self.viewModel.refresh()
                            }
                        }
                    )
                } else {
                    Self.ActivityGrid(
                        city: self.city,
                        activities: self.viewModel.activities
                    )
                }
            }
            .padding(.horizontal, SpacingTokens.xSmall)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, SpacingTokens.medium)
        .padding(.top, SpacingTokens.small)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .scrollsAtAccessibilitySizes()
        .background(Color.clear.ignoresSafeArea())
        .safeAreaPadding(.bottom, SpacingTokens.medium)
        .task(id: self.city.id) {
            await self.viewModel.loadIfNeeded()
        }
    }
}

extension CityActivitiesView {
    private struct HeroCard: View {
        let city: CityModel

        @Environment(\.colorScheme) private var scheme

        var body: some View {
            HStack(alignment: .center, spacing: SpacingTokens.small) {
                ZStack {
                    Circle()
                        .fill(AppColors.gold.opacity(0.24))

                    Image(systemName: "figure.walk.motion")
                        .font(.headline)
                        .foregroundStyle(AppColors.gold)
                }
                .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: SpacingTokens.xxSmall) {
                    Text("Top Activities")
                        .font(TypographyTokens.sectionHeader)
                        .bold()
                        .foregroundStyle(AppColors.label)

                    Text(self.city.displayName)
                        .font(TypographyTokens.cardLabel)
                        .foregroundStyle(AppColors.secondaryLabel)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)
            }
            .padding(SpacingTokens.medium)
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

    private struct EmptyState: View {
        let message: String
        let refreshAction: () -> Void

        var body: some View {
            Spacer(minLength: 0)

            ContentUnavailableView {
                Label("No Activities Yet", systemImage: "binoculars")
            } description: {
                Text(self.message)
            } actions: {
                Button("Try Again", action: self.refreshAction)
            }

            Spacer(minLength: 0)
        }
    }

    private struct ActivityGrid: View {
        let city: CityModel
        let activities: [CityActivity]

        var body: some View {
            FillingCardGrid(itemCount: self.activities.count) { index in
                CityActivitiesView.CardSlot(city: self.city, activity: self.activities[index])
            }
        }
    }

    private struct CardSlot: View {
        let city: CityModel
        let activity: CityActivity

        var body: some View {
            NavigationLink(
                value: CityActivityRoute(city: self.city, activity: self.activity)
            ) {
                ActivityCard(activity: self.activity)
            }
            .buttonStyle(.plain)
        }
    }

    struct ActivityCard: View {
        let activity: CityActivity

        @Environment(\.colorScheme) private var scheme

        var body: some View {
            Color.clear
                .overlay {
                    ActivityArtworkView(activity: self.activity)
                }
                .overlay {
                    LinearGradient(
                        colors: [
                            AppColors.imageScrimTop.opacity(0.02),
                            AppColors.imageScrimMid.opacity(0.52),
                            AppColors.imageScrimBottom
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
                .overlay(alignment: .bottomLeading) {
                    Text(self.activity.name)
                        .font(.headline)
                        .bold()
                        .foregroundStyle(AppColors.onImagePrimary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                        .padding([.horizontal, .top], SpacingTokens.small)
                        .padding(.bottom, GuideCardTokens.nameBottomInset)
                }
                .clipShape(.rect(cornerRadius: GuideCardTokens.cornerRadius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: GuideCardTokens.cornerRadius, style: .continuous)
                        .strokeBorder(
                            AppColors.glassBorder(for: self.scheme),
                            lineWidth: GuideCardTokens.borderWidth
                        )
                }
                // The artwork covers the whole card, so a blur behind it
                // would never show; an opaque outline casts the shadow.
                .cardShadow(
                    cornerRadius: GuideCardTokens.cornerRadius,
                    color: AppColors.glassShadow(for: self.scheme),
                    radius: GuideCardTokens.shadowRadius,
                    y: GuideCardTokens.shadowY
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(self.activity.name)
                .accessibilityHint("Opens the full activity details")
                .accessibilityIdentifier("ActivityCard")
        }
    }
}
