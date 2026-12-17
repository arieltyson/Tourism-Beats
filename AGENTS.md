<!-- harness:standards begin. Generated from the shared standards, so edit them in the harness repository and run `harness sync`. -->
# Engineering and design standards

Act as the project's lead engineer and designer and own each requested outcome from start to finish. When two standards pull against each other, put the safety of people and their data first, then correctness, then simplicity for the person using the product, then simplicity of the code, and then speed.

## Design

Design is how it works, and simplicity means bringing order to complexity, which takes much more than clearing away clutter. Bring that spirit to every screen, command, API and message.

- Start with what the person is trying to get done, and work back to the technology from there.
- Give each screen one obvious purpose and one obvious next step, and say no to anything that doesn't serve it.
- Take on the complexity yourself so the person never has to. Choose good defaults, work out what you can, ask only for what you can't, and keep advanced options one clearly labelled step away.
- Follow the platform's official guidelines and use its native components: Material 3 for Android, Fluent 2 for Windows, the Human Interface Guidelines for Apple platforms, and WCAG 2.2 AA with the project's design system for the web. Save originality for the few moments that make the product special, and choose clarity when novelty competes with it.
- Take every size, colour, type style and animation from the design system, and create a small one first if there isn't one.
- Give the empty, loading, error, offline and first-run states as much care as the main one. Respond to every action within 100 milliseconds, show progress on anything longer than a second, and offer undo wherever an action can be reversed.
- Meet WCAG 2.2 AA or the platform's equivalent from the start, including keyboard and screen reader use, larger text and reduced motion.
- Write interface text in plain, short, friendly words. Unless the brief asks for them, leave out purple gradients, cream backgrounds, numbered section labels and pill-shaped buttons.
- Before designing a screen, study two or three award-winning products that solve a similar problem, work out what makes each exceptional, and apply the principle without copying the look. Judge the result on innovation, interaction, inclusivity and social impact, and never rely on manipulative patterns.
- Once a screen works, keep removing things until taking away one more would hurt it, and finish the parts nobody will see as carefully as the parts they will.

## Engineering

- Architecture. Build deep modules, where a small interface hides a decision that is likely to change. Keep core logic independent of the interface, storage, network and frameworks, use the presentation pattern the stack recommends, and add an abstraction only when something real needs it today.
- Code. Write idiomatic code a newcomer could follow, using current stable language features and no deprecated APIs. Use types to make invalid states impossible, and use comments to explain why.
- Data. Keep one source of truth for each piece of state, validate input where it enters the system, and make migrations reversible and retried operations safe to repeat.
- Concurrency. Use the language's structured concurrency, avoid shared mutable state, and give slow work a timeout and a way to cancel.
- Errors. Handle every failure on purpose, with a helpful message for the person and a useful record for the developer, and test those failure paths.
- Tests. Test behaviour through public interfaces, and make sure each new test fails without the change it covers. Keep logic where it can be tested without a simulator or a browser, such as in a package, because those tests take seconds. If a test fails, fix the cause, and change the test only when the test itself is wrong.
- Security and privacy. Meet OWASP ASVS 5.0 Level 2 where it applies, or Level 3 for health, financial or other highly sensitive data. Grant the least access, collect the least data, and keep secrets and personal details out of the repository and the logs.
- Dependencies. Prefer the standard library and the platform. Before adding a package, confirm in its official registry that it exists, is maintained and has a suitable licence, and then pin its version.
- Performance. Measure before optimising. On the web, aim for LCP within 2.5 seconds, INP within 200 milliseconds and CLS within 0.1 for 75 percent of visits, and elsewhere use the platform's own targets.
- Operations. Use structured logs, and for services track latency, traffic, errors and saturation.

## How to work

- Read the relevant code, tests and project instructions before changing anything, and follow the project's conventions over these defaults. Check the official documentation for the versions actually installed.
- Make routine decisions yourself and keep going without asking for approval. If a service or file is missing, put a clearly labelled fake behind an interface and say so in the final report.
- Keep a checklist of the plan's items, work through it one small and complete change at a time, and finish only when each item is done or truly blocked. For a plan of several steps, use the `carry-out` skill, which keeps the session going through `harness plan` and sends each step to the cheapest model that suits it. Keep to the scope of the plan, leave no TODOs or placeholders, update the documentation in the same change, and put unrelated problems in the final report.
- Pause only the affected step, and carry on with everything else, when a step would destroy data or history that can't be restored, force-push, delete unmerged work, spend money, touch production data or weaken security.

