#!/usr/bin/env python3
"""Builds the bundled walking routes shown for cities with a Walk Score of 90 or more.

Each route visits a few landmarks in the city's historic or commercial core
along real streets, and the script, not a person, decides the order and the
streets. Landmarks are looked up by their OpenStreetMap name, so their
positions come from the map rather than from memory.

How a route is chosen
- The walkable street network comes from OpenStreetMap through the Overpass
  API. Pavements mapped as separate footways are left out, so a route follows
  the named street that a visitor would read on a sign.
- Every pair of landmarks is joined by its shortest walk (Dijkstra), and every
  order of the landmarks is tried. The shortest order whose legs share no
  stretch of street wins, so the route never walks the same block twice.
- A route must fit in 30 minutes at 1.25 m/s. Bohannon and Andrews (2011,
  Physiotherapy 97:182) pooled 23,111 adults and found normal walking speeds
  of 1.24 to 1.43 m/s between the ages of 20 and 69, so the low end leaves
  time for crossings and crowds.

Sources
- OpenStreetMap contributors, through the Overpass API. The data is available
  under the Open Database License, and THIRD_PARTY_NOTICES.md says so for the
  generated file. https://www.openstreetmap.org/copyright

Usage
    python3 Scripts/generate_walking_routes.py "Tourism Beats/Resources/walking_routes.json"

Responses are cached in Scripts/.overpass-cache, so a second run works
offline and gives the same output. Delete the folder to fetch fresh data.
"""

import hashlib
import heapq
import itertools
import json
import math
import pathlib
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

WALKING_SPEED_MPS = 1.25
TIME_BUDGET_MINUTES = 30
MAX_DISTANCE_M = WALKING_SPEED_MPS * TIME_BUDGET_MINUTES * 60

# The streets drawn around the route reach past it by this share of its
# longer side, and at least the minimum, in every direction. The app keeps
# its map between 4:5 and 5:4, so the streets reach every edge whichever way
# the route and the map are shaped.
CONTEXT_MARGIN_SHARE = 0.4
CONTEXT_MARGIN_M = 260
# Near a stop, the way in may also be the way out, such as the path into a
# square that has one entrance.
SPUR_M = 60
# The furthest a landmark may sit from the nearest walkable street.
MAX_SNAP_M = 150
# The furthest the map's position for a landmark may be from the one given.
MAX_LANDMARK_SHIFT_M = 400

OVERPASS_ENDPOINTS = [
    "https://maps.mail.ru/osm/tools/overpass/api/interpreter",
    "https://overpass-api.de/api/interpreter",
    "https://overpass.private.coffee/api/interpreter",
]
USER_AGENT = "walking-route-builder/1.0"
CACHE_DIR = pathlib.Path(__file__).resolve().parent / ".overpass-cache"

WALKABLE = {
    "primary", "primary_link", "secondary", "secondary_link", "tertiary", "tertiary_link",
    "unclassified", "residential", "living_street", "pedestrian", "footway", "path",
    "steps", "service", "trunk", "trunk_link", "cycleway", "track",
}
# Drawn as streets around the route. Footpaths, alleys and service roads only
# appear where the route itself uses them.
CONTEXT = {
    "trunk", "primary", "secondary", "tertiary", "unclassified", "residential",
    "living_street", "pedestrian",
}
MAJOR = {"trunk", "primary", "secondary"}
WATER_KINDS = {
    None, "river", "canal", "lake", "reservoir", "harbour", "lagoon", "basin", "moat",
    "dock", "oxbow", "stream_pool",
}
MIN_WATER_AREA_M2 = 4000

