# Artwork for activity cards

A city's Top Activities shows six cards, and until December 2026 a card whose place had no Wikipedia or Wikidata photo showed a purple gradient with a sparkles badge. This note records what the published evidence says about images on listing cards, which free sources can fill the gap and on what terms, and how much the change moved the numbers. Every source below was opened and read, and two that refused automated reading (the ScienceDirect hotel-list study and the INFORMS full text) are left out rather than quoted from search summaries.

## What the evidence says

**People look at images that carry information and skip decoration.** Nielsen Norman Group's eyetracking work found that "users pay attention to information-carrying images" and "ignore purely decorative images that don't add real content to the page", and that photos of real things are treated as content while generic stock imagery is ignored ([Nielsen, *Photos as Web Content*, 2010, reviewed 2026](https://www.nngroup.com/articles/photos-as-web-content/)). The gradient is decoration by that definition, because it looks the same for a glacier garden as for a shopping street, so it gives the eye nothing to use and reads as missing content.

**A real photo of the place itself is worth more than a stand-in.** In a panel of 7,423 Airbnb properties over 16 months, properties with verified photos had 8.98 percent higher occupancy than those with host-taken photos, and most measured image qualities correlated with demand in the expected direction ([Zhang, Lee, Singh and Srinivasan, *Management Science* 68(8), 2022](https://econpapers.repec.org/RePEc:inm:ormnsc:v:68:y:2022:i:8:p:5644-5666)). This supports preferring a genuine photo of the specific place whenever one can be found.

**Going from no image to one image changes behaviour the most.** Across properties in TripAdvisor's 25 most reviewed cities in July and August 2014, going from no photos to at least one photo came with 138 percent more engagement and a 225 percent higher likelihood of a booking enquiry, while going from one to more than 100 photos added comparatively little (151 and 238 percent) ([TripAdvisor, 2014](https://tripadvisor.mediaroom.com/2014-09-03-Responding-to-reviews-online-drives-booking-enquiries-study-reveals)). This is a company study that reports associations rather than causes, so it is weaker evidence, but it points the same way. Filling every empty card matters more than adding a second photo to cards that have one.

### What this means for the design

1. A photo of the actual place comes first, from any free source that can be verified to show that place.
2. A wrong photo is worse than none, because it is confident misinformation, so a candidate photo is used only when its title names the place and it was taken close to it.
3. When no photo exists, the card shows imagery that is still true and informative about the place, such as Apple's street-level Look Around view or a satellite view of the exact spot. Both are real pictures of where the person would stand, which is the information the studies above say people look for.
4. Only a place with no coordinates falls back to an illustration, and that illustration says what kind of place it is (a church, a museum, a viewpoint) rather than decorating.

## Free sources and their terms

| Source | What it gives | Cost | Terms that shape the code |
| --- | --- | --- | --- |
| Wikidata `P18` and Wikipedia page images | A chosen photo for places with an article or item, already used | Free | Images live on Wikimedia Commons, so Commons' attribution terms apply |
| OpenStreetMap `wikimedia_commons` and `image` tags | A Commons file the mapper attached to the place | Free | `wikimedia_commons` holds `File:` or `Category:` values, and the wiki says to prefer it to `image`, whose licensing "might be missed by a direct link" and which offers "no guarantee whatsoever that you can display this image" ([Key:wikimedia_commons](https://wiki.openstreetmap.org/wiki/Key:wikimedia_commons), [Key:image](https://wiki.openstreetmap.org/wiki/Key:image)). So only `File:` values on Commons are used |
| Wikimedia Commons geosearch | Geotagged photos near a coordinate, with titles | Free | `list=geosearch` runs on Commons through the GeoData extension and works as a generator with `prop` modules ([API:Geosearch](https://www.mediawiki.org/wiki/API:Geosearch)). Requests must send an informative User-Agent with contact details or they may be blocked ([User-Agent policy](https://foundation.wikimedia.org/wiki/Policy:Wikimedia_Foundation_User-Agent_Policy)) |
| Apple Look Around | A street-level photo of the spot where Apple has coverage | Free with MapKit | `MKLookAroundSceneRequest(coordinate:)` returns no scene where there is no coverage, and `MKLookAroundSnapshotter` renders a still image (MapKit headers in the iOS 27.3 SDK) |
| Apple satellite snapshot | A 3D satellite view of any coordinate on Earth | Free with MapKit | Apple's logo and legal notices must not be removed, and map data may be cached only "on a temporary and limited basis" ([Apple Developer Program License Agreement, Attachment 6, sections 2.1 and 2.5](https://developer.apple.com/support/terms/apple-developer-program-license-agreement/)). So snapshots stay in memory only, and map artwork carries an Apple Maps credit |

Commons photos are mostly under Creative Commons licences, whose credit line needs the author's name, the work's title where given, and the licence, in a format "reasonable to the medium or means" ([Commons:Credit line](https://commons.wikimedia.org/wiki/Commons:Credit_line), [Reusing content outside Wikimedia](https://commons.wikimedia.org/wiki/Commons:Reusing_content_outside_Wikimedia)). The app credits its sources in Settings, so Commons, OpenStreetMap and Apple Maps are credited there, and each photo's own page stays one tap away from the activity's detail screen.

Paid sources such as Google Places photos were not considered, because the app spends no money on data.

## Measurements

`Scripts/measure_activity_artwork.sh` builds each city's guide as a first visit would, with the app's own pipeline on the check simulator, for thirty cities spread evenly through the catalogue plus Zermatt, and counts the first ten cards, which is what fits on an iPhone 17 Pro. `Scripts/compare_activity_artwork.py` compares two runs.

The first two runs weren't repeatable, with 61 photos in one and 87 in the next, because a city's guide changes with how fast OpenStreetMap's Overpass server answers. Portland got no cards at all in one run and Belgrade went from 2 photos to 10. The measurement now waits five seconds between cities, as Overpass asks of clients, retries a guide that came back without OpenStreetMap up to three times, and marks each city complete or not, so runs are compared only on cities complete in both. Two baseline runs of the code before this work then agreed within two cards.

| Run | Cities compared | Cards | With a photo | With a location |
| --- | --- | --- | --- | --- |
| Before, first run | 29 | 290 | 83 (29%) | 273 (94%) |
| Before, second run | 29 | 290 | 85 (29%) | 270 (93%) |

So before this work, seven of every ten activity cards showed the purple gradient, while more than nine in ten had a location that Apple's views could show.

After the change, measured the same way on the same cities, against each baseline on the cities that were complete in both runs.

| Compared with | Cities compared | Photos before | Photos after |
| --- | --- | --- | --- |
| First baseline | 25 | 72 of 250 (29%) | 92 of 250 (37%) |
| Second baseline | 24 | 73 of 240 (30%) | 91 of 240 (38%) |

The two baselines differ by a point and the change adds eight, so about one in nine of the cards that were blank now shows a photo of the place, from Wikivoyage's listings, OpenStreetMap's tags, Wikidata and geotagged Commons photos. Every other card with a location, 93 percent of all cards, shows Apple's Look Around or satellite view of the spot, and the few with no location show an illustration of what kind of place they are, so no card shows the gradient any more.

Single cities still move from run to run, such as Cluj-Napoca, which had 7 and then 3 photos across the two baselines alone, because the sources rank places slightly differently each time. The totals are what to compare.
