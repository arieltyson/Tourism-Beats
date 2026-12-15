# Restaurant recommendations and best dishes, December 2026

## What changed

"Why It's Recommended" used to be a template that strung together the ranking signals a restaurant had, such as "It stands out for high popularity among visitors and locals". Every restaurant in the list is popular, so that told people nothing. It now says only what sets a restaurant apart, in at most three full sentences and about three lines. The text comes from two places.

- What the editors of the city's Wikivoyage guide wrote about the restaurant, up to two of their sentences. Sentences about prices, hours, directions or facilities are left out, because the page's links cover those. So are fragments under four words and sentences too long for three lines. The quote is credited, with a link, because Wikivoyage text is shared under CC BY-SA 4.0.
- The awards Wikidata records for the restaurant, such as Michelin stars or a Bib Gourmand.

A restaurant with neither shows no card, rather than filler.

A new Best Dish line sits between the recommendation and the links, and names the one dish the guide's editors single out. Where they single none out, the line isn't shown.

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
- Morkes, J. and Nielsen, J. (1997). "Concise, SCANNABLE, and Objective: How to Write for the Web". Concise text measured 58% more usable than a promotional version.