# Each landmark gives the name a visitor knows, the name OpenStreetMap uses
# for it (local or English), and roughly where it is. A fifth value names the
# street its entrance faces, for a landmark so large that its middle is far
# from the door. Its position then gives the door, which joins that street,
# and the map's feature still has to be close by. An empty street name joins
# the door to whichever street is nearest. The order here doesn't matter, because the script works out
# the best one.
CITIES = [
    {
        "city": "Vatican City", "countryCode": "VA", "area": "St. Peter's & Borgo",
        "stops": [
            ("Vatican Museums", "Musei Vaticani", 41.9065, 12.4536, "Viale Vaticano"),
            ("St. Peter's Square", "Piazza San Pietro", 41.9022, 12.4568),
            ("Castel Sant'Angelo", "Castel Sant'Angelo", 41.9031, 12.4663),
        ],
    },
    {
        "city": "Tokyo", "countryCode": "JP", "area": "Marunouchi & Ginza",
        "stops": [
            ("Tokyo Station", "東京駅", 35.6812, 139.7640, "行幸通り"),
            ("Marunouchi Brick Square", "丸の内ブリックスクエア", 35.6784, 139.7634, "丸の内仲通り"),
            ("Yurakucho Station", "有楽町駅", 35.6750, 139.7630),
            ("Ginza 4-chome Crossing", "node:銀座四丁目", 35.6717, 139.7650),
            ("Kabukiza Theatre", "歌舞伎座", 35.6695, 139.7680, "晴海通り"),
        ],
    },
    {
        "city": "New York", "countryCode": "US", "area": "Midtown Manhattan",
        "stops": [
            ("Grand Central Terminal", "Grand Central Terminal", 40.7527, -73.9772),
            ("Bryant Park", "Bryant Park", 40.7541, -73.9836, "West 42nd Street"),
            ("Times Square", "Times Square", 40.7580, -73.9855),
            ("Rockefeller Center", "node:Rockefeller Center", 40.7587, -73.9787),
        ],
    },
    {
        "city": "Monaco", "countryCode": "MC", "area": "Monaco-Ville",
        "stops": [
            ("Port Hercule", "Stade Nautique Rainier III", 43.7362, 7.4219),
            ("Place d'Armes", "Place d'Armes", 43.7330, 7.4189),
            ("Prince’s Palace", "Place du Palais", 43.7311, 7.4209),
            ("Monaco Cathedral", "Cathédrale Notre-Dame-Immaculée", 43.7303, 7.4232),
            ("Oceanographic Museum", "Musée Océanographique", 43.7308, 7.4253),
        ],
    },
    {
        "city": "Monte Carlo", "countryCode": "MC", "area": "Casino Quarter",
        "stops": [
            ("Monte Carlo Casino", "Casino de Monte Carlo", 43.7394, 7.4282),
            ("Boulingrins Gardens", "Jardin des Boulingrins", 43.7400, 7.4264),
            ("Japanese Garden", "Jardin Japonais", 43.7426, 7.4335),
            ("Grimaldi Forum", "Grimaldi Forum", 43.7436, 7.4325),
        ],
    },
    {
        "city": "Paris", "countryCode": "FR", "area": "Île de la Cité & Louvre",
        "stops": [
            ("Notre-Dame", "Cathédrale Notre-Dame de Paris", 48.8534, 2.3490, "Parvis Notre-Dame - Place Jean-Paul II"),
            ("Sainte-Chapelle", "Sainte-Chapelle", 48.8553, 2.3459, "Boulevard du Palais"),
            ("Pont Neuf", "Pont Neuf", 48.8572, 2.3413),
            ("Louvre Pyramid", "Pyramide du Louvre", 48.8611, 2.3358),
        ],
    },
    {
        "city": "Amsterdam", "countryCode": "NL", "area": "Canal Ring",
        "stops": [
            ("Centraal Station", "Amsterdam Centraal", 52.3781, 4.9003, ""),
            ("Dam Square", "Dam", 52.3731, 4.8926),
            ("Westerkerk", "Westerkerk", 52.3746, 4.8840),
        ],
    },
    {
        "city": "Copenhagen", "countryCode": "DK", "area": "Strøget & Nyhavn",
        "stops": [
            ("City Hall Square", "Rådhuspladsen", 55.6759, 12.5690),
            ("Amagertorv", "Amagertorv", 55.6789, 12.5794),
            ("Kongens Nytorv", "Kongens Nytorv", 55.6795, 12.5850, "Kongens Nytorv"),
            ("Nyhavn", "Nyhavn", 55.6800, 12.5895, "Nyhavn"),
        ],
    },
    {
        "city": "Hong Kong", "countryCode": "HK", "area": "Tsim Sha Tsui",
        "stops": [
            ("Star Ferry Pier", "Tsim Sha Tsui Star Ferry Pier", 22.2939, 114.1686),
            ("Clock Tower", "Tsim Sha Tsui Clock Tower", 22.2936, 114.1695),
            ("Avenue of Stars", "Avenue of Stars", 22.2930, 114.1740),
            ("1881 Heritage", "1881 Heritage", 22.2953, 114.1700),
            ("Kowloon Park", "Kowloon Park", 22.3005, 114.1700),
        ],
    },
    {
        "city": "City of Victoria", "countryCode": "HK", "area": "Central",
        "stops": [
            ("Statue Square", "Statue Square", 22.2808, 114.1597),
            ("Lan Kwai Fong", "Lan Kwai Fong", 22.2810, 114.1556),
            ("Tai Kwun", "Tai Kwun", 22.2817, 114.1541),
            ("PMQ", "PMQ", 22.2836, 114.1517),
            ("Man Mo Temple", "Man Mo Temple", 22.2840, 114.1501),
        ],
    },
    {
        "city": "London", "countryCode": "GB", "area": "Westminster",
        "stops": [
            ("Trafalgar Square", "Trafalgar Square", 51.5075, -0.1279, ""),
            ("Horse Guards", "Horse Guards", 51.5046, -0.1270, "Whitehall"),
            ("Parliament Square", "Parliament Square", 51.5008, -0.1264, ""),
            ("London Eye", "London Eye", 51.5033, -0.1196),
        ],
    },
    {
        "city": "Barcelona", "countryCode": "ES", "area": "La Rambla & Gothic Quarter",
        "stops": [
            ("Plaça de Catalunya", "Plaça de Catalunya", 41.3870, 2.1701),
            ("La Boqueria", "Mercat de Sant Josep - La Boqueria", 41.3818, 2.1720, "la Rambla"),
            ("Plaça Reial", "Plaça Reial", 41.3801, 2.1754),
            ("Plaça de Sant Jaume", "Plaça de Sant Jaume", 41.3826, 2.1770),
            ("Barcelona Cathedral", "Catedral de la Santa Creu i Santa Eulàlia", 41.3840, 2.1762),
        ],
    },
    {
        "city": "Florence", "countryCode": "IT", "area": "Centro Storico",
        "stops": [
            ("Duomo", "Cattedrale di Santa Maria del Fiore", 43.7731, 11.2560),
            ("Piazza della Repubblica", "Piazza della Repubblica", 43.7714, 11.2541),
            ("Piazza della Signoria", "Piazza della Signoria", 43.7696, 11.2558),
            ("Uffizi", "Galleria degli Uffizi", 43.7678, 11.2553),
            ("Ponte Vecchio", "Ponte Vecchio", 43.7680, 11.2531),
            ("Santa Croce", "Piazza di Santa Croce", 43.7686, 11.2618),
        ],
    },
    {
        "city": "Bologna", "countryCode": "IT", "area": "Piazza Maggiore",
        "stops": [
            ("Neptune Fountain", "Fontana del Nettuno", 44.4945, 11.3426),
            ("Piazza Maggiore", "Piazza Maggiore", 44.4937, 11.3430),
            ("Archiginnasio", "Archiginnasio Palace and Anatomical Theater", 44.4920, 11.3435, "Via dell'Archiginnasio"),
            ("Two Towers", "Piazza di Porta Ravegnana", 44.4942, 11.3466),
            ("Santo Stefano", "Piazza porticata di Santo Stefano", 44.4930, 11.3470),
            ("San Domenico", "Piazza San Domenico", 44.4899, 11.3434),
        ],
    },
]


