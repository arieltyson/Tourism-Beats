<div align="center">

# Tourism Beats: Travel Guide 🌍🎶

<kbd>
    <img src="docs/assets/banner.png" alt="Tourism Beats, every city has a beat." width="1000" height="500">
</kbd>

## Project Description 🎨

**Tourism Beats: Travel Guide** is a free travel guide and trip planner app for iPhone and iPhone Duo. It helps travelers explore cities, find the best things to do and places to eat, and plan every day of a trip, with no account, no ads and no tracking.

Tourism Beats is a native iOS app covering 545 cities in 218 countries. You can spin a 3D globe, find cities on a full-screen map, and page through each city's weather, local time, trending music, top activities, restaurants, walkability, visa rules and safety advice. Music comes from Apple Music through MusicKit, while activities and restaurants are ranked from Apple Maps, OpenStreetMap, Wikivoyage, Wikipedia and Wikidata. A food journal keeps your restaurants, dishes and meal photos, and trip planning, a flight countdown with a Home Screen widget and a bucket list round out the app.

</div>

## At a Glance 🧭

- **What is Tourism Beats?** A travel guide, trip planner and food journal for iPhone covering 545 cities in 218 countries.
- **What can I do with it?** Explore a city's weather, local time, music, safety, visa rules, walkability, top activities and restaurants, get a suggested day-by-day itinerary, keep a food journal and a bucket list, and count down to your flight.
- **Is it good for food lovers?** Yes. Each city's restaurants put Michelin-starred places alongside the ones diners rate highest, with a short note on what sets each apart. A journal ranks the world's fifteen gastronomic capitals, from Tokyo, Paris and Lyon to San Sebastián, Bangkok and Lima, on Michelin stars, The World's 50 Best Restaurants and culinary heritage.
- **Does it work on iPhone Duo?** Yes. Unfolded, Home, city pages and the food journal open into two-page layouts made for the larger display.
- **What does it cost?** It's free, with no ads, subscriptions or in-app purchases.
- **What about privacy?** Trips, journals and photos stay on your iPhone, and translation and labelling happen on the device. The app never asks for your location. See the [privacy policy](PRIVACY.md).

<div align="center">

## Technologies Used 💻

Built with native Apple frameworks, Apple platform services and lightweight web APIs, with no third-party SDKs.

### Frameworks

- [x] **SwiftUI** for declarative UI with `@Observable`, `NavigationStack`, the `Tab` API and `MeshGradient`
- [x] **Observation** for state, through `@Observable` view models
- [x] **SwiftData** to store restaurants, meal photos, trip itineraries and the bucket list
- [x] **WidgetKit** for flight countdowns shared through an App Group
- [x] **EventKitUI** for a permission-free New Event sheet that adds flights to any calendar account
- [x] **MapKit** for the world map, city search, restaurant and activity discovery, and walking route maps
- [x] **CoreLocation** for city distances and nearby filtering
- [x] **WeatherKit** for live conditions
- [x] **MusicKit** for Apple Music city charts, playlists and artwork
- [x] **SceneKit** for the 3D Earth on the home screen
- [x] **AVFoundation** for audio-session-aware playback
- [x] **Foundation Models** for on-device cuisine labels and the dishes a guide singles out
- [x] **Translation** to translate local-language Wikipedia articles on the device
- [x] **NaturalLanguage** to check that a suggested dish is food and to keep staff names out of recommendations
- [x] **PhotosUI** for the out-of-process photo picker
- [x] **UIKit** for quick actions, mail and SceneKit hosting
- [x] **OSLog** for structured logging across services
- [x] **Swift Concurrency** with `async` and `await`, actors and structured tasks throughout

### APIs & Web Services

- [x] **Apple Music API** for catalog charts, playlists and track metadata
- [x] **Spotify handoff** to open a song in the Spotify app or on the web, with no sign-in
- [x] **Apple Maps search** for city search, attraction demand and restaurant rankings
- [x] **Overpass API (OpenStreetMap)** for places of interest and restaurant details
- [x] **Wikipedia** for city and activity summaries, and the opening of a notable restaurant's article
- [x] **Wikivoyage** for travel-guide listings and its editors' notes on restaurants
- [x] **Wikidata** for Michelin stars, awards and the articles that describe each place
- [x] **Wikimedia Commons** for activity and destination images, including photos geotagged at a place

### Data Sources

