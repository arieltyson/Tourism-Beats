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