# MARK: - Geometry

EARTH_RADIUS_M = 6_371_008.8


def haversine(a, b):
    lat1, lon1, lat2, lon2 = map(math.radians, (a[0], a[1], b[0], b[1]))
    h = math.sin((lat2 - lat1) / 2) ** 2 + math.cos(lat1) * math.cos(lat2) * math.sin((lon2 - lon1) / 2) ** 2
    return 2 * EARTH_RADIUS_M * math.asin(math.sqrt(h))


class Projection:
    """A flat, metre-based plane around one point, accurate to well under a
    metre across a few kilometres."""

    def __init__(self, lat, lon):
        self.lat0, self.lon0 = lat, lon
        self.kx = math.cos(math.radians(lat)) * math.pi * EARTH_RADIUS_M / 180
        self.ky = math.pi * EARTH_RADIUS_M / 180

    def xy(self, p):
        return ((p[1] - self.lon0) * self.kx, (p[0] - self.lat0) * self.ky)

    def latlon(self, q):
        return (q[1] / self.ky + self.lat0, q[0] / self.kx + self.lon0)


def simplify(points, tolerance, projection):
    """Douglas-Peucker in metres, keeping the first and last point."""
    if len(points) < 3:
        return list(points)
    xy = [projection.xy(p) for p in points]
    if math.dist(xy[0], xy[-1]) < 0.01:
        # A closed ring has no baseline to measure from, so split it at the
        # point furthest from its start and simplify each half.
        far = max(range(len(xy)), key=lambda i: math.dist(xy[0], xy[i]))
        if far in (0, len(xy) - 1):
            return list(points)
        return simplify(points[: far + 1], tolerance, projection) + simplify(points[far:], tolerance, projection)[1:]
    keep = [False] * len(points)
    keep[0] = keep[-1] = True
    stack = [(0, len(points) - 1)]
    while stack:
        start, end = stack.pop()
        ax, ay = xy[start]
        bx, by = xy[end]
        dx, dy = bx - ax, by - ay
        length = math.hypot(dx, dy) or 1e-9
        best, index = 0.0, None
        for i in range(start + 1, end):
            px, py = xy[i]
            distance = abs(dy * (px - ax) - dx * (py - ay)) / length
            if distance > best:
                best, index = distance, i
        if index is not None and best > tolerance:
            keep[index] = True
            stack += [(start, index), (index, end)]
    return [p for p, k in zip(points, keep) if k]


def encode_polyline(points):
    """Google's encoded polyline format at five decimal places, about a metre."""
    out, last_lat, last_lon = [], 0, 0
    for lat, lon in points:
        ilat, ilon = round(lat * 1e5), round(lon * 1e5)
        for value in (ilat - last_lat, ilon - last_lon):
            value = ~(value << 1) if value < 0 else value << 1
            while value >= 0x20:
                out.append(chr((0x20 | (value & 0x1F)) + 63))
                value >>= 5
            out.append(chr(value + 63))
        last_lat, last_lon = ilat, ilon
    return "".join(out)


def polygon_area(ring_xy):
    return abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(ring_xy, ring_xy[1:] + ring_xy[:1]))) / 2


def clip_polygon(ring_xy, box):
    """Sutherland-Hodgman against an axis-aligned box (minx, miny, maxx, maxy)."""
    minx, miny, maxx, maxy = box
    edges = [
        (lambda p: p[0] >= minx, lambda a, b: (minx, a[1] + (b[1] - a[1]) * (minx - a[0]) / (b[0] - a[0]))),
        (lambda p: p[0] <= maxx, lambda a, b: (maxx, a[1] + (b[1] - a[1]) * (maxx - a[0]) / (b[0] - a[0]))),
        (lambda p: p[1] >= miny, lambda a, b: (a[0] + (b[0] - a[0]) * (miny - a[1]) / (b[1] - a[1]), miny)),
        (lambda p: p[1] <= maxy, lambda a, b: (a[0] + (b[0] - a[0]) * (maxy - a[1]) / (b[1] - a[1]), maxy)),
    ]
    output = ring_xy
    for inside, intersect in edges:
        if not output:
            break
        points, output = output, []
        for i, current in enumerate(points):
            previous = points[i - 1]
            if inside(current):
                if not inside(previous):
                    output.append(intersect(previous, current))
                output.append(current)
            elif inside(previous):
                output.append(intersect(previous, current))
    return output