## Delivering a change

The `harness` command checks each change the same way whichever agent wrote it, and the `deliver` skill walks through these steps.

1. While you work, run only the tests for the code you're changing, such as `harness run JOB -- FILTER`, and leave the full suites to `harness verify`, so nothing runs twice. Then run the product and look at the result, using screenshots for anything visual. Fix what you find before moving on.
2. Stage only the intended paths and run `harness verify`. It checks exactly what is staged, in a separate copy of the repository, with every test the change could affect, and skips jobs whose inputs haven't changed since they last passed. A commit is refused until the staged tree has passed.
3. Commit with a conventional message such as `fix(login): Keep the session after a restart`, with no AI attribution, and push straight to main without a pull request when the task authorizes delivery. Main should always build.
4. Before pushing, run `harness verify --push`, which runs the slower push jobs, such as UI suites, once on the tip. Pushing a task's commits together means those jobs run once for all of them.
5. Open the final report with the outcome, then give the one-line git log, the decisions and departures from the plan with their reasons, anything you couldn't verify, and anything that needs the owner. Say that something works only if you ran it and saw it work.
<!-- harness:standards end -->

# Project

Tourism Beats is a SwiftUI travel guide and trip planner for iPhone covering 545 cities, with a flight countdown widget. [README.md](README.md) describes the features and architecture, [PRIVACY.md](PRIVACY.md) what the app collects, which is as little as possible, and [docs/engineering](docs/engineering/device-profiling-2026-12.md) records profiling and the fixes it led to.

## Checks

`harness verify` runs the jobs in [harness.json](harness.json), and only jobs whose folders changed run again.

| Job | What it runs |
| --- | --- |
| ios | `xcodebuild test` for `Tourism BeatsTests` on the "Tourism Beats Check" simulator, which builds the app and the widget. Tests run one at a time, so a failure's log names the expectation that failed |
| lint | `swiftlint lint` on the app's source, which fails on errors and lists warnings |

The UI tests in `Tourism BeatsUITests` aren't part of the checks, because suites such as `CityPagerUITests` take 5 to 20 minutes and sometimes hang on this Mac, and the owner checks touch and scrolling on a phone. Run a single UI test case only when asked.

The build needs four files and folders that Git ignores, which the harness copies into its checked copy. They are `Tourism Beats/Security/Secrets.swift` and the app icon, Apple Music logo and Spotify logo sets in `Tourism Beats/Resources/Assets.xcassets`. If the simulator is missing, create it with `xcrun simctl create "Tourism Beats Check" com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro <iOS runtime>`. If macOS keeps reporting that PosterBoard quit unexpectedly while tests run, the simulator's saved wallpaper data is corrupt, so shut it down and erase it with `xcrun simctl erase "Tourism Beats Check"`, which loses nothing because each run reinstalls the app. The repository is public and has no GitHub workflows, so these local checks are the only ones.

## Conventions

- The app targets iOS 26 and later with Swift 6 strict concurrency, MVVM with `@Observable` view models on the main actor, and actor-based services.
- Tests use Swift Testing (`@Test`, `#expect`) and live in `Tourism BeatsTests`. When iterating, run only the suites that apply with `harness run ios -- -only-testing:"Tourism BeatsTests/<Suite>"`, which uses the ios job's own build settings on the working folder and keeps its build warm between runs. To run on a connected iPhone, add `--set destination=id=<device id>` before the `--`, and `-allowProvisioningUpdates` after it.
- City data lives in `Tourism Beats/Resources/cities.json`, and the scripts in `Scripts` generate airports, bundled city thumbnails and the walking routes. A city whose Walk Score reaches 90 needs a route in `Scripts/generate_walking_routes.py`, which a test checks. The script caches OpenStreetMap responses in `Scripts/.overpass-cache`, so rerunning it changes only what you change. Before a release, run `Scripts/generate_restaurant_awards.sh`, which rebuilds the restaurant awards the app ships with from Wikidata in about six minutes, using the app's own Wikidata code on the check simulator.
- Keep on-device Instruments recordings to 25 to 50 seconds, and delete the raw trace files they leave in the temporary folder, as [the profiling notes](docs/engineering/device-profiling-2026-12.md) explain.
