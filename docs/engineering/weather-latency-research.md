# How fast a city's weather should appear

Opening a city showed a spinner in its weather card on every visit. This note records what the research says about waiting, what Apple's WeatherKit terms allow, and how long the weather took before and after the change. Every source below was opened and read. Two studies that refused automated reading (Harrison, Yeo and Hudson's 2010 CHI paper on progress bars, and Mejtoft, Långström and Söderström's 2018 study of skeleton screens) are left out rather than quoted from summaries.

## What the research says

**Under a tenth of a second feels instant, and a second is where attention starts to slip.** The three limits have held since Miller's 1968 work on response time and Card, Robertson and Mackinlay's 1991 CHI paper: 0.1 seconds "is about the limit for having the user feel that the system is reacting instantaneously", 1 second "is about the limit for the user's flow of thought to stay uninterrupted", and 10 seconds "is about the limit for keeping the user's attention focused on the dialogue" ([Nielsen, *Response Time Limits*, 1993, updated 2014](https://www.nngroup.com/articles/response-times-3-important-limits/)). A card that is already filled when the page opens meets the first limit, which no loading indicator can.

**Progress belongs to waits over a second, and a spinner to waits of a few seconds.** Nielsen Norman Group's guidance is to "use a progress indicator for any action that takes longer than about 1.0 second", with a looping indicator "for delays of 2–9 seconds", citing a study in which people shown a moving progress bar were willing to wait about three times longer than people shown nothing ([Sherwin, *Progress Indicators Make a Slow System Less Insufferable*, 2014](https://www.nngroup.com/articles/progress-indicators/), citing Nah, *Behaviour and Information Technology* 23(3), 2004). For waits under a second, "skeleton screens or spinners aren't necessary" ([Tankala, *Skeleton Screens 101*, 2023, reviewed 2026](https://www.nngroup.com/articles/skeleton-screens/)). So the card should hold its shape quietly at first, and show progress only if the wait passes a second.

### What this means for the design

1. The best wait is none, so a city's weather is kept while it is still valid and shown at once on the next visit.
2. A first visit asks for only what the card shows, and starts the moment the city is chosen rather than once the card is drawn, so the request runs while the page slides in.
3. When the weather still isn't there, the card keeps its layout so nothing jumps when it arrives, and shows progress only after a second.

## What Apple's terms allow

- **Keeping data.** "Apple Weather Data may not be cached, pre-fetched, or stored ... other than on a temporary and limited basis" ([Apple Developer Program License Agreement, the WeatherKit attachment, section 1.6](https://developer.apple.com/support/terms/apple-developer-program-license-agreement/)). Every WeatherKit result carries `metadata.expirationDate` (WeatherKit's interface in the iOS 27.3 SDK), so the app keeps a reading until that date and no longer, and never shows one after it.
- **Crediting it.** Apps "must clearly display the Apple Weather trademark ( Weather), as well as the legal link to other data sources" ([WeatherKit, Get started](https://developer.apple.com/weatherkit/get-started/)). The card keeps both.
- **Cost.** Membership "includes up to 500,000 WeatherKit API calls per month" ([agreement, attachment on subscriptions](https://developer.apple.com/support/terms/apple-developer-program-license-agreement/); [Get started](https://developer.apple.com/weatherkit/get-started/)). Keeping readings until they expire also means fewer calls, so prefetching the one city a person is about to open stays well within it.

## Measurements

`Scripts/measure_weather.sh` times WeatherKit itself for twenty cities spread through the catalogue, asking for every forecast, as the card first did, and for current conditions only, then asking again at once. Which request goes first alternates by city, so neither gains from the other warming WeatherKit up. `DEVICE=<id>` runs it on a connected iPhone and `REV=<commit>` measures an earlier commit. `Scripts/measure_weather.sh --screen` opens eight cities in the app instead and reads from the app's own log how long each city's weather took to reach its card, because a UI test looking from outside sees the screen only every hundred milliseconds or so.

WeatherKit on its own, in milliseconds, medians over twenty cities on 17 December 2026.

| Where | First call of a launch | Every forecast | Current conditions | Asked again at once | Valid for |
| --- | --- | --- | --- | --- | --- |
| iPhone 15 Pro Max on Wi-Fi | 268 | 130 | 70 to 106 when asked first | 1 | 300 s |
| Simulator on the Mac's Wi-Fi | about 1,500 | 194 | 110 to 163 when asked first | 1 | 300 s |

Three things follow. WeatherKit itself is quick once it has signed in, well under the one-second limit. Every reading is valid for only five minutes, so saving readings to disk for later visits would almost never help, and Apple's terms prefer that anyway. And WeatherKit keeps readings in memory within a launch, so the slow part of a visit is not WeatherKit but the card, which starts in its loading state, asks only once it is on screen, and fades its spinner out over a third of a second however fast the answer comes.

### The wait a person sees

The app records how long each city's weather took to reach its card, from the moment the card was made, in its own log and, when a UI test launches it with `-recordWeatherTimings`, in a file that `Scripts/measure_weather.sh --screen` copies off an iPhone, whose system log needs administrator rights to collect. Measured on the iPhone 15 Pro Max on Wi-Fi, opening the same eight cities, with runs of the original card and the new one taken in turn so the network changed equally for both.

| | Visits | Weather reached the card, median | Range | Request still running when the card asked, median | Spinner |
| --- | --- | --- | --- | --- | --- |
| Original card | 16 | 258 ms | 235 to 459 ms | 124 ms | On every visit, from the first frame |
| New card | 16 | 201 ms | 183 to 485 ms | 54 ms | Never, since every wait was under a second |

The weather now arrives about 60 milliseconds sooner, because the request starts when the city is chosen and asks for less, and most of what is left is the card being built and drawn, which happens whatever the weather does. The larger change is what a person sees in that fifth of a second: before, a spinner appeared at once on every visit and faded away, and now the card keeps its shape and fills in, with no indicator for a wait the research says people don't notice. A city opened again within five minutes shows its weather on the card's first frame, which the tests check.

The same measurement on the simulator, driven by a UI test, varied from 0.3 to 4.5 seconds between runs of identical code, because a UI test inspects the app through its main thread, so it isn't used for comparisons. The simulator's first call of a launch took about three seconds against the iPhone's 268 milliseconds, and the carousel's prefetch now makes that call at launch, before any city is opened.