def clip_polyline(points_xy, box):
    """Splits a line into the runs that lie inside the box (Liang-Barsky)."""
    minx, miny, maxx, maxy = box
    runs, current = [], []
    for a, b in zip(points_xy, points_xy[1:]):
        t0, t1 = 0.0, 1.0
        dx, dy = b[0] - a[0], b[1] - a[1]
        accepted = True
        for p, q in ((-dx, a[0] - minx), (dx, maxx - a[0]), (-dy, a[1] - miny), (dy, maxy - a[1])):
            if p == 0:
                if q < 0:
                    accepted = False
                    break
            else:
                t = q / p
                if p < 0:
                    t0 = max(t0, t)
                else:
                    t1 = min(t1, t)
                if t0 > t1:
                    accepted = False
                    break
        if not accepted:
            if current:
                runs.append(current)
                current = []
            continue
        start = (a[0] + t0 * dx, a[1] + t0 * dy)
        end = (a[0] + t1 * dx, a[1] + t1 * dy)
        if not current:
            current = [start]
        current.append(end)
        if t1 < 1.0:
            runs.append(current)
            current = []
    if current:
        runs.append(current)
    return [run for run in runs if len(run) >= 2]


def sea_polygons(coastlines_xy, box):
    """Fills the sea inside the box from OpenStreetMap coastlines, which keep
    the land on their left. Each piece of coastline crossing the box is joined
    to the next one by walking the box's edge clockwise, which keeps the water
    inside the ring."""
    minx, miny, maxx, maxy = box
    width, height = maxx - minx, maxy - miny
    perimeter = 2 * (width + height)

    def position(p):
        # Clockwise from the top-left corner, with y pointing north.
        x, y = p
        if abs(y - maxy) < 1e-6:
            return x - minx
        if abs(x - maxx) < 1e-6:
            return width + (maxy - y)
        if abs(y - miny) < 1e-6:
            return width + height + (maxx - x)
        return 2 * width + height + (y - miny)

    def corners_between(start, end):
        corners = [(width, (maxx, maxy)), (width + height, (maxx, miny)),
                   (2 * width + height, (minx, miny)), (perimeter, (minx, maxy))]
        span = (end - start) % perimeter
        result = []
        for offset, corner in sorted(corners, key=lambda c: (c[0] - start) % perimeter):
            if 0 < (offset - start) % perimeter < span:
                result.append(corner)
        return result

    pieces = []
    for line in coastlines_xy:
        pieces += clip_polyline(line, box)
    pieces = [p for p in pieces if len(p) >= 2]
    # Merge pieces that continue one another before matching them to the edge.
    merged = True
    while merged:
        merged = False
        for i, a in enumerate(pieces):
            for j, b in enumerate(pieces):
                if i != j and math.dist(a[-1], b[0]) < 0.5:
                    pieces[i] = a + b[1:]
                    del pieces[j]
                    merged = True
                    break
            if merged:
                break

    # Closed coastlines inside the box are islands, which this map leaves
    # out, because each route stays on one shore.
    open_pieces = [p for p in pieces if math.dist(p[0], p[-1]) > 0.5]
    rings = []
    used = set()
    for i, piece in enumerate(open_pieces):
        if i in used:
            continue
        ring, current = list(piece), i
        used.add(i)
        while True:
            exit_at = position(open_pieces[current][-1])
            candidates = sorted(
                (j for j in range(len(open_pieces))),
                key=lambda j: (position(open_pieces[j][0]) - exit_at) % perimeter,
            )
            following = candidates[0]
            entry_at = position(open_pieces[following][0])
            ring += corners_between(exit_at, entry_at)
            if following == i:
                break
            if following in used:
                break
            used.add(following)
            ring += open_pieces[following]
            current = following
        rings.append(ring)
    return rings


# MARK: - Overpass

def overpass(query):
    CACHE_DIR.mkdir(exist_ok=True)
    key = hashlib.sha256(query.encode()).hexdigest()[:24]
    cached = CACHE_DIR / f"{key}.json"
    if cached.exists():
        return json.loads(cached.read_text())

    body = urllib.parse.urlencode({"data": query}).encode()
    delay = 5
    for attempt in range(6):
        for endpoint in OVERPASS_ENDPOINTS:
            request = urllib.request.Request(endpoint, data=body, headers={"User-Agent": USER_AGENT})
            try:
                with urllib.request.urlopen(request, timeout=180) as response:
                    text = response.read().decode()
                data = json.loads(text)
            except (urllib.error.URLError, TimeoutError, json.JSONDecodeError) as error:
                print(f"  {endpoint} failed ({error}), trying the next", file=sys.stderr)
                continue
            if "remark" in data and not data.get("elements"):
                print(f"  {endpoint} answered: {data['remark']}", file=sys.stderr)
                continue
            cached.write_text(json.dumps(data))
            return data
        time.sleep(delay)
        delay *= 2
    raise SystemExit("Every Overpass endpoint failed; try again later.")


def bbox_string(south, west, north, east):
    return f"{south:.6f},{west:.6f},{north:.6f},{east:.6f}"


