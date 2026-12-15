# Restaurant recommendations and best dishes, December 2026

## What changed

"Why It's Recommended" used to be a template that strung together the ranking signals a restaurant had, such as "It stands out for high popularity among visitors and locals". Every restaurant in the list is popular, so that told people nothing. It now says only what sets a restaurant apart, in at most three full sentences and about three lines. The text comes from two places.

- What the editors of the city's Wikivoyage guide wrote about the restaurant, up to two of their sentences. Sentences about prices, hours, directions or facilities are left out, because the page's links cover those. So are fragments under four words and sentences too long for three lines. The quote is credited, with a link, because Wikivoyage text is shared under CC BY-SA 4.0.
- The awards Wikidata records for the restaurant, such as Michelin stars or a Bib Gourmand.

A restaurant with neither shows no card, rather than filler.

A new Best Dish line sits between the recommendation and the links, and names the one dish the guide's editors single out. Where they single none out, the line isn't shown.

## Second round, after review on a phone

Three failures showed on the phone. The French Laundry was missing from Napa. Lasarte, Barcelona's three-star restaurant, said only that it was "recognised in the Michelin Guide". And one page recommended a restaurant for a waitress's Tuesday shift. The sources had been too thin and the filters too loose, so this round changed four things.

- **Expert recognition adds restaurants, not only detail.** Wikidata records Michelin stars as a count on the award, which is now read. A starred restaurant Apple Maps' popularity ranking left out is added and looked up by name for its address. Starred restaurants rank first, three stars before two and one, because once a restaurant holds a star its crowd rating stops mattering to diners (Anderson and Magruder, 2012). FiveThirtyEight found the two broadly agree, with crowd ratings also rising with price. At most three of a city's first six are starred, so the list still shows where most visitors eat.
- **Closed restaurants and lost stars are left out.** That covers any restaurant Wikidata marks dissolved or closed, any award with an end date, and any restaurant whose Wikipedia article says it "was a restaurant" or "closed in".
- **Wikipedia comes first.** The opening of a restaurant's English Wikipedia article is written to be objective, which was 27% more usable than promotional text in Morkes and Nielsen's study. It is read for the restaurants that will be shown, and the full article is searched for a signature dish. The city's Wikivoyage district pages are now read as well as its main page, which for Barcelona adds 76 listings.
- **Sentences must say why, and stay true.** The writer picks the sentences that name an award, a ranking, a chef or what the place is known for. It leaves out sentences that only repeat the name, city and country, that name a member of staff rather than a chef, owner or founder, or that depend on a day of the week, a price or opening hours. Pronunciation guides and brackets are removed.

On the iPhone, through the real pipeline, 63 of the top six restaurants in 15 cities (90 in all) had a recommendation. In an earlier probe of five cities, the first version wrote one for about one in five. Cities whose restaurants aren't covered by Wikipedia, Wikidata or Wikivoyage, such as Tokyo's and Sanaa's top six, still have none, and best dishes stayed rare at 2 of 90. Free sources name a signature dish for very few restaurants. Even The French Laundry's Wikipedia article doesn't mention "Oysters and Pearls".

### Third round, local-language articles and saved awards

Many cities' notable restaurants are written about only in their own language. Within 15 km of central Tokyo, Wikidata lists 112 restaurants, and 51 have a Japanese Wikipedia article but no English one. When there's no English article, the app now reads the one in the country's language and translates its first three sentences on the device, with Apple's Translation framework, so nothing leaves the phone. It translates only languages the person already has installed, because installing one needs their consent. The on-device language model was tried first, but it invented an owner's name for Sukiyabashi Jiro, while the Translation framework only translates.

Wikidata took between 2 and 16 seconds to answer the same Paris query, depending on its load, and a guide waits only 3 seconds once Apple Maps has answered, so large cities often lost their starred restaurants. Each city's awards are now saved on the phone for two weeks, because Michelin publishes once a year. The query also finishes in the background when the guide stops waiting, so the next visit has the awards.

On the iPhone, a returning visit's top six had a recommendation for 6 of 6 restaurants in Paris (none before), 3 in Tokyo (none before), 3 in Kyoto, 2 in Seoul and 4 in Bangkok.

