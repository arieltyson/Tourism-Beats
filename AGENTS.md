# Project

Tourism Beats is a SwiftUI travel guide and trip planner for iPhone covering 545 cities, with a flight countdown widget. [README.md](README.md) describes the features and architecture, [PRIVACY.md](PRIVACY.md) what the app collects, which is as little as possible, and [docs/engineering](docs/engineering/device-profiling-2026-12.md) records profiling and the fixes it led to.

## Checks

`dev-harness verify` runs the jobs in [dev-harness.json](dev-harness.json), and only jobs whose folders changed run again.

| Job | What it runs |
| --- | --- |
| ios | `xcodebuild test` for `Tourism BeatsTests` on the "Tourism Beats Check" simulator, which builds the app and the widget. Tests run one at a time, so a failure's log names the expectation that failed |
| lint | `swiftlint lint` on the app's source, which fails on errors and lists warnings |

The UI tests in `Tourism BeatsUITests` aren't part of the checks, because suites such as `CityPagerUITests` take 5 to 20 minutes and sometimes hang on this Mac, and the owner checks touch and scrolling on a phone. Run a single UI test case only when asked.

The build needs four files and folders that Git ignores, which the harness copies into its checked copy. They are `Tourism Beats/Security/Secrets.swift` and the app icon, Apple Music logo and Spotify logo sets in `Tourism Beats/Resources/Assets.xcassets`. If the simulator is missing, create it with `xcrun simctl create "Tourism Beats Check" com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro <iOS runtime>`. If macOS keeps reporting that PosterBoard quit unexpectedly while tests run, the simulator's saved wallpaper data is corrupt, so shut it down and erase it with `xcrun simctl erase "Tourism Beats Check"`, which loses nothing because each run reinstalls the app. The repository is public and has no GitHub workflows, so these local checks are the only ones.

To ship a build, `dev-harness release` archives the app with its widget and uploads it to App Store Connect from a pushed commit that passed `dev-harness verify --push`, using the `release` settings in [dev-harness.json](dev-harness.json), and then tags the commit as `vVERSION+BUILD`. The app-store skill takes it from there in App Store Connect.

## Conventions

- The app targets iOS 26 and later with Swift 6 strict concurrency, MVVM with `@Observable` view models on the main actor, and actor-based services.
- Tests use Swift Testing (`@Test`, `#expect`) and live in `Tourism BeatsTests`. When iterating, run only the suites that apply with `dev-harness run ios -- -only-testing:"Tourism BeatsTests/<Suite>"`, which uses the ios job's own build settings on the working folder and keeps its build warm between runs. To run on a connected iPhone, add `--set destination=id=<device id>` before the `--`, and `-allowProvisioningUpdates` after it.
- City data lives in `Tourism Beats/Resources/cities.json`, and the scripts in `Scripts` generate airports, bundled city thumbnails and the walking routes. A city whose Walk Score reaches 90 needs a route in `Scripts/generate_walking_routes.py`, which a test checks. The script caches OpenStreetMap responses in `Scripts/.overpass-cache`, so rerunning it changes only what you change. Before a release, run `Scripts/generate_restaurant_awards.sh`, which rebuilds the restaurant awards the app ships with from Wikidata in about six minutes, using the app's own Wikidata code on the check simulator.
- `Scripts/measure_activity_artwork.sh` measures how many of the first ten activity cards show a photo across a fixed sample of thirty cities, with the app's own pipeline on the check simulator, and `Scripts/measure_activity_artwork.sh HEAD~1` measures an earlier commit with the same measurement, so a change to where photos come from can be compared before and after. The live sources don't always answer in time, so compare runs on the cities marked `complete=true` in both. Results are kept in [the artwork research note](docs/engineering/activity-artwork-research.md).
- `Scripts/measure_weather.sh` times WeatherKit for twenty cities, and `Scripts/measure_weather.sh --screen` opens eight cities in the app and reports how long each weather card waited, from the app's own record. Use `DEVICE=<id>` for an iPhone, because the simulator's timings under a UI test vary too much to compare, and `REV=<commit>` for an earlier commit. Results are kept in [the weather note](docs/engineering/weather-latency-research.md).
- Keep on-device Instruments recordings to 25 to 50 seconds, and delete the raw trace files they leave in the temporary folder, as [the profiling notes](docs/engineering/device-profiling-2026-12.md) explain.