# MARK: - Landmarks

def split_kind(osm_name):
    """A name such as "node:銀座四丁目" asks for that kind of feature only, for
    a crossing that shares its name with the district around it."""
    kind, _, name = osm_name.partition(":")
    if kind in {"node", "way", "relation"} and name:
        return kind, name
    return None, osm_name


def locate_landmarks(spec):
    """Finds each landmark by name near the position given, and uses the
    map's position for it."""
    parts = []
    for _, osm_name, lat, lon, *_ in spec["stops"]:
        escaped = split_kind(osm_name)[1].replace("\\", "\\\\").replace('"', '\\"')
        around = f"(around:{MAX_LANDMARK_SHIFT_M},{lat},{lon})"
        parts.append(f'nwr["name"="{escaped}"]{around};')
        parts.append(f'nwr["name:en"="{escaped}"]{around};')
    data = overpass(f"[out:json][timeout:90];({''.join(parts)});out center tags;")

    located = []
    for display, osm_name, lat, lon, *entrance in spec["stops"]:
        wanted_kind, wanted_name = split_kind(osm_name)
        matches = []
        for element in data["elements"]:
            tags = element.get("tags", {})
            if wanted_name not in (tags.get("name"), tags.get("name:en")):
                continue
            if wanted_kind and element["type"] != wanted_kind:
                continue
            # Bus stops, docks and stations named after the landmark.
            if tags.get("public_transport") in {"platform", "stop_position", "stop_area"}:
                continue
            if tags.get("type") == "route" or tags.get("highway") == "bus_stop" or tags.get("railway") == "platform":
                continue
            if tags.get("amenity") in {"bicycle_rental", "parking", "taxi"}:
                continue
            point = (element["lat"], element["lon"]) if "lat" in element else (
                element["center"]["lat"], element["center"]["lon"])
            matches.append((haversine(point, (lat, lon)), element["type"], element["id"], point))
        if not matches:
            raise SystemExit(f"{spec['city']}: no map feature named {osm_name!r} near {lat}, {lon}")
        # Prefer the feature itself over an entrance or a stop named after it.
        rank = {"relation": 0, "way": 1, "node": 2}
        matches.sort(key=lambda m: (rank[m[1]], m[0]))
        _, kind, ident, point = matches[0]
        located.append({
            "name": display, "osm": f"{kind}/{ident}",
            "point": (lat, lon) if entrance else point,
            "street": entrance[0] or None if entrance else None,
        })
    return located


# MARK: - Street network

def is_latin(text):
    return all(ord(c) < 0x250 or c in "’‘·" for c in text)


def display_names(ways):
    """Each street's name as a visitor reads it, by way.

    A name in Latin script stays as the signs give it. A name in another
    script, such as 晴海通り, takes the English name its ways most often
    carry, because mappers spell one street several ways and the map should
    call it one thing."""
    votes = {}
    for way in ways.values():
        tags = way.get("tags", {})
        name, english = tags.get("name"), tags.get("name:en")
        if name and english and not is_latin(name):
            counts = votes.setdefault(name, {})
            counts[english] = counts.get(english, 0) + 1
    names = {}
    for way_id, way in ways.items():
        name = way.get("tags", {}).get("name")
        if name and not is_latin(name) and name in votes:
            counts = votes[name]
            name = max(sorted(counts), key=counts.get)
        names[way_id] = name
    return names


def is_walkable(tags):
    highway = tags.get("highway")
    if highway not in WALKABLE:
        return False
    # Pavements mapped beside a street are left out, so the route follows
    # the street itself, except on a bridge whose road carries no one on foot.
    is_bridge = tags.get("bridge") not in {None, "no"}
    if (tags.get("footway") == "sidewalk" or tags.get("path") == "sidewalk") and not is_bridge:
        return False
    if tags.get("footway") == "crossing":
        return False
    # Station concourses and subways, which a street map can't show.
    # A passage through a building at street level, such as a colonnade or an
    # archway, is still part of the street.
    if tags.get("indoor") not in {None, "no"} or tags.get("tunnel") not in {None, "no", "building_passage"}:
        return False
    if tags.get("location") == "underground" or tags.get("layer", "0").startswith("-"):
        return False
    if tags.get("level", "0").lstrip().startswith("-"):
        return False
    # Footbridges inside stations and skyways between buildings.
    if highway in {"footway", "path", "steps"} and tags.get("layer", "0") != "0" and tags.get("bridge") in {None, "no"}:
        return False
    # Where pavements are mapped as their own ways, the road between them is
    # often marked foot=no. The route follows the street's centre line, which
    # stands for its pavements, so a city street counts whatever that says,
    # unless it is a bridge or tunnel that only cars use.
    if tags.get("foot") in {"no", "private"}:
        if highway not in CONTEXT or tags.get("bridge") not in {None, "no"}:
            return False
    if tags.get("access") in {"no", "private"} and tags.get("foot") not in {"yes", "designated", "permissive"}:
        return False
    # A city's trunk roads have pavements, often mapped separately, but an
    # expressway built for cars doesn't.
    if tags.get("motorroad") == "yes" or tags.get("expressway") == "yes":
        return False
    if highway == "service" and tags.get("service") in {"parking_aisle", "drive-through"}:
        return False
    return True


def fetch_network(south, west, north, east):
    box = bbox_string(south, west, north, east)
    return overpass(f'[out:json][timeout:120];way["highway"]({box});out body geom;')