- [x] **Visa requirements** for all 39,601 passport and destination pairs (Passport Index data, February 2026), offline
- [x] **Safety advisories** with each country's advisory level, offline
- [x] **Restaurant awards** for every city's starred, awarded and notable restaurants, from Wikidata, shipped with the app

</div>

## Architecture 🏗️

- **Pattern** MVVM with `@Observable` view models on the main actor and actor-based services
- **Navigation** `NavigationStack` with `NavigationPath` for programmatic routing and pop-to-root
- **Concurrency** Swift 6 strict concurrency, with every slow source given a time limit
- **Caching** Restaurant and activity guides are kept in memory and on disk, and a saved guide shows at once while a fresh one loads in the background
- **Target** iOS 26.0 and later, Swift 6.2, Xcode 26

## Features 🌟

- 🌐 **545 Cities** in 218 countries on every continent, found by name, country, or state and province
- 🗺️ **Interactive Map** with city pins and search
- 🌍 **3D Globe** with a featured city carousel on the home screen
- 🎵 **Trending Music** from city-specific Apple Music playlists
- 🏛️ **Top Activities** from OpenStreetMap, Wikivoyage and Apple Maps, described from Wikipedia and each a tap away in Google Maps. Each card shows a photo of the place, with its photographer and licence credited on the place's page, or Apple's Look Around or satellite view of where it stands, so no card is left blank ([why](docs/engineering/activity-artwork-research.md))
- 🍴 **Top Restaurants** ranked on what Apple Maps' diners rate highest and on Michelin stars and other awards, with up to three starred places among the first six, a two or three sentence note from Wikipedia or Wikivoyage on why each is worth a visit, and the dish a guide singles out where one does, filtered by any of dozens of cuisines
- 🍽️ **Food Journal** to track restaurants, best dishes and meal photos in each city. A new journal opens on the world's fifteen gastronomic capitals, ranked on Michelin stars, The World's 50 Best Restaurants and culinary heritage, with the five best cuisines from the TasteAtlas Awards a filter away
- ✈️ **Trip Planner** to create and manage itineraries, and to fill any trip or day with suggested sights and restaurants from the city guide, grouped by area, centred on your hotel when you add one, and reviewed before they're added
- ✈️ **Flight Countdown** in Settings, then Tools. It counts down to any flight, yours or a loved one's, found by airline and airport name or city. The count moves from months and days to days and hours to hours and minutes as departure nears, on one of five card designs or up to four of your own photos, each framed by dragging and pinching. A small or medium Home Screen widget counts down to your next flight and moves on once it departs, and a flight can be added to Apple, Google, Outlook or Notion Calendar without calendar access
- ✅ **Bucket List** in Settings, then Tools, for the places you dream of and the things you want to do. One search finds countries and the app's cities, a city can be added or removed from its page, and items are checked off as you go, with fireworks waiting on an empty list
- 🌤️ **Live Weather** from WeatherKit, fetched as soon as a city is chosen and kept for the five minutes each reading is valid, so it is usually there when the page opens ([why](docs/engineering/weather-latency-research.md))
- 🕐 **Local Time** with a live clock for every city, its hands sweeping and its face light by day and dark by night there
- 🚶 **Walkability** scores and pedestrian insights. In each Walker's Paradise, with a Walk Score of 90 or more, a tap on Walking opens a minimap of a walk through the core of under 30 minutes, with numbered stops, arrows and the names of the streets it follows
- 🛂 **Visa Requirements** for any passport and destination
- 🛡️ **Safety Advisories** with country risk levels and travel warnings
- 📱 **iPhone Duo** support. Unfolded, Home becomes a two-page spread, city pages set photos beside facts and songs beside their artwork, and guides and journals show more at once. Folded, it's the iPhone app you know
- ♿ **Accessibility** with WCAG AA contrast, Dynamic Type, VoiceOver and Reduce Motion support
- 🎨 **Dark Mesh Gradients** in 34 dark-palette `MeshGradient` backgrounds

<div align="center">

## Contributing ⚙️

We welcome contributions from developers and enthusiasts who are passionate about creating immersive mobile experiences. If you have an idea for a new feature or a code improvement, feel free to fork the repository, make your changes and open a pull request.

## License 🪪

This project is licensed under the MIT License, so you can modify, distribute and use the code with credit to the original creators.

</div>

## Data Sources

The airport and airline directories, the walking routes and the restaurant awards are bundled for offline use, and restaurant notes quote Wikipedia and Wikivoyage, which the app credits under Acknowledgements in the Settings app. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for sources and licences.
