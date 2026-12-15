# Device profiling, December 2026

## How it was measured

On December 2, 2026 a Release build ran on an iPhone 15 Pro Max (iOS 27.2.1) under Instruments, using the Animation Hitches template with the Time Profiler added, and symbolicated with the build's dSYM. There were three runs, one each for the home carousel and opening a city, swiping through the city pages, and panning and zooming the map. Each was kept to 25 to 50 seconds, because the Hitches template writes a raw system trace of several gigabytes into the temporary folder, and that file isn't always removed when a recording stops.

## What it found

| Where | Hitch | Main thread cause |
| --- | --- | --- |
| Opening a city from home | 613 ms, and 1.66 s on a cold launch | The tap switched to the Map tab, so one frame built the map, its `MKMapView` and map styles, and three city pages |
| Dragging the carousel | A steady run of one and two frame drops | `HomeViewModel.localTime(for:at:)` reset a shared `DateFormatter`'s time zone for every card on every frame, about 143 ms over the swipes |
| Launch | About 140 ms | `EarthView` decoded an 8192 by 4096 night texture on the main thread |
| Zooming the map out | A drop about every 0.35 s | 544 plain pins with no view provider, so MapKit built a marker for each |
| Every tab change | Small | `WorldView.init` rebuilt the city search index that State then discarded |

Swiping through the five city pages was mostly smooth, with only scattered single frame drops, so the pager work in [city-detail-interaction-fixes.md](city-detail-interaction-fixes.md) held up.

## What changed

- A featured city opens on the Home tab's own stack, so the map is never built to show it, and Back returns to the carousel.
- The pager builds only the first page as a city opens, and the rest one at a time once it is still.
- Each carousel clock is formatted once a minute, in the reader's own clock style.
- The night texture is 4096 by 2048 and decodes off the main thread.
- City pins share one reusable marker that clusters, and a cluster zooms in when tapped.
- The search index is built on the first typed query.

The Explore map's grey squares on returning from a city were measured separately in [map-camera-2026-12.md](map-camera-2026-12.md).