def fetch_water(south, west, north, east):
    box = bbox_string(south, west, north, east)
    return overpass(
        "[out:json][timeout:120];("
        f'way["natural"="water"]({box});'
        f'relation["natural"="water"]({box});'
        f'way["natural"="coastline"]({box});'
        f'way["waterway"="riverbank"]({box});'
        ");out geom;"
    )


def build_graph(network):
    nodes, edges, ways = {}, {}, {}
    for way in network["elements"]:
        if way["type"] != "way":
            continue
        tags = way.get("tags", {})
        if not is_walkable(tags):
            continue
        ways[way["id"]] = way
        ids, geometry = way["nodes"], way["geometry"]
        for (a, pa), (b, pb) in zip(zip(ids, geometry), zip(ids[1:], geometry[1:])):
            nodes[a] = (pa["lat"], pa["lon"])
            nodes[b] = (pb["lat"], pb["lon"])
            length = haversine(nodes[a], nodes[b])
            key = (min(a, b), max(a, b))
            if key not in edges or edges[key][0] > length:
                edges[key] = (length, way["id"])
    adjacency = {}
    for (a, b), (length, way_id) in edges.items():
        adjacency.setdefault(a, []).append((b, length, way_id))
        adjacency.setdefault(b, []).append((a, length, way_id))
    return nodes, adjacency, ways


def snap_to_street(point, adjacency, nodes, edge_way, allowed_ways=None):
    """The point on the nearest walkable street, added to the network as a
    node of its own, so a stop sits beside its landmark rather than at the
    nearest corner."""
    projection = Projection(*point)
    best = (math.inf, None, None)
    for (a, b), way_id in edge_way.items():
        if allowed_ways is not None and way_id not in allowed_ways:
            continue
        ax, ay = projection.xy(nodes[a])
        bx, by = projection.xy(nodes[b])
        dx, dy = bx - ax, by - ay
        length_squared = dx * dx + dy * dy
        t = 0.0 if length_squared == 0 else max(0.0, min(1.0, -(ax * dx + ay * dy) / length_squared))
        distance = math.hypot(ax + t * dx, ay + t * dy)
        if distance < best[0]:
            best = (distance, (a, b), t)
    _, edge, t = best
    if edge is None:
        raise SystemExit("No street to join a stop to")
    a, b = edge
    if t < 0.02 or t > 0.98:
        return a if t < 0.5 else b

    way_id = edge_way.pop(edge)
    ax, ay = projection.xy(nodes[a])
    bx, by = projection.xy(nodes[b])
    node = min(min(nodes), 0) - 1
    nodes[node] = projection.latlon((ax + t * (bx - ax), ay + t * (by - ay)))
    adjacency[a] = [e for e in adjacency[a] if e[0] != b]
    adjacency[b] = [e for e in adjacency[b] if e[0] != a]
    adjacency[node] = []
    for end in (a, b):
        length = haversine(nodes[node], nodes[end])
        adjacency[node].append((end, length, way_id))
        adjacency[end].append((node, length, way_id))
        edge_way[(min(node, end), max(node, end))] = way_id
    return node


def largest_component(adjacency):
    seen, best = set(), set()
    for start in adjacency:
        if start in seen:
            continue
        component, stack = {start}, [start]
        while stack:
            for neighbour, _, _ in adjacency[stack.pop()]:
                if neighbour not in component:
                    component.add(neighbour)
                    stack.append(neighbour)
        seen |= component
        if len(component) > len(best):
            best = component
    return best


def dijkstra(adjacency, source, target, blocked=frozenset()):
    distances, previous = {source: 0.0}, {}
    queue = [(0.0, source)]
    while queue:
        distance, node = heapq.heappop(queue)
        if node == target:
            break
        if distance > distances.get(node, math.inf):
            continue
        for neighbour, length, _ in adjacency[node]:
            if (min(node, neighbour), max(node, neighbour)) in blocked:
                continue
            candidate = distance + length
            if candidate < distances.get(neighbour, math.inf):
                distances[neighbour] = candidate
                previous[neighbour] = node
                heapq.heappush(queue, (candidate, neighbour))
    if target not in distances:
        return math.inf, []
    path = [target]
    while path[-1] != source:
        path.append(previous[path[-1]])
    return distances[target], path[::-1]


def path_edges(path):
    return {(min(a, b), max(a, b)) for a, b in zip(path, path[1:])}


def best_order(adjacency, stop_nodes, spurs=frozenset()):
    """The shortest order of every stop whose legs never share a street.

    Every order is tried, which is exact and fast for the five or six stops a
    30-minute walk can hold. Where the shortest legs would overlap, the later
    leg is routed again around the streets already walked. The few metres
    in and out of a square or forecourt (spurs) may be walked twice, because
    there is no other way to visit it."""
    count = len(stop_nodes)
    legs = {}
    for i in range(count):
        for j in range(count):
            if i != j:
                legs[(i, j)] = dijkstra(adjacency, stop_nodes[i], stop_nodes[j])

    best = (math.inf, None, None)
    for order in itertools.permutations(range(count)):
        if order[0] > order[-1]:
            continue  # The same walk backwards; the forward one is tried too.
        lower_bound = sum(legs[(a, b)][0] for a, b in zip(order, order[1:]))
        if lower_bound >= best[0]:
            continue
        walked, total, paths = set(), 0.0, []
        for a, b in zip(order, order[1:]):
            length, path = legs[(a, b)]
            edges = path_edges(path)
            if (edges & walked) - spurs:
                length, path = dijkstra(adjacency, stop_nodes[a], stop_nodes[b], frozenset(walked - spurs))
                edges = path_edges(path)
            if not path:
                total = math.inf
                break
            walked |= edges
            total += length
            paths.append(path)
        if total < best[0]:
            best = (total, order, paths)

    return best