Apple Maps was also returning the person's own neighbourhood for cities within about 100 km of them, because a search region is only a hint, so Victoria showed no restaurants for someone near Vancouver. Every city search now sets `regionPriority` to `.required`.

## How the best dish is found, and why this way

Studies that rank a restaurant's dishes from reviews count how often each dish is mentioned. Gu and Yoo (2011) reported 0.90 accuracy for picking popular menu items that way, and Chao and others found that the most mentioned dish isn't always the one people recommend. The app has no review data and no paid service, so it relies on what is free and explicit, which is an editor writing that a restaurant is "famous for", "known for" or "specialising in" a dish, or telling the reader to "try" one.

Each method was measured on guide text it hadn't been tuned on. That text was Wikivoyage Eat listings for the app's own cities, taken in turn as tuning and held-out sets, and then district pages of large cities, which no rule had seen. A dish counted as right only if it was a dish the restaurant is singled out for, named fully and correctly.

| Method | Held-out set | Right |
| --- | --- | --- |
| Cue phrases and rules | 106 cities (333 descriptions) | about 20 of 25 |
| Rules with more filters | 150 cities (432 descriptions) | 23 of 33 |
| Rules with more filters | 225 cities (798 descriptions) | 41 of 55 |
| Rules, a food check and the weakest cue removed | district pages of 34 cities (390 descriptions) | 12 of 16 |
| The same | district pages of 32 more cities (340 descriptions) | 6 of 11 |
| Cue phrases decide, the on-device model names, every check applies | both district sets (730 descriptions), on an iPhone 15 Pro Max | 33 of 35 |

The rules were good at telling whether a description singles a dish out at all, and poor at where its name starts and ends ("Rapid service and classic sandwiches"). Apple's on-device language model was the reverse. It named dishes precisely, but also named dishes that were merely listed ("Menu: fish, scallops, crab"). So each does its part.

1. A cue phrase must single a dish out, or the model isn't asked. The cue "the best X in town" isn't used, because on held-out guides it named the kind of place ("the best diner") 9 times out of 13.
2. The on-device model copies the dish's name from the description.
3. The answer counts only if it appears word for word inside a cue's phrase, isn't the room, a drink, a cuisine, a meal time or a broad kind of food, has no numbers, and is food by meaning. The last check uses Apple's on-device English word embedding. A word counts as food when it sits within a cosine distance of 1.0 of a food word such as "meat", "soup" or "pastry", which separated "noodles" (0.52) and "steak" (0.76) from "charm" (1.02) and "service" (1.27). A word the embedding doesn't know, such as "tafelspitz" or "manduguk", is nearly always a dish's own name.

The two misses in the final set were "soul food", a cuisine, and "premium beef", an ingredient. "Soul food" is now refused. Without Apple Intelligence or the embedding, no dish is named, because the rules alone were right too rarely to show.

About one guide description in twenty singles out a dish this way, and only restaurants that Apple Maps ranks and the guide lists can have one. So most restaurants show no Best Dish line. That is the cost of never showing a guessed one.

## Verified on device

The real pipeline ran on the iPhone 15 Pro Max for thirteen cities. The Merchantman in Charlottetown, whose guide says "Known for its oysters", showed Oysters as its best dish, and Quintonil in Mexico City showed its Michelin recognition. Restaurants with nothing specific showed neither card.

## Sources

- Gu, J. and Yoo, S. (2011). "Mining popular menu items of a restaurant from web reviews". Springer.
- Chao, J. and others. "Dish Discovery via Word Embeddings on Restaurant Reviews".
- Morkes, J. and Nielsen, J. (1997). "Concise, SCANNABLE, and Objective: How to Write for the Web". Concise text measured 58% more usable than a promotional version, and objective text 27%.
- Anderson, M. and Magruder, J. (2012). "Learning from the Crowd: Regression Discontinuity Estimates of the Effects of an Online Review Database". The Economic Journal.
- Silver, N. (2015). "Yelp and Michelin Have The Same Taste In New York Restaurants". FiveThirtyEight.
