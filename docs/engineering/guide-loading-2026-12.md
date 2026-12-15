# How quickly a city's restaurants and activities load, December 2026

A city's restaurant and activity guides start loading in the background a moment after the city opens, so the wait people noticed, about two seconds on the restaurants page, was the tail of a much longer build. A response within a second keeps a person's flow of thought, and after ten seconds their attention goes elsewhere (Nielsen, 1993), so the aim was to bring most visits under a second.

## What a first visit cost

Measured on an iPhone 15 Pro Max with the saved guides cleared, through the app's own services.

| City | Apple Maps | Wikidata | Restaurants in all | Activities in all |
| --- | --- | --- | --- | --- |
| Paris | 0.7 s | 11.4 s | 18.5 s | 3.5 s |
| Tokyo | 0.5 s | 2.8 s | 12.6 s | 6.3 s |
| Vancouver | 0.5 s | 0.6 s | 6.8 s | 6.5 s |
| Lisbon | 0.5 s | 2.3 s | 11.2 s | 4.0 s |

In Paris, the restaurant guide spent 3 seconds waiting for its other sources, 6.4 seconds looking up starred restaurants Apple Maps had missed one at a time, 3.7 seconds reading Wikipedia, and 5.4 seconds on on-device cuisine labels. The activity guide spent most of its time in a 3-second wait for OpenStreetMap, which often didn't answer in time. Reading a saved guide took under 10 milliseconds.

## What changed

1. **A saved guide is shown at once.** A guide past its lifetime but under a month old is shown straight away, and a fresh one is built in the background for the next visit. Only a guide older than a month, or none at all, is waited for. `GuideFreshness` holds this rule for both guides.
2. **Time limits end on time.** `Task.value(within:)`, which sets every grace period in the guides, cancelled slow work at its deadline but then waited for that work to finish, and a translation only notices cancellation when it's done. Tokyo's 3-second limit on reading Wikipedia took 9.4 seconds. It now answers at the deadline and leaves the cancelled work to wind down on its own.
3. **Awards ship with the app.** Wikidata took from half a second to 16 seconds to answer for a city, and Michelin publishes once a year, so `restaurant_awards.json` holds every city's starred, awarded and Wikipedia-described restaurants, 3,062 of them in 600 KB. A guide uses its own saved copy from Wikidata first, then the shipped one, and asks Wikidata only for a city the app doesn't cover. Once the shipped copy is two weeks old it is refreshed in the background. `Scripts/generate_restaurant_awards.sh` rebuilds it with the app's own Wikidata code in about six minutes, and should be run before each release.
4. **Slow steps run alongside the sources.** The shipped awards name the best-known restaurants and their articles, so those articles are read from the start, and the starred restaurants Apple Maps missed are looked up as soon as Apple Maps answers, while the slower sources finish. Only the six most starred are looked up, all at once, because Apple allows an app 50 searches a minute and a guide already makes seven, and the rest come from Wikidata alone. Articles in other languages are translated a language at a time in one batch.
5. **The list shows as soon as it's ranked.** The on-device model's cuisines and best dishes, which took 3 to 5.4 seconds, now fill in once they're ready. They never change the order, so nothing moves, and trip plans, which pair meals by cuisine, still wait for them.
6. **Loading starts sooner.** The guides now start half a second after a city opens instead of a second, which is still after the 0.35-second push transition. Starting when a map pin is tapped was left out, because a tap only asks whether to explore the city, and starting both guides then would spend Apple Maps' allowance on cities people decline.

## After

Measured the same way, with every saved guide cleared.

| City | Restaurants before | Restaurants after | Top six with a recommendation |
| --- | --- | --- | --- |
| Paris | 18.5 s | 6.0 s | 6 |
| Tokyo | 12.6 s | 6.5 s | 3 |
| Vancouver | 6.8 s | 3.0 s | 2 |
| Lisbon | 11.2 s | 5.5 s | 3 |

The remaining time is two 3-second grace periods, one for OpenStreetMap and Wikivoyage and one for the articles still being read, which keep the guide's stars and recommendations. Any visit after the first shows a saved guide in under 10 milliseconds.

## References

- Nielsen, J. (1993). "Response Times: The 3 Important Limits". Nielsen Norman Group. <https://www.nngroup.com/articles/response-times-3-important-limits/>