# MARK: - A city

def street_runs(route_nodes, edge_way, names, nodes):
    """The named streets along the route, in order, each with its length."""
    runs = []
    for a, b in zip(route_nodes, route_nodes[1:]):
        name = names[edge_way[(min(a, b), max(a, b))]]
        length = haversine(nodes[a], nodes[b])
        if runs and runs[-1]["name"] == name:
            runs[-1]["points"].append(nodes[b])
            runs[-1]["length"] += length
        else:
            runs.append({"name": name, "points": [nodes[a], nodes[b]], "length": length})
    return runs


def build_city(spec):
    print(f"{spec['city']}…", file=sys.stderr)
    landmarks = locate_landmarks(spec)
    lats = [l["point"][0] for l in landmarks]
    lons = [l["point"][1] for l in landmarks]
    center = ((min(lats) + max(lats)) / 2, (min(lons) + max(lons)) / 2)
    projection = Projection(*center)

    # Fetch generously, so the shortest walk between two stops is never cut
    # off by the edge of the download.
    pad = 700
    sw = projection.latlon((min(projection.xy(l["point"])[0] for l in landmarks) - pad,
                            min(projection.xy(l["point"])[1] for l in landmarks) - pad))
    ne = projection.latlon((max(projection.xy(l["point"])[0] for l in landmarks) + pad,
                            max(projection.xy(l["point"])[1] for l in landmarks) + pad))
    network = fetch_network(sw[0], sw[1], ne[0], ne[1])
    nodes, adjacency, ways = build_graph(network)
    component = largest_component(adjacency)
    adjacency = {n: [e for e in edges if e[0] in component] for n, edges in adjacency.items() if n in component}
    edge_way = {}
    for a, edges in adjacency.items():
        for b, _, way_id in edges:
            edge_way[(min(a, b), max(a, b))] = way_id

    stop_nodes = []
    for landmark in landmarks:
        street = landmark["street"]
        allowed = {w for w, way in ways.items() if way.get("tags", {}).get("name") == street} if street else None
        if allowed is not None and not allowed:
            raise SystemExit(f"{spec['city']}: no walkable street named {street!r}")
        nearest = snap_to_street(landmark["point"], adjacency, nodes, edge_way, allowed)
        distance = haversine(nodes[nearest], landmark["point"])
        if distance > MAX_SNAP_M:
            raise SystemExit(f"{spec['city']}: {landmark['name']} is {distance:.0f} m from any street")
        print(f"    {landmark['name']}: {landmark['osm']} at {landmark['point'][0]:.5f}, "
              f"{landmark['point'][1]:.5f}, joins the streets {distance:.0f} m away", file=sys.stderr)
        stop_nodes.append(nearest)

    spurs = frozenset(
        edge for edge in edge_way
        if any(max(haversine(nodes[edge[0]], nodes[s]), haversine(nodes[edge[1]], nodes[s])) <= SPUR_M
               for s in stop_nodes)
    )
    total, order, paths = best_order(adjacency, stop_nodes, spurs)
    if order is None:
        raise SystemExit(f"{spec['city']}: no order of the stops avoids walking a street twice")
    for position, (index, path) in enumerate(zip(order, paths)):
        length = sum(haversine(nodes[a], nodes[b]) for a, b in zip(path, path[1:]))
        print(f"    {landmarks[index]['name']} → {landmarks[order[position + 1]]['name']}: {length:.0f} m",
              file=sys.stderr)
    if total > MAX_DISTANCE_M:
        raise SystemExit(
            f"{spec['city']}: the best route is {total:.0f} m, over the {MAX_DISTANCE_M:.0f} m "
            f"a {TIME_BUDGET_MINUTES}-minute walk allows")

    route_nodes = [paths[0][0]]
    for path in paths:
        route_nodes += path[1:]
    walked = [(min(a, b), max(a, b)) for a, b in zip(route_nodes, route_nodes[1:])]
    if len({e for e in walked if e not in spurs}) != len([e for e in walked if e not in spurs]):
        raise SystemExit(f"{spec['city']}: the route walks a street twice")

    route_points = [nodes[n] for n in route_nodes]
    stops = []
    for index in order:
        node = stop_nodes[index]
        stops.append({
            "name": landmarks[index]["name"],
            # The map feature the stop was found from, so it can be checked.
            "osm": landmarks[index]["osm"],
            "point": [round(nodes[node][0], 6), round(nodes[node][1], 6)],
        })

    # The map's frame: the route plus a margin, and the streets inside it.
    route_xy = [projection.xy(p) for p in route_points]
    xs, ys = [x for x, _ in route_xy], [y for _, y in route_xy]
    longest = max(max(xs) - min(xs), max(ys) - min(ys))
    reach = longest / 2 + max(CONTEXT_MARGIN_M, CONTEXT_MARGIN_SHARE * longest)
    middle = ((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2)
    frame = (middle[0] - reach, middle[1] - reach, middle[0] + reach, middle[1] + reach)
    route_ways = {edge_way[e] for e in path_edges(route_nodes)}

    streets = []
    for way_id, way in ways.items():
        tags = way.get("tags", {})
        highway = tags["highway"]
        if highway not in CONTEXT and way_id not in route_ways:
            continue
        points = [(g["lat"], g["lon"]) for g in way["geometry"]]
        for run in clip_polyline([projection.xy(p) for p in points], frame):
            latlon = [projection.latlon(q) for q in run]
            simplified = simplify(latlon, 2.0, projection)
            if sum(haversine(a, b) for a, b in zip(simplified, simplified[1:])) < 15:
                continue
            streets.append({
                "kind": "major" if highway in MAJOR else "minor",
                "line": encode_polyline(simplified),
            })

    water = []
    water_data = fetch_water(*projection.latlon((frame[0], frame[1])), *projection.latlon((frame[2], frame[3])))
    coastlines = []
    for element in water_data["elements"]:
        tags = element.get("tags", {})
        if tags.get("natural") == "coastline":
            coastlines.append([projection.xy((g["lat"], g["lon"])) for g in element["geometry"]])
            continue
        if tags.get("water") not in WATER_KINDS:
            continue
        # Each body of water is its outer rings and the islands cut out of
        # them, such as the Île de la Cité in the Seine, filled even-odd.
        if element["type"] == "way":
            outers, inners = [[(g["lat"], g["lon"]) for g in element["geometry"]]], []
        else:
            members = [m for m in element.get("members", []) if m.get("geometry")]
            outers, inners = (
                join_rings([[(g["lat"], g["lon"]) for g in m["geometry"]] for m in members if m.get("role") == role])
                for role in ("outer", "inner")
            )
        body, has_outer = [], False
        for index, ring in enumerate(outers + inners):
            ring_xy = [projection.xy(p) for p in ring]
            is_outer = index < len(outers)
            if is_outer and polygon_area(ring_xy) < MIN_WATER_AREA_M2:
                continue
            clipped = clip_polygon(ring_xy, frame)
            if len(clipped) >= 3 and polygon_area(clipped) >= (MIN_WATER_AREA_M2 if is_outer else 1):
                body.append(clipped)
                has_outer = has_outer or is_outer
        if has_outer:
            water.append(body)
    water += [[ring] for ring in sea_polygons(coastlines, frame) if polygon_area(ring) >= MIN_WATER_AREA_M2]
    water = [
        [encode_polyline(simplify([projection.latlon(q) for q in ring], 3.0, projection)) for ring in body]
        for body in water
    ]

    runs = street_runs(route_nodes, edge_way, display_names(ways), nodes)
    labels = {}
    for run in runs:
        if run["name"] and (run["name"] not in labels or labels[run["name"]]["length"] < run["length"]):
            labels[run["name"]] = run
    labels = sorted(
        (r for r in labels.values() if r["length"] >= 90),
        key=lambda r: -r["length"],
    )

    minutes = total / WALKING_SPEED_MPS / 60
    print(f"  {total:.0f} m, {minutes:.0f} min, stops {[s['name'] for s in stops]}", file=sys.stderr)
    return {
        "city": spec["city"],
        **({"administrativeArea": spec["administrativeArea"]} if spec.get("administrativeArea") else {}),
        "countryCode": spec["countryCode"],
        "area": spec["area"],
        "distanceMeters": round(total),
        "minutes": max(5, round(minutes / 5) * 5),
        "stops": stops,
        "path": encode_polyline(simplify(route_points, 1.5, projection)),
        "streetNames": [
            {"name": r["name"], "line": encode_polyline(simplify(r["points"], 1.5, projection))}
            for r in labels
        ],
        "streets": sorted(streets, key=lambda s: (s["kind"], s["line"])),
        "water": sorted(water),
    }


def join_rings(lines):
    """Joins a multipolygon's outer ways end to end into closed rings."""
    rings, pending = [], [list(line) for line in lines if len(line) >= 2]
    while pending:
        ring = pending.pop()
        changed = True
        while changed and ring[0] != ring[-1]:
            changed = False
            for i, line in enumerate(pending):
                if line[0] == ring[-1]:
                    ring += line[1:]
                elif line[-1] == ring[-1]:
                    ring += line[::-1][1:]
                elif line[-1] == ring[0]:
                    ring = line + ring[1:]
                elif line[0] == ring[0]:
                    ring = line[::-1] + ring[1:]
                else:
                    continue
                del pending[i]
                changed = True
                break
        if ring[0] == ring[-1] and len(ring) >= 4:
            rings.append(ring)
    return rings


def main():
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    # Naming cities after the output builds only those, for trying out stops.
    only = set(sys.argv[2:])
    routes = [build_city(spec) for spec in CITIES if not only or spec["city"] in only]
    routes.sort(key=lambda r: (r["countryCode"], r["city"]))
    output = pathlib.Path(sys.argv[1])
    output.write_text(json.dumps(routes, ensure_ascii=False, separators=(",", ":")) + "\n")
    print(f"Wrote {len(routes)} routes, {output.stat().st_size // 1024} KB, to {output}", file=sys.stderr)


if __name__ == "__main__":
    main()
