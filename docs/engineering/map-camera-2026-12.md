# Map camera, December 2026

## The question

Grey squares showed on the Explore map as it came back from a city. MapKit draws that neutral grey, RGB (38, 39, 42) in the dark muted style, wherever a tile hasn't loaded yet, and the app can't draw over it. The question was whether moving the camera less would reduce that churn and make navigation feel lighter.

## What the recording showed

The December 15 screen recording was measured frame by frame at 30 frames a second, counting the share of the map that was placeholder grey. Every grey episode on the map came straight after returning from a city that had been opened from search.

| Return from | Grey for | Most of the map grey at once |
| --- | --- | --- |
| Tokyo | about 730 ms | 97% |
| Berlin | about 670 ms | 80% |
| Beijing | about 930 ms | 92% |
| Vancouver | about 270 ms | 43% |

Each shows the same pattern, which is a small drawn rectangle, the close view the map had been left at, shrinking in a field of grey. Opening a city set the map to a 2 degree view of it while its pages covered the map, and coming back zoomed out twentyfold to a 40 degree view. That is about four zoom levels, flown through a region that had never been drawn, so MapKit had to fetch and draw tiles for each level on the way.

## What was measured

The camera moves were timed with the map's own rendering callbacks, from the move until `mapViewDidFinishRenderingMap(_:fullyRendered:)` reported the map whole and it stayed that way. They ran on the iPhone 15 Pro Max (iOS 27.2.1) and in the simulator, eight trials each, with every trial on a different city so no move benefited from tiles another had loaded.

| Move | Median until drawn | Slowest |
| --- | --- | --- |
| Tap a pin, zooming to 2 degrees (before) | 1,200 ms | 2,113 ms |
| Tap a pin, zooming in at most two levels (after) | 885 ms | 982 ms |
| Back from search, 2 degrees zooming out to 40 (before) | 1,060 ms | 1,127 ms |
| Back to the map as it was left (after) | 0 ms | 0 ms |

Coming back to a map that hasn't moved costs nothing, because MapKit has nothing new to draw. MapKit also doesn't draw while the map is covered, so setting a new region behind a city's pages doesn't load it in advance.

Grey itself could not be reproduced on a bare map, even on the phone, because tiles load quickly when nothing else is happening. In the app, the zoom ran during the navigation transition while a city's pages were being torn down. A run of the real Explore screen on the phone, tapping a pin, confirming, opening the city and coming back, compared the two versions over six cities:

| | Before | After |
| --- | --- | --- |
| Zoom on tapping a pin | about 19 times closer, over four levels | two to three times closer |
| Camera movement on coming back | 1,029 to 1,063 ms of zooming out | none |

## The evidence for moving less

- Animating a change of viewpoint helps people build a mental map of a space they are navigating, with no cost in task time (Bederson and Boltman, "Does Animation Help Users Build Mental Maps of Spatial Information?", InfoVis 1999). A tap still eases toward the pin, because that move shows where the chosen city is. Coming back to the view the person left shows nothing new, so it doesn't move.
- About 35% of US adults over 40 have measurable vestibular dysfunction (Agrawal and others, Archives of Internal Medicine, 2009), and WCAG 2.2's Animation from Interactions criterion asks that motion triggered by an interaction can be turned off. The map now follows Reduce Motion for every camera move and when a cluster opens out.

## What changed

- `MapCamera` holds where the map looks and whether it animates. A tapped pin zooms in at most two levels, four times closer, and never nearer than a 2 degree view, and Cancel eases back to where the person was.
- Coming back from a city, however it was opened, leaves the map exactly where it was. That also fixes a related problem, because the old zoom-out ran on every appearance, so switching tabs and back zoomed the map out around the last city again.
- With Reduce Motion on, the map changes view without animating.

## Limits

The grey depends on the network and on Apple's tile servers, so it can still appear when someone pans or zooms into a region for the first time. The measurements came from one iPhone on Wi-Fi, and the frame counts from the recording are accurate to one frame, about 33 ms.
